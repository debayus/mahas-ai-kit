---
name: process-spec
description: Spec-driven change rules for {{PROJECT_NAME}} — which changes take the quick, the light, or the full path, the change folder and its id, the approval gate before code is written, and how an approved change is archived into the specs. Load at the start of /pipeline and /plan, and before archiving a change.
---

# Spec-driven changes — {{PROJECT_NAME}}

Used by the main session. The formats (requirement, scenario, delta) are in [specs/README.md](../../../specs/README.md) only.

## 1. Quick, light, or full

Decide before any agent runs and say which path and why in one line. `--quick`, `--light`, and `--full` override the decision.

**Quick** — all three hold:

- The request is a typo, a text or label change, styling, or a comment or doc fix: an edit that leaves behaviour as it is.
- It touches 1–2 files. Find them first.
- It changes no stored data, migration, API contract, permission rule, or calculation, and no requirement in `specs/` describes what is edited.

**Light** — a bug fix or small change whose outcome the request already makes clear, in at most 5 files. It changes no stored data, migration, API contract, or permission rule, and no requirement in `specs/` has to change (a fix that restores what a spec says is light).

**Full** — everything else, and whenever you are unsure.

The quick path is Developer → Reviewer; the light path is Developer → Tester → Reviewer. Neither has a change folder, an approval gate, or an archive step. Quick has no Tester: before committing, run the gate yourself: `{{ANALYZE_CMD}}`, `{{FORMAT_CHECK_CMD}}`, `{{TEST_CMD}}`. If the workflow returns `QUICK_NOT_SMALL` or `LIGHT_NOT_SMALL`, the Developer or Reviewer found that the change does not fit: do not commit, tell the user, and offer the next larger path.

## 2. Change folder (full path)

`changes/<change-id>/`. Change id: {{CHANGE_ID_FORMAT}}

Settle the id before the Planner runs and pass the folder to the workflow. A folder that already holds `proposal.md`, `design.md`, and `tasks.md` is a change to continue: go to the gate and pass the proposal's requirement as the task.
If the `process-git-delivery` skill exists and you are on the default branch, create the branch it defines before the folder is written, with the change id as its slug. Already on another branch: stay on it and say so.

| File | Written by | Holds |
|---|---|---|
| `proposal.md` | Planner; the Architect corrects | Why, what changes, out of scope, risks, acceptance criteria |
| `tasks.md` | Planner; the Architect corrects; the Developer ticks | `- [ ]` implementation tasks, in order |
| `specs/<capability>/spec.md` | Planner; the Architect corrects | The delta: ADDED, MODIFIED, REMOVED requirements |
| `design.md` | Architect | The technical design, and under plan gaps each correction it made to the files above |

## 3. Approval gate

When the Planner and Architect have finished, stop. Show the user the plan summary, the plan gaps, and the paths of the files, then ask with AskUserQuestion:

- **Approve** — the Developer starts.
- **Revise** — the user says what; rerun the stage that owns the file, then ask again.
- **Stop** — nothing is implemented; the folder stays for later.

The user may edit the files before approving. The Developer implements the files, not this conversation. `--yes` skips the question; say that it was skipped.

## 4. Archive (after APPROVED, before the commit)

1. Every task in `tasks.md` is ticked. A task the Developer could not tick (it is the gate, a review, or a manual check, which `tasks.md` should not hold): tick it if this run proves it done, otherwise ask the user.
2. Merge each delta into `specs/<capability>/spec.md`: append ADDED, replace MODIFIED by requirement name, delete REMOVED. A new spec file starts with `# <Capability> specification` and a `## Purpose` taken from the proposal's "What changes" line for that capability. Give each added or modified requirement its `Evidence:` link: the test that proves it, otherwise the source file.
3. Move the folder with `mv changes/<change-id> changes/archive/<YYYY-MM-DD>-<change-id>` (not `git mv`: the folder is usually not committed yet), then stage the archived folder.
4. Commit the code, the specs, and the archived folder together.

Not approved, or tests red: do not archive. The folder stays active.
