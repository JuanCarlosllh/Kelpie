# 13: Fold long messages and code

**What to build:** A user message over 12 lines folds to 8 with Show more, and a code block over 30 lines folds to 20 with a control that says how many lines it has. The fold state survives scrolling away and back, and copy takes the whole block. See the spec's "Fold limits".

**Blocked by:** 03

**Status:** ready-for-agent

- [ ] Folded and unfolded heights of a long message and a long code block
- [ ] The state is kept per entry and block
- [ ] Copy gives the whole block while folded
