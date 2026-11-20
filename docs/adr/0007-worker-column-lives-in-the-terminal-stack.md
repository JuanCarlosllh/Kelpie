# The worker column lives in the terminal stack and holds the preview

The orchestrator's space has one side panel, the worker column, and a click on a worker slides its preview into that column. The preview used to be a second panel at the right edge of the space, which took up to 55% of it and squeezed the conversation between two panels. The preview shows a worker's real terminal, as ADR 0005 decides, and every terminal surface stays a direct subview of `TerminalStack` for its whole life. So the column moved from the SwiftUI layout beside the stack into the stack itself, which hosts the column's pages and places the worker's surface inside the column's frame.

## Considered Options

- **Keep the column in SwiftUI and report its frame to the stack.** Rejected. Two layouts would have to agree on one frame on every pass, and a Metal surface under a SwiftUI view does not take its clicks reliably.
- **Move the surface into the column's view while it shows.** Rejected. A surface must never change its superview.
- **Slide the surface with the preview.** Rejected. A surface is a sibling of the column, so nothing clips it, and it would draw over the conversation during the slide. It shows when the slide ends instead.

## Consequences

- The stack owns the column's width, its resize edge and its placement. A change of placement moves the column through the stack, without a new layout from the window.
- The column's hosting view covers only the preview's header while a worker's terminal shows below it, so the surface is never under a SwiftUI view.
- The Bottom placement went away, because a strip of 300 pt is too short for a worker's terminal.
