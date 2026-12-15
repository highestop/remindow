# Manual releases

Maintain the app, product guide and website in this private repository. **App tag → local package → review → site snapshot if changed → site Release.** Start each step manually. A push, tag or PR never starts a build. Only the [site repository](https://github.com/highestop/apple-event-reminder-site) receives a GitHub Release.

Keep both repositories private with Pages off during testing. This process produces ad hoc builds. It stops if either repository is public or has Pages enabled.

## 1. Prepare the app and website together

- Update the product guide in [Site/README.md](../Site/README.md), the [page](../Site/index.html) and [styles](../Site/style.css) in the App PR. Keep drafts, review notes and verification evidence here. Use English demo screenshots from [docs/images](images) and the shared [icon and license](../Resources/icon-source).
- Open `Site/index.html` locally. Check desktop and mobile sizes, keyboard navigation, both screenshot choices and both release links. Use synthetic reminders only.
- Increment `build_number` in [scripts/build.sh](../scripts/build.sh) for a new binary. Review and merge the App PR first. For a **website-only update**, leave the version alone, sync the approved App `main`, run `./scripts/release.py site`, set `snapshot=".build/site/$(git rev-parse HEAD)"` and do only step 4.

## 2. Tag the approved App commit

From the App root on a Mac, sign in to GitHub CLI with access to both repositories. Start with a clean checkout. Check the version printed by `check` and replace the sample tag below. Stop on any error.

```sh
git switch main
git pull --ff-only origin main
git status --short
./scripts/release.py check
```

```sh
tag=v2.0.0-build.40
git tag -a "$tag" -m "Apple Event Reminder $tag" HEAD
git push origin "refs/tags/$tag"
```

## 3. Package and review locally

```sh
./scripts/release.py package
out=".build/releases/$tag"
snapshot="$out/site"
(cd "$out/downloads" && shasum -a 256 -c SHA256SUMS)
open "$snapshot/index.html"
```

Inspect the ZIP and review the exported page and README. The offline package step tests the tagged source, verifies both Mac architectures and the signature, and refuses to overwrite an existing package. Keep the entire ignored folder for verification and retries.

| Output | Destination |
| --- | --- |
| `site/` | Seven reviewed website files in the site Git tree |
| `downloads/Apple-Event-Reminder.zip` and `downloads/SHA256SUMS` | Site Release attachments only |
| `source.json` and the unpacked `.app` | Local verification only |

## 4. Mirror only the final website

Use a clean, independent Site checkout. Check its remote and status before copying. Stop if it contains local work. Run these commands from the App root with `snapshot` from step 1 or 3.

```sh
site="$HOME/Workspace/apple-event-reminder-site"
git -C "$site" remote get-url origin
git -C "$site" switch main
git -C "$site" pull --ff-only origin main
git -C "$site" status --short
```

```sh
for file in README.md index.html style.css assets/app-icon.svg assets/icon-license.txt \
            assets/in-progress.png assets/reminder-details.png
do
  cp "$snapshot/$file" "$site/$file" || break
done
git -C "$site" status --short
git -C "$site" diff --stat
git -C "$site" diff --check
```

**No difference → skip the site commit.** Otherwise review every changed file, including images, then submit one final snapshot commit through the site PR process. Wait for it to reach Site `main`. Check the author email before committing. Use a GitHub no-reply address for privacy and keep branch names, commit text and PR text public-safe. Never push App history, merge the repositories or copy the whole output folder. Exclude private URLs, commit IDs, maintenance notes and personal data. Website-only work ends here.

## 5. Publish the reviewed package

```sh
./scripts/release.py publish
```

This command uses the stored ZIP without rebuilding. It checks the App tag against remote `main` and compares the seven website files with Site `main`. It creates a matching Site tag on the site's own commit, uploads the two files to a draft and verifies them before publication and again from [Latest](https://github.com/highestop/apple-event-reminder-site/releases/latest). Multiple versions can share the same site commit.

- Confirm the latest tag, download link and checksum. Record the tag, App and Site commits, ZIP hash and any release-specific findings in the private [validation log](validation/README.md).
- Retry with the same folder while the tagged App commit and the draft's site commit still match. Inspect partial uploads and mismatches. Never replace published bytes or move a released tag. Use a new build number for changed code.
- **Optional hosted build** — For a separate manual build, first mirror the approved website. Configure `SITE_RELEASE_TOKEN` in App Actions with **Contents: Read and write** limited to Site. Choose **Actions → Deliver private Mac release → Run workflow**, select `main` and enter the exact tag. The runner packages and publishes its own ZIP in one run. Use the local path above to review a specific ZIP before publishing. Never run both paths for one version. If a hosted run stops after upload, inspect its draft first. A new runner can produce different bytes and cannot replace an existing upload.

Before going public, audit the entire Site history, tags, author emails, PRs and test releases. Review signing, Apple notarization, public copy and the private-only guards separately. A new snapshot does not hide earlier history.
