# 07: Conversation editing and copying

**What to build:** The conversation's input and messages behave like a Mac text view. Shift-Return adds a line where the caret is, and the user can copy a whole message or select across a whole reply.

**Blocked by:** None (can start immediately).

**Status:** done

- [x] Shift-Return inserts a newline at the caret, or replaces the selection, instead of appending at the end of the draft
- [x] Return still sends, and an empty draft still does not
- [x] Each user message and reply has a context menu with Copy Message, which copies its text as markdown
- [ ] A drag selection can span the paragraphs, lists and code of one reply. Not done: SwiftUI selects within one Text, and a reply draws each block as its own view. It needs the reply drawn in one text view, a larger change; Copy Message covers copying a whole reply
