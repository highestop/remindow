#!/usr/bin/env python3
"""Build from a pinned commit and deliver only verified assets to the private site."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
import zipfile

APP = "highestop/apple-event-reminder"
SITE = "highestop/apple-event-reminder-site"
BUNDLE = "Apple Event Reminder.app"
ZIP = "Apple-Event-Reminder.zip"
SUMS = "SHA256SUMS"
ROOT = Path(__file__).resolve().parents[1]
# Never pass a cross-repository credential to compilers, tests or git.
SITE_TOKEN = os.environ.pop("SITE_RELEASE_TOKEN", None)


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def run(*args, capture=False, **kwargs):
    if capture:
        kwargs["stdout"] = subprocess.PIPE
    result = subprocess.run(args, check=True, **kwargs)
    if capture:
        return result.stdout.decode().strip()


def credentials(repo):
    env = os.environ.copy()
    if repo == SITE and SITE_TOKEN:
        env["GH_TOKEN"] = SITE_TOKEN
    env["GH_HOST"] = "github.com"
    return env


def api(repo, path="", **kwargs):
    args = ["gh", "api", "--hostname", "github.com", f"repos/{repo}{path}"]
    payload = None
    if kwargs:
        args += ["--method", kwargs.pop("method", "POST"), "--input", "-"]
        payload = json.dumps(kwargs).encode()
    return json.loads(run(*args, env=credentials(repo), capture=True, input=payload))


def private(repo):
    info = api(repo)
    require(info["full_name"] == repo and info["private"] and not info["fork"],
            f"Expected the independent private repository {repo}.")
    require(not info["has_pages"], f"Pages is enabled on {repo}. Stop before distributing test builds.")
    return api(repo, "/commits/" + info["default_branch"])["sha"]


def releases(repo, tag):
    # Include drafts. A failed API call must never be treated as an absent release.
    items = api(repo, "/releases?per_page=100")
    for item in items:
        if item["tag_name"] == tag:
            return item
    return None


def check_tag(repo, tag, commit, *, create_site_tag=False):
    name = "refs/tags/" + tag
    refs = api(repo, "/git/matching-refs/tags/" + tag)
    ref = next((item for item in refs if item["ref"] == name), None)
    if ref is None and repo == SITE and create_site_tag:
        ref = api(SITE, "/git/refs", ref=name, sha=commit)
    require(ref is not None, f"Push {name} to {repo} before publishing.")
    obj = ref["object"]
    # Resolve annotated tags without accidentally selecting a same-named branch.
    while obj["type"] == "tag":
        obj = api(repo, "/git/tags/" + obj["sha"])["object"]
    require(obj["type"] == "commit" and obj["sha"] == commit,
            f"{repo} tag {tag} does not point to the expected commit.")


def prepare_release(mode, tag, sha, title):
    if os.getenv("GITHUB_ACTIONS") == "true":
        require(mode == "deliver" and os.getenv("GITHUB_EVENT_NAME") == "workflow_dispatch"
                and os.getenv("GITHUB_REF") == "refs/heads/main" and os.getenv("RELEASE_TAG") == tag,
                f"Run manual delivery from main and enter the exact tag {tag}.")
        require(SITE_TOKEN, "Set SITE_RELEASE_TOKEN before running hosted delivery.")
    require(private(APP) == sha, "Check out the latest app main commit before releasing.")
    check_tag(APP, tag, sha)
    site_head = private(SITE)
    release = releases(APP, tag)
    if not release and mode == "publish":
        release = api(APP, "/releases", tag_name=tag, target_commitish=sha, name=title,
                      body="Private test build for macOS. Locally signed and not notarized.",
                      make_latest="true")
    require(release and not release["draft"] and not release["prerelease"],
            "Expected a published, stable App release for this build.")
    print("Source", release["html_url"], flush=True)
    return site_head


def version(source):
    script = (source / "scripts/build.sh").read_text()
    v = re.search(r'^marketing_version="(\d+\.\d+\.\d+)"$', script, re.M)
    b = re.search(r'^build_number="(\d+)"$', script, re.M)
    require(v and b, "Missing release version or build number.")
    return v[1], b[1]


def verify(bundle, v, build):
    contents = bundle / "Contents"
    info = plistlib.loads((contents / "Info.plist").read_bytes())
    require((info["CFBundleIdentifier"], info["CFBundleShortVersionString"], info["CFBundleVersion"])
            == ("com.highestop.apple-event-reminder", v, build), "Wrong app identity or version.")
    binary = contents / "MacOS/AppleEventReminder"
    require(set(run("lipo", "-archs", binary, capture=True).split()) == {"arm64", "x86_64"},
            "Expected a universal binary.")
    run("codesign", "--verify", "--strict", "--all-architectures", bundle)
    details = run("codesign", "-dv", bundle, capture=True, stderr=subprocess.STDOUT)
    require("Signature=adhoc" in details, "This workflow is only for locally signed test builds.")
    files = {"Info.plist", "MacOS/AppleEventReminder", "_CodeSignature/CodeResources",
             "Resources/AppIcon.icns", "Resources/Icon-LICENSE.txt"}
    files.update(f"Resources/{lang}.lproj/{name}.strings" for lang in ("en", "zh-Hans")
                 for name in ("InfoPlist", "Localizable"))
    paths = list(contents.rglob("*"))
    require(not any(p.is_symlink() for p in paths) and
            {str(p.relative_to(contents)) for p in paths if p.is_file()} == files,
            "Unexpected bundle contents. Review the release file list.")


def checksum(data):
    return f"{hashlib.sha256(data).hexdigest()}  {ZIP}\n".encode()


def compare_zip(archive, bundle):
    expected = {str(p.relative_to(bundle.parent)): p for p in bundle.rglob("*") if p.is_file()}
    with zipfile.ZipFile(archive) as z:
        files = [i for i in z.infolist() if not i.is_dir()]
        require(sorted(i.filename for i in files) == sorted(expected), "Unexpected archive contents.")
        for entry in files:
            path = expected[entry.filename]
            require(entry.file_size == path.stat().st_size and z.read(entry) == path.read_bytes(),
                    f"Archive differs at {entry.filename}.")
            require(((entry.external_attr >> 16) & 0o177777) == path.stat().st_mode,
                    f"Archive permissions differ at {entry.filename}.")


def check_assets(release, bundle, folder):
    assets = {a["name"]: a for a in release["assets"]}
    require(len(release["assets"]) == 2 and set(assets) == {ZIP, SUMS}, "Release must have exactly the ZIP and checksum.")
    for name, asset in assets.items():
        require(asset["state"] == "uploaded", f"Incomplete asset {name}.")
        with (folder / name).open("wb") as out:
            run("gh", "api", "--hostname", "github.com", "-H", "Accept: application/octet-stream",
                f"repos/{SITE}/releases/assets/{asset['id']}", env=credentials(SITE), stdout=out)
    require((folder / SUMS).read_bytes() == checksum((folder / ZIP).read_bytes()), "SHA-256 mismatch.")
    compare_zip(folder / ZIP, bundle)


def deliver(tag, site_head, title, bundle, archive, work):
    work.mkdir()
    require(private(SITE) == site_head, "The site changed during the build. Retry.")
    release = releases(SITE, tag)
    if not release:
        check_tag(SITE, tag, site_head, create_site_tag=True)
        release = api(SITE, "/releases", tag_name=tag, target_commitish=site_head, draft=True,
                      name=title, body="Private test build for macOS 26 or later (Apple silicon and Intel). "
                      "Locally signed, not notarized by Apple. macOS may block launch.\n\n"
                      f"Download **{ZIP}** and **{SUMS}**. Verify with `shasum -a 256 -c {SUMS}`.")
    require(not release["prerelease"], "Unexpected prerelease. Review it before continuing.")
    remote = "/releases/" + str(release["id"])
    if release["draft"]:
        require(release["target_commitish"] == site_head and release["name"] == title,
                "Unexpected draft. Review its target and title.")
        check_tag(SITE, tag, site_head)
        if not release["assets"]:
            run("gh", "release", "upload", tag, archive, archive.with_name(SUMS),
                "-R", SITE, env=credentials(SITE))
        check_assets(api(SITE, remote), bundle, work)
        require(private(SITE) == site_head, "The site changed. Check the draft before proceeding.")
        release = api(SITE, remote, method="PATCH", draft=False, make_latest="true")
    latest = api(SITE, "/releases/latest")
    require(latest["id"] == release["id"], "The site's latest release does not match this build.")
    check_assets(latest, bundle, work)
    print("Verified", latest["html_url"], (work / SUMS).read_text().strip())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["check", "publish", "deliver"], nargs="?", default="check")
    args = parser.parse_args()
    os.chdir(ROOT)
    sha = run("git", "rev-parse", "HEAD", capture=True)
    if args.mode != "check":
        require(not run("git", "status", "--porcelain", capture=True), "Start with a clean checkout.")
    with tempfile.TemporaryDirectory(prefix="aer-release-") as tmp:
        work = Path(tmp)
        source = work / "source"
        source.mkdir()
        with (work / "source.tar").open("wb") as out:
            run("git", "archive", sha, "App", "Resources", "scripts", "Tests", stdout=out)
        run("tar", "-xf", work / "source.tar", "-C", source)
        v, build = version(source)
        tag = f"v{v}-build.{build}"
        title = f"Apple Event Reminder {v} ({build})"
        print(f"{title} · {tag} · {sha}", flush=True)
        if args.mode != "check":
            site_head = prepare_release(args.mode, tag, sha, title)
        env = {**os.environ, "AER_BUILD_DIR": str(work / "build")}
        env.pop("GH_TOKEN", None)
        env.pop("GITHUB_TOKEN", None)
        run("python3", "-B", ROOT / "Tests/test_release.py", env=env)
        run(source / "scripts/test.sh", cwd=source, env=env)
        run(source / "scripts/build.sh", "Release", cwd=source, env=env)
        bundle = work / "build/Release" / BUNDLE
        verify(bundle, v, build)
        archive = work / ZIP
        run("ditto", "-c", "-k", "--keepParent", "--norsrc", bundle, archive)
        compare_zip(archive, bundle)
        (work / SUMS).write_bytes(checksum(archive.read_bytes()))
        if args.mode != "check":
            check_tag(APP, tag, sha)
            deliver(tag, site_head, title, bundle, archive, work / "download")
        else:
            print("Verified locally. No upload.")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        raise SystemExit(f"{error.cmd[0]} exited with status {error.returncode}. Check its output before retrying.")
