# Upgrade notes

One file per kit version: `<version>.md`. A note lists what that version changed in the files a setup already has, so an existing setup is brought up to date by applying the notes between its recorded version and this kit's version. Nothing is analyzed again for that.

`SKILL.md` ("Upgrade mode") says how the notes are applied. This file says how a note is written.

## Format

```
# <version>

From: <the version before it>

## Changes to generated files

### `<path in the project>`

Applies when: <a condition on .claude/kit.json: tier, a module option; or "every setup">
Template: `<path under skills/setup/>`
Change: <which lines or sections are new or replaced, and which filled values of the old file are kept>

## New pieces (offered, not applied)

<a new module, command, or agent this version adds, with the flag that adds it; or "None">

## Needs the code

<what has to be read from the project for this upgrade, and for which entry; or "Nothing">
```

## Rules

- Every version gets a note, also one that changes no generated file: write "None" under the first heading. `tests/run.sh` fails when the version in `.claude-plugin/plugin.json` has no note.
- One entry per generated file. Name the template the new text comes from; a path that does not exist fails the tests.
- Describe a change so that it can be applied as a diff to a file the project may have edited: name the section, step, or line, not "regenerate the file".
- A change to the kit's own scripts, to `SKILL.md`, or to the analysis rules needs no entry: the next run uses them as they are. Only what was written into the project counts.
- "Needs the code" stays "Nothing" unless a new placeholder has no value in the existing files. Then name the one file or command that answers it.

## Versions without a note

The notes start at 0.5.0, which covers a setup recorded as 0.4.1. A record older than 0.4.1 has no notes: update mode compares its files with the current templates once, and then records the current version.

## Several notes for one file

When two notes change the same file, it gets one diff, built from the current template: the older note only says why the file is in the list.
