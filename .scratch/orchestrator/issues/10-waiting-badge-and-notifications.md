# 10: Waiting badge and notifications

**What to build:** the user sees from anywhere in Kelpie how many agents wait on them, and hears about new ones when Kelpie is in the background. The badge opens the Control Panel. See "Answering waiting agents" in the spec.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] A title bar badge shows the number of waiting agents and hides at zero.
- [ ] Clicking the badge opens the Control Panel.
- [ ] A macOS notification fires when an agent starts waiting while Kelpie is not the active app. Clicking it opens the Control Panel.
- [ ] A setting turns notifications off. They are on by default.
- [ ] The Control Panel feature doc describes the badge, the notifications and the setting.
