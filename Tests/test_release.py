"""Offline checks for the private release boundary. Run with python3 -B Tests/test_release.py."""
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import call, patch
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import release as r


class ReleaseTests(unittest.TestCase):
    def test_repository_guards(self):
        repo = dict(full_name=r.SITE, private=True, fork=False, has_pages=False)
        for change in (dict(private=False), dict(fork=True), dict(has_pages=True), dict(full_name=r.APP)):
            with self.subTest(change=change), patch.object(r, "api", return_value={**repo, **change}):
                with self.assertRaises(SystemExit):
                    r.private(r.SITE)

    @patch.dict(r.os.environ, {"GITHUB_ACTIONS": "false"})
    def test_missing_or_mismatched_source_tag_cannot_create_release(self):
        for refs in ([], [{"ref": "refs/tags/v10"}],
                     [{"ref": "refs/tags/v1", "object": {"type": "commit", "sha": "other"}}]):
            with self.subTest(refs=refs), patch.object(r, "private", return_value="approved"), \
                    patch.object(r, "api", return_value=refs) as api:
                with self.assertRaises(SystemExit):
                    r.prepare_release("v1", "approved")
                api.assert_called_once_with(r.APP, "/git/matching-refs/tags/v1")

    @patch.dict(r.os.environ, {"GITHUB_ACTIONS": "false"})
    def test_app_tag_alone_is_enough_and_only_the_site_has_releases(self):
        tag = {"ref": "refs/tags/v1", "object": {"type": "commit", "sha": "approved"}}
        with patch.object(r, "private", side_effect=["approved", "site-head"]), \
                patch.object(r, "api", side_effect=[[tag], []]) as api:
            self.assertEqual(r.prepare_release("v1", "approved"), "site-head")
            self.assertIsNone(r.site_release("v1"))
            self.assertEqual(api.call_args_list, [
                call(r.APP, "/git/matching-refs/tags/v1"),
                call(r.SITE, "/releases?per_page=100"),
            ])

    @patch.dict(r.os.environ, {"GITHUB_ACTIONS": "false"})
    def test_stale_checkout_stops_before_accessing_site(self):
        with patch.object(r, "private", return_value="newer") as repo, patch.object(r, "api") as api:
            with self.assertRaisesRegex(SystemExit, "latest app main"):
                r.prepare_release("v1", "approved")
            repo.assert_called_once_with(r.APP)
            api.assert_not_called()

    def test_lightweight_and_annotated_tags(self):
        commit = {"sha": "approved", "type": "commit"}
        for obj in (commit, {"sha": "annotation", "type": "tag"}):
            refs = [{"ref": "refs/tags/v1", "object": obj}]
            with patch.object(r, "api", side_effect=[refs, {"object": commit}]):
                r.check_tag(r.APP, "v1", "approved")

    def test_site_tag_uses_its_own_commit(self):
        created = {"object": {"sha": "site-head", "type": "commit"}}
        with patch.object(r, "api", side_effect=[[], created]) as api:
            r.check_tag(r.SITE, "v1", "site-head", create_site_tag=True)
            api.assert_called_with(r.SITE, "/git/refs", ref="refs/tags/v1", sha="site-head")

    def test_hosted_delivery_requires_the_exact_tag_and_site_token(self):
        env = {"GITHUB_ACTIONS": "true", "GITHUB_EVENT_NAME": "workflow_dispatch",
               "GITHUB_REF": "refs/heads/main", "RELEASE_TAG": "v1"}
        with patch.object(r, "private", side_effect=["approved", "site-head"]) as repo, \
                patch.object(r, "check_tag") as check, patch.dict(r.os.environ, env):
            with patch.object(r, "SITE_TOKEN", None), self.assertRaisesRegex(SystemExit, "SITE_RELEASE_TOKEN"):
                r.prepare_release("v1", "approved")
            with patch.object(r, "SITE_TOKEN", "stub"):
                for change in (dict(GITHUB_EVENT_NAME="release"), dict(GITHUB_REF="refs/tags/v1"),
                               dict(GITHUB_EVENT_NAME="push", GITHUB_REF="refs/tags/v1"),
                               dict(RELEASE_TAG="v2")):
                    with self.subTest(change=change), patch.dict(r.os.environ, change), self.assertRaises(SystemExit):
                        r.prepare_release("v1", "approved")
                repo.assert_not_called()
                self.assertEqual(r.prepare_release("v1", "approved"), "site-head")
                check.assert_called_once_with(r.APP, "v1", "approved")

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
            binary.write_bytes(b"original")
            with ZipFile(archive, "a") as z:
                z.writestr("App.swift", "unexpected")
            with self.assertRaises(SystemExit):
                r.compare_zip(archive, app)

    def test_bad_checksum_stops_before_publication(self):
        files = [dict(id=i, name=n, state="uploaded") for i, n in enumerate((r.ZIP, r.SUMS))]
        with tempfile.TemporaryDirectory() as folder, patch.object(r, "run"):
            with self.assertRaisesRegex(SystemExit, "SHA-256 mismatch"):
                r.check_assets({"assets": files}, None, Path(folder))

    def test_partial_upload_stops(self):
        with self.assertRaises(SystemExit):
            r.check_assets({"assets": [{"name": r.ZIP}]}, None, None)

    @patch.dict(r.os.environ, {"GITHUB_ACTIONS": "false"})
    def test_main_advancing_during_build_or_upload_blocks_publication(self):
        draft = dict(id=10, draft=True, prerelease=False, target_commitish="site-head", name="title", assets=[{}, {}])
        for heads in (["newer"], ["approved", "site-head", "newer"]):
            with self.subTest(heads=heads), tempfile.TemporaryDirectory() as folder, \
                    patch.object(r, "private", side_effect=heads), patch.object(r, "check_tag"), \
                    patch.object(r, "site_release", return_value=draft), patch.object(r, "check_assets"), \
                    patch.object(r, "api") as api, self.assertRaisesRegex(SystemExit, "latest app main"):
                r.deliver("tag", "approved", "site-head", "title", None, None, Path(folder) / "work")
            self.assertFalse(any(c.kwargs for c in api.call_args_list))

    @patch.dict(r.os.environ, {"GITHUB_ACTIONS": "false"})
    def test_resume_draft_and_recheck_latest_without_replacing_assets(self):
        published = dict(id=10, prerelease=False, draft=False, html_url="site")
        draft = dict(published, draft=True, target_commitish="site-head", name="title", assets=[{}, {}])
        with tempfile.TemporaryDirectory() as folder, patch.object(r, "private", side_effect=["approved", "site-head"] * 3), \
                patch.object(r, "site_release", side_effect=[draft, published]), patch.object(r, "check_tag"), \
                patch.object(r, "run") as upload, patch.object(r, "check_assets") as verify, \
                patch.object(r, "api", side_effect=[draft, published, published, published]) as api:
            verify.side_effect = lambda _, __, dest: (dest / r.SUMS).write_text("verified")
            with patch("builtins.print"):
                for attempt in ("first", "retry"):
                    r.deliver("tag", "approved", "site-head", "title", None, None, Path(folder) / attempt)
            self.assertEqual(verify.call_count, 3)
            self.assertEqual(sum(c.kwargs.get("method") == "PATCH" for c in api.call_args_list), 1)
            upload.assert_not_called()


if __name__ == "__main__":
    unittest.main()
