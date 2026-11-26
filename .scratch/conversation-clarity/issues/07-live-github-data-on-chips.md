# 07: Live GitHub data on chips

**What to build:** Pull request and issue chips show their title and a coloured state, open, draft, merged or closed, fetched through `gh` with one query per batch. A GitHub refresh follows the Jira refresh's rules. See the spec's "Live link data".

**Blocked by:** 06

**Status:** ready-for-agent

- [ ] A new lookup on the pull request port answers references with kind, title, state, author, last update and checks
- [ ] The reply decoder handles a reply where one alias failed
- [ ] The GitHub refresh: unread is due, age decides dueness, absent counts as read, failures back off
- [ ] Chips show title and coloured state
- [ ] Without gh or a login, chips stay offline
