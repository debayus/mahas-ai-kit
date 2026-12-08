#!/usr/bin/env bash
# Test suite for the kit's own scripts and templates. Run from anywhere: bash tests/run.sh
# Needs bash, git, and python3. Writes only to a temporary folder.
set -u
KIT=$(cd "$(dirname "$0")/.." && pwd)
VERIFY="$KIT/skills/setup/scripts/verify.sh"
DETECT="$KIT/skills/setup/scripts/detect.sh"
BUILD="$KIT/tests/build_setup.py"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/kit-tests.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
pass=0; failed=0
yes() { echo "ok   $1"; pass=$((pass+1)); }
no()  { echo "FAIL $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/       /' | head -12; failed=$((failed+1)); }

# --- verify.sh on setups built from the templates -------------------------------------

build() { # name, then build_setup.py arguments
  local name=$1; shift
  python3 "$BUILD" "$KIT" "$TMP/$name" "$@" 2> "$TMP/$name.err" || no "build from templates: $name" "$(tail -1 "$TMP/$name.err")"
}
expect_pass() { # name [verify arguments]
  local name=$1; shift
  local out; out=$(cd "$TMP/$name" && bash "$VERIFY" "$@" 2>&1)
  if printf '%s\n' "$out" | grep -q '^RESULT: PASS$'; then yes "verify passes: $name"
  else no "verify should pass: $name" "$(printf '%s\n' "$out" | grep -E '^FAIL' )"; fi
}
expect_fail() { # name, text the failure must contain [verify arguments]
  local name=$1 want=$2; shift 2
  local out; out=$(cd "$TMP/$name" && bash "$VERIFY" "$@" 2>&1)
  if printf '%s\n' "$out" | grep -q '^RESULT: FAIL$' && printf '%s\n' "$out" | grep -qF "$want"; then yes "verify rejects: $name"
  else no "verify should reject: $name (expected \"$want\")" "$(printf '%s\n' "$out" | tail -4)"; fi
}

echo "## Templates resolve to a setup that passes"
build standard-direct     --modules git-flow --options direct
build standard-branch     --modules git-flow --options branch
build standard-pr-ticket  --modules git-flow,ticket --options pr
build testing-existing    --modules git-flow,testing --options branch
build testing-extended    --modules git-flow,ticket,testing --options branch,golden,e2e,load,coverage
build db-supabase-read    --modules git-flow,database --options branch,supabase,read
build db-firebase-files   --modules git-flow,database --options branch,firebase
build db-sql-files        --modules database --options sql
build protect-only        --modules git-flow --options branch --no-format
build lite                --tier lite
build lite-testing        --tier lite --modules testing
build knowledge-only      --no-pipeline --modules ticket,database --options supabase
build everything          --modules git-flow,ticket,testing,database --options pr,golden,e2e,load,coverage,supabase,firebase,read
build spec-only           --modules spec
build spec-pr-trello      --modules git-flow,ticket,spec --options pr,spec-checklist
build spec-everything     --modules git-flow,ticket,testing,database,spec --options pr,golden,e2e,load,coverage,supabase,firebase,read,spec-checklist
for s in standard-direct standard-branch standard-pr-ticket testing-existing testing-extended db-supabase-read db-firebase-files db-sql-files protect-only lite lite-testing knowledge-only everything spec-only spec-pr-trello spec-everything; do
  expect_pass "$s"
done

echo "## verify.sh rejects a broken setup"
bad() { build "$1" --modules git-flow --options branch; }
bad bad-placeholder; echo 'Uses {{TEST_CMD}} here.' >> "$TMP/bad-placeholder/CLAUDE.md"
expect_fail bad-placeholder "leftover placeholders"
bad bad-placeholder-digit; echo 'Uses {{E2E_CMD}} here.' >> "$TMP/bad-placeholder-digit/CLAUDE.md"
expect_fail bad-placeholder-digit "leftover placeholders"
bad bad-helper; rm "$TMP/bad-helper/.claude/hooks/_file-path.sh"
expect_fail bad-helper "_file-path.sh is missing"
if command -v node >/dev/null 2>&1; then
  bad bad-workflow; echo "const x = 'it's broken';" >> "$TMP/bad-workflow/.claude/workflows/engineer-pipeline.js"
  expect_fail bad-workflow "JavaScript syntax error"
fi
bad bad-marker; printf '<!-- option: pr -->\nx\n<!-- /option -->\n' >> "$TMP/bad-marker/.claude/commands/plan.md"
expect_fail bad-marker "leftover option markers"
bad bad-hook; printf '#!/usr/bin/env bash\nexit 0\n' > "$TMP/bad-hook/.claude/hooks/extra.sh"; chmod +x "$TMP/bad-hook/.claude/hooks/extra.sh"
expect_fail bad-hook "extra.sh exists but is not wired"
bad bad-link; echo 'See [missing](.claude/.agent/missing.md).' >> "$TMP/bad-link/CLAUDE.md"
expect_fail bad-link "broken link"
bad bad-skill-ref; echo 'Load the `process-nothing` skill.' >> "$TMP/bad-skill-ref/.claude/agents/planner.md"
expect_fail bad-skill-ref "skill 'process-nothing' is referenced but does not exist"
bad bad-size; for i in $(seq 1 45); do echo "line $i" >> "$TMP/bad-size/CLAUDE.md"; done
expect_fail bad-size "CLAUDE.md has"
bad bad-skill-cap
for i in 1 2 3 4 5 6 7 8; do d="$TMP/bad-skill-cap/.claude/skills/process-extra$i"; mkdir -p "$d"; printf -- '---\nname: process-extra%s\ndescription: x\n---\n' "$i" > "$d/SKILL.md"; done
expect_fail bad-skill-cap "skills in total (max 10)"
bad bad-name; sed -i.bak 's/^name: process-planning$/name: planning/' "$TMP/bad-name/.claude/skills/process-planning/SKILL.md"; rm -f "$TMP/bad-name/.claude/skills/process-planning/SKILL.md.bak"
expect_fail bad-name "name must equal folder name"
bad bad-json; echo '{' > "$TMP/bad-json/.claude/settings.json"
expect_fail bad-json "settings.json is not valid JSON"
bad bad-secret; echo 'key: sk_live_abcdefghijklmnop' >> "$TMP/bad-secret/.claude/README.md"
expect_fail bad-secret "possible secrets"
bad no-record; rm "$TMP/no-record/.claude/kit.json" "$TMP/no-record/.claude/README.md"
expect_fail no-record "kit.json missing"

bad bad-hot-rules; for i in 1 2 3 4 5 6 7; do sed -i.bak "s|^## Run\$|- Rule $i, see [README](README.md).\\
## Run|" "$TMP/bad-hot-rules/CLAUDE.md"; done; rm -f "$TMP/bad-hot-rules/CLAUDE.md.bak"
expect_fail bad-hot-rules "7 hot rules in CLAUDE.md (max 6)"
bad bad-hot-link; sed -i.bak 's|^## Run$|- A rule with no proof.\
## Run|' "$TMP/bad-hot-link/CLAUDE.md"; rm -f "$TMP/bad-hot-link/CLAUDE.md.bak"
expect_fail bad-hot-link "without a link to the file that proves"
bad bad-command; echo 'Then run `/ship <request>`.' >> "$TMP/bad-command/.claude/commands/plan.md"
expect_fail bad-command "command '/ship' is named"
bad bad-agent; echo 'Spawn the `deployer` agent.' >> "$TMP/bad-agent/.claude/commands/plan.md"
expect_fail bad-agent "agent 'deployer' is named"

echo "## verify.sh does not flag what is fine"
bad fine-refs
{ echo 'Run `flutter analyze`/build first, use `/clear` after, and see `/lib` for sources.'; echo 'Use `mcp__trello__get_card` and `mcp__my_server__get_x` to read the card.'; } >> "$TMP/fine-refs/.claude/commands/plan.md"
mkdir -p "$TMP/fine-refs/lib" "$TMP/fine-refs/.claude/worktrees/x"; echo 'Leftover {{TEST_CMD}} in another checkout.' > "$TMP/fine-refs/.claude/worktrees/x/CLAUDE.md"
expect_pass fine-refs
out=$(cd "$TMP/fine-refs" && bash "$VERIFY" 2>&1)
printf '%s\n' "$out" | grep -q "MCP server 'trello' are named" && yes "an MCP server missing from .mcp.json is a warning" || no "an MCP server missing from .mcp.json is a warning" "$(printf '%s\n' "$out" | grep -i mcp)"

printf '%s\n' "$out" | grep -q "MCP server 'my_server' are named" && yes "an MCP server name with an underscore is recognised" || no "an MCP server name with an underscore is recognised" "$(printf '%s\n' "$out" | grep -i mcp)"

bad long-lines; python3 -c "import sys; open(sys.argv[1],'a').write('x'*20000+chr(10))" "$TMP/long-lines/.claude/commands/plan.md"
expect_fail long-lines "very long lines"
bad no-hot-heading; sed -i.bak 's/^## Hot rules.*$/## Constraints/' "$TMP/no-hot-heading/CLAUDE.md"; rm -f "$TMP/no-hot-heading/CLAUDE.md.bak"
expect_fail no-hot-heading "no '## Hot rules' section"
expect_pass no-hot-heading --existing

echo "## --existing turns size and record problems into warnings"
expect_pass no-record --existing
expect_pass bad-size --existing
expect_fail bad-placeholder "leftover placeholders" --existing

# --- the spec module: specs/ and changes/ ----------------------------------------------

echo "## the spec module: templates"
grep -q '^tools: Read, Grep, Glob, Bash, Skill$' "$TMP/standard-branch/.claude/agents/planner.md" && yes "without the spec module the planner stays read-only" || no "without the spec module the planner stays read-only"
grep -q '^tools: Read, Write, Edit, Grep, Glob, Bash, Skill$' "$TMP/spec-only/.claude/agents/planner.md" && yes "with the spec module the planner may write" || no "with the spec module the planner may write"
grep -q 'stage: "plan"' "$TMP/spec-only/.claude/commands/pipeline.md" && grep -q -- '--yes' "$TMP/spec-only/.claude/commands/pipeline.md" && yes "/pipeline has the plan stage and --yes" || no "/pipeline has the plan stage and --yes"
grep -q 'changeDir' "$TMP/standard-branch/.claude/commands/pipeline.md" && no "/pipeline without the spec module has no change folder" || yes "/pipeline without the spec module has no change folder"
grep -q '^## Manual test checklist' "$TMP/spec-pr-trello/.claude/skills/process-ticket/SKILL.md" && yes "Trello with the spec module gets the checklist section" || no "Trello with the spec module gets the checklist section"
grep -q 'Manual test checklist' "$TMP/standard-pr-ticket/.claude/skills/process-ticket/SKILL.md" && no "the ticket skill alone has no checklist section" || yes "the ticket skill alone has no checklist section"
[ -f "$TMP/spec-only/specs/README.md" ] && [ -f "$TMP/spec-only/changes/README.md" ] && yes "specs/ and changes/ get their README" || no "specs/ and changes/ get their README"

echo "## verify.sh: specs and changes"
spec() { build "$1" --modules git-flow,spec --options branch; }
mkspec() { # setup name: a living spec with one proven requirement
  mkdir -p "$TMP/$1/specs/cart"
  printf '# Cart specification\n\n## Purpose\nWhat the cart holds.\n\n## Requirements\n\n### Requirement: Add item\nThe system SHALL add an item.\nEvidence: [README](../../README.md)\n\n#### Scenario: One item\n- GIVEN an empty cart\n- WHEN an item is added\n- THEN the cart shows one line\n' > "$TMP/$1/specs/cart/spec.md"
}
mkchange() { # setup name, change id: a change in progress that adds one requirement to "checkout"
  local c="$TMP/$1/changes/$2"; mkdir -p "$c/specs/checkout"
  printf '# Proposal\n\n## Acceptance criteria\n\n- Scenario: Percentage discount\n' > "$c/proposal.md"
  printf '# Design\n' > "$c/design.md"
  printf -- '- [x] T1 one\n- [ ] T2 two\n' > "$c/tasks.md"
  printf '# Delta: checkout\n\n## ADDED Requirements\n### Requirement: Item discount\nThe system SHALL discount one line.\n\n#### Scenario: Percentage discount\n- GIVEN a line of 20.000\n- WHEN a 10 percent discount is set\n- THEN the line shows 18.000\n' > "$c/specs/checkout/spec.md"
}
delta() { # setup name, change id, section, requirement name, body: a delta for "cart"
  mkdir -p "$TMP/$1/changes/$2/specs/cart"
  printf '# Delta: cart\n\n## %s Requirements\n### Requirement: %s\n%b' "$3" "$4" "$5" > "$TMP/$1/changes/$2/specs/cart/spec.md"
}
SCEN='The system SHALL do it.\n\n#### Scenario: Works\n- GIVEN a\n- WHEN b\n- THEN c\n'

spec spec-fine; mkspec spec-fine; mkchange spec-fine 1078-diskon-per-item
expect_pass spec-fine
out=$(cd "$TMP/spec-fine" && bash "$VERIFY" 2>&1)
printf '%s\n' "$out" | grep -q '1078-diskon-per-item: 1 of 2 tasks open' && yes "an active change reports its open tasks" || no "an active change reports its open tasks" "$(printf '%s\n' "$out" | grep changes)"
spec spec-archive; mkdir -p "$TMP/spec-archive/changes/archive/2026-01-01-Old/specs"; echo 'Left {{TEST_CMD}} and [gone](missing.md).' > "$TMP/spec-archive/changes/archive/2026-01-01-Old/specs/notes.md"
expect_pass spec-archive
spec spec-done; mkchange spec-done add-discount; printf -- '- [x] T1 one\n- [x] T2 two\n' > "$TMP/spec-done/changes/add-discount/tasks.md"
expect_pass spec-done
out=$(cd "$TMP/spec-done" && bash "$VERIFY" 2>&1)
printf '%s\n' "$out" | grep -q 'WARN: changes/add-discount: every task is ticked but the change is not archived' && yes "a finished change that is not archived is a warning" || no "a finished change that is not archived is a warning" "$(printf '%s\n' "$out" | grep -i warn)"
spec spec-modified; mkspec spec-modified; mkchange spec-modified edit-cart; delta spec-modified edit-cart MODIFIED "Add item" "$SCEN"
expect_pass spec-modified
spec spec-removed; mkspec spec-removed; mkchange spec-removed drop-cart; delta spec-removed drop-cart REMOVED "Add item" 'Reason: replaced by quick add.\n'
expect_pass spec-removed
build spec-off --modules git-flow --options branch; mkdir -p "$TMP/spec-off/changes/Not_Ours"; echo '{{NOT_A_KIT_FILE}}' > "$TMP/spec-off/changes/Not_Ours/notes.md"
expect_pass spec-off

spec spec-no-tasks; mkchange spec-no-tasks add-discount; rm "$TMP/spec-no-tasks/changes/add-discount/tasks.md"
expect_fail spec-no-tasks "changes/add-discount: tasks.md is missing"
spec spec-empty-tasks; mkchange spec-empty-tasks add-discount; echo 'Do the work.' > "$TMP/spec-empty-tasks/changes/add-discount/tasks.md"
expect_fail spec-empty-tasks "tasks.md has no '- [ ]' task"
spec spec-bad-id; mkchange spec-bad-id Diskon_Item
expect_fail spec-bad-id "a change id is lowercase letters, digits, and hyphens"
spec spec-no-scenario; mkspec spec-no-scenario; printf '\n### Requirement: Remove item\nThe system SHALL remove an item.\nEvidence: [README](../../README.md)\n' >> "$TMP/spec-no-scenario/specs/cart/spec.md"
expect_fail spec-no-scenario "requirement 'Remove item' has no scenario"
spec spec-no-evidence; mkspec spec-no-evidence; sed -i.bak '/^Evidence:/d' "$TMP/spec-no-evidence/specs/cart/spec.md"; rm -f "$TMP/spec-no-evidence/specs/cart/spec.md.bak"
expect_fail spec-no-evidence "1 requirement(s) without an 'Evidence:' link"
spec spec-broken-evidence; mkspec spec-broken-evidence; sed -i.bak 's|README.md)|test/gone_test.dart)|' "$TMP/spec-broken-evidence/specs/cart/spec.md"; rm -f "$TMP/spec-broken-evidence/specs/cart/spec.md.bak"
expect_fail spec-broken-evidence "broken link: ../../test/gone_test.dart"
spec spec-twice; mkspec spec-twice; printf '\n### Requirement: Add item\nThe system SHALL add it again.\nEvidence: [README](../../README.md)\n\n#### Scenario: Again\n- GIVEN a\n- WHEN b\n- THEN c\n' >> "$TMP/spec-twice/specs/cart/spec.md"
expect_fail spec-twice "requirement name used twice: Add item"
spec spec-long; mkspec spec-long; for i in $(seq 1 200); do echo "- THEN line $i" >> "$TMP/spec-long/specs/cart/spec.md"; done
expect_fail spec-long "specs/cart/spec.md has"
spec spec-delta-ghost; mkspec spec-delta-ghost; mkchange spec-delta-ghost edit-cart; delta spec-delta-ghost edit-cart MODIFIED "Ghost" "$SCEN"
expect_fail spec-delta-ghost "changes requirement 'Ghost', which specs/cart/spec.md does not have"
spec spec-delta-dup; mkspec spec-delta-dup; mkchange spec-delta-dup edit-cart; delta spec-delta-dup edit-cart ADDED "Add item" "$SCEN"
expect_fail spec-delta-dup "adds requirement 'Add item', which specs/cart/spec.md already has"
spec spec-delta-plain; mkchange spec-delta-plain edit-cart; echo '# Delta: checkout' > "$TMP/spec-delta-plain/changes/edit-cart/specs/checkout/spec.md"
expect_fail spec-delta-plain "a delta needs an ADDED, MODIFIED, or REMOVED Requirements section"
spec spec-delta-no-scenario; mkchange spec-delta-no-scenario edit-cart; delta spec-delta-no-scenario edit-cart ADDED "Quick add" 'The system SHALL add fast.\n'
expect_fail spec-delta-no-scenario "requirement 'Quick add' has no scenario"
spec spec-stray; mkchange spec-stray edit-cart; echo 'notes' > "$TMP/spec-stray/changes/edit-cart/specs/notes.md"
expect_fail spec-stray "a delta is specs/<capability>/spec.md"
spec spec-no-purpose; mkspec spec-no-purpose; sed -i.bak '/^## Purpose$/d' "$TMP/spec-no-purpose/specs/cart/spec.md"; rm -f "$TMP/spec-no-purpose/specs/cart/spec.md.bak"
expect_fail spec-no-purpose "a spec starts with a '## Purpose' section"
spec spec-delta-evidence; mkchange spec-delta-evidence add-discount; printf 'Evidence: [README](../../../../README.md)\n' >> "$TMP/spec-delta-evidence/changes/add-discount/specs/checkout/spec.md"
expect_fail spec-delta-evidence "a delta has no 'Evidence:' lines"
spec spec-unnamed; mkchange spec-unnamed add-discount; printf '# Proposal\n\n## Acceptance criteria\n\n- Discounts work.\n' > "$TMP/spec-unnamed/changes/add-discount/proposal.md"
expect_pass spec-unnamed
out=$(cd "$TMP/spec-unnamed" && bash "$VERIFY" 2>&1)
printf '%s\n' "$out" | grep -q "WARN: .*scenario 'Percentage discount' is not named in changes/add-discount/proposal.md" && yes "a scenario missing from the proposal's criteria is a warning" || no "a scenario missing from the proposal's criteria is a warning" "$(printf '%s\n' "$out" | grep -i warn)"
spec spec-placeholder; echo 'Belongs to {{PROJECT_NAME}}.' >> "$TMP/spec-placeholder/specs/README.md"
expect_fail spec-placeholder "leftover placeholders"
spec spec-no-readme; rm "$TMP/spec-no-readme/specs/README.md"
expect_fail spec-no-readme "specs/README.md is missing"

if command -v node >/dev/null 2>&1; then
  echo "## the pipeline workflow: stages, change folder, quick path"
  WF="$KIT/skills/setup/templates/workflows/engineer-pipeline.js"
  wf() { node "$KIT/tests/workflow_stub.js" "$WF" "$@" 2>&1; }
  wfis() { # name, expected text, then workflow_stub.js arguments
    local name=$1 want=$2; shift 2
    local out; out=$(wf "$@")
    if printf '%s' "$out" | grep -qF -- "$want"; then yes "$name"; else no "$name (expected: $want)" "$(printf '%s' "$out" | cut -c1-300)"; fi
  }
  wfis "a plain requirement runs all five stages" '"verdict":"APPROVED","labels":["planner","architect","developer","tester-r1","reviewer-r1"]' '"add a discount"'
  wfis "stage plan stops after the design" '"verdict":"PLANNED","labels":["planner","architect"]' '{"task":"x","stage":"plan","changeDir":"changes/add-discount/"}'
  wfis "the planner is told where to write" 'Change folder: changes/add-discount/. Write the plan there' '{"task":"x","stage":"plan","changeDir":"changes/add-discount/"}'
  wfis "stage build starts at the developer" '"verdict":"APPROVED","labels":["developer","tester-r1","reviewer-r1"]' '{"task":"x","stage":"build","changeDir":"changes/add-discount"}'
  wfis "stage build points at the files, not at JSON" 'read changes/add-discount/design.md, changes/add-discount/tasks.md' '{"task":"x","stage":"build","changeDir":"changes/add-discount"}'
  wfis "stage build without a change folder is refused" 'needs changeDir' '{"task":"x","stage":"build"}'
  wfis "the quick path is developer then reviewer" '"verdict":"APPROVED","labels":["developer-quick","reviewer-quick-r1"]' '{"task":"fix a typo","quick":true}'
  wfis "a quick change that is not small stops" '"verdict":"QUICK_NOT_SMALL","labels":["developer-quick"]' '{"task":"fix a typo","quick":true}' not-small
  wfis "the quick reviewer leaves earlier uncommitted changes out" 'Other uncommitted changes in the working tree predate this run' '{"task":"fix a typo","quick":true}'
  wfis "the quick path takes no change folder" 'quick takes no stage and no changeDir' '{"task":"x","quick":true,"changeDir":"changes/a"}'
  wfis "the light path skips the plan and the design" '"verdict":"APPROVED","labels":["developer-light","tester-r1","reviewer-r1"]' '{"task":"fix the total","light":true}'
  wfis "a light change that is not small stops" '"verdict":"LIGHT_NOT_SMALL","labels":["developer-light"]' '{"task":"fix the total","light":true}' not-small
  wfis "the light tester and reviewer are told there is no plan" 'none were written (light path). The request is the only criterion.' '{"task":"fix the total","light":true}'
  wfis "the light path takes no change folder" 'light takes no quick, no stage, and no changeDir' '{"task":"x","light":true,"changeDir":"changes/a"}'
  wfis "light and quick together are refused" 'light takes no quick' '{"task":"x","light":true,"quick":true}'
  out=$(wf '{"task":"x","stage":"build","changeDir":"changes/add-discount"}')
  printf '%s' "$out" | grep -qE 'undefined|:\\nnull' && no "stage build leaves no empty plan or design in a prompt" || yes "stage build leaves no empty plan or design in a prompt"
fi

echo "## /pipeline chooses a path in every setup"
for s in standard-branch spec-only; do
  f="$TMP/$s/.claude/commands/pipeline.md"
  grep -q -- '--quick | --light | --full' "$f" && grep -q '"light": true\|light: true' "$f" && grep -q 'LIGHT_NOT_SMALL' "$f" && yes "/pipeline names the three paths: $s" || no "/pipeline names the three paths: $s"
done
grep -q '^\*\*Light\*\*' "$TMP/spec-only/.claude/skills/process-spec/SKILL.md" && yes "process-spec has the light criteria" || no "process-spec has the light criteria"

# --- upgrade notes ---------------------------------------------------------------------

echo "## upgrade notes"
UP="$KIT/skills/setup/upgrades"
VER=$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['version'])" "$KIT/.claude-plugin/plugin.json")
[ -f "$UP/$VER.md" ] && yes "version $VER has an upgrade note" || no "version $VER has an upgrade note (write skills/setup/upgrades/$VER.md)"
for note in "$UP"/[0-9]*.md; do
  v=$(basename "$note" .md)
  head -1 "$note" | grep -qx "# $v" && grep -q '^From: [0-9]' "$note" && grep -q '^## Changes to generated files$' "$note" && grep -q '^## Needs the code$' "$note" \
    && yes "note $v has its headings" || no "note $v has its headings"
  missing=$(grep -E '^Template: ' "$note" | grep -oE '`[^`]+`' | tr -d '`' | while read -r t; do [ -e "$KIT/skills/setup/$t" ] || echo "$t"; done)
  [ -z "$missing" ] && yes "note $v names templates that exist" || no "note $v names templates that exist" "$missing"
done

# --- drift.sh --------------------------------------------------------------------------

echo "## drift.sh: what changed since the recorded commit"
DRIFT="$KIT/skills/setup/scripts/drift.sh"
D="$TMP/drift"; mkdir -p "$D/lib/core" "$D/lib/ui" "$D/.claude/.agent"; cd "$D"
drift_is() { # name, expected text
  local out; out=$(bash "$DRIFT" 2>&1)
  if printf '%s\n' "$out" | grep -qF -- "$2"; then yes "$1"; else no "$1 (expected: $2)" "$out"; fi
}
drift_is "without a kit record the answer is a full read" "RESULT: FULL — no .claude/kit.json"
echo '{"kit": "0.5.0", "commit": "abc1234"}' > .claude/kit.json
drift_is "outside git the answer is a full read" "RESULT: FULL — not a git repository"
git init -q . && git config user.email t@example.com && git config user.name t
echo a > lib/core/db.dart; echo b > lib/ui/home.dart; echo 'name: x' > pubspec.yaml; echo '# x' > README.md
git add -A && git commit -qm init
drift_is "a commit git does not have is a full read" "RESULT: FULL — commit abc1234 is not in this repository"
printf '{\n  "kit": "0.5.0",\n  "commit": "%s"\n}\n' "$(git rev-parse --short HEAD)" > .claude/kit.json
printf '# Architecture\nSee [db](../../lib/core/db.dart#L3) and [ui](../../lib/ui/).\n' > .claude/.agent/architecture.md
printf '# Overview\n[readme](../../README.md) and [site](https://example.com/lib/core/db.dart)\n' > .claude/.agent/overview.md
printf '# x\n[manifest](pubspec.yaml)\n' > CLAUDE.md
drift_is "nothing changed: the setup's own files do not count" "RESULT: CURRENT"
echo c >> lib/core/db.dart; git rm -q lib/ui/home.dart; mkdir server; echo x > server/main.go
drift_is "a doc is listed with the changed files it links to" "- .claude/.agent/architecture.md: lib/core/db.dart, lib/ui/home.dart"
drift_is "a doc whose evidence did not change is not reread" "- .claude/.agent/overview.md"
out=$(bash "$DRIFT" 2>&1 | sed -n '/^## Docs to recheck/,/^## Docs with no/p')
printf '%s\n' "$out" | grep -q 'overview.md' && no "a web link is not a file" "$out" || yes "a web link is not a file"
drift_is "a new top-level folder is reported" "- server/"
out=$(bash "$DRIFT" 2>&1 | sed -n '/^## Gate inputs changed/,/^## Changed areas/p')
printf '%s\n' "$out" | grep -qx -- '- none' && yes "an unchanged manifest leaves the baseline alone" || no "an unchanged manifest leaves the baseline alone" "$out"
echo 'version: 2' >> pubspec.yaml
drift_is "a changed manifest asks for a new baseline" "- pubspec.yaml"
drift_is "changes give a partial read" "RESULT: PARTIAL"
cd "$KIT"

# --- the protect hook ------------------------------------------------------------------

echo "## protect-files.sh blocks protected paths, also in another worktree"
H="$TMP/hookrepo"; mkdir -p "$H" && cd "$H" && git init -q -b main . && git config user.email a@example.com && git config user.name "Dev One"
mkdir -p .claude/hooks supabase/migrations lib
cp "$KIT"/skills/setup/templates/hooks/*.sh .claude/hooks/
printf 'supabase/migrations/2024*.sql\npubspec.lock\n' > .claude/hooks/protected-paths.txt
echo 'select 1;' > supabase/migrations/20240101000000_init.sql
git add -A && git commit -q -m init
git worktree add -q "$TMP/hook-wt-outside" -b wt-a
git worktree add -q .claude/worktrees/inside -b wt-b
hook() { # file path -> exit status of the hook
  printf '{"tool_input":{"file_path":"%s"}}' "$1" | CLAUDE_PROJECT_DIR="$H" bash "$H/.claude/hooks/protect-files.sh" 2>/dev/null; echo $?
}
blocked() { [ "$(hook "$2")" = 2 ] && yes "blocked: $1" || no "should be blocked: $1"; }
allowed() { [ "$(hook "$2")" = 0 ] && yes "allowed: $1" || no "should be allowed: $1"; }
blocked "applied migration in the main checkout" "$H/supabase/migrations/20240101000000_init.sql"
blocked "new file matching a protected glob" "$H/supabase/migrations/20241231000000_new.sql"
blocked "the same file in a worktree outside the project" "$TMP/hook-wt-outside/supabase/migrations/20240101000000_init.sql"
blocked "the same file in a worktree inside .claude/" "$H/.claude/worktrees/inside/supabase/migrations/20240101000000_init.sql"
blocked "protected file at the root" "$H/pubspec.lock"
allowed "a migration from another year" "$H/supabase/migrations/20260101000000_new.sql"
allowed "ordinary source file" "$H/lib/main.dart"
allowed "new file in a folder that does not exist yet" "$H/lib/new/deep/file.dart"
# Without git, and reached through a symlink: the path is spelled differently from the root.
N="$TMP/hook-nogit"; mkdir -p "$N/.claude/hooks" && cp "$KIT"/skills/setup/templates/hooks/*.sh "$N/.claude/hooks/" && echo '.env' > "$N/.claude/hooks/protected-paths.txt" && ln -s "$N" "$TMP/hook-link"
r=$(printf '{"tool_input":{"file_path":"%s"}}' "$TMP/hook-link/.env" | CLAUDE_PROJECT_DIR="$N" bash "$N/.claude/hooks/protect-files.sh" 2>/dev/null; echo $?)
[ "$r" = 2 ] && yes "blocked: protected file reached through a symlink, no git" || no "should be blocked: protected file reached through a symlink, no git"

# Paths spelled in other ways must not get past the hook.
touch "$H/pubspec.lock"; ln -s pubspec.lock "$H/alias.lock"
printf '  .env  \n**/*.g.dart\n' >> "$H/.claude/hooks/protected-paths.txt"
blocked "\"..\" through a folder that does not exist" "$H/nope/../pubspec.lock"
blocked "a relative path" "pubspec.lock"
blocked "a doubled slash" "$H//pubspec.lock"
blocked "another letter case" "$H/PUBSPEC.LOCK"
blocked "a symlink to a protected file" "$H/alias.lock"
blocked "a pattern written with spaces around it" "$H/.env"
blocked "a **/ pattern at the root" "$H/foo.g.dart"
blocked "a **/ pattern in a subfolder" "$H/lib/a/foo.g.dart"
allowed "a file whose name only contains a protected name" "$H/lib/pubspec.lock.md"
# The project is a subfolder of a larger repository.
M="$TMP/hook-mono"; mkdir -p "$M/apps/web/.claude/hooks" && (cd "$M" && git init -q -b main .) && cp "$KIT"/skills/setup/templates/hooks/*.sh "$M/apps/web/.claude/hooks/" && echo 'package-lock.json' > "$M/apps/web/.claude/hooks/protected-paths.txt"
r=$(printf '{"tool_input":{"file_path":"%s"}}' "$M/apps/web/package-lock.json" | CLAUDE_PROJECT_DIR="$M/apps/web" bash "$M/apps/web/.claude/hooks/protect-files.sh" 2>/dev/null; echo $?)
[ "$r" = 2 ] && yes "blocked: protected file when the project is a subfolder of a larger repository" || no "should be blocked: protected file when the project is a subfolder of a larger repository"

# --- detect.sh on small repositories ---------------------------------------------------

repo() { # name: creates an empty git repository and enters it
  mkdir -p "$TMP/$1" && cd "$TMP/$1" && git init -q -b main . && git config user.email a@example.com && git config user.name "Dev One"
}
commit() { git commit -q --allow-empty -m "$1"; }
scan() { bash "$DETECT" 2>&1; }
has()  { if printf '%s\n' "$OUT" | grep -qF -- "$2"; then yes "$1"; else no "$1 (expected: $2)" "$(printf '%s\n' "$OUT" | grep -iE "${3:-xxxxxxxx}")"; fi; }
hasnt() { if printf '%s\n' "$OUT" | grep -qF -- "$2"; then no "$1 (unexpected: $2)"; else yes "$1"; fi; }

echo "## detect.sh: git history"
repo r-git
commit "feat: first"
commit "Merge pull request #1 from x/y"
commit "Merge pull request #2 from x/z"
commit "fix: total rounding (#1928)"
commit "fix: stock sync (#1930)"
commit "feat: receipts (#1931)"
commit "Merge branch 'feature/a'"
git -c user.email=other@example.com commit -q --allow-empty -m "chore: same person, second email"
git -c user.name="Claude" -c user.email=noreply@example.com commit -q --allow-empty -m "chore: automated"
OUT=$(scan); code=$?
[ "$code" -eq 0 ] && yes "exit status 0 on a successful scan" || no "exit status 0 on a successful scan (got $code)"
has "PR merges are counted on their own" "'Merge pull request #N' commits (last 200): 2" "Merge pull"
has "(#N) endings are counted apart from PR merges" "(last 200; a squash-merged PR or a ticket number — check against the Tickets section): 3" "ending in"
has "local branch merges are counted" "'Merge branch ...' (last 200): 1" "local branch"
has "one person with two emails is one author; automation is separate" "human commit authors by name (last 200): 1; automated authors: 1" "authors"
git checkout -q -b wt/t2101 && commit "fix: on a ticket branch" && git checkout -q main && git merge -q --no-ff -m "Merge branch 'wt/t2101'" wt/t2101 && git branch -q -D wt/t2101
OUT=$(scan)
has "a merged, deleted ticket branch is still seen" "branch names with a ticket code (live and merged): 1 — for example: wt/t2101" "ticket code"
has "merged branch prefixes are listed" "merged branch name prefixes (from merge subjects): wt/ (1)" "prefixes"
has "a repo with nothing to release says so" "- none found" "none"
has "no .claude folder is a fresh setup" "no .claude/ folder (fresh setup)" "claude"
hasnt "a repo without specs/ or changes/ has no spec folders line" "spec folders"
mkdir -p specs/cart changes/add-discount changes/archive/2026-01-01-old && echo '# Cart' > specs/cart/spec.md
OUT=$(scan)
has "a project's own specs/ and changes/ are reported" "- spec folders: specs/ (1 spec.md files) changes/ (1 active, 1 archived) (see the spec module)" "spec folders"
echo 'See the process-spec skill.' > specs/README.md
OUT=$(scan)
has "folders the kit made are told apart" "specs/ (1 spec.md files, made by this kit)" "spec folders"

echo "## detect.sh: tests, data libraries, existing setup"
repo r-flutter
mkdir -p lib test/unit integration_test .claude supabase/migrations
cat > pubspec.yaml <<'EOF'
name: mock
dependencies:
  archive: ^3.0.0
  supabase_flutter: ^2.0.0
  # drift: was replaced
EOF
echo 'void main() {}' > lib/main.dart
echo '// whenever the perpanjangan runs' > lib/note.dart
echo 'void main() {}' > test/unit/a_test.dart
echo 'void main() {}' > test/unit/b_test.dart
echo 'void main() {}' > integration_test/app_test.dart
echo 'select 1;' > supabase/migrations/20260101000000_init.sql
echo 'select 1;' > test/seed_test.sql
echo '{}' > .claude/launch.json
echo 'SECRET=x' > .env
git add -A && commit "feat: app"
OUT=$(scan)
has "test files are counted by code extension only" "- test files: 3" "test files"
has "unit count is not reduced twice" "- unit and component: 2 test files" "unit and"
has "Flutter integration_test files are end-to-end, not integration" "- end-to-end: 1 test files" "end-to-end"
has "integration count excludes them" "- integration: 0 test files" "integration:"
hasnt "\"archive\" is not read as the hive library" "hive"
hasnt "a library named only in a comment is not listed" "drift"
has "supabase migrations are found" "supabase migrations: ./supabase/migrations/ (1 files" "supabase"
has "a .claude folder without agents, skills, or commands is a fresh setup" "treat as a fresh setup" "claude"
has "a tracked .env is flagged" "TRACKED IN GIT" "env"
hasnt "the value inside .env is never printed" "SECRET=x"
has "\"whenever\" and \"perpanjangan\" are not invariant markers" "- 0 lines (text" "lines"

echo "## detect.sh: ticket evidence and folders without git"
repo r-tickets
commit "feat: start"
for i in 1 2 3 4 5; do git commit -q --allow-empty -m "docs(DEC-$i): record a decision" -m "Refs: https://trello.com/c/abc$i/1-card"; done
commit "Merge pull request #7 from someone/feat/new-thing"
OUT=$(scan)
has "tracker links in commit bodies are counted" "tracker links in commit bodies: trello.com 5" "tracker links"
has "a KEY code comes with the warning about ids defined in docs" "is not a ticket)" "KEY-123"
has "branch prefixes are read from PR merges too" "merged branch name prefixes (from merge subjects): feat/ (1)" "prefixes"
mkdir -p "$TMP/r-nogit/src" && cd "$TMP/r-nogit"
printf '{\n  "name": "tool",\n  "dependencies": { "@modelcontextprotocol/sdk": "^1.0.0" }\n}\n' > package.json
echo 'export {}' > src/index.mjs; echo 'junk' > src/._index.mjs; echo '.env' > .gitignore
OUT=$(GIT_CEILING_DIRECTORIES="$TMP" scan); code=$?
[ "$code" -eq 0 ] && yes "a folder without git scans with exit status 0" || no "a folder without git scans with exit status 0"
has "a folder without git is named as such" "not a git repository: no branch, no commit, no history" "git"
has "the Tickets section still exists without git" "no git history to read ticket codes from" "ticket"
hasnt "nothing is claimed about .gitignore without git" ".env ignored by git"
has ".mjs is source and macOS metadata files are not" "- source files: 1" "source files"

echo "## detect.sh: other stacks"
repo r-godot
printf 'config/name="Mock"\nconfig/features=PackedStringArray("4.7")\n' > project.godot
mkdir -p scripts tests/unit tests/integration addons/gut .specify
echo 'extends Node' > scripts/player.gd
echo 'extends Node' > addons/gut/plugin.gd
echo 'extends GutTest' > tests/unit/test_player.gd
echo 'extends GutTest' > tests/integration/test_save.gd
git add -A && commit "feat: game"
OUT=$(scan)
has "a Godot project is recognised by its manifest" "- project.godot" "godot"
has "GDScript counts as source, addons excluded" "- source files: 1" "source files"
has "GDScript tests are counted by level" "- unit and component: 1 test files (by extension: gd 1" "unit and"
has "a workflow framework folder is reported" "workflow framework folders: .specify/" "workflow"
repo r-astro
mkdir -p site/src/pages site/.astro
printf '{\n  "name": "site",\n  "dependencies": {\n    "astro": "^6.0.0"\n  }\n}\n' > site/package.json
echo '<h1>x</h1>' > site/src/pages/index.astro
echo 'export {}' > site/.astro/content.d.ts
git add -A && commit "feat: site"
OUT=$(scan)
has "the app root is found in a subfolder" "primary app root: site/" "app root"
has "Astro is listed as a dependency of interest" '"astro": "^6.0.0"' "astro"
has ".astro pages count as source, generated .astro/ does not" "- source files: 1" "source files"

echo "## detect.sh: empty repository and Firestore in code"
repo r-web
cat > package.json <<'EOF'
{
  "name": "mock",
  "version": "1.2.3",
  "dependencies": { "firebase": "^11.0.0", "react": "^19.0.0" },
  "scripts": { "build": "vite build" }
}
EOF
mkdir -p .github/workflows
cat > .github/workflows/deploy.yml <<'EOF'
on:
  push:
    branches: [main]
jobs:
  deploy:
    steps:
      - uses: FirebaseExtended/action-hosting-deploy@v0
EOF
mkdir -p src && echo "import { getFirestore } from 'firebase/firestore'" > src/db.ts
echo '{ "hosting": {} }' > firebase.json
git add -A && commit "feat: web"
OUT=$(scan)
has "no test files is stated" "- no test files found" "test"
has "a repo without tests is tier lite" "suggested tier: lite" "tier"
has "Firestore used in code is reported" "Firestore or Realtime Database used in code: 1 files" "Firestore"
has "the package.json version is listed under release signals" "- ./package.json:3: \"version\": \"1.2.3\"" "version"
has "a deploy done by CI is listed under release signals" "- deploy in CI:" "deploy"
has "firebase.json alone is not called a database" "not by itself a database" "firebase.json"

echo "## detect.sh: secrets in scripts, env files, release scripts"
repo r-secrets
cat > package.json <<'EOF'
{
  "name": "x",
  "scripts": {
    "deploy": "VERCEL_TOKEN=tok_abc123 vercel deploy",
    "maps": "sentry-cli --auth-token sntrys_abc123 upload"
  }
}
EOF
mkdir -p tools src "my app" prisma && echo 'echo release' > tools/release.sh && echo "export const a = 1" > "src/it's.ts"
printf 'generator client {\n  provider = "prisma-client-js"\n}\ndatasource db {\n  provider = "postgresql"\n}\n' > prisma/schema.prisma
echo 'A=1' > .env.production; echo 'A=' > .env.example; echo 'A=1' > .env; echo '/.env' > .gitignore
echo '{}' > app-firebase-adminsdk-abc.json
mkdir -p test/ci db/tests .claude/skills/real .claude/skills/broken
echo "void main() { expectMatchesTextGolden('a'); }" > test/ci/two_device_e2e_static_test.dart
echo 'select 1;' > db/tests/rls_test.sql
printf -- '---\nname: real\ndescription: x\n---\n' > .claude/skills/real/SKILL.md
git add -A && commit "feat: tool"
OUT=$(scan)
hasnt "a token in a package.json script is not printed" "tok_abc123"
hasnt "a token passed as a flag is not printed" "sntrys_abc123"
has "the script itself is still listed" "VERCEL_TOKEN=<redacted> vercel deploy" "deploy"
has "a tracked .env.production is flagged" ".env.production" "TRACKED"
hasnt "a tracked .env.example is not flagged" "TRACKED IN GIT (values not read; ask the user whether this is intended): .env.example"
has "/.env in .gitignore counts as ignored" "- .env ignored by git: yes" "ignored"
has "each env file is reported on its own" "- .env.production ignored by git: NO" "ignored"
has "a tracked admin SDK key file is flagged" "app-firebase-adminsdk-abc.json" "TRACKED"
has "\"e2e\" inside a longer test name is not end-to-end" "- end-to-end: 0 test files" "end-to-end"
has "a project's own golden helper is counted" "- golden or snapshot: 1 files" "golden"
has "SQL test files are reported" "- SQL test files: 1" "SQL"
has "a skills entry without SKILL.md is not listed as a skill" "without a SKILL.md (not skills; a broken link?): broken" "skills"
has "a release script in tools/ is listed" "- script: tools/release.sh" "script"
has "a file name with an apostrophe does not empty the list" "it's.ts" "Largest"
has "the Prisma provider is read from the datasource block" "postgresql" "prisma"

echo
echo "$pass passed, $failed failed"
[ "$failed" -eq 0 ]
