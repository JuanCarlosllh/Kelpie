# 10: Standard controls

**What to build:** Hand-built tabs, disclosure arrows and the filter field give way to the standard controls, which bring the system's look, keyboard behaviour and states.

**Blocked by:** None (can start immediately).

**Status:** done

- [x] The worker preview's Activity and Terminal switch is a segmented picker, like the orchestrator header's Conversation and Terminal switch
- [x] Tool-call rows in the conversation use the standard disclosure control, and keep their expanded state
- [ ] Inspector section headers use the standard disclosure control. Not done: the header draws Finder's Get Info disclosure with its count and toggles from the whole row, and SwiftUI's DisclosureGroup toggles only from its arrow on macOS, a smaller target
- [x] The Control Panel filter is a search field, and Command-F focuses it while the Control Panel shows
- [x] When the filter matches nothing, the board shows a "No Results" content-unavailable view instead of "None" in every column
