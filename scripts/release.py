#!/usr/bin/env python3
"""Prepare verified local releases, archive builds in the private App repo, and sync the website."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tempfile
import zipfile

APP = "highestop/apple-event-reminder"
SITE = "highestop/apple-event-reminder-site"
BUNDLE = "Apple Event Reminder.app"
DSYM = "Apple Event Reminder.app.dSYM"
ZIP = "Apple-Event-Reminder.zip"
DSYM_ZIP = "AppleEventReminder.dSYM.zip"
SUMS = "SHA256SUMS"
MANIFEST = "manifest.json"
NOTES = "RELEASE_NOTES.md"
ROOT = Path(__file__).resolve().parents[1]
PAGES = ("README.md", "index.html", "style.css")
ASSETS = {
    "Resources/icon-source/AppIcon.svg": "assets/app-icon.svg",
    "Resources/icon-source/LICENSE.txt": "assets/icon-license.txt",
    "docs/images/in-progress.png": "assets/in-progress.png",
    "docs/images/reminder-details.png": "assets/reminder-details.png",
}
SITE_REPO_STATIC = {".gitignore", ".nojekyll", ".github/workflows/pages.yml"}
INTERNAL_TAG_RE = re.compile(r"^v(\d+\.\d+\.\d+)-build\.(\d+)$")
PUBLIC_TAG_RE = re.compile(r"^v(\d+\.\d+\.\d+)$")
PRIVATE_BINARY_TOKENS = (
    b"/Users/",
    b"/var/folders/",
    APP.encode(),
    b"PreviewFixtures",
    b"ReadCheck",
)


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def run(*args, capture=False, **kwargs):
    if capture:
        kwargs["stdout"] = subprocess.PIPE
    result = subprocess.run(args, check=True, **kwargs)
    if capture:
        return result.stdout.decode().strip()
    return None


def gh_env():
    env = os.environ.copy()
    env["GH_HOST"] = "github.com"
    return env


def api(path="", *, paginate=False, **kwargs):
    args = ["gh", "api", "--hostname", "github.com"]
    if paginate:
        args += ["--paginate", "--slurp"]
    args.append(f"repos/{APP}{path}")
    payload = None
    if kwargs:
        args += ["--method", kwargs.pop("method", "POST"), "--input", "-"]
        payload = json.dumps(kwargs).encode()
    data = json.loads(run(*args, env=gh_env(), capture=True, input=payload))
    if paginate:
        return [item for page in data for item in page]
    return data


def require_private_app():
    info = api()
    require(info["full_name"] == APP and info["private"] and not info["fork"],
            f"Expected the independent private repository {APP}.")
    require(not info["has_pages"], f"Pages is enabled on {APP}. Keep the private source repository off Pages.")
    return info


def app_release(tag):
    # Include drafts and paginate across all releases.
    for item in api("/releases?per_page=100", paginate=True):
        if item["tag_name"] == tag:
            return item
    return None


def check_remote_app_tag(tag, commit):
    name = "refs/tags/" + tag
    refs = api("/git/matching-refs/tags/" + tag)
    ref = next((item for item in refs if item["ref"] == name), None)
    require(ref is not None, f"Push {name} to {APP} before archiving.")
    obj = ref["object"]
    while obj["type"] == "tag":
        obj = api("/git/tags/" + obj["sha"])["object"]
    require(obj["type"] == "commit" and obj["sha"] == commit,
            f"{APP} tag {tag} does not point to commit {commit}.")


def version(source):
    script = (source / "scripts/build.sh").read_text()
    v = re.search(r'^marketing_version="(\d+\.\d+\.\d+)"$', script, re.M)
    b = re.search(r'^build_number="(\d+)"$', script, re.M)
    m = re.search(r'^minimum_macos="(\d+\.\d+)"$', script, re.M)
    require(v and b and m, "Missing release version, build number or minimum macOS in scripts/build.sh.")
    return v[1], b[1], m[1]


def parse_tag(tag, v, build):
    internal = INTERNAL_TAG_RE.fullmatch(tag)
    if internal:
        require((internal[1], internal[2]) == (v, build),
                f"Internal tag {tag} does not match scripts/build.sh version {v} ({build}).")
        return "internal"
    public = PUBLIC_TAG_RE.fullmatch(tag)
    if public:
        require(public[1] == v,
                f"Public tag {tag} does not match scripts/build.sh marketing_version {v}.")
        return "public"
    raise SystemExit(
        f"Unsupported tag {tag!r}. Use v<version>-build.<number> for App-internal builds "
        f"or v<version> for public Site releases."
    )


def resolve_local_tag(tag):
    if tag is None:
        tags = [t for t in run("git", "tag", "--points-at", "HEAD", capture=True).splitlines() if t]
        matching = [t for t in tags if INTERNAL_TAG_RE.fullmatch(t) or PUBLIC_TAG_RE.fullmatch(t)]
        require(len(matching) == 1,
                "Pass an explicit release tag or point HEAD at exactly one release tag "
                "(v<version>-build.<number> or v<version>).")
        tag = matching[0]
    try:
        commit = run("git", "rev-parse", "--verify", f"refs/tags/{tag}^{{commit}}", capture=True)
    except subprocess.CalledProcessError:
        raise SystemExit(f"Local git tag {tag} does not exist. Tag a commit on main first.")
    try:
        run("git", "merge-base", "--is-ancestor", commit, "main")
    except subprocess.CalledProcessError:
        raise SystemExit(f"Tag {tag} ({commit[:7]}) is not on main. Only tag commits on main.")
    return tag, commit


def sha256_hex(data):
    return hashlib.sha256(data).hexdigest()


def checksum(data, filename=ZIP):
    return f"{sha256_hex(data)}  {filename}\n".encode()


def parse_uuids(output):
    return {arch: uuid.upper() for uuid, arch in re.findall(r"^UUID:\s+([0-9A-Fa-f-]+)\s+\(([^)]+)\)", output, re.M)}


def verify_binary_privacy(binary):
    data = binary.read_bytes()
    leaked = [token.decode() for token in PRIVATE_BINARY_TOKENS if token in data]
    require(not leaked, f"Release binary contains unexpected private/debug strings: {', '.join(leaked)}")


def verify_dsym(binary, dsym):
    require(dsym.is_dir() and not dsym.is_symlink(), f"Missing dSYM bundle at {dsym}.")
    binary_uuids = parse_uuids(run("xcrun", "dwarfdump", "--uuid", binary, capture=True))
    dsym_uuids = parse_uuids(run("xcrun", "dwarfdump", "--uuid", dsym, capture=True))
    require(set(binary_uuids) == {"arm64", "x86_64"} and binary_uuids == dsym_uuids,
            f"dSYM UUID mismatch: binary={binary_uuids}, dsym={dsym_uuids}.")


def verify(bundle, v, build, minimum_macos, *, dsym=None):
    contents = bundle / "Contents"
    info = plistlib.loads((contents / "Info.plist").read_bytes())
    require(
        (info["CFBundleIdentifier"], info["CFBundleShortVersionString"],
         info["CFBundleVersion"], info["LSMinimumSystemVersion"])
        == ("com.highestop.apple-event-reminder", v, build, minimum_macos),
        "Wrong app identity, version or minimum macOS.",
    )
    binary = contents / "MacOS/AppleEventReminder"
    require(set(run("lipo", "-archs", binary, capture=True).split()) == {"arm64", "x86_64"},
            "Expected a universal binary.")
    run("codesign", "--verify", "--strict", "--all-architectures", bundle)
    details = run("codesign", "-dv", bundle, capture=True, stderr=subprocess.STDOUT)
    if "Signature=adhoc" in details:
        signing = "adhoc"
    else:
        auth = re.search(r"^Authority=(.+)$", details, re.M)
        require(auth is not None, "Could not determine code signing identity.")
        signing = auth[1].strip()
    files = {
        "Info.plist",
        "MacOS/AppleEventReminder",
        "_CodeSignature/CodeResources",
        "Resources/AppIcon.icns",
        "Resources/Icon-LICENSE.txt",
    }
    files.update(
        f"Resources/{lang}.lproj/{name}.strings"
        for lang in ("en", "zh-Hans")
        for name in ("InfoPlist", "Localizable")
    )
    paths = list(contents.rglob("*"))
    require(
        not any(p.is_symlink() for p in paths)
        and {str(p.relative_to(contents)) for p in paths if p.is_file()} == files,
        "Unexpected bundle contents. Review the release file list.",
    )
    verify_binary_privacy(binary)
    if dsym is not None:
        verify_dsym(binary, dsym)
    return signing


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


def check_public_bytes(name, data):
    require(APP.encode() not in data.replace(SITE.encode(), b"") and b"/Users/" not in data,
            f"Review private paths or links in {name}.")


def site_files(source):
    source = source.resolve()

    def read(name):
        path = source / name
        require(path.is_file() and not path.is_symlink() and path.resolve() == path.absolute(),
                f"Missing or linked site input: {name}")
        return path.read_bytes()

    files = {dest: read(src) for src, dest in ASSETS.items()}
    for name in PAGES:
        page = read("Site/" + name).decode()
        for src, dest in ASSETS.items():
            page = page.replace("../" + src, dest)
        require("../" not in page, f"Review private paths or links in {name}.")
        files[name] = page.encode()
    for name, data in files.items():
        check_public_bytes(name, data)
    return files


def public_notes(source, tag):
    source = source.resolve()
    rel = f"Site/releases/{tag}.md"
    path = source / rel
    require(path.is_file() and not path.is_symlink() and path.resolve() == path.absolute(),
            f"Public release {tag} requires user-facing release notes at {rel}.")
    data = path.read_bytes()
    text = data.decode().strip()
    require(bool(text), f"Public release notes at {rel} are empty.")
    require("../" not in text, f"Review private relative paths in {rel}.")
    check_public_bytes(rel, data)
    return data


def export_site(files, folder):
    folder.mkdir(parents=True, exist_ok=False)
    for name, data in files.items():
        path = folder / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)


def archive_source(commit, work):
    source = work / "source"
    source.mkdir()
    tarball = work / "source.tar"
    with tarball.open("wb") as out:
        run("git", "archive", commit, "App", "Resources", "scripts", "Tests", "Site", "docs/images", stdout=out)
    run("tar", "-xf", tarball, "-C", source)
    return source


def build_package(source, work, v, build, minimum_macos):
    env = {**os.environ, "AER_BUILD_DIR": str(work / "build")}
    env.pop("GH_TOKEN", None)
    env.pop("GITHUB_TOKEN", None)
    run("python3", "-B", source / "Tests/test_release.py", env=env)
    run(source / "scripts/test.sh", cwd=source, env=env)
    run(source / "scripts/build.sh", "Release", cwd=source, env=env)
    bundle = work / "build/Release" / BUNDLE
    dsym = work / "build/Release" / DSYM
    signing = verify(bundle, v, build, minimum_macos, dsym=dsym)
    archive = work / ZIP
    run("ditto", "-c", "-k", "--keepParent", "--norsrc", bundle, archive)
    compare_zip(archive, bundle)
    dsym_archive = work / DSYM_ZIP
    run("ditto", "-c", "-k", "--keepParent", "--norsrc", dsym, dsym_archive)
    return bundle, archive, dsym_archive, signing


def save_release(folder, *, tag, channel, commit, v, build, minimum_macos, signing,
                 bundle, archive, dsym_archive, files=None, notes=None):
    folder.mkdir(parents=True, exist_ok=False)
    shutil.copytree(bundle, folder / BUNDLE)
    internal = folder / "internal"
    internal.mkdir()
    shutil.copyfile(dsym_archive, internal / DSYM_ZIP)

    zip_bytes = archive.read_bytes()
    dsym_bytes = dsym_archive.read_bytes()
    sums = checksum(zip_bytes, ZIP)

    if channel == "public":
        require(files is not None and notes is not None, "Public release requires site files and release notes.")
        public_release = folder / "public" / "release"
        public_release.mkdir(parents=True)
        shutil.copyfile(archive, public_release / ZIP)
        (public_release / SUMS).write_bytes(sums)
        (public_release / NOTES).write_bytes(notes)
        export_site(files, folder / "public" / "site")
    else:
        shutil.copyfile(archive, internal / ZIP)
        (internal / SUMS).write_bytes(sums)

    manifest = {
        "tag": tag,
        "channel": channel,
        "commit": commit,
        "version": v,
        "build": build,
        "minimum_macos": minimum_macos,
        "signing": signing,
        "zip_sha256": sha256_hex(zip_bytes),
        "dsym_sha256": sha256_hex(dsym_bytes),
    }
    (internal / MANIFEST).write_text(json.dumps(manifest, indent=2) + "\n")
    return manifest


def load_prepared(folder):
    manifest_path = folder / "internal" / MANIFEST
    require(manifest_path.is_file() and not manifest_path.is_symlink(),
            f"No prepared release found at {folder}. Run `./scripts/release.py prepare <tag>` first.")
    manifest = json.loads(manifest_path.read_text())
    channel = manifest["channel"]
    require(channel in ("internal", "public"), f"Unknown release channel in {manifest_path}.")
    release_dir = folder / ("public/release" if channel == "public" else "internal")
    archive = release_dir / ZIP
    sums_path = release_dir / SUMS
    dsym_archive = folder / "internal" / DSYM_ZIP
    bundle = folder / BUNDLE
    required = [archive, sums_path, dsym_archive]
    notes_path = None
    if channel == "public":
        notes_path = release_dir / NOTES
        required.append(notes_path)
    require(all(p.is_file() and not p.is_symlink() for p in required) and bundle.is_dir(),
            f"Incomplete prepared release at {folder}.")
    zip_bytes = archive.read_bytes()
    require(sha256_hex(zip_bytes) == manifest["zip_sha256"] and sums_path.read_bytes() == checksum(zip_bytes, ZIP),
            "Prepared ZIP or SHA256SUMS does not match manifest.json.")
    require(sha256_hex(dsym_archive.read_bytes()) == manifest["dsym_sha256"],
            "Prepared dSYM archive does not match manifest.json.")
    verify(bundle, manifest["version"], manifest["build"], manifest["minimum_macos"])
    compare_zip(archive, bundle)
    return {
        "manifest": manifest,
        "manifest_path": manifest_path,
        "archive": archive,
        "sums_path": sums_path,
        "dsym_archive": dsym_archive,
        "notes_path": notes_path,
    }


def verify_app_assets(release, archive, sums_path, dsym_archive, manifest_path, work):
    expected_names = {ZIP, SUMS, DSYM_ZIP, MANIFEST}
    assets = {a["name"]: a for a in release["assets"]}
    require(len(release["assets"]) == len(expected_names) and set(assets) == expected_names,
            f"App release must have exactly {sorted(expected_names)}.")
    for name, asset in assets.items():
        require(asset["state"] == "uploaded", f"Incomplete uploaded asset {name}.")
    for name, local_path in ((ZIP, archive), (SUMS, sums_path), (DSYM_ZIP, dsym_archive), (MANIFEST, manifest_path)):
        dest = work / name
        with dest.open("wb") as out:
            run("gh", "api", "--hostname", "github.com", "-H", "Accept: application/octet-stream",
                f"repos/{APP}/releases/assets/{assets[name]['id']}", env=gh_env(), stdout=out)
        require(dest.read_bytes() == local_path.read_bytes(), f"Uploaded {name} differs from prepared file.")


def archive_app_release(tag, folder, work):
    prepared = load_prepared(folder)
    manifest = prepared["manifest"]
    require(manifest["tag"] == tag, f"Manifest tag {manifest['tag']} does not match {tag}.")
    require_private_app()
    check_remote_app_tag(tag, manifest["commit"])

    title = f"Apple Event Reminder {manifest['version']} ({manifest['build']})"
    is_prerelease = manifest["channel"] == "internal"
    lines = [
        f"Internal archive for `{tag}` (`{manifest['channel']}` channel).",
        "",
        f"- Commit: `{manifest['commit']}`",
        f"- Version: `{manifest['version']} ({manifest['build']})`",
        f"- Signing: `{manifest['signing']}`",
        f"- ZIP SHA-256: `{manifest['zip_sha256']}`",
        f"- dSYM SHA-256: `{manifest['dsym_sha256']}`",
    ]
    if prepared["notes_path"] is not None:
        lines += ["", "---", "", prepared["notes_path"].read_text().strip()]
    body = "\n".join(lines) + "\n"

    release = app_release(tag)
    if not release:
        release = api(
            "/releases",
            tag_name=tag,
            target_commitish=manifest["commit"],
            draft=True,
            prerelease=is_prerelease,
            name=title,
            body=body,
        )
    remote = "/releases/" + str(release["id"])
    if release["draft"]:
        require(release["tag_name"] == tag and release["name"] == title,
                "Unexpected draft in App repository. Review its tag and title.")
        if not release["assets"]:
            run(
                "gh", "release", "upload", tag,
                prepared["archive"], prepared["sums_path"], prepared["dsym_archive"], prepared["manifest_path"],
                "-R", APP, env=gh_env(),
            )
        verify_app_assets(
            api(remote),
            prepared["archive"], prepared["sums_path"], prepared["dsym_archive"], prepared["manifest_path"],
            work,
        )
        release = api(remote, method="PATCH", draft=False, prerelease=is_prerelease)
    else:
        verify_app_assets(
            release,
            prepared["archive"], prepared["sums_path"], prepared["dsym_archive"], prepared["manifest_path"],
            work,
        )
    print("Archived in private App repo:", release["html_url"])


def check_site_checkout(site_dir, allowed_files):
    require(site_dir.is_dir(), f"Site directory does not exist: {site_dir}")
    remote = run("git", "-C", site_dir, "remote", "get-url", "origin", capture=True)
    require(remote.rstrip("/").endswith(SITE) or remote.rstrip("/").endswith(SITE + ".git"),
            f"Unexpected Site remote URL: {remote}")
    branch = run("git", "-C", site_dir, "branch", "--show-current", capture=True)
    require(branch == "main", f"Switch Site checkout to main first (currently on {branch or 'detached HEAD'}).")
    require(not run("git", "-C", site_dir, "status", "--porcelain", capture=True),
            f"Site checkout {site_dir} has uncommitted changes. Clean it before syncing.")
    allowed = set(allowed_files) | SITE_REPO_STATIC
    existing = {
        str(p.relative_to(site_dir))
        for p in site_dir.rglob("*")
        if ".git" not in p.parts and (p.is_file() or p.is_symlink())
    }
    unexpected = sorted(existing - allowed)
    require(not unexpected,
            f"Unexpected files in Site checkout: {', '.join(unexpected)}. Clean them before syncing.")


def sync_site(site_dir, *, tag=None):
    if tag is not None:
        folder = ROOT / ".build/releases" / tag
        prepared = load_prepared(folder)
        manifest = prepared["manifest"]
        require(manifest["channel"] == "public",
                f"Tag {tag} is an internal build ({manifest['channel']}). Only public v<version> tags may sync to Site.")
        snapshot = folder / "public" / "site"
        files = {}
        expected = set(PAGES) | set(ASSETS.values())
        for name in sorted(expected):
            path = snapshot / name
            require(path.is_file() and not path.is_symlink(), f"Missing prepared site file: {path}")
            data = path.read_bytes()
            check_public_bytes(name, data)
            files[name] = data
    else:
        require(not run("git", "status", "--porcelain", capture=True), "Start with a clean App checkout.")
        sha = run("git", "rev-parse", "HEAD", capture=True)
        with tempfile.TemporaryDirectory(prefix="aer-site-") as tmp:
            source = archive_source(sha, Path(tmp))
            files = site_files(source)

    check_site_checkout(site_dir, files)
    for name, data in files.items():
        dest = site_dir / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)

    status = run("git", "-C", site_dir, "status", "--short", capture=True)
    if not status:
        print("No website changes in", site_dir)
        return False
    print("Synced website files to", site_dir)
    print(status)
    diff_stat = run("git", "-C", site_dir, "diff", "--stat", capture=True)
    if diff_stat:
        print(diff_stat)
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="mode")
    sub.add_parser("check", help="Offline check of committed HEAD (tests, build, dSYM, zip, site export).")
    sub.add_parser("site", help="Export a local preview snapshot of the seven website files.")

    p_prep = sub.add_parser("prepare", help="Build and stage a tagged commit on main into .build/releases/<tag>.")
    p_prep.add_argument("tag", nargs="?", help="Exact git tag (v<version>-build.<number> or v<version>).")

    p_arch = sub.add_parser("archive-app", help="Upload a prepared release to the private App repo GitHub Release.")
    p_arch.add_argument("tag", help="Prepared tag to archive in highestop/apple-event-reminder.")

    p_sync = sub.add_parser("sync-site", help="Copy validated website files into a clean local Site checkout.")
    p_sync.add_argument("site_dir", type=Path, help="Path to the local apple-event-reminder-site checkout.")
    p_sync.add_argument("--tag", help="Prepared public release tag (omit for a website-only update from HEAD).")

    args = parser.parse_args()
    mode = args.mode or "check"
    os.chdir(ROOT)

    if mode == "sync-site":
        sync_site(args.site_dir.resolve(), tag=args.tag)
        return

    if mode == "archive-app":
        folder = ROOT / ".build/releases" / args.tag
        with tempfile.TemporaryDirectory(prefix="aer-archive-") as tmp:
            archive_app_release(args.tag, folder, Path(tmp))
        return

    if mode == "site":
        require(not run("git", "status", "--porcelain", capture=True), "Start with a clean checkout.")
        sha = run("git", "rev-parse", "HEAD", capture=True)
        snapshot = ROOT / ".build/site" / sha
        require(not snapshot.exists(), f"Snapshot already exists at {snapshot}. Review or remove it first.")
        with tempfile.TemporaryDirectory(prefix="aer-site-") as tmp:
            source = archive_source(sha, Path(tmp))
            files = site_files(source)
            export_site(files, snapshot)
        print("Site preview snapshot:", snapshot)
        return

    if mode == "check":
        sha = run("git", "rev-parse", "HEAD", capture=True)
        if run("git", "status", "--porcelain", capture=True):
            print(f"Note: working tree has uncommitted changes; checking committed HEAD ({sha[:7]}).", flush=True)
        with tempfile.TemporaryDirectory(prefix="aer-check-") as tmp:
            work = Path(tmp)
            source = archive_source(sha, work)
            site_files(source)
            v, build, minimum_macos = version(source)
            print(f"Apple Event Reminder {v} ({build}) · {sha[:7]}", flush=True)
            for candidate in (f"v{v}-build.{build}", f"v{v}"):
                if run("git", "tag", "--list", candidate, capture=True) == candidate:
                    print(f"Note: local git tag {candidate} already exists.", flush=True)
            build_package(source, work, v, build, minimum_macos)
        print("Verified locally. No files written.")
        return

    if mode == "prepare":
        require(not run("git", "status", "--porcelain", capture=True), "Start with a clean checkout.")
        tag, commit = resolve_local_tag(args.tag)
        folder = ROOT / ".build/releases" / tag
        require(not folder.exists(), f"Prepared release already exists at {folder}. Review or remove it first.")
        with tempfile.TemporaryDirectory(prefix="aer-prepare-") as tmp:
            work = Path(tmp)
            source = archive_source(commit, work)
            v, build, minimum_macos = version(source)
            channel = parse_tag(tag, v, build)
            print(f"Apple Event Reminder {v} ({build}) · {tag} ({channel}) · {commit[:7]}", flush=True)
            files = site_files(source)
            notes = public_notes(source, tag) if channel == "public" else None
            bundle, archive, dsym_archive, signing = build_package(source, work, v, build, minimum_macos)
            save_release(
                folder,
                tag=tag,
                channel=channel,
                commit=commit,
                v=v,
                build=build,
                minimum_macos=minimum_macos,
                signing=signing,
                bundle=bundle,
                archive=archive,
                dsym_archive=dsym_archive,
                files=files if channel == "public" else None,
                notes=notes,
            )
        print("Prepared locally:", folder)
        if channel == "internal":
            print("Channel: internal (App repo only; Site delivery disabled).")
            print(f"Optional archive: ./scripts/release.py archive-app {tag}")
        else:
            print("Channel: public (ready for App archive and manual Site delivery).")
            print(f"Review page:   open \"{folder / 'public/site/index.html'}\"")
            print(f"Review notes:  cat \"{folder / 'public/release/RELEASE_NOTES.md'}\"")
            print(f"Optional archive: ./scripts/release.py archive-app {tag}")
            print(f"Sync website:  ./scripts/release.py sync-site ../apple-event-reminder-site --tag {tag}")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        raise SystemExit(f"{error.cmd[0]} exited with status {error.returncode}. Check its output before retrying.")
