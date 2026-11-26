# 02: Rounded chips and inline code

**What to build:** Chips and inline code show as rounded pills drawn by the reply's layout manager instead of flat rectangles from the text background. A copy of selected text still gives their plain text. See the spec's "Chips" and "Turns and typography".

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Chips carry a chip attribute with their fill instead of a background colour
- [ ] Inline code keeps its code attribute and gets a rounded tint
- [ ] The layout manager draws a rounded fill per line fragment of each span
- [ ] Copying selected text gives the text without extra characters
- [ ] Rendering tests cover the attributes, and a screenshot confirms the look in light and dark
