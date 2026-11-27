# A clearer conversation view

Status: ready-for-agent

## Problem Statement

The conversation view works, but it reads flat and hides what the user needs at a glance.

The user's own messages sit in a blue accent bubble with white text and one pointed corner. It looks like a phone messenger, not a work tool. The text inside is plain: backticks, asterisks and links stay as typed, and a pasted log of hundreds of lines pushes the rest of the conversation off screen.

Links say almost nothing. A Jira link reads as "yourdomain.atlassian.net/…/KEL-12" on a flat grey rectangle, with no icon, no summary and no status. A GitHub pull request reads as "#412" and shows its status only when it belongs to a worker, and only in the orchestrator's conversation. Every other conversation gets no context at all for its chips. To learn what a link points to, the user opens the browser. A Jira key written without a link stays plain text unless it names a worker.

Code blocks are monospaced text in one colour, while the markdown reader and the editor colour the same languages. A long code block takes the whole screen.

Turns run together. A user message and the reply after it sit as close as two paragraphs. Headings cling to the paragraph above them. Inline code is a flat rectangle, tables have no structure beyond a rule under the header, checklists show their brackets and GitHub-style notes show their markers.

Tool calls fold into a grey caption such as "Used 3 tools · Atlassian, Bash" with no icons. The thinking line says only "Thinking…", with no hint of what the agent is doing. Copying a reply takes the context menu.

## Solution

The conversation keeps its structure, its data source and its performance, and changes how it looks and what it tells the user.

The user's messages become soft neutral cards in the label colour with even, continuous corners, still on the trailing side. They render inline markdown, link chips and fenced code as replies do. A long message folds behind Show more.

Fenced code in a known language gets the editor's colours, computed off the main thread as the markdown reader does. Diff fences colour added and removed lines. A long code block folds behind a control that shows all its lines.

Links become rounded chips with an icon that say where they go. From the URL alone, a Jira link shows its key, a GitHub link its repository and number, short commit or file name, and a Confluence link its page title. With the user's Jira settings and `gh`, the chips then fill in live data in the Atlassian style: the issue summary and a status coloured by its category, the pull request title and state. Hovering a chip shows a card with more detail. A Jira key written without a link becomes a chip once Jira confirms it. Chips work in every conversation, not only the orchestrator's.

Tool lines get an icon per kind, and the thinking line names the tool call the turn runs now.

Reading gets easier: more room before each user message, a small line with the agent's name and time at the start of each agent turn, space above headings, a clearer heading scale, rounded inline code, structured tables, checkboxes for checklists, and coloured callouts for GitHub-style notes. Hovering a message or reply shows its time and a Copy button.

## User Stories

### The user's messages

1. As a Kelpie user, I want my messages on a soft neutral card instead of a blue bubble, so that the conversation reads like a work tool rather than a phone messenger.
2. As a Kelpie user, I want my message text in the normal label colour, so that my words are as easy to read as the agent's.
3. As a Kelpie user, I want the card to have even, continuous corners with no pointed corner, so that it matches the rest of the app.
4. As a Kelpie user, I want my message card to stay on the trailing side with room on the leading side, so that I still tell my turns from the agent's at a glance.
5. As a Kelpie user, I want the card to hug short messages and wrap long ones at the column's width less that room, so that a one-word message does not stretch across the view.
6. As a Kelpie user, I want inline code, bold, italics and strikethrough in my messages to render as they do in replies, so that what I typed reads as I meant it.
7. As a Kelpie user, I want links in my messages to show as the same chips as in replies, so that a pasted Jira or GitHub link reads as what it points to.
8. As a Kelpie user, I want a fenced code block I pasted into a message to show as a code box with colours, so that a snippet I sent reads as code.
9. As a Kelpie user, I want a message that is sending or queued to look like a sent one, dimmed, with its note below, so that pending and sent messages never look like two designs.
10. As a Kelpie user, I want a message with images to show its thumbnails above the same card, so that images and text read as one message.
11. As a Kelpie user, I want a long message to fold after a few lines with a Show more button, so that a pasted log does not push the conversation away.
12. As a Kelpie user, I want Show less on an unfolded message, so that I fold it again once I have read it.
13. As a Kelpie user, I want a message I unfolded to stay unfolded when it scrolls away and back, so that the view does not undo what I did.
14. As a Kelpie user, I want a `!` command to keep its orange look on the new card shape, so that shell commands still stand apart from messages.
15. As a Kelpie user, I want selecting text in my message to work across lines and copy what I typed, so that I can reuse part of it.
16. As a VoiceOver user, I want my message card to read as "You:" followed by its text, so that I know who said it.

### Code

17. As a Kelpie user, I want fenced code in a known language coloured with the editor's palette, so that code in a reply reads as it does in the editor.
18. As a Kelpie user, I want the code colours to follow light and dark appearance, so that code stays readable in both.
19. As a Kelpie user, I want a fence named by an alias or an extension, such as `shell`, `js` or `golang`, coloured as its language, so that the agent's usual fence names work.
20. As a Kelpie user, I want code without a language, or in a language Kelpie has no grammar for, to stay plain, so that nothing is coloured wrongly.
21. As a Kelpie user, I want a `diff` fence to show added lines in green and removed lines in red, so that a proposed change reads at a glance.
22. As a Kelpie user, I want a very large code block, or one with a very long line, to show plain rather than slow the conversation down, so that scrolling stays smooth.
23. As a Kelpie user, I want a code block longer than a screenful to fold with a control that says how many lines it has, so that one block does not take over the reply.
24. As a Kelpie user, I want the copy button to copy the whole block even while it is folded, so that folding never changes what I copy.
25. As a Kelpie user, I want a code box I unfolded to stay unfolded when it scrolls away and back, so that the view does not undo what I did.
26. As a Kelpie user, I want coloured code to keep scrolling sideways as it does today, so that long lines stay readable.

### Link chips from the URL alone

27. As a Kelpie user, I want a Jira issue link to show as a chip with the Jira icon and the issue key, so that I know which issue it is without opening it.
28. As a Kelpie user, I want a Jira board link with a selected issue to show that issue's key, so that a link copied from a board reads as the issue.
29. As a Kelpie user, I want a GitHub pull request link to show the repository name and number with a pull request icon, so that I know which pull request it is.
30. As a Kelpie user, I want a GitHub issue link to show the repository name and number with an issue icon, so that I tell issues from pull requests.
31. As a Kelpie user, I want a GitHub commit link to show the repository name and a short commit hash, so that a commit reads as a commit.
32. As a Kelpie user, I want a GitHub file link to show the file name and its line when the link names one, so that I know which file the agent points at.
33. As a Kelpie user, I want a Confluence page link to show the page title from its address with a page icon, so that I know which page it is.
34. As a Kelpie user, I want any other link to show its host and path with a globe icon, so that every link still says where it goes.
35. As a Kelpie user, I want chips drawn as rounded pills, so that they read as objects and not as highlighted text.
36. As a Kelpie user, I want a chip to move to the next line whole rather than break in two, so that a chip never splits across lines.
37. As a Kelpie user, I want a long chip title truncated with an ellipsis, so that one chip never fills a line.
38. As a Kelpie user, I want a click on a chip to open its link in the browser, as today, so that chips stay links.
39. As a Kelpie user, I want a copy of selected text that holds a chip to give the chip's title, and Copy Message to give the original markdown with the link, so that what I paste makes sense.
40. As a Kelpie user, I want link chips in the message field to look like chips in the conversation, so that a link looks the same before and after I send it.
41. As a Kelpie user, I want chips in every conversation, in tabs, in a worker's preview and in the orchestrator, so that every conversation reads the same.
42. As a Kelpie user, I want a worker chip in the orchestrator's conversation to keep its orange "needs you" look and its click that shows the worker, so that nothing the orchestrator offers today goes away.
43. As a Kelpie user, I want a link inside inline code or a code block to stay text, so that code reads exactly as written.

### Live data on chips

44. As a Kelpie user, I want a Jira chip to show the issue summary after its key, so that I know what the issue is about.
45. As a Kelpie user, I want a Jira chip to show the issue status coloured by its category, grey for to do, blue for in progress and green for done, so that I read progress at a glance as Jira shows it.
46. As a Kelpie user, I want a Jira chip to show Jira's own issue type icon once it is known, so that a bug and a story look different.
47. As a Kelpie user, I want a pull request chip to show its title and its state, open, draft, merged or closed, coloured as GitHub colours them, so that I know where it stands without opening it.
48. As a Kelpie user, I want a GitHub issue chip to show its title and whether it is open or closed, so that I know where it stands.
49. As a Kelpie user, I want a pull request chip of a worker's worktree to keep its checks status, so that the orchestrator's conversation loses nothing.
50. As a Kelpie user, I want chip data fetched only for the rows near the screen, so that a long conversation does not flood Jira or GitHub.
51. As a Kelpie user, I want an issue or pull request asked again at most as often as branch issues are, so that chips stay fresh without extra load.
52. As a Kelpie user, I want chip lookups to back off after a failure and respect a rate limit, so that Jira and GitHub never block me.
53. As a Kelpie user, I want a link Jira or GitHub cannot answer to stay an offline chip with no error in the conversation, so that a private or deleted item does not clutter the reply.
54. As a Kelpie user, I want my Jira token sent only to the Jira site in my settings, so that a link to another Atlassian site never receives my credentials.
55. As a Kelpie user without Jira settings or without `gh`, I want chips to keep working from the URL alone, so that the feature never depends on a login.
56. As a Kelpie user, I want the line I read to stay in place while chips above it grow with their data, so that the view does not jump.
57. As a Kelpie user, I want only the replies whose links changed to be laid out again when data arrives, so that the conversation stays smooth.

### Hover card

58. As a Kelpie user, I want hovering a Jira chip for a moment to show a card with the type icon, key, summary, status, assignee, priority and last update, so that I learn more without leaving Kelpie.
59. As a Kelpie user, I want hovering a GitHub chip to show a card with the repository, number, title, author, state, checks and last update, so that I learn more without leaving Kelpie.
60. As a Kelpie user, I want the card to leave when the pointer leaves both the chip and the card, so that it never gets in the way.
61. As a Kelpie user, I want the card to show what is known at once and fill in the rest when it arrives, so that hovering never feels slow.
62. As a Kelpie user, I want no card on a chip that only knows its URL, so that hovering does not show an empty card.

### Jira keys without a link

63. As a Kelpie user, I want a Jira key written without a link, such as KEL-12, to become a Jira chip once Jira confirms the issue, so that the agent's mentions of issues become useful.
64. As a Kelpie user, I want text that only looks like a key, such as UTF-8 or ISO-8601, to stay text, so that the conversation does not fill with false chips.
65. As a Kelpie user, I want a key inside inline code or a code block to stay text, so that code reads exactly as written.
66. As a Kelpie user, I want a key of a worker in the orchestrator's conversation to keep opening that worker in the preview, so that the worker chip wins over the Jira chip.
67. As a Kelpie user, I want a key chip to open the issue on my Jira site, so that a click takes me to it.

### Tools and the thinking line

68. As a Kelpie user, I want each tool line to have an icon for its kind, shell, read, edit, search, web, skill or MCP server, so that I scan what the agent did.
69. As a Kelpie user, I want the folded tool group to show the icons of the kinds it holds, so that I see what happened without unfolding it.
70. As a Kelpie user, I want an unfolded tool line to show the command or file in monospace, so that it reads as code.
71. As a Kelpie user, I want the thinking line to name the latest tool call of the running turn, such as "Bash · make test", so that I know what the agent is doing.
72. As a Kelpie user, I want the thinking line to say "Thinking…" when the turn has run no tool yet, so that it never shows a stale call from an earlier turn.

### Turns and reading

73. As a Kelpie user, I want more space before each of my messages than between the paragraphs of a reply, so that each turn reads as a unit.
74. As a Kelpie user, I want each agent turn to open with a small line naming the agent and the time, so that I see who spoke and when.
75. As a Kelpie user, I want headings to have space above them, so that a heading belongs to the text below it.
76. As a Kelpie user, I want a clear size step between heading levels, so that a reply's structure shows.
77. As a Kelpie user, I want slightly taller lines in replies, so that long replies are easier to read.
78. As a Kelpie user, I want inline code on a rounded tint, so that it reads as code without looking like a highlight.
79. As a Kelpie user, I want tables with a tinted header row, light lines between rows and padding in each cell, so that tables read as tables.
80. As a Kelpie user, I want a copied table to keep pasting into a spreadsheet, so that the new look loses nothing.
81. As a Kelpie user, I want checklist items to show as checked or empty boxes, so that a plan's progress reads at a glance.
82. As a Kelpie user, I want GitHub-style note, tip, important, warning and caution quotes to show as coloured callouts with an icon and a title, so that warnings stand out.

### Hover actions

83. As a Kelpie user, I want hovering a message or a reply to show its time and a Copy button at its top trailing corner, so that I copy without the context menu.
84. As a Kelpie user, I want Copy on a reply to copy its markdown and Copy on my message to copy what I typed, as Copy Message does, so that both paths give the same text.
85. As a Kelpie user, I want the Copy button to turn into a check after a copy, so that I know it worked.
86. As a VoiceOver user, I want Copy as an action on each message and reply, so that I can copy without a pointer.

### Performance

87. As a Kelpie user, I want scrolling a long conversation to stay as smooth as today, so that the new look costs nothing while I read.

## Implementation Decisions

### Where the work lands

- The conversation stays a native view over the session's transcript, as ADR 0006 and ADR 0008 decide. The transcript format, the read window and the list's row machinery do not change.
- `ReplyComposer` stays the one place that turns markdown into attributed text, now for the user's messages too. `ReplyLayouts` stays the one place that measures rows. `ReplyContext` stays the one value that carries outside data into composition, now built for every conversation.

### Markdown blocks, in KelpieCore

- A list item gains an optional checked state, read from `[ ]` and `[x]` after its marker. Items without brackets have none.
- A new callout block holds its kind, one of note, tip, important, warning and caution, and its text. A quote whose first line is `[!KIND]` in any letter case becomes a callout. Any other quote stays a quote.
- A `diff` fence stays a code block with the language `diff`.

### Link kinds, in KelpieCore

- `ReplyLinks` classifies each link into a kind: a Jira issue with its key, a GitHub reference, a Confluence page with its title, or a web link. The current pull request kind becomes one case of the GitHub reference.
- A GitHub reference holds the owner, the repository and one of pull request with its number, issue with its number, commit with its hash, or file with its path and optional line.
- A Jira issue link is a link to `/browse/KEY`, or a link with `selectedIssue=KEY`, on any host under `atlassian.net`, read the way `worktree.create` reads an issue link. Only links on the configured site get live data.
- A Confluence page is a link under `/wiki/spaces/` on an `atlassian.net` host. Its title comes from the last part of the path, with plus signs read as spaces. Dashes stay, since a title can hold one.
- A bare Jira key is found outside links as a whole word of the form an uppercase project, a dash and a number. Scanning finds the candidates. A candidate becomes a chip only when the context holds Jira's issue for it. A worker's name still wins over a candidate with the same text.
- The title of each kind is decided in KelpieCore, so the field and the conversation title a link the same way.

### Live link data

- Jira data comes from the window's existing Jira refresh, with its age limit, its batch size, its backoff and its `Retry-After` handling. The keys it asks for become the branch keys plus the Jira keys of the conversation rows near the screen. Pruning keeps both sets.
- A bare key is asked for only when its project is one Jira already confirmed, from a branch, a link, a search or an earlier answer. Other look-alikes stay text and cost no request.
- Jira's issue type icons come from the cache the branch rows already use, loaded only from the site, as today.
- The hover card for a Jira chip asks for the issue's details through the existing details lookup on first hover, and keeps the answer for the same age as issues.
- GitHub data comes from a new lookup on `PullRequestFinding`: given GitHub references, it returns for each the kind, title, state of open, draft, merged or closed, author, last update and, for a pull request, its checks. `GitHubPullRequests` answers it with one GraphQL query through `gh` per batch, one alias per reference, so a missing or private item fails only its own alias.
- A new GitHub refresh follows the same rules as the Jira refresh: due when unread or older than the age limit, an absent item counts as read, one request at a time, and backoff after a failure. Sharing the rules through one generic keyed refresh is allowed when the Jira refresh's tests pass unchanged.
- Without `gh`, without a GitHub login, or without the Jira site, email and token, chips stay offline and no request is sent.
- The conversation list reports the link references of the rows within its reach of the screen to the window's model, which feeds both refreshes. The answers flow back into `ReplyContext`.

### Reply context and recomposition

- `ReplyContext` gains the Jira site, the known Jira issues by key, the known GitHub items by reference, and the issue type icons. The orchestrator's context keeps its workers and their pull requests on top.
- Every conversation gets a context. Tabs and previews no longer get an empty one.
- Composing a reply records which link references it used. When the context changes, `ReplyLayouts` composes again only the replies whose references changed. A change to the workers still recomposes every reply, as today.
- A reply laid out again with wider chips changes height, and the list keeps the row at the top of the screen in place, as it does today.

### Chips

- A chip is text in the reply's storage with a chip attribute that carries its style: fill, icon, and status colour. `ReplyLayoutManager` draws the rounded pill and the icon from that attribute, as it draws quote bars and rules today. The text background attribute is no longer used for chips.
- The icon is drawn in room the chip reserves before its title, not as a text attachment, so copying selected text gives the title only.
- A chip's title uses spaces that do not break, so it wraps as a whole. A title longer than the chip limit ends in an ellipsis. Live data appends the summary or title, and the status as its own coloured part.
- Status colours follow Jira's categories for Jira and GitHub's states for GitHub. They are defined once in `ReplyStyle` for both appearances and increased contrast, as the attention colour is.
- Every chip's icon is an SF Symbol: a ticket for Jira, as the branch rows show, a rich text page for Confluence, and symbols for pull requests, issues, commits, files and the globe. Decided during ticket 05 instead of bundled service marks, which would bring brand assets and their terms into the app.
- The message field's link chip draws from the same title, icon and colours, so a link looks the same before and after sending.
- The hover card is an AppKit popover that opens after a short hover delay over a chip with live data and closes when the pointer leaves both. A click on the chip still opens the link.

### The user's messages

- `BubbleBox` and its view become a message card: a neutral tint fill, label colour text, a uniform continuous corner radius, trailing aligned, with the same room on the leading side as today.
- The card's text comes from `ReplyComposer`: inline markdown, chips and fenced code boxes. Other block syntax stays as the user typed it, with line breaks kept.
- The SwiftUI view for pending messages and messages with images uses the same fill, colour and shape, taken from `ReplyStyle`, so the two always match. The shell bubble takes the same shape with its orange tint.
- A message taller than the fold limit shows its first lines, a fade and Show more. `RowExpansion` keeps the state by the entry's id.

### Code boxes

- `ReplyComposer` colours code on the background queue that composes replies: it looks up the grammar for the fence, runs the tree-sitter `Highlighter`, and sets foreground colours from `EditorPalette`. KelpieEditor makes its fence lookup public for this.
- The same size budget and long-line guard as the markdown reader decide when a block stays plain.
- A `diff` fence is coloured by the first character of each line, with no grammar.
- A code box taller than the fold limit shows its first lines and a control that says how many lines it has. `RowExpansion` keeps the state by the entry's id and the block's position. Copy always copies the whole block.

### Fold limits

| Content | Folds when longer than | Shows when folded |
|---|---|---|
| User message | 12 lines | 8 lines |
| Code block | 30 lines | 20 lines |

### Tools and the thinking line

- `ToolCall` gains a kind in KelpieCore, read from its name: shell, read, edit, search, web, skill, MCP with its server, or other. The view maps each kind to an icon.
- The folded tool group shows up to three kind icons before its summary. An unfolded line shows its icon, its name and its subject in monospace.
- `Conversation` reports the running tool: the last call of the last item when that item is a tool group that follows the last reply. The thinking line shows its label, or "Thinking…" when there is none.

### Turns and typography

- `Conversation` marks the entry that opens each agent turn: the first reply, tool group or subagent after a user message or a shell command.
- A native row that opens a turn draws a header line with the agent's name, as the place names it, and the time of the entry. A SwiftUI row that opens a turn draws the same line in SwiftUI.
- The space before a user message is larger than the block spacing inside a reply.
- `ReplyStyle` adds space before headings, widens the step between heading sizes, and raises line spacing a little.
- Inline code keeps its code attribute, and `ReplyLayoutManager` draws a rounded tint behind it instead of the text background.
- Tables keep one paragraph per row with tabs between cells. The box tints the header row as a layer as tall as its first line, the layout manager draws the lines between rows from attributes, and the tab stops add padding to each cell.
- A checklist item shows an empty or checked box symbol in place of its marker. It cannot be clicked.
- A callout draws like a quote with a bar and a fill in its kind's colour, and a first line with its icon and title.

### Hover actions

- A row shows a small floating bar at its top trailing corner while the pointer is over it, with the entry's time and a Copy button. Native rows track the pointer in AppKit, and SwiftUI rows use hover in SwiftUI.
- Copy gives what Copy Message gives today. The context menu keeps Copy Message.
- Each message and reply offers Copy as an accessibility action.

### Docs

- Each change updates the conversations feature doc in the same commit, as AGENTS.md asks. The change to which keys the Jira refresh asks for also updates the Jira and issues feature doc.

## Testing Decisions

A good test drives the feature from its outside: markdown text, a transcript or a reply context goes in, and the composed text, the layout or the refresh state comes out. It asserts on what the user would see, such as the string, a link's URL, a chip's title, the colour of a highlighted range, a row's height or which keys are due. It never asserts on private helpers or the order of internal calls. Tests use Swift Testing with no mocks of behaviour, as the repo's conventions say.

### Rendering seam

Rendering tests pass markdown and a `ReplyContext` through `ReplyComposer` and `ReplyLayouts`, as the reply text tests and the reply layout tests do today. Link classification and the markdown block parser are tested through this seam, not on their own. They cover:

- Each link kind's chip title and URL, from Jira, GitHub, Confluence and other links.
- Chips with live data in the context: summary, status and its colour, pull request state, issue type icon.
- Bare keys: a chip when the context knows the issue, text when it does not, text inside code, and a worker's name winning over a key.
- The user's message: inline markdown, chips and code boxes in the card, and the card's frame hugging short text.
- Highlighting: a keyword gets the palette's keyword colour, an unknown language stays plain, a block over the budget stays plain, and a diff fence colours its lines.
- Folding: the folded and unfolded heights of a long message and a long code block, and Copy giving the whole block.
- Headings with space above, table attributes, checklist boxes, callouts with their kind, and inline code keeping its code attribute.
- Tool lines with their kind and label, and the turn header on the row that opens a turn.
- Recomposition: a context change that touches one link lays out again only the replies that use it.

The running tool and the turn marks come from `Conversation`, so they are tested through the existing conversation tests from transcript lines.

### Link data seam

- The Jira refresh tests gain cases for keys from conversations: they are due like branch keys, pruning keeps them, and a bare key of an unconfirmed project is never asked.
- The GitHub refresh gets the same cases as the Jira refresh: unread is due, age decides dueness, absent items count as read, and failures back off.
- The GitHub lookup's reply decoding is tested on recorded `gh` replies, as the pull request response tests do, including a reply where one alias failed.
- The live GitHub test runs the lookup against GitHub with `KELPIE_LIVE_GITHUB=1`, as the existing live test does.

### Outside unit tests

- Drawing, the hover card and the hover bar are checked by eye with `KELPIE_BENCH_SHOTS` and with `bin/kelpie screenshot` on the running app, in light and dark appearance.
- `KELPIE_BENCH=1 make test FILTER=ConversationScrollBenchmark` runs before and after each change to the rows, and the main thread's time per frame must not grow.

## Out of Scope

- Diff previews of Edit and Write calls, tool results and exit status. The conversation leaves tool results out today.
- Titles or previews fetched from arbitrary web pages.
- Editing or resending a sent message.
- Avatars and logos for the user or the agent.
- Clickable checkboxes.
- Hover cards for worker chips.
- Moving the SwiftUI rows for images, subagents and shell commands to AppKit.
- Live data for Jira sites other than the configured one, and for GitHub Enterprise hosts.
- Code colours that follow the editor theme beyond what `EditorPalette` gives.
- Changes to the message field other than how its chips look.

## Further Notes

- Suggested order, one issue per line and one commit each:
  1. The user's message card with inline markdown and chips.
  2. Code highlighting and diff fences.
  3. Link kinds and offline chips with icons and rounded pills, in the conversation and the field.
  4. Context for every conversation, and Jira live data on chips.
  5. GitHub lookup and live data on chips.
  6. The hover card.
  7. Bare Jira keys.
  8. Tool icons and the running tool in the thinking line.
  9. Turn spacing, turn headers, headings and line height.
  10. Rounded inline code and table structure.
  11. Folding long messages and code blocks.
  12. Hover time and Copy.
  13. Checklists and callouts.
- The Jira token rules do not change: it never enters the settings file, `state`, the log or a command, and it reaches only the configured site.
- The transcript format remains internal to Claude Code, so an update can still break the view, and Show Terminal stays the fallback.
- The glossary calls this the conversation, not the chat. Issues and docs for this work should do the same.
