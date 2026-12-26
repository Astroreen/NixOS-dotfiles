"""Simulate agent churn and pressure without touching live cgroups."""

from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from t3_memory import GIB, Guard, MAX_PAUSE


class GuardTest(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.state = self.root / "state"
        self.state.mkdir()
        self.guard = Guard(self.root, self.state)
        self.agents = self.root / "app-t3code-agents.slice/app-t3code-agents-test.slice"
        self.agents.mkdir(parents=True)
        self.codex = self.scope("codex", 4)
        self.claude = self.scope("claude", 2)
        self.set_load(18, 30)
        worker = patch("t3_memory.subprocess.Popen")
        self.spawn = worker.start()
        self.addCleanup(worker.stop)

    def scope(self, kind, gib):
        scope = self.agents / f"t3code-{kind}-12345678.scope"
        scope.mkdir()
        (scope / "cgroup.freeze").write_text("0")
        (scope / "memory.current").write_text(str(gib * GIB))
        return scope

    def set_load(self, gib, psi):
        (self.root / "memory.current").write_text(str(gib * GIB))
        (self.root / "memory.pressure").write_text(f"full avg10={psi} avg60=0 avg300=0")

    def ticks(self, *times):
        for now in times:
            self.guard.tick(now)

    def test_pressure_and_recovery(self):
        self.set_load(18, 0)
        self.ticks(0, 2, 4)
        self.set_load(17, 7)
        self.ticks(6, 8)
        self.assertFalse(self.guard.paused)
        self.ticks(10)
        self.assertEqual(list(self.guard.paused), [self.claude.name])
        self.spawn.assert_called_once()
        self.set_load(13, 7)
        self.ticks(12)
        self.assertEqual((self.claude / "cgroup.freeze").read_text(), "0")
        self.assertFalse(list(self.state.iterdir()))

    def test_deadline_and_cooldown(self):
        self.ticks(0, 2, 4, 12)
        self.assertEqual(len(self.guard.paused), 1)
        self.ticks(4 + MAX_PAUSE)
        self.assertFalse(self.guard.paused)
        self.ticks(50)
        self.assertNotIn(self.claude.name, self.guard.paused)

    def test_manual_freeze_and_unrelated_scopes(self):
        (self.claude / "cgroup.freeze").write_text("1")
        self.scope("preview-browser", 9)
        self.ticks(0, 2, 4, 12)
        self.assertFalse(self.guard.paused)
        self.guard.recover()
        self.assertEqual((self.claude / "cgroup.freeze").read_text(), "1")

    def test_restart_recovers_only_owned_scopes(self):
        self.ticks(0, 2, 4)
        (self.codex / "cgroup.freeze").write_text("1")
        (self.state / self.codex.name).write_text("0")  # old inode
        Guard(self.root, self.state).recover()
        self.assertEqual((self.claude / "cgroup.freeze").read_text(), "0")
        self.assertEqual((self.codex / "cgroup.freeze").read_text(), "1")

    def test_cap_and_disappearing_scope(self):
        acp = self.scope("acp", 3)
        self.ticks(0, 2, 4, 12, 20)
        self.assertEqual(len(self.guard.paused), 2)
        acp.rename(self.root / "gone")
        self.ticks(22)
        self.assertNotIn(acp.name, self.guard.paused)
        self.assertFalse((self.state / acp.name).exists())


if __name__ == "__main__":
    unittest.main()
