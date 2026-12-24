"""Exercise rollback and concurrency guards entirely in temporary directories."""
import importlib.util
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("sync_release", ROOT / "deploy/boxplotr_shiny/sync_release.py")
sync = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sync)
upgrade_spec = importlib.util.spec_from_file_location("upgrade_shared_gateway", ROOT / "deploy/boxplotr_mcp/upgrade_shared_gateway.py")
upgrade = importlib.util.module_from_spec(upgrade_spec)
upgrade_spec.loader.exec_module(upgrade)


class DeploymentTests(unittest.TestCase):
    def test_shared_gateway_upgrade_preserves_other_tools_analytics_and_identity(self):
        template = (ROOT / "deploy/boxplotr_mcp/app.py").read_text()
        protected = '\n# Shared tools and custom analytics remain untouched.\nregister_chemgrid_tools(mcp)\nregister_molclass_tools(mcp)\n'
        shared = template + protected
        result = upgrade.prepare(shared, template)
        self.assertEqual(result, shared)
        changed = template.replace('raise ValueError("Dataset contains a NUL byte")',
                                   'raise ValueError("Updated input validation")')
        result = upgrade.prepare(shared, changed)
        self.assertIn('raise ValueError("Updated input validation")', result)
        self.assertTrue(result.endswith(protected))
        with self.assertRaisesRegex(ValueError, "Expected"):
            upgrade.prepare("", template)

    def scenario(self, directory):
        root = Path(directory)
        source, app, analytics = root / "source", root / "app", root / "analytics.js"
        source.mkdir(); app.mkdir()
        (source / "ui.R").write_text("new UI\n")
        (source / "www").mkdir()
        (source / "www/guide.html").write_text("new guide\n")
        (source / "deploy/analytics").mkdir(parents=True)
        (source / "deploy/analytics/chemgrid-analytics.js").write_text("newest analytics\n")
        analytics.write_text("newest analytics\n")
        (app / "ui.R").write_text("old UI\n")
        baseline = {"ui.R": sync.digest(app / "ui.R"), "www/guide.html": None,
                    "@analytics": sync.digest(analytics)}
        return source, app, analytics, baseline, root / "backup"

    def test_success_preserves_analytics_and_publishes_exact_application(self):
        with tempfile.TemporaryDirectory() as directory:
            source, app, analytics, baseline, backup = self.scenario(directory)
            result = sync.synchronize(source, app, analytics, baseline, backup, lambda: None)
            self.assertEqual(result["sha256"]["ui.R"], sync.digest(source / "ui.R"))
            self.assertEqual((app / "www/guide.html").read_text(), "new guide\n")
            self.assertEqual((backup / "ui.R").read_text(), "old UI\n")
            self.assertEqual(analytics.read_text(), "newest analytics\n")

    def test_failed_probe_restores_existing_files_and_removes_new_files(self):
        with tempfile.TemporaryDirectory() as directory:
            source, app, analytics, baseline, backup = self.scenario(directory)
            def fail():
                raise RuntimeError("probe failed")
            with self.assertRaisesRegex(RuntimeError, "probe failed"):
                sync.synchronize(source, app, analytics, baseline, backup, fail)
            self.assertEqual((app / "ui.R").read_text(), "old UI\n")
            self.assertFalse((app / "www/guide.html").exists())
            self.assertEqual(analytics.read_text(), "newest analytics\n")

    def test_concurrent_application_or_analytics_changes_are_never_overwritten(self):
        for name in ("application", "analytics"):
            with self.subTest(name=name), tempfile.TemporaryDirectory() as directory:
                source, app, analytics, baseline, backup = self.scenario(directory)
                changed = app / "ui.R" if name == "application" else analytics
                changed.write_text("concurrent update\n")
                with self.assertRaisesRegex(RuntimeError, "changed"):
                    sync.synchronize(source, app, analytics, baseline, backup, lambda: None)
                self.assertEqual(changed.read_text(), "concurrent update\n")
                self.assertFalse(backup.exists())


if __name__ == "__main__":
    unittest.main()
