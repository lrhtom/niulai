"""Exercise archive recovery boundaries using disposable source trees."""

import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


SPEC = importlib.util.spec_from_file_location(
    "art_archive", Path(__file__).resolve().parents[1] / "tools" / "art_archive.py")
archive_tool = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(archive_tool)


class ArtArchiveRecoveryTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="niulai-archive-test-")
        self.addCleanup(self.temporary.cleanup)
        self.original_project = archive_tool.PROJECT
        self.addCleanup(setattr, archive_tool, "PROJECT", self.original_project)
        self.directory = Path(self.temporary.name)
        archive_tool.PROJECT = self.directory / "source"
        for relative in archive_tool.SOURCE_DIRECTORIES:
            folder = archive_tool.PROJECT / relative
            folder.mkdir(parents=True)
            (folder / "sample.txt").write_text(relative, encoding="utf-8")
        self.archives = self.directory / "archives"
        archive_tool.create_archives(self.archives)
        self.manifest_path = self.archives / "art-source-manifest.json"
        archive_tool.PROJECT = self.directory / "restored"
        archive_tool.PROJECT.mkdir()

    def change_manifest(self, change):
        manifest = json.loads(self.manifest_path.read_text(encoding="utf-8"))
        change(manifest)
        self.manifest_path.write_text(json.dumps(manifest), encoding="utf-8")

    def restore(self):
        archive_tool.restore_archives(self.manifest_path, self.archives)

    def test_restores_exact_bytes_into_empty_checkout(self):
        self.restore()
        for relative in archive_tool.SOURCE_DIRECTORIES:
            self.assertEqual((archive_tool.PROJECT / relative / "sample.txt").read_text(encoding="utf-8"), relative)

    def test_accepts_equivalent_project_path(self):
        alias_parent = self.directory / "alias-parent"
        alias_parent.mkdir()
        archive_tool.PROJECT = alias_parent / ".." / "restored"
        self.restore()
        self.assertTrue((self.directory / "restored/art/blend/sample.txt").is_file())

    def test_refuses_to_overwrite_different_local_file(self):
        local = archive_tool.PROJECT / "art/blend/sample.txt"
        local.parent.mkdir(parents=True)
        local.write_text("local work", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Refusing to overwrite"):
            self.restore()
        self.assertEqual(local.read_text(encoding="utf-8"), "local work")

    def test_rejects_path_traversal_before_writing(self):
        self.change_manifest(lambda manifest: manifest["files"][0].update(path="../outside.txt"))
        with self.assertRaisesRegex(ValueError, "escapes project"):
            self.restore()
        self.assertFalse((self.directory / "outside.txt").exists())

    def test_rejects_corrupted_volume_before_writing(self):
        volume = next(self.archives.glob("*.zip"))
        with volume.open("ab") as stream:
            stream.write(b"corrupted")
        with self.assertRaisesRegex(ValueError, "checksum mismatch"):
            self.restore()
        self.assertEqual(list(archive_tool.PROJECT.iterdir()), [])

    def test_rejects_file_pointing_to_missing_volume(self):
        self.change_manifest(lambda manifest: manifest["files"][0].update(volume="missing.zip"))
        with self.assertRaisesRegex(ValueError, "missing archive volume"):
            self.restore()


if __name__ == "__main__":
    unittest.main()
