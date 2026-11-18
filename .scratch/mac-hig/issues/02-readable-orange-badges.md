# 02: Orange badges readable

**What to build:** Every orange status badge and small orange label reaches readable contrast in light and dark mode, and becomes stronger under Increase Contrast. White text on system orange, roughly 2:1 today, goes away.

**Blocked by:** None (can start immediately).

**Status:** done

- [x] The orchestrator header's "N need you" capsule, the waiting badge in the toolbar, the orchestrator sidebar counts and the Control Panel sidebar count use dark text on orange, or a bordered style with an orange symbol and primary text
- [x] Small orange caption text on the agent prompt card, worker rows and agent cards uses primary or secondary text, with orange kept to a symbol or a fill. Changed: it keeps orange, in the measured `StatusPalette` orange that reaches 4.5:1 on the window. Prominent orange buttons use a darker fill under their white title
- [x] Each badge darkens or gains a border under Increase Contrast, as the worker chips already do
- [x] Status is still told by text or shape as well as colour
- [ ] A screenshot in light and dark mode shows each badge. Not done: the badges need waiting agents, which the smoke copy has none of. Tests measure the contrast instead
