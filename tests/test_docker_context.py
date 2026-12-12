"""Check real Docker COPY behavior using synthetic private files only."""
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import unittest
import uuid

ROOT = Path(__file__).resolve().parents[1]


class DockerContextTests(unittest.TestCase):
    def test_private_files_are_excluded_but_application_sources_remain(self):
        if not shutil.which("docker"):
            self.skipTest("Docker is not installed")
        if subprocess.run(["docker", "info"], stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL).returncode:
            self.skipTest("Docker daemon is unavailable")
        image = "boxplotr-context-test:" + uuid.uuid4().hex
        container = None
        with tempfile.TemporaryDirectory() as directory:
            context = Path(directory)
            shutil.copy2(ROOT / ".dockerignore", context / ".dockerignore")
            (context / "Dockerfile").write_text("FROM scratch\nCOPY . /context/\n")
            private = [".local/availability/evidence.json", ".local/sync/evidence.json",
                       ".aws/credentials", ".codex/auth.json", ".agents/private.txt",
                       ".venv/private.txt", ".git/config", ".Rhistory", ".env",
                       "analytics.env", "evidence.sqlite", "evidence.sqlite-wal",
                       "usage.sqlite3", "usage.sqlite3-shm"]
            for name in private + ["BoxPlotR_data.R", "ui.R", "www/example.csv"]:
                path = context / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("synthetic test fixture\n")
            try:
                build = subprocess.run(["docker", "build", "--quiet", "-t", image,
                                        str(context)], capture_output=True, text=True)
                self.assertEqual(build.returncode, 0, build.stderr)
                container = subprocess.check_output(["docker", "create", image,
                                                     "/unused"], text=True).strip()
                archive = context / "image.tar"
                subprocess.run(["docker", "export", "-o", str(archive), container],
                               check=True, capture_output=True)
                with tarfile.open(archive) as contents:
                    names = set(contents.getnames())
                for name in private:
                    self.assertNotIn("context/" + name, names)
                for name in ["BoxPlotR_data.R", "ui.R", "www/example.csv"]:
                    self.assertIn("context/" + name, names)
            finally:
                if container:
                    subprocess.run(["docker", "rm", "-f", container],
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                subprocess.run(["docker", "image", "rm", "-f", image],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


if __name__ == "__main__":
    unittest.main()
