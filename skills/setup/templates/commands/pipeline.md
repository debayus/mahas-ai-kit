---
<!-- option: no-spec -->
description: Run the pipeline — sorts the request first (quick, light, or full) and runs only what that path needs, until APPROVED, then commit
argument-hint: "<requirement or task description> [--quick | --light | --full] [--e2e]"
allowed-tools: Workflow, TaskOutput, TaskStop, Bash, Read, Grep, Glob, Task, AskUserQuestion
<!-- /option -->
<!-- option: spec -->
description: Run the pipeline — a quick or light path for a small change; otherwise Planner → Architect → your approval → Developer → Tester → Reviewer until APPROVED, then archive and commit
argument-hint: "<requirement or change id> [--quick | --light | --full] [--yes] [--e2e]"
allowed-tools: Workflow, TaskOutput, TaskStop, Bash, Read, Edit, Write, Grep, Glob, Task, Skill, AskUserQuestion
<!-- /option -->
---

Run the engineer pipeline on this requirement:

$ARGUMENTS

## Steps
1. Check `git status`. If there are unrelated uncommitted changes, warn the user and ask whether to proceed.
<!-- option: no-spec -->
2. Choose the path before any agent runs, and say which and why in one line. Find the files first; when unsure take the larger path. `--quick`, `--light`, or `--full` forces it.
   - **quick** (Developer → Reviewer): a typo, text, label, styling, comment, or doc fix in 1–2 files; behaviour stays as it is.
   - **light** (Developer → Tester → Reviewer): a bug fix or small change whose outcome the request already makes clear, in at most 5 files.
   - **full** (all five agents): everything else, and whatever changes stored data, a migration, an API contract, or a permission rule.
3. Call the **Workflow** tool with `{name: "engineer-pipeline", args: {task: "<the requirement, verbatim>"}}`; add `"quick": true` or `"light": true` for those paths, and `"e2e": true` only if the user passed `--e2e`. Wait for completion. `QUICK_NOT_SMALL` or `LIGHT_NOT_SMALL` → commit nothing, tell the user, and offer the next larger path.
4. Relay to the user in their language: the path taken, plan summary, design approach, files changed, tester status, review verdict.
<!-- /option -->
<!-- option: spec -->
2. Load the `process-spec` skill and choose the path as it defines; `--quick`, `--light`, or `--full` forces it. Each **Workflow** call below is `{name: "engineer-pipeline", args: {task: "<the requirement, verbatim>", ...}}`; add `"e2e": true` only if the user passed `--e2e`, and wait for completion.
3. Quick path: call it with `quick: true`; light path: with `light: true`. Then go to step 5. `QUICK_NOT_SMALL` or `LIGHT_NOT_SMALL` → stop, as the skill says.
4. Full path: settle the change id and call it with `stage: "plan", changeDir: "changes/<change-id>"`, which returns `PLANNED` (skip this call for a folder that is already complete). Then the approval gate as the skill defines it; `--yes` skips the gate. Once approved, call it with `stage: "build"` and the same `changeDir`.
5. Relay to the user in their language: the path taken, plan summary, design approach, files changed, tester status, review verdict.
<!-- /option -->

## After the workflow returns

**`APPROVED`:**
1. Cross-check every acceptance criterion against the final `git diff` yourself (quick and light: the request is the criterion). If one looks unmet, treat it as not approved and say so.
<!-- option: no-spec -->
2. Confirm the tester report is green and quote its summary line. The quick path has none: run the gate yourself first (`{{ANALYZE_CMD}}`, `{{FORMAT_CHECK_CMD}}`, `{{TEST_CMD}}`).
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
