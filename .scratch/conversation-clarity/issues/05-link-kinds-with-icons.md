# 05: Link kinds with icons

**What to build:** Links become chips with an icon and a title that says where they go, from the URL alone: a Jira key, a GitHub repository with its number, short commit or file, a Confluence page title, or host and path. The message field's chips match. See the spec's "Link kinds" and "Chips".

**Blocked by:** 02

**Status:** resolved

- [x] Jira browse and board links read as their key with the Jira icon
- [x] GitHub pull request, issue, commit and file links read as their repository and number, short hash or file name and line, with their icon
- [x] Confluence page links read as their page title
- [x] Other links read as host and path with a globe icon
- [x] A chip's title wraps as a whole and long titles end in an ellipsis
- [x] The field's chip uses the same title and icon
- [x] A worker chip and a worker's pull request status still work in the orchestrator

## Comments

The icons are SF Symbols, not bundled service marks: a ticket for Jira as the branch rows show, a rich text page for Confluence. Bundled Atlassian and GitHub marks would bring brand assets and their terms into the app.
