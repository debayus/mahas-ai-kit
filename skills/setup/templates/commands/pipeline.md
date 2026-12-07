---
<!-- option: no-spec -->
description: Run the full pipeline — Planner → Architect → Developer → Tester → Reviewer until APPROVED, then commit
argument-hint: "<requirement or task description> [--e2e]"
allowed-tools: Workflow, TaskOutput, TaskStop, Bash, Read, Grep, Glob, Task, AskUserQuestion
<!-- /option -->
<!-- option: spec -->
description: Run the pipeline — a quick path for a small change; otherwise Planner → Architect → your approval → Developer → Tester → Reviewer until APPROVED, then archive and commit
argument-hint: "<requirement or change id> [--quick | --full] [--yes] [--e2e]"
allowed-tools: Workflow, TaskOutput, TaskStop, Bash, Read, Edit, Write, Grep, Glob, Task, Skill, AskUserQuestion
<!-- /option -->
---

Run the full engineer pipeline on this requirement:

$ARGUMENTS

## Steps

1. Check `git status`. If there are unrelated uncommitted changes, warn the user and ask whether to proceed.
<!-- option: no-spec -->
2. Call the **Workflow** tool with `{name: "engineer-pipeline", args: {task: "<the requirement, verbatim>"}}`. Add `"e2e": true` only if the user passed `--e2e`. Wait for completion.
3. Relay to the user in their language: plan summary, design approach, files changed, tester status, review verdict.
<!-- /option -->
<!-- option: spec -->
2. Load the `process-spec` skill and choose the path as it defines; `--quick` or `--full` forces it. Each **Workflow** call below is `{name: "engineer-pipeline", args: {task: "<the requirement, verbatim>", ...}}`; add `"e2e": true` only if the user passed `--e2e`, and wait for completion.
3. Quick path: call it with `quick: true`, then go to step 5. `QUICK_NOT_SMALL` → stop, as the skill says.
4. Full path: settle the change id and call it with `stage: "plan", changeDir: "changes/<change-id>"`, which returns `PLANNED` (skip this call for a folder that is already complete). Then the approval gate as the skill defines it; `--yes` skips the gate. Once approved, call it with `stage: "build"` and the same `changeDir`.
5. Relay to the user in their language: the path taken, plan summary, design approach, files changed, tester status, review verdict.
<!-- /option -->

## After the workflow returns

**`APPROVED`:**

1. Cross-check every acceptance criterion against the final `git diff` yourself. If one looks unmet, treat it as not approved and say so.
<!-- option: no-spec -->
2. Confirm the tester report is green and quote its summary line.
<!-- /option -->
<!-- option: spec -->
2. Confirm the tester report is green and quote its summary line; the quick path has none, so run the gate as the `process-spec` skill says. Full path: then archive the change as that skill defines.
<!-- /option -->
3. Commit following the `process-git-delivery` skill.
4. Do not push or merge on your own. Tell the user the next delivery step the skill defines.
<!-- option: pr -->
   Here that step is `/pr`.
<!-- /option -->
5. If the `process-ticket` skill exists, follow it for leftover findings.

**`NOT_APPROVED` or `BLOCKED_TESTS_RED`:** do not commit. Report the remaining issues or failing tests verbatim and which loop cap was hit, then ask how to proceed (raise the caps, narrow the scope, or take over manually).
