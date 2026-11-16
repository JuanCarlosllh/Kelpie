# 04: Jira issue search in Smart

**What to build:** Smart suggests Jira issues as the user types a key or words from a summary. The tracker-neutral issue port gains a search, and Jira implements it with its issue picker endpoint. Picking an issue names the worktree and branch after it with today's Jira branch naming. See "Issue search" in the spec.

**Blocked by:** 01: Native sheet with Smart and Name

**Status:** ready-for-agent

- [ ] The issue port gains a search that returns the key, summary, type icon and status of each match, so GitHub Issues can conform later.
- [ ] Jira answers it with `GET /rest/api/3/issue/picker` on the site, under the existing site guard, backoff and `Retry-After` rules, only while the app is active.
- [ ] Searches are debounced, a newer search cancels an older one, and a stale reply never replaces a newer list.
- [ ] Each suggestion shows the issue type icon, key, summary and status. Arrow keys, Return, Escape and VoiceOver work in the list.
- [ ] A progress indicator shows while Jira is searched.
- [ ] Without Jira credentials, Smart says so with an Open Settings… button. A Jira failure or rate limit shows its reason.
- [ ] The sheet opens in Smart when Jira is configured and in Name otherwise.
- [ ] The Jira token never reaches the log, `state` or a command.
- [ ] Jira wire tests with a JSON fixture cover the picker reply and the site guard. Tests beside the Jira task tests cover the debounce and stale-reply rule.
- [ ] The Jira feature doc describes the search.
