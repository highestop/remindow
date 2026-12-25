"""Offline checks for release preparation and the website export."""
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import release as r


def make_source_tree(root):
    for name in [*r.ASSETS, *("Site/" + page for page in r.PAGES)]:
        path = root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("product")


class ReleaseTests(unittest.TestCase):

    def test_tag_channel_parsing(self):
        self.assertEqual(r.parse_tag("v2.0.0-build.40", "2.0.0", "40"), "internal")
        self.assertEqual(r.parse_tag("v2.0.0", "2.0.0", "40"), "public")
        for bad in ("v2.0.1-build.40", "v2.0.0-build.41", "v2.0.1", "2.0.0", "v2.0.0-rc.1"):
            with self.subTest(tag=bad), self.assertRaises(SystemExit):
                r.parse_tag(bad, "2.0.0", "40")

    def test_site_exports_only_product_files_and_rewrites_shared_paths(self):
        expected = {
            "index.html",
            "style.css",
            "assets/app-icon.svg",
            "assets/icon-license.txt",
            "assets/in-progress.png",
            "assets/reminder-details.png",
            "assets/all-lists.png",
        }
        files = r.site_files(r.ROOT)
        self.assertEqual(set(files), expected)
        text = files["index.html"].decode()
        for path in ("assets/app-icon.svg", "assets/in-progress.png", "assets/reminder-details.png", "assets/all-lists.png"):
            self.assertIn(path, text)
        with tempfile.TemporaryDirectory() as folder:
            out = Path(folder) / "site"
            r.export_site(files, out)
            self.assertEqual({str(p.relative_to(out)) for p in out.rglob("*") if p.is_file()}, expected)

    def test_site_rejects_private_links_and_linked_inputs(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            make_source_tree(root)
            page = root / "Site/index.html"
            for invalid in ("../App/file.swift", "/Users/dev/secret", "/var/folders/tmp"):
                page.write_text(invalid)
                with self.assertRaisesRegex(SystemExit, "private paths"):
                    r.site_files(root)
            page.write_text("product")
            page.unlink()
            page.symlink_to("style.css")
            with self.assertRaisesRegex(SystemExit, "linked site input"):
                r.site_files(root)

    def test_public_release_notes_required_and_sanitized(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            with self.assertRaisesRegex(SystemExit, "requires user-facing release notes"):
                r.public_notes(root, "v2.0.0")
            notes = root / "Site/releases/v2.0.0.md"
            notes.parent.mkdir(parents=True)
            notes.write_text("   \n")
            with self.assertRaisesRegex(SystemExit, "empty"):
                r.public_notes(root, "v2.0.0")
            for invalid in ("../docs/spec.md", "/Users/alice/app"):
                notes.write_text(invalid)
                with self.assertRaises(SystemExit):
                    r.public_notes(root, "v2.0.0")
            notes.write_text("Highlights for Mac users.\n")
            self.assertEqual(r.public_notes(root, "v2.0.0"), b"Highlights for Mac users.\n")

    def test_binary_privacy_and_dsym_uuid_checks(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            binary = root / "Remindow"
            binary.write_bytes(b"Remindow/ReminderStore.swift")
            r.verify_binary_privacy(binary)
            for token in (b"/Users/dev/App.swift", b"/var/folders/tmp", r.APP.encode(), b"PreviewFixtures"):
                binary.write_bytes(token)
                with self.assertRaisesRegex(SystemExit, "unexpected private/debug"):
                    r.verify_binary_privacy(binary)
            dsym = root / r.DSYM
            dsym.mkdir()
            uuids_ok = "UUID: 1111-AAAA (x86_64) /a\nUUID: 2222-BBBB (arm64) /a\n"
            uuids_bad = "UUID: 1111-AAAA (x86_64) /a\nUUID: 9999-ZZZZ (arm64) /a\n"
            with patch.object(r, "run", side_effect=[uuids_ok, uuids_ok]):
                r.verify_dsym(binary, dsym)
            with patch.object(r, "run", side_effect=[uuids_ok, uuids_bad]), \
                    self.assertRaisesRegex(SystemExit, "dSYM UUID mismatch"):
                r.verify_dsym(binary, dsym)

    def test_archive_must_match_signed_files(self):
        with tempfile.TemporaryDirectory() as folder:
            app = Path(folder) / r.BUNDLE
            app.mkdir()
            binary = app / "binary"
            binary.write_bytes(b"original")
            binary.chmod(0o755)
            archive = Path(folder) / r.ZIP
            with ZipFile(archive, "w") as z:
                z.write(binary, binary.relative_to(folder))
            r.compare_zip(archive, app)
            binary.write_bytes(b"modified")
            with self.assertRaises(SystemExit):
                r.compare_zip(archive, app)

    def test_internal_and_public_staged_layouts_and_tamper_detection(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(r, "verify"), patch.object(r, "compare_zip"):
            root = Path(tmp)
            app = root / r.BUNDLE
            app.mkdir()
            archive = root / r.ZIP
            archive.write_bytes(b"zip-bytes")
            dsym = root / r.DSYM_ZIP
            dsym.write_bytes(b"dsym-bytes")

            internal_dir = root / "internal-rel"
            r.save_release(
                internal_dir,
                tag="v2.0.0-build.40",
                channel="internal",
                commit="abc123",
                v="2.0.0",
                build="40",
                minimum_macos="26.0",
                signing="adhoc",
                bundle=app,
                archive=archive,
                dsym_archive=dsym,
            )
            self.assertFalse((internal_dir / "public").exists())
            self.assertEqual(
                {p.name for p in (internal_dir / "internal").iterdir()},
                {r.ZIP, r.SUMS, r.DSYM_ZIP, r.MANIFEST},
            )
            loaded = r.load_prepared(internal_dir)
            self.assertEqual(loaded["manifest"]["channel"], "internal")

            public_dir = root / "public-rel"
            r.save_release(
                public_dir,
                tag="v2.0.0",
                channel="public",
                commit="def456",
                v="2.0.0",
                build="40",
                minimum_macos="26.0",
                signing="adhoc",
                bundle=app,
                archive=archive,
                dsym_archive=dsym,
                files={"index.html": b"page"},
                notes=b"Public notes\n",
            )
            self.assertEqual(
                {p.name for p in (public_dir / "internal").iterdir()},
                {r.DSYM_ZIP, r.MANIFEST},
            )
            self.assertEqual(
                {p.name for p in (public_dir / "public/release").iterdir()},
                {r.ZIP, r.SUMS, r.NOTES},
            )
            loaded_pub = r.load_prepared(public_dir)
            self.assertEqual(loaded_pub["manifest"]["channel"], "public")

            (public_dir / "public/release" / r.ZIP).write_bytes(b"tampered")
            with self.assertRaisesRegex(SystemExit, "does not match manifest"):
                r.load_prepared(public_dir)


if __name__ == "__main__":
    unittest.main()
