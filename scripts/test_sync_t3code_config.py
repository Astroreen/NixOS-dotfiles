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


def _load_sync_module():
    spec = importlib.util.spec_from_file_location(
        "sync_t3code_config", SCRIPTS_DIR / "sync-t3code-config.py"
    )
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


sync = _load_sync_module()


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


if __name__ == "__main__":
    unittest.main()
