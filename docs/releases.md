# Private Mac releases

Tag the approved App commit. Only the [site](https://github.com/highestop/apple-event-reminder-site/releases/latest) gets a GitHub Release. Its matching tag points to the site's own commit. Several versions can share that commit. The download link follows the latest release without a website edit.

Keep both repositories private and Pages disabled. Test builds use ad hoc signatures and macOS may block launch. Before public distribution, review the site history and test releases, use Developer ID signing and obtain Apple notarization.

## Choose one manual method

Pushing commits or tags, opening a PR and publishing a release never start a hosted build.

- **Local Mac** — Sign in to GitHub CLI with access to the App tag and permission to publish to the site. Run `./scripts/release.py publish` after pushing the tag. No hosted runner or Actions secret is required.
- **GitHub Actions** — In the App repository, set the Actions secret `SITE_RELEASE_TOKEN` to a fine-grained token limited to the site repository with **Contents: Read and write**. After pushing the tag, choose **Actions → Deliver private Mac release → Run workflow**, select `main` and enter the exact tag. This uses hosted macOS runner time. The built-in App token stays read-only. No site workflow is needed.

## Prepare a version

Increment `build_number` in `scripts/build.sh` through a PR. Merge it and sync a clean checkout of `main`. Run the offline checks. Review the commit and replace the sample tag with the exact version and build number printed by `check`.

```sh
git switch main
git pull --ff-only
./scripts/release.py check
tag=v2.0.0-build.40
git tag -a "$tag" -m "Apple Event Reminder $tag" HEAD
git push origin "refs/tags/$tag"
```

Publish once using your chosen method. The script checks that the App tag resolves to the current tip of remote `main`, tests the committed source and verifies the universal app. The only uploads are `Apple-Event-Reminder.zip` and `SHA256SUMS`. Downloads are checked in the draft and again after publication.

Retry a failed run manually while the App tag still matches `main`. To resume a draft, the site commit must still match and any existing uploads must verify completely. Inspect partial uploads or conflicting tags before proceeding. If App `main` has advanced, use a new build number. Never move a released tag.
