# Release checklist

The app, product guide, website and release notes live in this public repository. Treat everything committed here, including history, screenshots, validation records and CI logs, as public.

- **Website**: [`.github/workflows/pages.yml`](../.github/workflows/pages.yml) exports `Site/` with `./scripts/release.py site` and deploys it to GitHub Pages on every push to `main` that touches the site or its shared assets.
- **Binary releases**: on hold. No GitHub Release has been published yet.

## Before the first binary release

1. Sign with an Apple Developer ID and notarize. Ad hoc builds are blocked by Gatekeeper on other Macs.
2. Prefer building release binaries on a clean CI runner rather than a personal Mac, so archives carry no local paths, accounts or machine details. `./scripts/release.py prepare` already rejects binaries that contain `/Users/` or `/var/folders/`.
3. Publish only `Remindow.zip`, `SHA256SUMS` and user-facing notes. Never upload the `dSYM`, `manifest.json` or local build logs.

## Tag conventions

| Tag format | Channel | Scope |
| --- | --- | --- |
| `v<version>-build.<number>` (e.g. `v2.0.0-build.40`) | `internal` | Local test builds. Don't push these tags or publish their files. |
| `v<version>` (e.g. `v2.0.0`) | `public` | GitHub Release in this repository. |

## 1. Prepare the commit on `main`

- Update `marketing_version` and `build_number` in [scripts/build.sh](../scripts/build.sh).
- **Review website content**: check whether [Site/index.html](../Site/index.html), [Site/style.css](../Site/style.css), [README.md](../README.md), the demo screenshots in [docs/images](images) or the icon and license in [Resources/icon-source](../Resources/icon-source) need updates. If changed, run `./scripts/release.py site` and preview the exported `index.html` (desktop and mobile layouts, keyboard navigation, both screenshots and links).
- **Public releases only**: add user-facing English release notes at `Site/releases/<tag>.md` (see [Site/releases/README.md](../Site/releases/README.md)).
- Run local verification and merge the PR to `main`:

```sh
./scripts/release.py check
```

## 2. Build and stage

Tag the approved commit on `main`, then run `prepare`. It tests the tagged commit, compiles the universal Release app (`arm64` + `x86_64`), archives the matching universal `.dSYM` outside the bundle before stripping, verifies the signature, checks for private or debug strings, verifies the ZIP byte for byte, and writes a clean output folder under `.build/releases/<tag>/`.

```sh
git switch main
git pull --ff-only origin main
tag=v2.0.0
git tag -a "$tag" -m "Remindow $tag" HEAD
./scripts/release.py prepare "$tag"
```

| Channel | Output directory | Contents |
| --- | --- | --- |
| `internal` | `.build/releases/<tag>/internal/` | `Remindow.zip`, `SHA256SUMS`, `Remindow.dSYM.zip`, `manifest.json` |
| `public` | `.build/releases/<tag>/internal/` | `Remindow.dSYM.zip`, `manifest.json` (keep local) |
| `public` | `.build/releases/<tag>/public/release/` | `Remindow.zip`, `SHA256SUMS`, `RELEASE_NOTES.md` |

## 3. Publish (`public` tags only)

Only after the checks in [Before the first binary release](#before-the-first-binary-release) pass:

```sh
git push origin "refs/tags/$tag"
out=".build/releases/$tag/public/release"
(cd "$out" && shasum -a 256 -c SHA256SUMS)
gh release create "$tag" "$out/Remindow.zip" "$out/SHA256SUMS" \
  --verify-tag --title "Remindow ${tag#v}" --notes-file "$out/RELEASE_NOTES.md" --latest
```

Verify the download link and checksum, then record the tag, commit, ZIP SHA-256 and any findings in [validation](validation/README.md). Never replace published bytes or move a released tag. Update the download links on the website and in the README in the same change.
