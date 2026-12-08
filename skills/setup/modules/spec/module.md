# Module: spec

Decides whether changes are driven by written specs: one folder per change (proposal, design, tasks, spec deltas), an approval gate before code is written, and living specs that record what the system does today. It builds on the kit's pipeline and changes how `/pipeline` and `/plan` run.

## Options

| Option | Meaning | Generates |
|---|---|---|
| `none` | Plans and designs stay in the conversation; `/pipeline` runs without a stop | nothing |
| `changes` | Spec-driven changes (experimental) | `process-spec` skill, `specs/README.md`, `changes/README.md`, and the `spec` blocks in the pipeline agents, `/pipeline`, `/plan`, `process-planning`, and `process-tech-design` |

## Recommendation (scan sections "Size" and "Existing Claude setup")

Apply the first rule that matches and quote its evidence line in the question:

0. Tier lite, or the `pipeline` module is `none` → not asked, not recorded. Lite has no architect and no `/pipeline`; a project with another workflow framework keeps that framework's own spec flow. A pipeline the project made itself (`own`) does not match this rule: go on to the next ones.
1. The scan has a "spec folders" line that names a root `specs/` or `changes/` not made by this kit → `none`. Do not ask. Name the folder in the plan and never write into it.
2. Tier full → `changes`.
3. Tier standard → `none`, and still ask.

## Question

"Should changes be driven by written specs: a proposal, a design, and a task list on disk, approved by you before code is written?" — options in recommended order. Say in the description that a full-path change stops once for approval, that `--yes` skips the stop, and that small changes take the quick or light path without it. A project that already keeps a design per change somewhere else (a `docs/design/` folder, for example): say that with `changes` new designs go into the change folder and the old folder stays as history.

Ask a follow-up only when it applies:

- The feature traced in Step 2 has tests: "Write a first spec for `<feature>` from its tests, or start with no specs?" — "start with no specs" first. Update mode traces no feature: do not ask this there; specs start empty.
- This module is added after the ticket module, and the ticket option is `trello`: the ticket module's checklist follow-up, which was not asked then.

## Initial specs (evidence only)

`specs/` starts with its README and nothing else. Never write a spec from a README, a ticket, a comment, or what the product is assumed to do.

The one exception is the follow-up above. Then write `specs/<capability>/spec.md` for that feature only: one requirement per behaviour a test asserts, each scenario taken from a test case, each requirement with an `Evidence:` link to that test file. Behaviour that is in the code but that no test asserts is left out. Read nothing extra for this; what Step 2 read is the budget.

Every other spec arrives through an approved change, when it is archived.

## Placeholders

| Placeholder | Fill with |
|---|---|
| `{{CHANGE_ID_FORMAT}}` | Ticket module `none` or not asked: "`<slug>`: lowercase words joined by hyphens, verb first", with one example slug in the project's own language. Ticket module on: "`<ticket number>-<slug>`", with an example built from a real ticket code in the commit history (`Trello #1078` → `1078-diskon-per-item`, `KM-123` → `km-123-item-discount`), and "a change without a ticket uses the slug alone" |

`{{ANALYZE_CMD}}`, `{{FORMAT_CHECK_CMD}}`, and `{{TEST_CMD}}` are the kit-wide placeholders from `references/generation-rules.md`.

## Where the files go

`templates/docs/specs-README.md` → `specs/README.md` and `templates/docs/changes-README.md` → `changes/README.md`, both at the repository root, also when the app root is a subfolder. Name both folders in `{{SETUP_MAP}}`.

## Rules

- Resolve the blocks by this module's choice: keep `<!-- option: spec -->` blocks with `changes`; keep `<!-- option: no-spec -->` blocks otherwise, also when the module was not asked. The `spec-checklist` block in the ticket skill is kept only when this option is `changes` and the ticket module is `trello`.
- The workflow file has no blocks: the same file serves both options. `/pipeline` passes `stage` and `changeDir` only when this module is on; `quick` and `light` are passed in every setup.
- The quick-path and light-path criteria in `process-spec` are the ones under "Pipeline paths" in `references/generation-rules.md`. Do not loosen them for a project; a project that wants a different line edits its own skill afterwards.
- With the git-flow module on, the branch name takes the change id as its slug, in the branch style already recorded (`fix/1078-diskon-per-item`). A change made for several tickets takes the first ticket's number.
- Not a git repository: write "move the folder" instead of the `git mv` command, and apply the "Not a git repository" rules to the sentences that name a commit.
- Size limits for spec and change files are in `references/generation-rules.md`; `verify.sh` checks them and the folder structure when `kit.json` records `"spec": "changes"`.
- Adding this module to an existing setup changes files that already exist (five agents, two commands, two process skills, the ticket skill). Never regenerate them: show each as a diff that adds the module's blocks and keeps the project's lines. Two kinds of project line are touched, and the diff must show them: the `tools:` line and the read-only sentence of the planner and architect, which the blocks replace; and a project line that contradicts a block (the project's own rule for trivial changes, a rule on which files are staged), which is never removed silently: name the conflict and let the user choose. A file that a block pushes over its size limit is handled as Step 6 item 4 of `SKILL.md` says. A workflow file that differs from the kit's gets the arguments it lacks (`stage`, `changeDir`, and `quick` and `light` if it predates them) and what they do as a diff.
- A pipeline the project made itself (`own`): the module is offered, and the combination is experimental; say so in the plan. Port the behaviour, not the text:
  - Each block goes into the file recorded under `adopted` for that role. Two files share a role → the one the pipeline runs at that stage. The tester block goes to whichever agent writes tests in that pipeline.
  - The project has no `process-planning` or `process-tech-design` skill → their "With a change folder" blocks go into `specs/README.md` under a "Change files" heading, not into the agents and not into new skills.
  - The project's workflow keeps its own field and verdict names. The diff adds these behaviours where they are missing: stop after the design and return; start at the Developer from a change folder; a quick path of Developer → Reviewer; a light path of Developer → Tester → Reviewer. Say in the diff how `PLANNED`, `QUICK_NOT_SMALL`, and `LIGHT_NOT_SMALL` are spelled there. A pipeline that cannot be split between design and implementation → do not offer `changes`, and say why.
  - `process-spec` names the project's own command, workflow, and gate skill, as Step 6 says for every new kit file.
- Record the option in `.claude/kit.json` under `modules`.
