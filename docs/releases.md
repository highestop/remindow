# Private Mac releases

Publish manually from a Mac. Pushing a commit or tag and publishing a release never start a hosted build. Both repositories must stay private with Pages disabled. These ad hoc builds are for testing. They have no Apple notarization and macOS may block launch.

## Tag first, then publish

1. Increment `build_number` in `scripts/build.sh` through a PR. Merge it and sync a clean checkout of `main`. Sign in to GitHub CLI with write access to both repositories.
2. Run the offline checks. The first line prints the expected tag, formed from the version and build number.
3. Review the commit, create that exact tag on the App repository and push only that tag. Replace the example below with the tag printed for the new build.
4. Run `publish` to create the App release, build the tagged commit and deliver it to the site. This uses the local Mac and needs no Actions secret.

```sh
git switch main
git pull --ff-only
./scripts/release.py check
tag=v2.0.0-build.40
git tag -a "$tag" -m "Apple Event Reminder $tag" HEAD
git push origin "refs/tags/$tag"
./scripts/release.py publish
```

The App tag must resolve to the checked-out commit at the tip of remote `main`. The site gets its own same-named tag on its own commit. The script tests the committed source, verifies the universal app and uploads only `Apple-Event-Reminder.zip` and `SHA256SUMS`. It checks downloads from the draft and again from [Latest](https://github.com/highestop/apple-event-reminder-site/releases/latest).

Retry on the same commit. A complete draft can resume after verification. Inspect partial uploads before removing an incomplete draft. For conflicting tags or published files, investigate and assign a fresh build number. Never move a released tag to publish new code.

## Optional manual delivery on GitHub

Use this route only for an existing, published App release on the tagged `main` commit. It consumes hosted macOS runner usage. The workflow has read-only access to the App repository.

1. Configure `SITE_RELEASE_TOKEN` in the App repository secrets with **Contents: Read and write** limited to the private site repository. Keep personal CLI credentials local.
2. In **Actions → Deliver private Mac release → Run workflow**, choose `main`, enter the exact App tag and run once. Only this manual dispatch starts the job.
3. Alternatively, run `./scripts/release.py deliver` locally to deliver an existing App release without hosted CI.

Before public distribution, review the site history and test releases. Replace this process with Developer ID signing and Apple notarization.
