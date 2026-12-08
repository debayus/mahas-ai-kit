#!/usr/bin/env bash
# Says what changed in the code since the setup was generated or last updated, and which
# generated docs point at the changed files. Update mode reads only those docs again.
# Run from the repository root: drift.sh [extra doc folder ...]
set -u
REC=.claude/kit.json
sec() { echo; echo "## $1"; }
full() { echo "RESULT: FULL — $1. Read the code as Step 2 of SKILL.md says."; exit 0; }

[ -f "$REC" ] || full "no .claude/kit.json"
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || full "not a git repository"
commit=$(grep -oE '"commit": *"[0-9a-fA-F]{4,40}"' "$REC" | head -1 | sed -E 's/.*"([0-9a-fA-F]+)"$/\1/')
[ -n "$commit" ] || full "the kit record has no commit"
git cat-file -e "$commit^{commit}" 2>/dev/null || full "commit $commit is not in this repository (rebased or a shallow clone)"

# Everything that differs from the recorded commit, uncommitted work included. The setup's
# own files are left out: they are what is being checked, not evidence.
CHANGED=$(git diff --name-status "$commit" -- . ':!.claude' ':!CLAUDE.md' 2>/dev/null | awk -F'\t' '{print $1 "\t" $NF}')
NEW=$(git ls-files --others --exclude-standard -- . ':!.claude' ':!CLAUDE.md' 2>/dev/null)
ALL=$( { printf '%s\n' "$CHANGED" | cut -f2; printf '%s\n' "$NEW"; } | grep . | sort -u)
n=$(printf '%s\n' "$ALL" | grep -c .)
echo "# Drift since $commit"
echo "- commits since: $(git rev-list --count "$commit"..HEAD 2>/dev/null || echo unknown)"
echo "- files changed: $n (deleted: $(printf '%s\n' "$CHANGED" | grep -c '^D'))"

norm() { # collapse ./ and a/../ in a path
  local IFS=/ p; local out=()
  for p in $1; do
    case "$p" in ''|.) ;; ..) [ ${#out[@]} -gt 0 ] && unset "out[$(( ${#out[@]} - 1 ))]" ;; *) out+=("$p") ;; esac
  done
  echo "${out[*]-}"
}
hits() { # the changed files a doc links to, comma separated
  local doc=$1 dir link target found=""
  dir=$(dirname "$doc")
  while IFS= read -r link; do
    case "$link" in ''|http:*|https:*|mailto:*|'#'*) continue ;; esac
    link=${link%%#*}; link=${link%%:[0-9]*}
    case "$link" in /*) target=$(norm "$link") ;; *) target=$(norm "$dir/$link") ;; esac
    [ -n "$target" ] || continue
    while IFS= read -r f; do
      case "$f" in "$target"|"$target"/*) case ",$found," in *",$f,"*) ;; *) found="$found,$f" ;; esac ;; esac
    done <<< "$ALL"
  done < <(grep -oE '\]\([^) ]+\)' "$doc" 2>/dev/null | sed -E 's/^\]\(//; s/\)$//')
  echo "${found#,}"
}

DOCS=$( { ls CLAUDE.md .claude/.agent/*.md .claude/skills/*/SKILL.md .claude/agents/*.md 2>/dev/null
          for d in "$@"; do find "$d" -name '*.md' -not -name '._*' 2>/dev/null; done; } | sort -u)
recheck=""; same=""
while IFS= read -r doc; do
  [ -n "$doc" ] || continue
  h=$(hits "$doc")
  if [ -n "$h" ]; then recheck="$recheck- $doc: $(printf '%s' "$h" | tr ',' '\n' | head -8 | paste -sd, - | sed 's/,/, /g')"$'\n'
  else same="$same- $doc"$'\n'; fi
done <<< "$DOCS"

sec "Docs to recheck (they link to a changed file)"
[ -n "$recheck" ] && printf '%s' "$recheck" || echo "- none"
sec "Docs with no changed evidence (do not read them again)"
[ -n "$same" ] && printf '%s' "$same" || echo "- none"

# Files that decide the analyze, format, and test commands: a change here means the baseline is stale.
sec "Gate inputs changed (run the analyze and test baseline again)"
gate=$(printf '%s\n' "$ALL" | grep -E '(^|/)(pubspec\.yaml|package\.json|pyproject\.toml|requirements\.txt|go\.mod|Cargo\.toml|composer\.json|Gemfile|build\.gradle(\.kts)?|pom\.xml|Package\.swift|project\.godot|Makefile|analysis_options\.yaml|tsconfig[^/]*\.json|\.eslintrc[^/]*|eslint\.config\.[a-z]+|ruff\.toml|gdlintrc)$|^\.github/workflows/')
[ -n "$gate" ] && printf '%s\n' "$gate" | sed 's/^/- /' || echo "- none"

sec "Changed areas (files per folder)"
if [ "$n" -gt 0 ]; then
  printf '%s\n' "$ALL" | awk -F/ '{ if (NF==1) k="(root)"; else if (NF==2) k=$1"/"; else k=$1"/"$2"/"; c[k]++ } END { for (k in c) print c[k] "\t" k }' | sort -rn | head -12 | awk -F'\t' '{print "- " $2 ": " $1}'
else echo "- none"; fi

sec "New top-level folders"
newtop=$( { printf '%s\n' "$CHANGED" | grep '^A' | cut -f2; printf '%s\n' "$NEW"; } | grep / | cut -d/ -f1 | sort -u | while read -r d; do
  [ -n "$d" ] && [ -z "$(git ls-tree -d --name-only "$commit" -- "$d" 2>/dev/null)" ] && echo "- $d/"; done)
[ -n "$newtop" ] && printf '%s\n' "$newtop" || echo "- none"

echo
if [ -z "$recheck" ] && [ -z "$gate" ] && [ -z "$newtop" ]; then echo "RESULT: CURRENT — no generated doc points at a changed file."
else echo "RESULT: PARTIAL — read only what is listed above."; fi
