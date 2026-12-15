"""Offline checks for the App release preparation, archival and Site sync workflow."""
import json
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
    def test_private_app_repository_guards(self):
        repo = dict(full_name=r.APP, private=True, fork=False, has_pages=False)
        for change in (dict(private=False), dict(fork=True), dict(has_pages=True), dict(full_name=r.SITE)):
            with self.subTest(change=change), patch.object(r, "api", return_value={**repo, **change}):
                with self.assertRaises(SystemExit):
                    r.require_private_app()
        with patch.object(r, "api", return_value=repo):
            self.assertEqual(r.require_private_app(), repo)

    def test_tag_channel_parsing(self):
        self.assertEqual(r.parse_tag("v2.0.0-build.40", "2.0.0", "40"), "internal")
        self.assertEqual(r.parse_tag("v2.0.0", "2.0.0", "40"), "public")
        for bad in ("v2.0.1-build.40", "v2.0.0-build.41", "v2.0.1", "2.0.0", "v2.0.0-rc.1"):
            with self.subTest(tag=bad), self.assertRaises(SystemExit):
                r.parse_tag(bad, "2.0.0", "40")

    def test_site_exports_only_product_files_and_rewrites_shared_paths(self):
        expected = {
            "README.md",
            "index.html",
            "style.css",
            "assets/app-icon.svg",
            "assets/icon-license.txt",
            "assets/in-progress.png",
            "assets/reminder-details.png",
        }
        files = r.site_files(r.ROOT)
        self.assertEqual(set(files), expected)
        for name in ("README.md", "index.html"):
            text = files[name].decode()
            for path in (
                "assets/app-icon.svg",
                "assets/in-progress.png",
                "assets/reminder-details.png",
                f"https://github.com/{r.SITE}/releases/latest/download/{r.ZIP}",
            ):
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
            for invalid in ("../App/file.swift", f"https://github.com/{r.APP}/pull/1", "/Users/dev/secret"):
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
            for invalid in (f"See https://github.com/{r.APP}/pull/9", "../docs/spec.md", "/Users/alice/app"):
                notes.write_text(invalid)
                with self.assertRaises(SystemExit):
                    r.public_notes(root, "v2.0.0")
            notes.write_text("Highlights for Mac users.\n")
            self.assertEqual(r.public_notes(root, "v2.0.0"), b"Highlights for Mac users.\n")

    def test_binary_privacy_and_dsym_uuid_checks(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            binary = root / "AppleEventReminder"
            binary.write_bytes(b"AppleEventReminder/ReminderStore.swift")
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

    def test_sync_site_rejects_internal_tag_and_unexpected_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            site = root / "site"
            site.mkdir()
            (site / "index.html").write_text("old")
            (site / "AGENTS.md").write_text("stray")

            with patch.object(r, "run", side_effect=[f"https://github.com/{r.SITE}.git", "main", ""]), \
                    self.assertRaisesRegex(SystemExit, "Unexpected files in Site checkout: AGENTS.md"):
                r.check_site_checkout(site, {"index.html": b"new"})

            (site / "AGENTS.md").unlink()
            (site / ".nojekyll").write_text("")
            with patch.object(r, "run", side_effect=[f"https://github.com/{r.SITE}.git", "main", ""]):
                r.check_site_checkout(site, {"index.html": b"new"})

            with patch.object(r, "load_prepared", return_value={"manifest": {"channel": "internal"}}), \
                    self.assertRaisesRegex(SystemExit, "Only public"):
                r.sync_site(site, tag="v2.0.0-build.40")

    def test_archive_app_uses_only_app_repo_and_paginates(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(r, "verify"), patch.object(r, "compare_zip"):
            root = Path(tmp)
            app = root / r.BUNDLE
            app.mkdir()
            archive = root / r.ZIP
            archive.write_bytes(b"zip")
            dsym = root / r.DSYM_ZIP
            dsym.write_bytes(b"dsym")
            folder = root / "rel"
            r.save_release(
                folder,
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
            draft = dict(id=7, draft=True, prerelease=True, tag_name="v2.0.0-build.40",
                         name="Apple Event Reminder 2.0.0 (40)", assets=[])
            published = dict(draft, draft=False, html_url="https://github.com/highestop/apple-event-reminder/releases/tag/v2.0.0-build.40")
            with patch.object(r, "require_private_app") as guard, \
                    patch.object(r, "check_remote_app_tag") as check_tag, \
                    patch.object(r, "app_release", return_value=None), \
                    patch.object(r, "api", side_effect=[draft, draft, published]) as api, \
                    patch.object(r, "run") as upload, \
                    patch.object(r, "verify_app_assets") as verify_assets, \
                    patch("builtins.print"):
                r.archive_app_release("v2.0.0-build.40", folder, root / "work")
            guard.assert_called_once()
            check_tag.assert_called_once_with("v2.0.0-build.40", "abc123")
            self.assertEqual(upload.call_args.args[-2:], ("-R", r.APP))
            self.assertEqual(api.call_args_list[-1].kwargs, {"method": "PATCH", "draft": False, "prerelease": True})
            verify_assets.assert_called_once()

    def test_app_release_flattens_paginated_api_pages(self):
        pages = [[{"tag_name": "v1.0.0"}], [{"tag_name": "v2.0.0"}]]
        with patch.object(r, "run", return_value=json.dumps(pages)) as run_cmd:
            found = r.app_release("v2.0.0")
        self.assertEqual(found, {"tag_name": "v2.0.0"})
        self.assertIn("--paginate", run_cmd.call_args.args)
        self.assertIn("--slurp", run_cmd.call_args.args)


if __name__ == "__main__":
    unittest.main()
