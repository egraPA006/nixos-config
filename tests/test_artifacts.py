import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "artifacts", Path(__file__).resolve().parents[1] / "modules/pino/data/data_sync.py"
)
artifacts = importlib.util.module_from_spec(spec)
spec.loader.exec_module(artifacts)


class ArtifactTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.source = self.root / "external"
        self.folder = self.source / "pino/artifacts/music-full"
        self.folder.mkdir(parents=True)
        (self.folder / "setup.exe").write_bytes(b"installer fixture")
        self.target = self.root / "local"
        self.manifest = {"music-full": {"target": str(self.target)}}

    def restore_plan(self):
        manifest = {"kind": "artifacts", "entries": self.manifest}
        return artifacts.plan(manifest, self.source, "restore")[0]

    def test_import_and_retry_preserve_extra_files(self):
        files = self.restore_plan()
        self.assertFalse(self.target.exists())
        artifacts.apply(files)
        self.assertEqual((self.target / "setup.exe").read_bytes(), b"installer fixture")
        (self.target / "extra").write_text("keep")
        self.assertEqual(
            [a["action"] for a in self.restore_plan()[0]["actions"]], ["keep"]
        )
        self.assertTrue((self.target / "extra").exists())

    def test_conflict_is_planned_before_any_copy(self):
        self.target.mkdir()
        (self.folder / "aaa.exe").write_bytes(b"new")
        (self.target / "setup.exe").write_bytes(b"different")
        self.assertEqual(
            [a["action"] for a in self.restore_plan()[0]["actions"]], ["add", "replace"]
        )
        self.assertFalse((self.target / "aaa.exe").exists())

    def test_missing_folder_or_mount(self):
        with patch.object(artifacts.os.path, "ismount", return_value=False):
            self.manifest["music-full"]["requiredMount"] = "/data/fast"
            with self.assertRaises(ValueError):
                self.restore_plan()
        self.manifest["music-full"].pop("requiredMount")
        self.manifest["guitar-pro"] = {"target": str(self.root / "guitar")}
        with self.assertRaises(ValueError):
            self.restore_plan()
        self.assertFalse(self.target.exists())

    def test_symlinks_on_either_side_are_rejected(self):
        link = self.folder / "link"
        link.symlink_to(self.folder / "setup.exe")
        with self.assertRaises(ValueError):
            self.restore_plan()
        link.unlink()
        self.target.symlink_to(self.folder, target_is_directory=True)
        with self.assertRaises(ValueError):
            self.restore_plan()

    def test_source_changed_after_preflight(self):
        files = self.restore_plan()
        (self.folder / "setup.exe").write_bytes(b"changed")
        with self.assertRaises(ValueError):
            artifacts.apply(files)
        self.assertFalse((self.target / "setup.exe").exists())

    def test_concurrent_destination_is_not_replaced(self):
        files = self.restore_plan()
        self.target.mkdir()
        (self.target / "setup.exe").write_bytes(b"keep")
        with self.assertRaises(ValueError):
            artifacts.apply(files)
        self.assertEqual((self.target / "setup.exe").read_bytes(), b"keep")
