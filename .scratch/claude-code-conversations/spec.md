# Claude Code conversations in any tab

Status: ready-for-agent

## Problem Statement

The orchestrator's space shows its conversation as a native view over its terminal. Replies read as formatted text, tool calls fold into one line, prompts become cards with buttons, and the user can paste images and watch the context gauge. Every other Claude Code session in Kelpie still shows only as a raw terminal. The user runs many of them in projects and worktrees, and every worker runs one too. Reading those in a terminal is harder than reading the orchestrator's conversation, and the user cannot have both.

Opening a new Claude Code session also takes two steps. The user opens a terminal and types `claude`, and skipping permissions means typing the flags by hand each time.

The conversation view cannot simply be reused. It is one view tied to the orchestrator. It covers the orchestrator's whole space, and the state it reads is filled only for the orchestrator's terminal.

## Solution

Any tab where Claude Code runs can show its conversation instead of its terminal, inside its own pane, as ADR 0008 decides. Tabs still open on their terminal by default. The user flips a tab from its context menu, with Show Conversation and Show Terminal in the View menu, with a command, or with the Show Terminal link inside the conversation. The tab remembers the choice across relaunches. While Claude Code is gone from the tab, the tab shows its shell, and the conversation returns once Claude Code starts there again.

A new entry, New Claude Code Conversation, opens a tab that runs `claude` in the space's folder and shows its conversation from the start. It sits in the plus button's right-click menu and in the File menu, and it is a command. A setting in the Terminal section makes those tabs skip permissions.

The orchestrator keeps its conversation as it is today, now built on the same view, with its worker chips, nudges and hidden `kelpie` calls on top. The worker preview in the orchestrator's worker column gains a Conversation page between Activity and Terminal.

## User Stories

1. As a Kelpie user, I want any tab where Claude Code runs to show its conversation, so that I read replies as formatted text instead of terminal output.
2. As a Kelpie user, I want Show Conversation in a Claude Code tab's context menu, so that I switch a tab without hunting for a control.
3. As a Kelpie user, I want Show Terminal in the context menu of a tab that shows its conversation, so that I get back to the real terminal.
4. As a Kelpie user, I want the tab's context menu to offer the switch only while Claude Code runs in the tab, so that I never switch a plain shell to an empty view.
5. As a Kelpie user, I want ⌥⌘1 and ⌥⌘2 in the View menu to show the focused tab's conversation or terminal, so that I switch from the keyboard.
6. As a Kelpie user, I want those shortcuts to beep when the focused tab has no Claude Code, so that I know why nothing changed.
7. As a Kelpie user, I want a Show Terminal link inside the conversation, so that I reach the terminal for a prompt the view cannot answer.
8. As a Kelpie user, I want the conversation to stay inside its own pane, so that the tab strip and my splits stay where they are.
9. As a Kelpie user, I want a split to show a conversation beside a shell, so that I watch Claude Code while I run commands.
10. As a Kelpie user, I want two panes to show two conversations side by side, so that I follow two sessions at once.
11. As a Kelpie user, I want the other tabs of the same pane to keep showing their terminals, so that one tab's choice never changes another.
12. As a Kelpie user, I want new tabs to keep opening on their terminal, so that nothing changes until I ask for a conversation.
13. As a Kelpie user, I want a `claude` I typed by hand in a shell to offer its conversation too, so that I need not reopen the session.
14. As a Kelpie user, I want a resumed Claude Code session to offer its conversation, so that a relaunch loses nothing.
15. As a Kelpie user, I want each tab to remember whether it shows its conversation across a relaunch, so that my window comes back as I left it.
16. As a Kelpie user, I want a conversation tab to show its shell when Claude Code quits, so that I can type the next command.
17. As a Kelpie user, I want the conversation to come back when Claude Code starts again in that tab, so that I need not switch it again.
18. As a Kelpie user, I want `/clear` and `/resume` to make the conversation follow the new session, so that it never shows a stale one.
19. As a Kelpie user, I want to type a message in the conversation's field and send it with Return, so that I talk to Claude Code as I do to the orchestrator.
20. As a Kelpie user, I want Shift-Return to add a line, so that I write longer messages.
21. As a Kelpie user, I want a message sent during a turn to queue and say so, so that I know Claude Code will read it after the turn.
22. As a Kelpie user, I want a sent message to show at once, dimmed until the transcript has it, so that I see it left.
23. As a Kelpie user, I want a thinking line with the time the turn has run, so that I know Claude Code is working.
24. As a Kelpie user, I want permission prompts and single questions to show as cards with buttons, so that I answer without the terminal.
25. As a Kelpie user, I want a card for a prompt the view cannot answer to offer Open Terminal, so that I am never stuck.
26. As a Kelpie user, I want the subagent tray above the field, so that I see what Claude Code's subagents are doing.
27. As a Kelpie user, I want a message that starts with `!` to run in this tab's shell, shown in orange, so that I run a command without leaving the conversation.
28. As a Kelpie user, I want Escape in the field to interrupt the running turn, so that I stop Claude Code quickly.
29. As a Kelpie user, I want the context gauge and compaction in every conversation, so that I manage a long session's context.
30. As a Kelpie user, I want to paste or drop images into the field, so that I show Claude Code a screenshot.
31. As a Kelpie user, I want images sent from a tab opened with New Claude Code Conversation to be read without a prompt, so that a screenshot needs no extra click.
32. As a Kelpie user, I want an image sent from a hand-started session to raise its permission prompt as a card, so that I can allow it from the conversation.
33. As a Kelpie user, I want each tab to keep its own draft, so that switching to the terminal and back loses nothing.
34. As a Kelpie user, I want the drafts of two conversation tabs never to mix, so that a message reaches the session I wrote it for.
35. As a Kelpie user, I want text I left unsent in the terminal's own input to go out with my next message, so that nothing I typed is lost.
36. As a Kelpie user, I want my own `kelpie` CLI calls to show like any other tool outside the orchestrator, so that the conversation hides nothing I ran.
37. As a Kelpie user, I want links in replies to become chips, so that long URLs stay readable.
38. As a Kelpie user, I want Copy Message on each message and reply, so that I reuse a reply's markdown.
39. As a Kelpie user, I want a conversation Kelpie cannot read to say so and offer Show Terminal, so that I still reach the session.
40. As a Kelpie user, I want New Claude Code Conversation in the plus button's right-click menu, so that I start a session in one step.
41. As a Kelpie user, I want a plain click on the plus button to keep opening a terminal, so that my habit still works.
42. As a Kelpie user, I want New Claude Code Conversation in the File menu under New Terminal, so that I find it from the menu bar.
43. As a Kelpie user, I want the new session to start in the space's folder, or in my home folder in the Scratchpad, so that Claude Code works where I am.
44. As a Kelpie user, I want New Claude Code Conversation left out of the orchestrator's space, so that I never start a second Claude Code in the orchestrator's folder by mistake.
45. As a Kelpie user, I want the login shell to take the tab when the new session's Claude Code quits, so that the tab stays useful.
46. As a Kelpie user, I want a setting in the Terminal section to skip permissions in new Claude Code conversations, off by default, so that I choose when Claude Code runs without asking.
47. As a Kelpie user, I want that setting to apply only to tabs opened from the new entry, so that a `claude` I type keeps the flags I give it.
48. As a Kelpie user, I want a resumed tab to keep the flags it started with, so that changing the setting never changes a running session behind my back.
49. As an orchestrator user, I want the orchestrator's conversation to look and work as it does today, so that the extraction costs me nothing.
50. As an orchestrator user, I want worker chips, needs-you marks and nudges to stay in the orchestrator's conversation, so that I still reach workers from it.
51. As an orchestrator user, I want the orchestrator's header switch to keep covering its whole space, so that its layout stays the same.
52. As an orchestrator user, I want a Conversation page in the worker preview between Activity and Terminal, so that I read a worker's session in the orchestrator's space.
53. As an orchestrator user, I want to type to a worker from the preview's Conversation page, so that I unblock it without opening its worktree.
54. As an orchestrator user, I want the preview's page to stay apart from what the worker's own tab shows, so that one never flips the other.
55. As a Kelpie user, I want a Control Panel card to select the agent's tab in the mode the tab remembers, so that the board needs nothing new.
56. As a Kelpie user, I want a waiting notification to select the tab the same way, so that I land where I left it.
57. As a Kelpie user, I want tabs to keep their current look in either mode, so that the strip stays calm.
58. As an agent driving Kelpie, I want a command that shows a given terminal's conversation or terminal, so that I can script the switch.
59. As an agent driving Kelpie, I want a command that opens a new Claude Code conversation in a given pane, so that I can set up a window.
60. As an agent driving Kelpie, I want `state` to report each terminal's mode and, while it shows its conversation, how many items it holds, so that I can check what the user sees.
61. As a VoiceOver user, I want each conversation labelled and the switch offered as an action on the tab, so that I can use it without a pointer.

## Implementation Decisions

- **Vocabulary and decisions.** Terms follow `GLOSSARY.md`, whose Conversation entry now covers any Claude Code agent. ADR 0008 extends ADR 0006 to every Claude Code tab. ADR 0007's rule still holds: every surface stays a direct subview of the terminal stack and never changes its superview, so a pane's conversation is a sibling view framed over the pane's content.
- **What a tab shows.** The orchestrator's two-valued view, conversation or terminal, becomes a choice that every terminal holds, terminal by default. A pure rule in the core decides what a terminal shows: its conversation only while its choice is conversation and a Claude Code agent with a session runs in it, else its terminal. The workspace keeps the choices by terminal, beside the layout.
- **Layout file.** Each saved terminal gains an optional view. A missing view reads as terminal, so older layout files load unchanged. The orchestrator's view keeps the persistence it has today.
- **Per-terminal conversation state.** The window model's single-instance conversation fields become one record per terminal: the parsed conversation, the outbox, the draft and its images, the last send failure, the waiting prompt, the agent's state and since, its subagents and its context. The orchestrator reads the record of its own terminal. A record goes away when its terminal closes.
- **Following transcripts.** The orchestrator's follow loop generalises to every conversation on screen. That means the selected tab of each pane in the selected space that shows its conversation, the orchestrator's conversation while it covers its space, and the worker preview's Conversation page. Each follows its terminal's current agent session, so a `/clear` or `/resume` moves it to the new file. It polls once a second, parses only when the file grew, and stops once its conversation leaves the screen.
- **The conversation view.** It takes the terminal it shows and a set of extras from its host. The orchestrator passes its reply context of workers, issues and pull requests, its nudges, the hiding of `kelpie` calls, its New Session and its images folder. Every other tab passes an empty reply context and Kelpie's images folder. Texts that name the orchestrator become neutral, such as "runs in this tab's shell", and each host gives its own empty state.
- **The transcript parser.** Hiding `kelpie` calls becomes an option, on only for the orchestrator. Leaving out tagged user text such as wake-ups, caveats and reminders stays on for every conversation.
- **Steering.** Send, interrupt and compact take a terminal instead of finding the orchestrator's agent. The orchestrator's existing commands keep their ids and route to its terminal. Errors for other tabs say that Claude Code is not running in the tab. Escape in any conversation's field interrupts that tab's agent. Interrupt Orchestrator with ⌘. stays in the Orchestrator menu.
- **The terminal stack.** The orchestrator's space-wide cover stays as it is. On top of it, each pane whose selected tab shows its conversation gets a conversation hosting view framed to the pane's content, below its strip. That tab's surface hides and takes no keys, and focus in that pane goes to the conversation's field. Strips, dividers, drops and the other panes behave as before.
- **The new entry.** A new command, `conversation.new` with an optional `pane`, titled New Claude Code Conversation. It is listed in the plus button's menu and context menu and in the File menu under New Terminal, with no shortcut. It is refused in the orchestrator's space. It opens a terminal in the space's start folder that runs `claude` with `--add-dir` on Kelpie's conversation images folder, then `exec` of the login shell, as the orchestrator's start command does. The terminal starts with its choice set to conversation. While the setting below is on, the command adds `--dangerously-skip-permissions` and the settings flag that turns the sandbox off, after `claude`, as the orchestrator's setting does. The environment variable that replaces `claude` in the orchestrator's start command becomes one general variable that both start commands honour, and the run script, the login environment's blanked variables and the smoke follow the new name.
- **The switch command.** A new command, `terminal.view`, takes `terminal` and `view`, either `conversation` or `terminal`. It refuses `conversation` for a terminal where Claude Code does not run, as the context menu does. On the orchestrator's terminal it flips the orchestrator's view. `orchestrator.view` stays as it is.
- **Menus.** Show Conversation with ⌥⌘1 and Show Terminal with ⌥⌘2 move from the Orchestrator menu to the View menu. They act on the focused tab, and on the orchestrator while its space shows. They stay enabled and beep when they cannot act, as the app's keyed items do. A tab's context menu offers Show Conversation or Show Terminal while Claude Code runs in it, and VoiceOver offers the same as an action.
- **Images.** Kelpie owns one folder for conversation images. It is set per checkout like the other state folders and derived the same way when the app starts without them. Images older than 30 days go on the next save, as in the orchestrator's folder. The orchestrator keeps its own images folder. Hand-started sessions lack `--add-dir`, so Claude Code asks before reading an image, and the conversation shows that prompt as a card.
- **The setting.** `terminal.skip-conversation-permissions` in the Terminal section, labelled "Skip permissions in new Claude Code conversations", off by default. Each new-entry tab reads it at start. A resume keeps the flags the session started with, through the existing flag tables, which already list `--add-dir` as taking values.
- **The worker preview.** The preview's pages become Activity, Conversation and Terminal, and `previewTab` in `state` gains `conversation`. The Conversation page steers the worker's terminal directly and records nothing in the worker's activity. The worker's surface stays hidden while that page shows. The preview's page and the worktree tab's choice are independent.
- **`state`.** Each terminal reports `view`, `conversation` or `terminal`, as the rule above decides. While a terminal shows its conversation it also reports the number of items the conversation holds. The orchestrator's `view` stays.
- **Documentation.** A new feature document for conversations takes the orchestrator document's sections on the conversation, its input, subagents and prompts. The orchestrator document keeps only the orchestrator's extras and links to it. The agents guide's feature table gains its row. The terminals document's gotcha about covering panes, and the settings document's list of Terminal keys, change to match.

## Testing Decisions

- **What makes a good test.** A test checks what a user or a script can observe. That means what `state` reports, what the parser returns for given transcript lines, what the launch command holds, and which views the stack shows and where. It never checks how the model stores its records.
- **The smoke, through `bin/kelpie` and `state`.** The stand-in for Claude Code prints its arguments, reports like Claude Code's hooks, and now also writes a small transcript for its session. The smoke points transcript reading at a temporary folder, never at the user's own Claude Code folder. It checks the following:
  - `conversation.new` in a pane opens a terminal whose arguments hold `--add-dir`, and hold the skip flags only while the setting is on.
  - `conversation.new` is refused in the orchestrator's space.
  - `state` reports `view` as `conversation` for the new tab, and `terminal.view` flips it both ways.
  - `terminal.view` refuses `conversation` on a plain shell.
  - The item count in `state` grows after a typed line reaches the stand-in.
  - A relaunch keeps the tab's view.
  - When the stand-in quits, the view reads `terminal`, and it reads `conversation` again once the stand-in starts in that tab.
- **Pure core types.** The tests cover the rule from choice and agent to what a terminal shows. They cover the saved layout round trip, including an older file without views, and the new entry's launch command with and without the setting. They also cover the resume of a session started with `--add-dir` and the skip flags, the parser's option for `kelpie` calls, and an outbox per terminal.
- **The terminal stack with stand-in views.** A pane whose tab shows its conversation hides only that tab's surface and keeps its strip. Another pane is unaffected, and the hidden surface takes no keys. The orchestrator's space-wide cover and the worker column's preview behave as before.
- **Prior art.** `OutboxTests`, `ConversationTests`, `LayoutRestoreTests`, `SavedLayoutTests`, `OrchestratorLaunchTests`, `TerminalStackColumnTests`, `TerminalStackFocusTests`, and the orchestrator part of the smoke with its stand-in.
- **The scroll benchmark.** The conversation's rows change their inputs, so `ConversationScrollBenchmark` runs before and after the change, as the agents guide asks.

## Out of Scope

- Agents other than Claude Code.
- A mark on tabs that shows their mode.
- Any change to the Control Panel.
- A model picker or a New Session button in a tab's conversation.
- Flags other than skip permissions for the new entry, and settings per project.
- A shortcut for New Claude Code Conversation.
- Worker chips, needs-you marks and pull request status in conversations outside the orchestrator.
- Moving the orchestrator's images folder.
- Driving Claude Code over stream-json, which ADR 0006 rejected.

## Further Notes

- The transcript format is internal to Claude Code. More tabs now depend on it, and Show Terminal stays the fallback.
- Each conversation on screen polls its transcript once a second. Check the main thread's load with several conversations open, and keep the polling off the screen's hidden tabs.
- A Kelpie opened by hand from a Claude Code session passes markers that turn transcript saving off in its terminals. That gotcha now empties every conversation tab, not only the orchestrator's.
- Kelpie types into the terminal of a tab the user may also type into, which ADR 0006 avoided for the orchestrator. ADR 0008 accepts it, because the user sees one mode at a time and unsent terminal input travels with the next message.
