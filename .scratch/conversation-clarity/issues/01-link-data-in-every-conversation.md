# 01: Link data in every conversation

**What to build:** Every conversation, in a tab, a worker's preview or the orchestrator, gets a reply context with the link data the window knows, so a worker's pull request link shows its status in any conversation. Composing a reply records the links it used, and a change to link data lays out again only the replies that use the changed links. A change to the workers still lays out every reply. See the spec's "Reply context and recomposition".

**Blocked by:** None (can start immediately)

**Status:** resolved

- [x] Tabs and previews get a reply context with the known pull requests of workers, without worker names, so worker chips stay in the orchestrator
- [x] A composed reply knows which link keys it used
- [x] A change to one pull request's status lays out again only the replies that link to it
- [x] A change to the workers or their names lays out every reply again, as today
- [x] The conversations feature doc says so
