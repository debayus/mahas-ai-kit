# Specs — {{PROJECT_NAME}}

What the system does today, one folder per capability: `specs/<capability>/spec.md`. A spec changes only when an approved change is archived; the [process-spec](../.claude/skills/process-spec/SKILL.md) skill has the procedure. Do not edit a spec by hand to describe work that is not merged.

A capability is a part of the product a user can name (`checkout`, `stock-sync`), written in lowercase with hyphens. A spec over 200 lines is split into two capabilities.

## Evidence only

A requirement is written only when code or a test proves it. A capability without a spec has not been proven yet; that does not mean it has no behaviour. Do not fill a gap from a README, a ticket, or memory.

## Spec format

```
# <Capability> specification

## Purpose
<one or two sentences>

## Requirements

### Requirement: <short name, unique in this file>
The system SHALL <one observable behaviour>.
Evidence: <relative Markdown link to the test or source file that proves it>

#### Scenario: <short name>
- GIVEN <the starting state>
- WHEN <one action>
- THEN <what can be observed, and where>
```

Every requirement has at least one scenario. Write a scenario so that a test or a person can run it as it stands: concrete values, one action, a result that can be seen.

## Delta format

A change describes what it does to the specs in `changes/<change-id>/specs/<capability>/spec.md`:

```
# Delta: <capability>

## ADDED Requirements
### Requirement: <new name>
<the requirement and its scenarios>

## MODIFIED Requirements
### Requirement: <name exactly as in the spec>
<the whole requirement as it will read, scenarios included>

## REMOVED Requirements
### Requirement: <name exactly as in the spec>
Reason: <one line>
```

Leave out a section that is empty. A delta has no `Evidence:` lines and no `## Purpose`; both are added when the change is archived. A change that leaves behaviour as it is has no delta.
