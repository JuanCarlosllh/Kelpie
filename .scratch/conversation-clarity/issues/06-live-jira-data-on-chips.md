# 06: Live Jira data on chips

**What to build:** Jira chips on the configured site show the issue summary, the status coloured by its category and Jira's type icon. The list reports the link keys of rows near the screen to the window, and the existing Jira refresh asks for them with its age limit, batching and backoff. See the spec's "Live link data".

**Blocked by:** 01, 05

**Status:** ready-for-agent

- [ ] The Jira refresh asks for conversation keys beside branch keys, and pruning keeps both
- [ ] A Jira chip with data shows key, summary and a coloured status
- [ ] Links to other Atlassian hosts stay offline
- [ ] Without Jira settings no request is sent and chips stay offline
- [ ] The Jira and issues feature doc says which keys the refresh asks for
