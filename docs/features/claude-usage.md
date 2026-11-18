# Claude usage

The title bar shows, just left of the inspector's section buttons, how much of the Claude subscription is used: a ring and a percentage for the 5 hour session limit, then the same for the weekly limit. A ring turns orange at 75% and red at 90%. A click on it, View > Show Claude Usage, or `invoke usage.show` opens a popover below it, and the same command closes it. The popover shows the plan, three tabs, and when the numbers were read. Its refresh button runs `invoke usage.refresh`. A problem, such as a missing or expired login, shows as one line in the popover and dims the badge, and the last numbers stay.

- **Now** shows the session and weekly limits with a bar, the percentage and when each resets, the weekly limit of each model that has one, and the extra usage credits when they are on. A tick on each bar marks where an even pace would be by now.
- **History** draws the session so far against an even pace, with a dashed projection to the reset, and the weekly use per day against a seventh of the week. Both come from Kelpie's own reads, so they fill in while Kelpie runs.
- **Activity** reads Claude Code's session files: the projects and models with the most tokens this week, and a grid of the last 4 weeks by weekday and hour. A folder takes the name of the Kelpie project or worktree that holds it.

`invoke usage.show tab=now|history|activity` opens the popover on that tab, or switches to it while the popover shows. The tab picker runs the same command. Before the first read the Now tab shows a No Usage Yet placeholder.

The setting General > Toolbar > Show Claude usage, key `general.claude-usage`, hides the badge, closes the popover and stops the reads. `usage.show` then fails.

`state` reports `claudeUsage` with `isShown`, `updatedAt`, `problem`, `popover` with the popover's window while it shows, `tab`, `samples` with the number of saved reads, `activity` with the top projects of the week by tokens once the Activity tab has read them, and `usage`. `usage` holds `session` and `week` with `fraction` and `resetsAt`, `models` with `name` and `window`, `extra` with `used`, `limit`, `currency` and `exponent` in minor units, and `plan` with `subscription` and `tier`.

Kelpie reads the numbers from `https://api.anthropic.com/api/oauth/usage` with the OAuth token of Claude Code. It reads the token from the login Keychain on every request and drops it after. The token never reaches the log, `state`, the settings file or a command. It reads at launch, every 5 minutes while the app is active and the window visible, and when the app becomes active. Opening the popover or the refresh button reads again when the last read is a minute old. A 429 waits for its `Retry-After`, or 5, 10, 20 and then 30 minutes.

Each read is saved to `~/Library/Application Support/Kelpie/usage-history-<variant>.json`, or the path in `KELPIE_USAGE_HISTORY`, for 8 days. A read within 4 minutes of the last replaces it.

## Gotchas

- The badge sits before `.inspectorTrackingSeparator`. After it, the toolbar has only the inspector column's width, which a hidden inspector leaves too narrow, so the badge folded into the overflow menu.
- Claude Code stores its login as the generic password `Claude Code-credentials` for the account of the macOS user. With `CLAUDE_CONFIG_DIR` set, the service ends in `-` and the first 8 hex digits of the SHA-256 of that path, so each config folder has its own login. Kelpie takes the variable from the login environment of the terminals, because an app opened from the Dock does not see it.
- Kelpie reads the item through `/usr/bin/security`, never `SecItemCopyMatching`. Claude Code writes the item with that tool, so the tool is on its access list and no Keychain prompt appears, even after a rebuild changes Kelpie's ad-hoc signature.
- Kelpie never refreshes the token. A refresh replaces the refresh token and signs Claude Code out. An expired token shows "expired" until Claude Code runs and renews it.
- The endpoint is undocumented and its reply holds many fields with code names. `UsageReply` reads `five_hour`, `seven_day`, the `limits` list for the models, and `spend` or `extra_usage`, all optional. A missing part is left out rather than failing the read.
- The usage endpoint answers 429 to frequent callers, so keep the poll at 5 minutes.
- Session files live in `projects` under `CLAUDE_CONFIG_DIR`, or `~/.claude`, and reach gigabytes. Only files changed in the last 4 weeks are read. Each is read once, then only from where the last read stopped, at most every 5 minutes and only while the Activity tab shows. Only the fields that place and count a reply are decoded, never the conversation.
- A reply repeats on one line per content block with the same message id, so only its first line counts. Tokens add input, cache creation and output. Cache reads cost a tenth of other input and would bury the rest, so they are left out.
- The history knows only what Kelpie read. The use before its first read of the week is reported apart, and a day Kelpie was closed is counted on the day of the next read.
- `KELPIE_LIVE_CLAUDE_USAGE=1 make test FILTER=ClaudeUsageLive` reads the real usage with the signed-in login.
