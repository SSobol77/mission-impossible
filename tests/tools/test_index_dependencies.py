# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Regression coverage for dependencies used by mission navigation and test tools."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import impl_index


class IndexDependencies(unittest.TestCase):
    def test_autoload_and_constant_destination(self):
        deps, _ = impl_index.scan_file(
            "src/ui/mission/briefing_screen.gd", {}, impl_index.build_autoload_map()
        )
        self.assertIn(("src/core/scene_router.gd", "autoload"), deps)
        self.assertIn(("src/ui/mission/hangar.tscn", "ext_resource"), deps)

    def test_test_dependencies_resolve_against_tools_directory(self):
        deps, _ = impl_index.scan_file("tests/tools/test_index_dependencies.py", {})
        self.assertIn(("tools/impl_index.py", "python_import"), deps)

    def test_formatted_loads_have_concrete_targets(self):
        deps, _ = impl_index.scan_file("tests/unit/ai/test_ai_profiles.gd", {})
        self.assertIn(("content/ai/fighter_ace.tres", "load"), deps)
        self.assertFalse(any("%" in path for path, _ in deps))
        self.assertNotIn(("content/ai/wingman.tres", "load"), deps)
        self.assertIn("default_bus_layout.tres", impl_index.iter_repo_files())
        self.assertIn("i18n/en.json", impl_index.iter_repo_files())
        self.assertIn("icon.svg", impl_index.iter_repo_files())
