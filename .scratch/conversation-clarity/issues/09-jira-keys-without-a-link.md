# 09: Jira keys without a link

**What to build:** A Jira key written without a link becomes a Jira chip once Jira confirms the issue. Only keys of projects Jira already confirmed are asked for, so look-alikes such as UTF-8 cost no request and stay text. See the spec's "Link kinds" and "Live link data".

**Blocked by:** 06

**Status:** ready-for-agent

- [ ] A known key becomes a chip that opens the issue on the site
- [ ] An unknown key or a key in code stays text
- [ ] A worker's name wins over a key with the same text
- [ ] Keys of unconfirmed projects are never asked for
