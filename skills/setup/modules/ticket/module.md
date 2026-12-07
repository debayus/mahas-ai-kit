# Module: ticket

Decides which tracker holds the work items and how ticket codes appear in branches, commits, and pull requests.

## Options

| Option | Meaning | Generates |
|---|---|---|
| `trello` | Cards on a Trello board | `process-ticket` skill |
| `jira` | Issues in a Jira project (experimental) | `process-ticket` skill |
| `github` | GitHub Issues through the `gh` CLI (experimental) | `process-ticket` skill |
| `none` | No tracker | nothing; delete every "if the `process-ticket` skill exists" line from the generated commands |

## Recommendation (scan sections "Tickets" and "Release and operations signals")

Apply the first rule that matches and quote its evidence line in the question:

0. Not a git repository → `none`. Do not ask.
1. A tracker server is listed in `.mcp.json`, or the scan's "tracker links in commit bodies" line shows at least 3 links to one tracker → that tracker.
2. Ticket codes appear in at least 5 of the last 200 commit subjects → the tracker their shape points to: `Trello #123` → `trello`; `ABC-123` → `jira`; a bare `#123` with a GitHub remote → `github`. Two shapes pass → the more frequent one. A key that the repo's own docs define (decision ids such as `DEC-12`, requirement ids) is not a ticket code: check the docs for the key before counting it.
3. Otherwise → `none`. Still ask, with `none` first.

## Question

"Where are this project's tickets kept?" — options in recommended order. Then ask only what the scan and the tracker itself cannot answer:

- The board or project to bind to (name or URL), and the label or component that marks this project if the board is shared.
- The list or status names for: new work, in progress, waiting for review, done.
- Option `trello` with the `spec` module on: the name of the checklist this board uses for manual tests, only if the existing cards do not show one.

Read the rest from the tracker when a tool for it is connected (list names, labels) instead of asking.

The scan reads `.mcp.json` only. A tracker can also be connected at user level (a connector on the account, a user-level MCP server, or a user-level skill), which the scan cannot see. Before writing "not connected", look at the tools and skills available in this session for that tracker; if none is visible, ask the user how they reach it.

## Placeholders

| Placeholder | Fill with |
|---|---|
| `{{TRACKER}}` | Tracker name |
| `{{TRACKER_BINDING}}` | Board or project, its URL, the project label or component, and the four list or status names |
| `{{TICKET_TOOL}}` | How this machine reaches the tracker, in this order of preference: a user-level skill the user already has for it (name it, and say it holds the procedure); an MCP server that is already configured (name it as configured); a CLI (`gh issue` for GitHub). None of these → write "not connected" |
| `{{TICKET_CODE_FORMAT}}` | How a ticket is referred to, taken from the commit history (for example `Trello #2197` or `KM-123`), and where it goes: branch name, commit subject, PR title |
| `{{TICKET_CHECKLIST}}` | Only with option `trello` and the `spec` module on. The checklist name this board uses for manual tests, read from existing cards when a tool is connected, otherwise the user's answer; then what writes it: a skill that already exists for it, the project's own before a user-level one (name it, and say it holds the procedure), otherwise the tool in `{{TICKET_TOOL}}`. No board id and no URL here: `{{TRACKER_BINDING}}` is their only home |

## Rules

- The skill holds this project's binding and the rules below it. It does not repeat a procedure that a user-level skill or the tracker's own tool already provides.
- Tracker not connected → still generate the skill with `{{TICKET_TOOL}}` "not connected". The skill then produces paste-ready ticket text. Tell the user which connection is missing; do not add a server entry on your own.
- With the git-flow module on, pass `{{TICKET_CODE_FORMAT}}` to it so branch and commit rules include the code.
- With the `spec` module on (`changes`): pass `{{TICKET_CODE_FORMAT}}` to it so the change id carries the ticket number, and keep the `<!-- option: spec -->` line in the skill. With option `trello`, also keep the `spec-checklist` block. Jira and GitHub Issues have no card checklist: drop that block for them. A checklist skill that already exists keeps its own rules for length and wording; the block then only names `proposal.md` as the source of its items.
- Never write a token, API key, or board secret into any generated file.
