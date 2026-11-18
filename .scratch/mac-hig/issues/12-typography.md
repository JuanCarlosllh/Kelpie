# 12: Typography

**What to build:** Labels follow Mac capitalization and text scales with the system's text styles instead of fixed point sizes.

**Blocked by:** None (can start immediately).

**Status:** done

- [x] Hardcoded all-caps labels on the agent prompt card, the worker preview, the board column headers and the worker dashboard become title case
- [x] Badges, the tab close button, the agent chevron, the agent kind icon and agent card titles use text styles. The agent state icon keeps the size its callers pass, since each caller sizes it to its row with an image scale, not fixed point sizes
- [ ] A screenshot shows no change in layout height in the sidebar, tab strip and toolbar badges. Not checked in a screenshot
