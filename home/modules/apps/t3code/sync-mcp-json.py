"""Sync declarative Nix MCP servers into T3 Code's mutable settings.json.

Preserves all non-MCP settings and any manually/UI-added entries in
`mcpServers` (including entries backed by ~/.t3/userdata/secrets/ or OAuth).
Tracks Nix-owned server names in a manifest file so servers removed from Nix
(or disabling `custom.t3code.enableMcpIntegration`) cleanly drop only Nix-owned
entries.
"""

from __future__ import annotations

import copy
import json
import os
import sys
import tempfile
from pathlib import Path
from typing import Any


def load_manifest(path: Path) -> set[str]:
    if not path.exists():
        return set()
    return {
        line.strip()
        for line in path.read_text(encoding="utf-8").splitlines()
        if line.strip()
    }


def write_atomic(path: Path, text: str, mode: int | None = None) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(
        dir=path.parent, prefix=f".{path.name}.", suffix=".tmp"
    )
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(text)
        if mode is not None:
            os.chmod(tmp_path, mode)
        elif path.exists():
            os.chmod(tmp_path, path.stat().st_mode & 0o777)
        else:
            os.chmod(tmp_path, 0o644)
        tmp_path.replace(path)
    except BaseException:
        tmp_path.unlink(missing_ok=True)
        raise


def sync_mcp_servers(
    settings_path: Path, manifest_path: Path, payload_path: Path
) -> None:
    desired: dict[str, Any] = json.loads(payload_path.read_text(encoding="utf-8"))
    previous = load_manifest(manifest_path)

    # Nothing to write and nothing previously managed: leave settings.json untouched.
    if not desired and not manifest_path.exists():
        return

    existed = settings_path.exists()
    raw = settings_path.read_text(encoding="utf-8").strip() if existed else ""
    data: Any = json.loads(raw) if raw else {}
    if not isinstance(data, dict):
        data = {}

    original = copy.deepcopy(data)
    servers = data.get("mcpServers")
    had_servers = isinstance(servers, dict)
    if not had_servers:
        servers = {}

    # Remove servers previously managed by Nix that are no longer declared.
    for old_name in sorted(previous - set(desired.keys())):
        servers.pop(old_name, None)

    # Preserve pre-existing manual/UI entries even when a name collides.
    managed_now: list[str] = []
    for name in sorted(desired.keys()):
        if name in servers and name not in previous:
            continue
        servers[name] = desired[name]
        managed_now.append(name)

    if servers:
        data["mcpServers"] = servers
    elif "mcpServers" in data and (had_servers or desired):
        # Drop an empty mcpServers object once all entries have been removed.
        del data["mcpServers"]

    if existed or data:
        if not existed or data != original:
            write_atomic(
                settings_path,
                json.dumps(data, indent=2, ensure_ascii=False) + "\n",
            )

    if managed_now:
        manifest_text = "\n".join(managed_now) + "\n"
        old_manifest = (
            manifest_path.read_text(encoding="utf-8") if manifest_path.exists() else None
        )
        if manifest_text != old_manifest:
            write_atomic(manifest_path, manifest_text, mode=0o600)
    elif manifest_path.exists():
        manifest_path.unlink()


def main(argv: list[str]) -> int:
    if len(argv) != 4:
        print(
            f"usage: {argv[0]} <settings.json> <manifest> <payload.json>",
            file=sys.stderr,
        )
        return 2
    sync_mcp_servers(Path(argv[1]), Path(argv[2]), Path(argv[3]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
