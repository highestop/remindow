# Private Mac releases

Both repositories stay private with Pages disabled. Use the existing local ad hoc signature for internal tests. Apple has not notarized these builds and macOS may block them. Do not publish them publicly.

## Release from a Mac

Use the Command Line Tools, Python 3.9+ and GitHub CLI signed in with write access to both repositories. For each new build, increment `build_number` in `scripts/build.sh` through a PR. After merging, run these commands from a clean app checkout.

```sh
git switch main
git pull --ff-only
./scripts/release.py check
./scripts/release.py publish
```

- **Check** runs tests and builds a universal app from the committed source in a temporary directory. It verifies the identifier, version, architectures, signature, file list and ZIP. It never uploads.
- **Publish** creates or resumes the private source release, then runs the same checks and delivers the result. Version 2.0.0 and build 39 map to `v2.0.0-build.39`. Each repository tags its own commit. The site receives only `Apple-Event-Reminder.zip` and `SHA256SUMS`.
- The script downloads and checks the site draft before publishing it as [Latest](https://github.com/highestop/apple-event-reminder-site/releases/latest). It then downloads both files again and compares the contents and file modes with the signed build. The website uses the same ZIP name for every release.

Keep the build number unique. Retry the same command on the same commit after an interruption. It will not replace published files. If a draft has only part of the upload, review and remove that incomplete draft before retrying. If a tag conflicts or a published file differs, investigate and issue a new build.

## Optional GitHub release trigger

The local command needs no shared credential. Browser publication is separate and defaults to **off**. To enable it, add a fine-grained token limited to the site repository with **Contents: Read and write** as the app repository secret `SITE_RELEASE_TOKEN`. Set the app repository variable `AUTOMATE_SITE_RELEASES` to `true`. Never copy a personal CLI session into Actions.

Publish a regular app release on the current main commit with the exact tag above, adjusted for the version and build. The workflow runs `./scripts/release.py deliver` on a hosted Mac. It skips prereleases and releases already handled by the local command. Without the trigger, run `deliver` locally to finish a release created on GitHub.

Before public distribution, review the site history and remove test releases from the publication plan. Replace the ad hoc workflow with a Developer ID signed and notarized distribution process.
