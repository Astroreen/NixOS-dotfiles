"""Short, reversible pauses for T3 provider scopes on hercules (cgroup v2)."""

import errno
import os
from pathlib import Path
import re
import subprocess
import sys
import time

GIB = 1024**3
POLL = 2
MAX_PAUSE = 30
COOLDOWN = 120
SCOPE = re.compile(r"t3code-(claude|acp|codex)-[0-9a-f]{8}\.scope")
ROOT = Path(f"/sys/fs/cgroup/user.slice/user-{os.getuid()}.slice/"
            f"user@{os.getuid()}.service/app.slice/app-t3code.slice")


def number(path):
    return int(path.read_text().strip())


def pressure(root):
    lines = (root / "memory.pressure").read_text().splitlines()
    full = next(line for line in lines if line.startswith("full "))
    return float(dict(field.split("=") for field in full.split()[1:])["avg10"])


def reclaim(scope, amount):
    # Reclaim may block under contention. Keep the supervisor free to thaw.
    try:
        (scope / "memory.reclaim").write_text(f"{amount} swappiness=150")
    except OSError as exc:
        # EAGAIN is normal when the kernel could only reclaim part of the target.
        if exc.errno not in (errno.EAGAIN, errno.ENOENT):
            print(f"reclaim {scope.name}: {exc}", flush=True)


class Guard:
    def __init__(self, root, state):
        self.root = root
        self.state = state
        self.paused = {}
        self.cooldown = {}
        self.hot = 0
        self.next_pause = 0
        self.worker = None

    def scopes(self):
        agents = self.root / "app-t3code-agents.slice"
        return {p.name: p for p in agents.glob("app-t3code-agents-*.slice/*.scope")
                if SCOPE.fullmatch(p.name)}

    def thaw(self, marker, scope):
        # Never thaw a manually frozen scope or one recreated with the same name.
        if scope is not None:
            try:
                if marker.read_text() == str(scope.stat().st_ino):
                    (scope / "cgroup.freeze").write_text("0")
                    print(f"resumed {scope.name}")
            except FileNotFoundError:
                pass
        marker.unlink(missing_ok=True)

    def recover(self):
        scopes = self.scopes()
        for marker in self.state.glob("*.scope"):
            if SCOPE.fullmatch(marker.name):
                self.thaw(marker, scopes.get(marker.name))

    def pause(self, scope, size, now):
        marker = self.state / scope.name
        # Persist intent before freezing so ExecStopPost can undo even a SIGKILL.
        marker.write_text(str(scope.stat().st_ino))
        (scope / "cgroup.freeze").write_text("1")
        self.paused[scope.name] = now
        self.next_pause = now + 8
        print(f"paused {scope.name} ({size / GIB:.2f} GiB)")
        # Keep most of the working set resident for short pauses.
        if self.worker is None or self.worker.poll() is not None:
            amount = min(size // 3, GIB)
            self.worker = subprocess.Popen(
                [sys.executable, __file__, "--reclaim", str(scope), str(amount)]
            )

    def tick(self, now):
        scopes = self.scopes()
        self.cooldown = {n: t for n, t in self.cooldown.items() if t > now and n in scopes}
        for name in list(self.paused):
            if name not in scopes:
                self.thaw(self.state / name, None)
                del self.paused[name]
        if not scopes:
            self.hot = 0
            return

        used = number(self.root / "memory.current")
        psi = pressure(self.root)
        # Ignore short build bursts and high occupancy without actual stalls.
        self.hot = self.hot + 1 if used >= 16 * GIB and psi >= 5 else 0
        if self.paused:
            name = next(iter(self.paused))
            if used < 14 * GIB or psi < 2 or now - self.paused[name] >= MAX_PAUSE:
                self.thaw(self.state / name, scopes[name])
                del self.paused[name]
                self.cooldown[name] = now + COOLDOWN
                self.next_pause = now + 8
                return

        if self.hot < 3 or now < self.next_pause or len(self.paused) >= 2:
            return

        candidates = []
        active = 0
        for name, scope in scopes.items():
            if name in self.paused:
                continue
            try:
                if number(scope / "cgroup.freeze"):
                    continue
                size = number(scope / "memory.current")
            except FileNotFoundError:
                continue
            active += 1
            if name not in self.cooldown and size >= GIB // 2:
                # A shared Codex app-server may host several threads. Prefer
                # an individual Claude/ACP scope, then the largest working set.
                candidates.append((not name.startswith("t3code-codex-"), size, scope))
        if active > 1 and candidates:
            _, size, scope = max(candidates)
            try:
                self.pause(scope, size, now)
            except FileNotFoundError:
                (self.state / scope.name).unlink(missing_ok=True)


if __name__ == "__main__":
    if sys.argv[1:2] == ["--reclaim"]:
        reclaim(Path(sys.argv[2]), int(sys.argv[3]))
    else:
        guard = Guard(ROOT, Path(os.environ["RUNTIME_DIRECTORY"]))
        guard.recover()
        if "--recover" not in sys.argv:
            print(f"monitoring {ROOT}")
            while True:
                guard.tick(time.monotonic())
                time.sleep(POLL)
