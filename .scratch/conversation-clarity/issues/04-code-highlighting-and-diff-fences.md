# 04: Code highlighting and diff fences

**What to build:** Fenced code in a known language takes the editor's colours, computed on the background queue that composes replies, under the same budget and long-line guard as the markdown reader. A `diff` fence colours added lines green and removed lines red. See the spec's "Code boxes".

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] A keyword in a Swift fence gets the palette's keyword colour
- [ ] Aliases and extensions such as `shell`, `js` and `golang` find their grammar
- [ ] An unknown language and a block over the budget stay plain
- [ ] A diff fence colours lines by their first character
- [ ] The scroll benchmark shows no regression
