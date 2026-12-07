---
name: process-tech-design
description: Technical-design template and checklist for the Architect stage — approach, file-by-file changes, data migration, risks. Load when producing or evaluating a technical design for {{PROJECT_NAME}}.
---

# Technical design template — {{PROJECT_NAME}}

A design is good when the Developer **never has to make an architectural decision**.

## 1. Approach

The chosen solution in a paragraph, plus one line on why it beats the obvious alternative.

## 2. Plan gaps

Corrections to the plan. Empty is valid; silence is not — state "none".

## 3. File-by-file changes

Every file to create or modify, in implementation order, following this project's layering:

```
{{LAYER_FILE_MAP}}
```

{{DATA_SECTION}}

## Implementation notes & risks

Exact names, ordering constraints, gotchas, what could regress and how to probe it. Name the existing components to **reuse**.
<!-- option: spec -->

## With a change folder

Write this design to `changes/<change-id>/design.md`, at most 120 lines. Name the scenarios of the deltas each file change serves; a scenario the design cannot satisfy is a plan gap. Correct a plan gap in the Planner's file it concerns (`tasks.md`, `proposal.md`, or the delta) as well as listing it here: the delta is merged into the specs, so it must describe what will be built.
<!-- /option -->
