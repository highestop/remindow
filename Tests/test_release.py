"""Offline checks for the private release boundary. Run with python3 -B Tests/test_release.py."""
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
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
                    r.prepare_release("publish", "v1", "approved", "title")
                api.assert_called_once_with(r.APP, "/git/matching-refs/tags/v1")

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

    def test_only_manual_delivery_of_the_exact_published_tag(self):
        env = {"GITHUB_ACTIONS": "true", "GITHUB_EVENT_NAME": "workflow_dispatch",
               "GITHUB_REF": "refs/heads/main", "RELEASE_TAG": "v1"}
        with patch.object(r, "SITE_TOKEN", "stub"), patch.object(r, "private", return_value="head") as repo, \
                patch.object(r, "check_tag"), patch.object(r, "api") as write:
            for change in (dict(GITHUB_EVENT_NAME="release"), dict(GITHUB_REF="refs/tags/v1"),
                           dict(RELEASE_TAG="v2")):
                with patch.dict(r.os.environ, {**env, **change}), self.assertRaises(SystemExit):
                    r.prepare_release("deliver", "v1", "head", "title")
            repo.assert_not_called()
            with patch.dict(r.os.environ, env), patch.object(r, "releases") as lookup:
                lookup.return_value = None
                with self.assertRaises(SystemExit):
                    r.prepare_release("deliver", "v1", "head", "title")
                lookup.return_value = dict(draft=False, prerelease=False, html_url="source")
                with patch("builtins.print"):
                    self.assertEqual(r.prepare_release("deliver", "v1", "head", "title"), "head")
            write.assert_not_called()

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

    def test_resume_draft_and_recheck_latest_without_replacing_assets(self):
        published = dict(id=10, prerelease=False, draft=False, html_url="site")
        draft = dict(published, draft=True, target_commitish="site-head", name="title", assets=[{}, {}])
        with tempfile.TemporaryDirectory() as folder, patch.object(r, "private", return_value="site-head"), \
                patch.object(r, "releases", side_effect=[draft, published]), patch.object(r, "check_tag"), \
                patch.object(r, "run") as upload, patch.object(r, "check_assets") as verify, \
                patch.object(r, "api", side_effect=[draft, published, published, published]) as api:
            verify.side_effect = lambda _, __, dest: (dest / r.SUMS).write_text("verified")
            with patch("builtins.print"):
                for attempt in ("first", "retry"):
                    r.deliver("tag", "site-head", "title", None, None, Path(folder) / attempt)
            self.assertEqual(verify.call_count, 3)
            self.assertEqual(sum(c.kwargs.get("method") == "PATCH" for c in api.call_args_list), 1)
            upload.assert_not_called()


if __name__ == "__main__":
    unittest.main()
