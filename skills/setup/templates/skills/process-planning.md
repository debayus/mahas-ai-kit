---
name: process-planning
description: Plan template and quality bar for the Planner stage — tasks, dependencies, risks, edge cases, and acceptance criteria for a {{PROJECT_NAME}} change. Load when producing or evaluating an execution plan.
---

# Planning template — {{PROJECT_NAME}}

A plan is good when the next stage can work from it **without asking the user anything**.

## 1. Requirement

Business intent (what the user gets) + technical implication. One short paragraph.

## 2. Tasks

```
T1  <title> — <one-line detail>            (depends on: —)
T2  <title> — <one-line detail>            (depends on: T1)
```

Small, ordered, independently verifiable. Include test tasks, and an explicit migration task if stored data changes. Never include a commit, push, or tag task — the main session commits after APPROVED.

## 3. Risks

Always consider: {{PROJECT_RISKS}}

## 4. Edge cases

Minimum sweep: {{EDGE_CASES}}

## 5. Acceptance criteria

Concrete, testable, unambiguous — they become the Reviewer's checklist.

- Good: states an observable result and where to see it.
- Bad: "works correctly".

Criteria checked by text search must not match comment lines; say which files and which pattern.

## 6. Open questions / assumptions

Prefer a stated assumption over a blocking question.
<!-- option: spec -->

## With a change folder

Write the plan as files in `changes/<change-id>/`, in the formats of [specs/README.md](../../../specs/README.md):

- `proposal.md` — sections 1, 3, 4, 5, and 6, plus "What changes" (each capability touched, one line) and "Out of scope". At most 60 lines.
- `tasks.md` — section 2 as a checklist: `- [ ] T1 <title> — <detail> (depends on: —)`. At most 60 lines. Only work the Developer does and ticks: no gate, review, commit, or manual-test task; the Tester and Reviewer stages cover those.
- `specs/<capability>/spec.md` — one delta per capability whose behaviour changes. Read the current spec first: MODIFIED and REMOVED name a requirement exactly as it is written there. No spec yet → everything is ADDED, and only what this change makes true; do not describe the capability's other behaviour.

Acceptance criteria in `proposal.md`: one line per scenario, by its name, plus the criteria that are not behaviour. The GIVEN/WHEN/THEN text lives in the delta only.
<!-- /option -->
