# 01: The pointing hand only over links

**What to build:** Rows, tabs, cards, pickers, disclosure toggles and plain buttons show the arrow pointer, and keep their hover fill where they have one. Only real web links, and chips that open a page in the browser, such as the Jira and pull request chips, show the pointing hand. The HIG's Pointing devices page reserves the hand for links.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] The shared clickable and hover-highlight modifiers no longer set the link pointer
- [ ] The hover-underline modifier for web links keeps the pointing hand
- [ ] Sidebar rows, terminal tabs, the tab close and new-tab buttons, worker rows, agent cards, Files and Source Control outline rows, the comments picker, inspector section headers and the settings Reset button show the arrow
- [ ] Jira and pull request chips that open the browser still show the hand
- [ ] Disabled controls show the arrow, as today
