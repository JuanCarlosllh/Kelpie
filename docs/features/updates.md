# Updates

A Kelpie built by the release workflow updates itself. It asks GitHub for the latest release 30 seconds after launch and then every 4 hours. When the release is newer than the running version, Kelpie downloads its app, checks it, and keeps it ready next to the installed one. It then restarts into it once nobody is using it: after 5 minutes without a key or pointer event while Kelpie is in front, or after 2 minutes in the background. It never restarts while a file tab has unsaved edits. Terminals and agents keep running in their session hosts, and the restarted window joins them.

While an update waits, the toolbar shows Restart to Update, which restarts at once. Kelpie > Check for Updates… asks GitHub straight away and always answers with an alert: up to date, an update ready with a Restart Now button, or why it failed. `invoke app.checkForUpdates` checks without an alert. `invoke app.restartToUpdate` restarts into a waiting update, and fails while a file has unsaved edits or no update waits.

The setting General > Updates > Update automatically, key `general.update-automatically`, is on by default. When off, Kelpie neither checks nor restarts on its own, and the menu item and toolbar button still work.

## How it works

- **Which copies update.** Only a Release build whose Info.plist names the repository in `KelpieUpdateRepository`. The release workflow passes `UPDATE_REPOSITORY` to `make release`, which sets the build setting `KELPIE_UPDATE_REPOSITORY`. `make install` leaves it empty, so a build from source is never replaced. A copy that macOS translocated, or that sits in a folder Kelpie cannot write, does not update either. `UpdateInstallation` decides, and the menu alert gives its reason.
- **The check.** `GitHubReleases` reads `https://api.github.com/repos/<repository>/releases/latest` with no token. A 404, which a private repository and one without releases both answer, means no update. The release must carry `Kelpie-X.Y.Z-arm64.zip` with GitHub's `sha256:` digest. Failures back off 10, 20 and 40 minutes up to 4 hours.
- **The download.** Only `api.github.com`, `github.com` and `release-assets.githubusercontent.com` are asked, and a redirect elsewhere is refused. The zip must have the size and SHA-256 that GitHub gave, and stay under 256 MiB. `ditto` unpacks it into a folder that `FileManager` picks on the app's own volume. The app inside must have the running app's bundle id, the release's version, and pass `codesign --verify --deep --strict`. A file downloaded by `URLSession` carries no quarantine flag, so Gatekeeper does not stop the new app.
- **The restart.** The app starts `Contents/Helpers/kelpie update-install` and quits through the normal path. The helper waits up to 60 seconds for the old process to exit. It renames the old app into the staging folder and the new one into its place, and renames the old one back when the second rename fails. It then runs `open`, with `-g` when Kelpie was not in front, and passes on the `KELPIE_*` variables of a copy started by `scripts/run.sh`. Last, it deletes the staging folder with the old app.

## Gotchas

- Session hosts outlive an update. They run the old `kelpie-session` from its old inode, because the swap renames the bundle instead of rewriting its files, and the new app must still speak their protocol. Keep `SessionFrame.version` and its frames backward compatible, and keep the arguments of `kelpie-session report` stable, because agent hooks in old sessions call the new binary at the same path.
- Every push to main publishes a release, and every installed copy picks it up within 4 hours. A broken release reaches everyone.
- GitHub allows 60 requests an hour without a token for each address, so keep the check sparse.
- The repository must be public. Until then every check answers 404 and Kelpie reports itself up to date.
