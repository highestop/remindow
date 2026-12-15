# Release checklist

Maintain the app, product guide, website and public release notes in this private repository. All build and verification work runs locally on a Mac. There is no automatic cross-repository deployment.

- **App repository (`highestop/apple-event-reminder`)**: always stays **private** with GitHub Pages **off**. Holds closed-source code, validation evidence, and optional private GitHub Releases for internal archiving (ZIP, checksums, universal `dSYM` and manifest).
- **Site repository (`highestop/apple-event-reminder-site`)**: holds only the static website (`index.html`, `style.css`, `README.md`, `assets/`), GitHub Pages deployment workflow (`.github/workflows/pages.yml`), `.nojekyll`, `.gitignore`, and user-facing GitHub Releases (`Apple-Event-Reminder.zip`, `SHA256SUMS` and public release notes). Prepared for future public visibility and GitHub Pages.

## Tag conventions

| Tag format | Channel | Scope |
| --- | --- | --- |
| `v<version>-build.<number>` (e.g. `v2.0.0-build.40`) | `internal` | App repository only. Blocked from syncing or publishing to Site. |
| `v<version>` (e.g. `v2.0.0`) | `public` | App repository archive + manual copy to Site repository and Site Release. |

## 1. Prepare the commit on `main`

- Update `marketing_version` and `build_number` in [scripts/build.sh](../scripts/build.sh).
- **Review website content**: check whether [Site/README.md](../Site/README.md), [Site/index.html](../Site/index.html), [Site/style.css](../Site/style.css), the demo screenshots in [docs/images](images) or the icon/license in [Resources/icon-source](../Resources/icon-source) need updates for this release. If changed, preview `Site/index.html` locally (desktop/mobile layouts, keyboard navigation, both screenshots and release links).
- **Public releases (`v<version>`) only**: add user-facing English release notes at `Site/releases/<tag>.md` (see [Site/releases/README.md](../Site/releases/README.md)). Keep private repo URLs, internal PR numbers and local paths out of this file.
- Run local verification and merge the PR to `main`:

```sh
./scripts/release.py check
```

## 2. Tag the approved commit on `main`

Start from a clean checkout on `main` and push the tag to the App repository:

```sh
git switch main
git pull --ff-only origin main
git status --short

# Internal build (App repo only):
# tag=v2.0.0-build.40
# Public release (App repo + Site repo):
tag=v2.0.0

git tag -a "$tag" -m "Apple Event Reminder $tag" HEAD
git push origin "refs/tags/$tag"
```

## 3. Build and stage locally

Run `prepare` on the tagged commit. It tests the archived tag commit, compiles the universal Release app (`arm64` + `x86_64`), archives the matching universal `.dSYM` outside the bundle before stripping, verifies the signature, checks for private/debug string leakage, verifies the ZIP byte for byte, and writes a clean output folder under `.build/releases/<tag>/`.

```sh
./scripts/release.py prepare "$tag"
```

| Channel | Output directory | Contents |
| --- | --- | --- |
| `internal` | `.build/releases/<tag>/internal/` | `Apple-Event-Reminder.zip`, `SHA256SUMS`, `AppleEventReminder.dSYM.zip`, `manifest.json` (no `public/` folder is created) |
| `public` | `.build/releases/<tag>/internal/` | `AppleEventReminder.dSYM.zip`, `manifest.json` (private archive only) |
| `public` | `.build/releases/<tag>/public/release/` | `Apple-Event-Reminder.zip`, `SHA256SUMS`, `RELEASE_NOTES.md` |
| `public` | `.build/releases/<tag>/public/site/` | Seven exported website files |

Inspect the staged outputs before publishing:

```sh
out=".build/releases/$tag"
# For public tags:
(cd "$out/public/release" && shasum -a 256 -c SHA256SUMS)
cat "$out/public/release/RELEASE_NOTES.md"
open "$out/public/site/index.html"
```

## 4. Archive in the private App repository (recommended)

Upload the prepared ZIP, checksums, universal `dSYM` and `manifest.json` to a private GitHub Release in `highestop/apple-event-reminder` so symbols and exact build bytes remain recoverable across machines:

```sh
./scripts/release.py archive-app "$tag"
```

This command only talks to `highestop/apple-event-reminder`, refuses to run if the App repository is public or has Pages enabled, and verifies the uploaded files byte for byte.

For an **internal** tag (`v<version>-build.<number>`), the release process ends here.

## 5. Publish to the Site repository (`public` tags only)

### 5a. Sync website changes (if any)

Ensure your local Site checkout is clean on `main`, then sync the seven validated website files:

```sh
site="$HOME/Workspace/apple-event-reminder-site"
git -C "$site" switch main
git -C "$site" pull --ff-only origin main
./scripts/release.py sync-site "$site" --tag "$tag"
```

`sync-site` rejects internal tags and fails if unexpected files exist in the Site checkout.
- **If it reports no website changes**, skip the Site commit.
- **If files changed**, review `git -C "$site" diff`, then commit and push/merge to Site `main`. Once Site is public with GitHub Pages enabled (Source: **GitHub Actions**), `.github/workflows/pages.yml` automatically deploys only `index.html`, `style.css`, `.nojekyll` and `assets/`.

For a **website-only update** (no new binary), omit `--tag` from a clean App `main` checkout:

```sh
./scripts/release.py sync-site "$HOME/Workspace/apple-event-reminder-site"
```

### 5b. Publish the Site GitHub Release

Publish the exact reviewed ZIP, checksums and public release notes to `highestop/apple-event-reminder-site` (never commit binaries to the Site Git tree, and never upload `dSYM` or `manifest.json`):

```sh
out=".build/releases/$tag/public/release"
gh release create "$tag" \
  "$out/Apple-Event-Reminder.zip" \
  "$out/SHA256SUMS" \
  -R highestop/apple-event-reminder-site \
  --target main \
  --title "Apple Event Reminder ${tag#v}" \
  --notes-file "$out/RELEASE_NOTES.md" \
  --latest
```

Verify the published download link and checksum, then record the tag, App and Site commits, ZIP SHA-256 and any release findings in [validation](validation/README.md). Never replace published bytes or move a released tag.

## Before switching Site to public

1. Replace local ad hoc signing with Apple Developer ID signing and Apple notarization.
2. Remove the private test build notices from [Site/index.html](../Site/index.html) and [Site/README.md](../Site/README.md) and sync to Site.
3. Audit Site commits, tags and earlier private test releases.
4. Change `highestop/apple-event-reminder-site` visibility to **Public** and enable **Settings → Pages → Build and deployment → Source: GitHub Actions**.
