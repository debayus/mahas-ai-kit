---
<!-- option: standard full -->
description: Planning only — the Planner writes the plan, then the Architect writes the technical design; no code is changed
<!-- /option -->
<!-- option: lite -->
description: Planning only — the Planner writes the plan; no code is changed
<!-- /option -->
argument-hint: "<requirement or task description>"
<!-- option: no-spec -->
allowed-tools: Task, Read, Grep, Glob, Bash, AskUserQuestion
<!-- /option -->
<!-- option: spec -->
allowed-tools: Task, Read, Grep, Glob, Bash, Skill, AskUserQuestion
<!-- /option -->
---

Plan this requirement WITHOUT implementing any code:

$ARGUMENTS

<!-- option: spec -->
First load the `process-spec` skill and follow its section 2 (the change id, and the branch if it names one). Give the folder `changes/<change-id>/` to both agents: they write the proposal, tasks, deltas, and design there and nowhere else.

<!-- /option -->
1. Spawn the `planner` agent (Task tool) with the requirement verbatim.
<!-- option: standard full -->
2. Spawn the `architect` agent with the requirement + the full planner output.
3. Present both to the user in their language — plan first, then design — and offer to run `/pipeline` with this requirement or to implement it directly.
<!-- /option -->
<!-- option: spec -->
   The plan is on disk: offer `/pipeline <change-id>`, which continues from that folder at the approval gate, instead of the bare requirement.
<!-- /option -->
<!-- option: lite -->
2. Present the plan to the user in their language and offer to implement it directly.
<!-- /option -->
- If the `process-ticket` skill exists, follow it for open questions and out-of-scope work.

<!-- option: no-spec -->
Do not edit any files. Do not start implementation unless the user asks afterwards.
<!-- /option -->
<!-- option: spec -->
Do not edit any file outside the change folder. Do not start implementation unless the user asks afterwards.
<!-- /option -->
