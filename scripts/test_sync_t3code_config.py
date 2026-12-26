#!/usr/bin/env python3
"""Unit tests for scripts/sync-t3code-config.py."""

from __future__ import annotations

import importlib.util
import json
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPTS_DIR.parent
SETTINGS_PATH = REPO_ROOT / "home/astroreen/profiles/apps/t3code/settings.json"
MCP_SYNC_PATH = REPO_ROOT / "home/modules/apps/t3code/sync-mcp-json.py"


def _load_module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


sync = _load_module("sync_t3code_config", SCRIPTS_DIR / "sync-t3code-config.py")
mcp_sync = _load_module("t3code_sync_mcp_json", MCP_SYNC_PATH)


class SyncT3CodeConfigTests(unittest.TestCase):
    def test_drops_usage_limit_sources_with_masked_or_raw_keys(self) -> None:
        raw = {
            "defaultTheme": "gruvbox",
            "usageLimitSources": {
                "cliproxy-hercules.bumblebee-parrotfish.ts.net-8317": {
                    "kind": "cliproxy",
                    "label": "Hercules Usage Hub",
                    "url": "https://hercules.bumblebee-parrotfish.ts.net:8317",
                    "managementKey": "••••••",
                    "enabled": True,
                },
                "cliproxy-other": {
                    "kind": "cliproxy",
                    "url": "https://example.ts.net:8317",
                    "managementKey": "super-secret-key",
                    "enabled": True,
                },
            },
        }
        dropped: list[str] = []
        filtered = sync.strip(raw, sync.EXCLUDED_PATHS["settings.json"], dropped)

        self.assertEqual(filtered, {"defaultTheme": "gruvbox"})
        self.assertIn("usageLimitSources", dropped)

    def test_drops_host_specific_and_unmasked_secret_keys(self) -> None:
        raw = {
            "defaultTheme": "gruvbox",
            "environmentIcon": "server",
            "defaultThemeSetAt": 1234567890,
            "projectSettingsOverrides": {"uuid-1": {"defaultAutoPull": True}},
            "providerInstances": {
                "opencode": {
                    "config": {
                        "binaryPath": "opencode",
                        "serverPassword": "",
                    }
                },
                "custom": {
                    "config": {
                        "apiKey": "live-secret-token",
                        "managementKey": "live-mgmt-secret",
                    }
                },
            },
        }
        dropped: list[str] = []
        filtered = sync.strip(raw, sync.EXCLUDED_PATHS["settings.json"], dropped)

        self.assertNotIn("environmentIcon", filtered)
        self.assertNotIn("defaultThemeSetAt", filtered)
        self.assertNotIn("projectSettingsOverrides", filtered)
        self.assertEqual(
            filtered["providerInstances"]["opencode"]["config"]["serverPassword"],
            "",
        )
        self.assertEqual(filtered["providerInstances"]["custom"]["config"], {})
        self.assertIn("providerInstances.custom.config.apiKey (secret)", dropped)
        self.assertIn(
            "providerInstances.custom.config.managementKey (secret)", dropped
        )

    def test_sync_file_strips_usage_limit_sources_end_to_end(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            src_dir = Path(tmp) / "userdata"
            dst_dir = Path(tmp) / "repo"
            src_dir.mkdir()
            (src_dir / "settings.json").write_text(
                json.dumps(
                    {
                        "defaultTheme": "gruvbox",
                        "usageLimitSources": {
                            "cliproxy-test": {
                                "kind": "cliproxy",
                                "url": "https://hub.example.ts.net:8317",
                                "managementKey": "••••••",
                                "enabled": True,
                            }
                        },
                    }
                ),
                encoding="utf-8",
            )

            ok = sync.sync_file(
                sync.Source(None, str(src_dir)), dst_dir, "settings.json", False
            )
            self.assertTrue(ok)

            written = json.loads(
                (dst_dir / "settings.json").read_text(encoding="utf-8")
            )
            self.assertEqual(written, {"defaultTheme": "gruvbox"})

    def test_repo_settings_json_has_no_excluded_keys(self) -> None:
        data = json.loads(SETTINGS_PATH.read_text(encoding="utf-8"))
        dropped: list[str] = []
        sync.strip(data, sync.EXCLUDED_PATHS["settings.json"], dropped)

        self.assertNotIn("usageLimitSources", data)
        self.assertEqual(dropped, [])

    def test_activation_shallow_merge_preserves_host_usage_limit_sources(self) -> None:
        live = {
            "defaultTheme": "light",
            "usageLimitSources": {
                "cliproxy-local": {
                    "kind": "cliproxy",
                    "label": "Host Hub",
                    "url": "https://hercules.bumblebee-parrotfish.ts.net:8317",
                    "managementKey": "••••••",
                    "enabled": True,
                }
            },
        }
        with tempfile.TemporaryDirectory() as tmp:
            live_path = Path(tmp) / "live.json"
            live_path.write_text(json.dumps(live), encoding="utf-8")
            proc = subprocess.run(
                ["jq", "-s", ".[0] + .[1]", str(live_path), str(SETTINGS_PATH)],
                capture_output=True,
                text=True,
                check=True,
            )
            merged = json.loads(proc.stdout)

        self.assertEqual(merged["usageLimitSources"], live["usageLimitSources"])
        self.assertEqual(merged["defaultTheme"], "gruvbox")

    def test_drops_mcp_servers(self) -> None:
        raw = {
            "defaultTheme": "gruvbox",
            "mcpServers": {
                "context7": {
                    "enabled": True,
                    "transport": {
                        "type": "http",
                        "url": "https://mcp.context7.com/mcp",
                        "headers": [],
                    },
                },
                "example": {
                    "enabled": True,
                    "transport": {
                        "type": "stdio",
                        "command": "/nix/store/fake-example-mcp/bin/example-mcp",
                        "args": [],
                        "env": [],
                    },
                },
            },
        }
        dropped: list[str] = []
        filtered = sync.strip(raw, sync.EXCLUDED_PATHS["settings.json"], dropped)

        self.assertEqual(filtered, {"defaultTheme": "gruvbox"})
        self.assertIn("mcpServers", dropped)


class T3CodeMcpSyncTests(unittest.TestCase):
    def _run_sync(
        self, tmp: Path, desired: dict[str, object]
    ) -> tuple[Path, Path]:
        settings_path = tmp / "settings.json"
        manifest_path = tmp / ".nix-managed-mcp"
        payload_path = tmp / "payload.json"
        payload_path.write_text(json.dumps(desired), encoding="utf-8")
        mcp_sync.sync_mcp_servers(settings_path, manifest_path, payload_path)
        return settings_path, manifest_path

    def test_noop_when_disabled_and_never_managed(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            settings_path, manifest_path = self._run_sync(tmp, {})
            self.assertFalse(settings_path.exists())
            self.assertFalse(manifest_path.exists())

    def test_merges_enabled_and_disabled_servers_and_preserves_other_settings(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            settings_path = tmp / "settings.json"
            settings_path.write_text(
                json.dumps(
                    {
                        "defaultTheme": "gruvbox",
                        "usageLimitSources": {
                            "hub": {"managementKey": "••••••"},
                        },
                        "mcpServers": {
                            "manual-server": {
                                "enabled": True,
                                "transport": {
                                    "type": "http",
                                    "url": "https://manual.example/mcp",
                                    "headers": [
                                        {
                                            "name": "Authorization",
                                            "value": "",
                                            "sensitive": True,
                                            "valueRedacted": True,
                                        }
                                    ],
                                },
                            },
                            "context7": {
                                "enabled": True,
                                "transport": {
                                    "type": "http",
                                    "url": "https://custom-manual-context7.example/mcp",
                                    "headers": [],
                                },
                            },
                        },
                    },
                    ensure_ascii=False,
                )
                + "\n",
                encoding="utf-8",
            )

            desired = {
                "context7": {
                    "enabled": True,
                    "transport": {
                        "type": "http",
                        "url": "https://mcp.context7.com/mcp",
                        "headers": [],
                    },
                },
                "drawio": {
                    "enabled": True,
                    "transport": {
                        "type": "stdio",
                        "command": "pnpm",
                        "args": ["dlx", "@drawio/mcp"],
                        "env": [],
                    },
                },
                "playwright": {
                    "enabled": False,
                    "transport": {
                        "type": "stdio",
                        "command": "docker",
                        "args": ["run", "-i", "--rm", "mcp/playwright"],
                        "env": [],
                    },
                },
            }

            settings_path, manifest_path = self._run_sync(tmp, desired)
            raw_text = settings_path.read_text(encoding="utf-8")
            self.assertIn("••••••", raw_text)

            data = json.loads(raw_text)
            self.assertEqual(data["defaultTheme"], "gruvbox")
            # Pre-existing manual server and colliding manual entry are preserved.
            self.assertIn("manual-server", data["mcpServers"])
            self.assertEqual(
                data["mcpServers"]["context7"]["transport"]["url"],
                "https://custom-manual-context7.example/mcp",
            )
            # Nix-managed entries are added with exact enabled state.
            self.assertTrue(data["mcpServers"]["drawio"]["enabled"])
            self.assertFalse(data["mcpServers"]["playwright"]["enabled"])
            self.assertEqual(
                manifest_path.read_text(encoding="utf-8"),
                "drawio\nplaywright\n",
            )

            # Second identical run leaves mtime untouched.
            mtime_before = settings_path.stat().st_mtime_ns
            self._run_sync(tmp, desired)
            self.assertEqual(settings_path.stat().st_mtime_ns, mtime_before)

            # Disabling integration removes only Nix-managed entries and deletes manifest.
            self._run_sync(tmp, {})
            after_disable = json.loads(settings_path.read_text(encoding="utf-8"))
            self.assertEqual(
                sorted(after_disable["mcpServers"].keys()),
                ["context7", "manual-server"],
            )
            self.assertFalse(manifest_path.exists())

    def test_disabling_removes_empty_mcp_servers_key(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            settings_path = tmp / "settings.json"
            settings_path.write_text(
                json.dumps({"defaultTheme": "gruvbox"}) + "\n", encoding="utf-8"
            )

            desired = {
                "drawio": {
                    "enabled": True,
                    "transport": {
                        "type": "stdio",
                        "command": "pnpm",
                        "args": ["dlx", "@drawio/mcp"],
                        "env": [],
                    },
                }
            }
            self._run_sync(tmp, desired)
            self.assertIn("drawio", json.loads(settings_path.read_text())["mcpServers"])

            self._run_sync(tmp, {})
            after = json.loads(settings_path.read_text(encoding="utf-8"))
            self.assertEqual(after, {"defaultTheme": "gruvbox"})
            self.assertFalse((tmp / ".nix-managed-mcp").exists())


if __name__ == "__main__":
    unittest.main()
