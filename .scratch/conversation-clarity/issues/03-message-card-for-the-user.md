# 03: Message card for the user

**What to build:** The user's messages show on a soft neutral card in the label colour with even continuous corners, still on the trailing side. Inline markdown, link chips and fenced code render inside it. The pending, image and shell messages share the same shape and colours. See the spec's "The user's messages".

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] The card uses a neutral tint fill and label colour text, with no pointed corner
- [ ] Inline markdown and chips render in the card through the reply composer
- [ ] A fenced code block in a message shows as a code box
- [ ] Pending and image messages in SwiftUI match the card, and the shell bubble takes its shape with its orange tint
- [ ] VoiceOver still reads "You:" and the text
- [ ] Layout tests cover the card hugging short text and holding a code box
