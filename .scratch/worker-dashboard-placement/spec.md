# Worker dashboard placement

Status: ready-for-agent

## Problem Statement

The orchestrator's space always shows its workers below the terminals, across the full width of the terminals' part. The user cannot move that list. On a wide screen, a bottom strip of up to 300 pt steals height from the orchestrator's terminal, while plenty of horizontal room goes unused. With several workers, the list scrolls inside that short strip, so the user sees only a few rows at a time. The user wants the workers as a tall column beside the orchestrator's terminal, on whichever side suits their setup.

## Solution

The worker dashboard gets a placement: Bottom, Left or Right. Bottom is today's layout and stays the default. Left and Right show the dashboard as a vertical sidebar inside the orchestrator's space, beside its panes, using the full height of the space.

The user can change the placement in two places:

- **Settings > Orchestrator** has a new choice row for the placement, in the Workers group next to the maximum workers.
- **The dashboard's header** has a small control that switches between the three placements in place.

Both change the same setting, so they always agree. The choice is global to the app and survives a relaunch, like every other setting.

## User Stories

1. As an orchestrator user, I want to move the worker list to a sidebar on the right, so that my orchestrator terminal keeps its full height.
2. As an orchestrator user, I want to move the worker list to a sidebar on the left, so that it sits next to the app's sidebar where I already look for navigation.
3. As an orchestrator user, I want to put the worker list back at the bottom, so that I can return to the layout I had before.
4. As an existing user, I want the worker list to stay at the bottom after the update, so that nothing moves unless I ask for it.
5. As an orchestrator user, I want to change the placement in Settings > Orchestrator, so that I find it with the other orchestrator settings.
6. As an orchestrator user, I want to find the placement setting by searching for words like "sidebar", "left", "right", "position" or "dashboard", so that I do not need to know which section holds it.
7. As an orchestrator user, I want a control in the dashboard's header to change the placement, so that I can try each layout without opening Settings.
8. As an orchestrator user, I want the header control to show the current placement, so that I know which option is active.
9. As an orchestrator user, I want a change from the header to show up in Settings at once, so that both places never disagree.
10. As an orchestrator user, I want a change in Settings to move the dashboard at once, so that I see the effect without reopening the space.
11. As an orchestrator user, I want my placement to survive a relaunch, so that I set it once.
12. As an orchestrator user, I want Reset in Settings to bring the dashboard back to the bottom, so that I can undo my choice like any other setting.
13. As an orchestrator user with the dashboard on a side, I want it to use the full height of the space, so that I see many workers without scrolling.
14. As an orchestrator user with the dashboard on a side, I want it to scroll when its rows exceed the height, so that no worker is ever hidden.
15. As an orchestrator user with the dashboard on a side, I want the orchestrator's panes and tabs to fill the rest of the space, so that the terminal keeps working as before.
16. As an orchestrator user with the dashboard on a side, I want a sensible default width that fits a worker row, so that project, branch, workflow and step stay readable.
17. As an orchestrator user with the dashboard on a side, I want to drag the divider between the dashboard and the terminals, so that I can make it wider or narrower.
18. As an orchestrator user, I want the dashboard width I dragged to come back after a relaunch, so that I do not resize it every time.
19. As an orchestrator user with the dashboard on a side, I want long project and branch names to truncate in the middle, so that the row stays one line and still shows both ends.
20. As an orchestrator user with the dashboard on a side, I want the header summary, such as "1 needs you · 2 running", to wrap or shorten gracefully, so that it does not push the New Worker button out of view.
21. As an orchestrator user with the dashboard on a side, I want the New Worker button and its start form to work the same as at the bottom, so that starting a worker does not depend on the layout.
22. As an orchestrator user with the dashboard on a side, I want the start form popover to point at the New Worker button from a sensible edge, so that it does not open off screen.
23. As an orchestrator user with the dashboard on a side, I want approval boxes with their note field, Grant and Refuse to fit the column, so that I can answer approvals from the sidebar.
24. As an orchestrator user with the dashboard on a side, I want clone request boxes with Clone and Refuse to fit the column, so that I can decide on clones from the sidebar.
25. As an orchestrator user with the dashboard on a side, I want the groups Needs You, Running and Done in the same order, so that the list reads the same in every placement.
26. As an orchestrator user, I want a click on a worker row to open its terminal in every placement, so that navigation does not change.
27. As an orchestrator user with the dashboard on the right, I want the inspector to stay at the far right of the window, so that it keeps its sections and its own width.
28. As an orchestrator user with the dashboard on the left, I want the app's sidebar to stay at the far left of the window, so that projects and spaces keep their place.
29. As an orchestrator user, I want the dashboard to show only in the orchestrator's space in every placement, so that other spaces keep their full width.
30. As an orchestrator user, I want the Control Panel overlay to still cover the dashboard in every placement, so that the board looks the same as before.
31. As an orchestrator user with a narrow window, I want the dashboard and terminals to keep usable sizes, so that the window's minimum size still holds.
32. As an agent driving Kelpie, I want to set the placement with the settings command, so that I can switch layouts in a check or a smoke run.
33. As an agent driving Kelpie, I want the placement to appear in the changed settings that state reports, so that I can confirm the change.
34. As a VoiceOver user, I want the header control to announce the placement and its options, so that I can change it without seeing it.
35. As a VoiceOver user, I want the dashboard to stay one Workers group in every placement, so that I find it the same way.

## Implementation Decisions

- **New setting `orchestrator.worker-placement`.** A choice in the Orchestrator section, Workers group, with the values `bottom`, `left` and `right`, titled Bottom, Left and Right. The fallback is `bottom`, so existing users see no change. Keywords cover dashboard, sidebar, position, side, left, right and bottom.
- **New KelpieCore type for the placement.** A string-backed enum with every case, a title per case, and an initializer from `SettingValues`. An unset or unknown value gives Bottom. It mirrors the shape of the Markdown reader's width type, and the setting's choices are built from its cases and titles, so the menu and Settings always offer the same names.
- **Delivery to the window follows the existing settings pattern.** A new configuring port in KelpieCore, or an extra method on an existing one, receives the placement whenever the setting changes. The settings model calls it on every change, as it does for the review layout and the reader width. The app delegate applies the saved value once at launch. The window stores the placement on its workspace model, which the main view observes.
- **The header control only runs the settings command.** It runs `settings.set` with the placement key and the chosen value through the command registry, exactly as the review's layout control and the reader's width menu do. It never writes the model directly, so Settings and the dashboard stay in step through one path.
- **The control is a compact menu in the dashboard's header**, with one checked item per placement and a sidebar-style system image that reflects the current side. It sits next to the New Worker button.
- **Main view layout.** Bottom keeps today's vertical stack under the terminals. Left and Right place the dashboard beside the terminal stack inside the detail column, so the app sidebar stays outermost on the left and the inspector stays outermost on the right. The Control Panel overlay still covers the whole detail column.
- **Dashboard sizing per placement.** At the bottom it keeps growing with its rows up to 300 pt, then scrolls. On a side it takes the full height and scrolls, and its width is resizable within fixed bounds with a draggable divider. The default width fits one worker row with its badge and age.
- **The side width is saved with the window layout.** It is an optional field of the saved layout, next to the sidebar width, so an older layout file without it still decodes. One width serves both sides.
- **Row and box layout must hold in a narrow column.** Worker rows, approval boxes and clone boxes keep their content but may wrap the last message and truncate names in the middle. The header lets the summary shorten before the New Worker button and the placement menu.
- **No new commands and no wire changes.** The placement is a plain setting, so the existing settings commands and the changed values in `state` already expose it.
- **Docs.** The orchestrator feature doc describes the placement in its Dashboard paragraph, and the settings feature doc lists the new key in its Orchestrator section sentence, in the same commit.

## Testing Decisions

- **Good tests check what a caller sees, not how the view is built.** They feed setting values in and check the placement out, or press the control and check the command it ran. They never inspect SwiftUI view trees or private state.
- **KelpieCore placement type.** A new test suite modelled on the Markdown width tests. It checks that an unset value is Bottom, that a stored value wins, that an unknown value is refused by the setting, and that the setting offers every case by its title in the Orchestrator section.
- **Settings search.** Extend the existing settings search tests so that "sidebar" and "dashboard" find the new row.
- **Header control.** A test modelled on the reader width test in the Markdown content tests. Choosing a placement from the dashboard's control runs exactly one `settings.set` with the placement key and the chosen value.
- **Saved layout.** Extend the saved layout tests so the side width round-trips, and an older file without it still decodes with no width.
- **The visual layout is checked by hand, not by unit tests.** Run the app, set each placement with `settings.set`, and read a screenshot of the orchestrator's space for Bottom, Left and Right. A smoke run is not needed, since launch, sessions and the socket do not change.
- **Final run.** The test targets of KelpieCore and KelpieUI, plus `make lint`.

## Out of Scope

- A placement per window or per session. The setting is global to the app.
- Collapsing or hiding the dashboard entirely.
- Detaching the dashboard into its own window or making it a pane with tabs.
- Moving the dashboard into the inspector as a section.
- Placing the dashboard at the top of the space.
- Changing what a worker row shows, how groups are ordered, or how the start form works.
- Applying the placement to the Control Panel board.

## Further Notes

- The feature doc today says the dashboard spans the full width of the terminals' part so that the inspector keeps its sections. That rule still holds for Right, because the dashboard stays inside the detail column and the inspector stays outside it.
- The window's minimum width is 720 pt. With the app sidebar, a side dashboard and the inspector all open, the terminal can get narrow. The side width bounds should leave the terminal a usable width at that minimum.
