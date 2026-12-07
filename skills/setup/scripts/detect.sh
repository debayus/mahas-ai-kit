#!/usr/bin/env bash
# Deterministic repository scan. Prints a compact report for the setup skill.
# Read-only. Run from the repository root.
set -u
PRUNE='-name .git -o -name .claude -o -name node_modules -o -name build -o -name dist -o -name .dart_tool -o -name Pods -o -name .gradle -o -name vendor -o -name target -o -name .next -o -name coverage -o -name .venv -o -name venv -o -name __pycache__ -o -name .idea -o -name .symlinks -o -name ephemeral -o -path ./functions/lib -o -name .astro -o -name .svelte-kit -o -name .nuxt -o -name .output -o -name .turbo -o -name .godot'
# Godot keeps third-party plugins in addons/.
[ -f project.godot ] && PRUNE="$PRUNE -o -path ./addons"
# ._* files are macOS metadata written on some drives, never source.
ff() { find . \( $PRUNE \) -prune -o -type f ! -name '._*' "$@" -print 2>/dev/null; }
GIT=0; git rev-parse --git-dir >/dev/null 2>&1 && GIT=1
sec() { printf '\n## %s\n' "$1"; }
CODE_EXT="-name *.dart -o -name *.ts -o -name *.tsx -o -name *.js -o -name *.jsx -o -name *.mjs -o -name *.cjs -o -name *.py -o -name *.go -o -name *.rs -o -name *.kt -o -name *.swift -o -name *.php -o -name *.gd -o -name *.cs -o -name *.java -o -name *.rb -o -name *.vue -o -name *.svelte -o -name *.astro"
MANIFESTS='pubspec.yaml package.json pyproject.toml requirements.txt go.mod Cargo.toml composer.json Gemfile build.gradle build.gradle.kts pom.xml Package.swift project.godot'

echo "# Repo scan: $(basename "$(pwd)")"

sec "Manifests"
ROOT_HAS=0
for m in $MANIFESTS; do [ -e "$m" ] && { echo "- $m"; ROOT_HAS=1; }; done
for m in *.sln *.csproj; do [ -e "$m" ] && { echo "- $m"; ROOT_HAS=1; }; done
for m in Makefile melos.yaml firebase.json export_presets.cfg; do [ -e "$m" ] && echo "- $m"; done
lk=""; for m in package-lock.json pnpm-lock.yaml yarn.lock bun.lockb bun.lock pubspec.lock poetry.lock uv.lock Pipfile.lock go.sum Cargo.lock composer.lock Gemfile.lock; do [ -e "$m" ] && lk="$lk $m"; done
[ -n "$lk" ] && echo "- lockfiles:$lk"
[ -d supabase ] && echo "- supabase/ ($(ls supabase/migrations 2>/dev/null | grep -c '\.sql$') migrations)"
[ -d functions ] && echo "- functions/"

# App root = the folder that holds the main manifest. It is not always the repo root.
# Values that follow a secret-looking name are never printed (scripts and CI lines may hold them).
redact() { sed -E 's/([A-Za-z0-9_]*(TOKEN|SECRET|KEY|PASSWORD|PASSWD|AUTH|token|secret|key|password|passwd|auth)[A-Za-z0-9_]*=)[^ "]+/\1<redacted>/g; s/(--?[A-Za-z-]*(token|secret|key|password|passwd|auth)[A-Za-z-]*[ =])[^ "]+/\1<redacted>/g'; }

sec "App root"
NESTED=$(find . -maxdepth 3 \( $PRUNE -o -name android -o -name ios -o -name macos -o -name linux -o -name windows \) -prune -o -type f \( -name pubspec.yaml -o -name package.json -o -name pyproject.toml -o -name go.mod -o -name Cargo.toml \) -print 2>/dev/null | sed 's|^\./||' | grep / | sort | head -12)
APP=.
if [ "$ROOT_HAS" -eq 0 ] && [ -n "$NESTED" ]; then
  best=-1
  while IFS= read -r m; do
    d=$(dirname "$m")
    # shellcheck disable=SC2086
    n=$(set -f; find "$d" \( $PRUNE \) -prune -o -type f \( $CODE_EXT \) -print 2>/dev/null | wc -l | tr -d ' ')
    [ "$n" -gt "$best" ] && { best=$n; APP=$d; }
  done <<EOF
$NESTED
EOF
fi
if [ "$APP" = . ]; then
  [ "$ROOT_HAS" -eq 1 ] && echo "- primary app root: . (the repository root)" || echo "- no manifest found at the root or two levels below it"
else
  echo "- primary app root: $APP/ — the root has no manifest; run analyze, test, and build commands from $APP/"
fi
[ -n "$NESTED" ] && { echo "- nested manifests:"; echo "$NESTED" | sed 's/^/    /'; }

sec "Source files by extension (top 8, generated and vendored folders excluded)"
ff \( -name '*.dart' -o -name '*.ts' -o -name '*.tsx' -o -name '*.js' -o -name '*.jsx' -o -name '*.py' -o -name '*.go' -o -name '*.rs' -o -name '*.kt' -o -name '*.swift' -o -name '*.java' -o -name '*.php' -o -name '*.rb' -o -name '*.vue' -o -name '*.svelte' -o -name '*.astro' -o -name '*.gd' -o -name '*.cs' -o -name '*.sql' \) \
  | sed 's/.*\.//' | sort | uniq -c | sort -rn | head -8

sec "Size"
# shellcheck disable=SC2086
SRC=$(set -f; ff \( $CODE_EXT \) | grep -vE '(^|/)(test|tests|__tests__|integration_test|spec)/|_test\.|\.test\.|\.spec\.|(^|/)test_[^/]*$|\.g\.dart$|\.freezed\.dart$|\.d\.ts$' | wc -l | tr -d ' ')
TEXT='\.(dart|ts|tsx|js|jsx|mjs|py|go|rs|kt|swift|php|rb|gd|cs|java)$'
TST=$(ff \( -name '*_test.*' -o -name '*.test.*' -o -name '*.spec.*' -o -name 'test_*.py' -o -name 'test_*.gd' \) | grep -cE "$TEXT")
echo "- source files: $SRC"
echo "- test files: $TST"
if   [ "$SRC" -lt 40 ] || [ "$TST" -eq 0 ]; then echo "- suggested tier: lite (add single pieces from a higher tier if the code has shared data or several roles)"
elif [ "$SRC" -gt 300 ]; then echo "- suggested tier: full"
else echo "- suggested tier: standard (full if persistent data with migrations/sync or multiple roles)"; fi

sec "Top-level folders"
ls -d */ 2>/dev/null | grep -vE '^(node_modules|dist|build|coverage)/$' | tr '\n' ' '; echo

sec "Largest source files"
(set -f; ff \( $CODE_EXT \)) | grep -vE '(^|/)(test|tests|__tests__|integration_test|spec)/|_test\.|\.test\.|\.spec\.|(^|/)test_[^/]*$|\.g\.dart$|\.freezed\.dart$|\.d\.ts$|\.min\.js$' | tr '\n' '\0' | xargs -0 wc -l 2>/dev/null | grep -vE ' total$|^ *0$' | sort -rn | head -5

sec "Dependencies of interest"
if [ -f "$APP/pubspec.yaml" ]; then
  grep -nE '^\s+(provider|flutter_bloc|bloc|flutter_riverpod|riverpod|get|mobx|signals|sqflite|drift|isar|hive|objectbox|supabase_flutter|cloud_firestore|firebase_[a-z_]+|sentry_flutter|dio|http|go_router|auto_route|freezed|json_serializable|flutter_secure_storage|shared_preferences|purchases_flutter|flutter_lints|very_good_analysis|mocktail|mockito|integration_test|golden_toolkit):' "$APP/pubspec.yaml" | sed 's/^/- /'
  grep -nE '^\s*(sdk|flutter):\s*["^>=0-9]' "$APP/pubspec.yaml" | head -3 | sed 's/^/- /'
fi
if [ -f "$APP/package.json" ]; then
  grep -nE '"(react|next|vue|nuxt|svelte|@sveltejs/kit|astro|@angular/core|vite|express|fastify|hono|nestjs|@nestjs/core|electron|tailwindcss|@modelcontextprotocol/sdk|@anthropic-ai/sdk|openai|zod|prisma|@prisma/client|drizzle-orm|typeorm|@supabase/supabase-js|firebase|firebase-admin|@sentry/[a-z-]+|jest|vitest|playwright|@playwright/test|cypress|eslint|prettier|typescript)"' "$APP/package.json" | sed 's/^/- /'
  echo "- scripts:"; sed -n '/"scripts"/,/}/p' "$APP/package.json" | head -25 | cut -c1-160 | redact
fi
for m in pyproject.toml requirements.txt; do
  [ -f "$APP/$m" ] && grep -niE '(django|fastapi|flask|starlette|sqlalchemy|alembic|celery|pydantic|sentry|pytest|ruff|black|mypy|pyright|gdtoolkit)' "$APP/$m" | head -12 | sed "s|^|- $m:|"
done
[ -f "$APP/go.mod" ] && { grep -nE '^go [0-9]' "$APP/go.mod" | sed 's/^/- go.mod:/'; grep -nE '(gin-gonic/gin|labstack/echo|gofiber/fiber|go-chi/chi|gorm\.io|jmoiron/sqlx|jackc/pgx|stretchr/testify|getsentry)' "$APP/go.mod" | head -10 | sed 's/^/- go.mod:/'; }
[ -f "$APP/Cargo.toml" ] && grep -nE '^(axum|actix-web|rocket|tokio|sqlx|diesel|serde|sentry)\b' "$APP/Cargo.toml" | head -10 | sed 's/^/- Cargo.toml:/'
if [ -f project.godot ]; then
  grep -nE '^config/(name|features)=' project.godot | cut -c1-120 | sed 's/^/- project.godot:/'
  [ -d addons ] && echo "- godot addons: $(ls addons | tr '\n' ' ')"
fi

sec "Quality gates"
for f in analysis_options.yaml .eslintrc .eslintrc.js .eslintrc.json eslint.config.js eslint.config.mjs .prettierrc .prettierrc.json tsconfig.json ruff.toml mypy.ini dart_test.yaml jest.config.js vitest.config.ts .pre-commit-config.yaml lefthook.yml gdlintrc .gdlintrc gdformatrc .golangci.yml .golangci.yaml rustfmt.toml clippy.toml pytest.ini tox.ini .editorconfig; do
  [ -e "$APP/$f" ] && echo "- ${APP#.}${APP:+/}$f" | sed 's|^- /|- |'
done
AO="$APP/analysis_options.yaml"
[ -f "$AO" ] && { grep -qE 'strict-(casts|inference|raw-types)' "$AO" && echo "- dart strict modes: on" || echo "- dart strict modes: off"; grep -q 'unawaited_futures' "$AO" && echo "- unawaited_futures: on" || echo "- unawaited_futures: off"; }
if [ -d .github/workflows ]; then
  for w in .github/workflows/*.y*ml; do
    [ -e "$w" ] || continue
    echo "- CI $w:"; grep -nE '^\s*-?\s*run:|^\s*-?\s*uses:.*(deploy|hosting|pages|vercel|netlify|upload-google-play|testflight)|^\s*branches:|channelId:' "$w" | head -14 | cut -c1-150 | redact | sed 's/^/    /'
  done
fi

sec "Tests"
for d in test tests __tests__ integration_test e2e spec; do [ -d "$APP/$d" ] && echo "- $APP/$d/ ($(find "$APP/$d" -type f ! -name '._*' ! -name '*.uid' ! -name '*.import' | wc -l | tr -d ' ') files)"; done
for d in test/helpers test/fakes test/mocks tests/fixtures tests/helpers; do [ -d "$APP/$d" ] && echo "- helpers: $APP/$d/"; done
[ "$TST" -eq 0 ] && echo "- no test files found"

# Evidence for the testing module: which test levels the repo already has. Counts are files.
sec "Test levels"
tg() { grep -rIlE "$1" "$APP" --include='*.dart' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.py' --include='*.go' --exclude-dir=node_modules --exclude-dir=build --exclude-dir=dist --exclude-dir=.dart_tool --exclude-dir=.next --exclude-dir=.venv --exclude-dir=venv --exclude-dir=Pods 2>/dev/null | wc -l | tr -d ' '; }
cnt() { wc -l | tr -d ' '; }
ALLT=$(cd "$APP" && ff \( -name '*_test.*' -o -name '*.test.*' -o -name '*.spec.*' -o -name 'test_*.py' -o -name 'test_*.gd' \) | grep -E "$TEXT")
E2EP='(^|/)(e2e[^/]*|end-to-end|end_to_end|playwright|cypress|integration_test)/|\.e2e\.|_e2e_test\.|_e2e\.(test|spec)\.'
E2EF=$(printf '%s\n' "$ALLT" | grep -cE "$E2EP")
INTEG=$(printf '%s\n' "$ALLT" | grep -vE "$E2EP" | grep -cE '(^|/)(integration|integration_tests|it)/|[._]integration[._]|_integration_test\.')
TOTAL=$(printf '%s\n' "$ALLT" | grep -c .)
byext=$(printf '%s\n' "$ALLT" | grep -vE "$E2EP" | grep -vE '(^|/)(integration|integration_tests|it)/|[._]integration[._]|_integration_test\.' | grep . | sed 's/.*\.//' | sort | uniq -c | sort -rn | awk '{printf "%s %s, ", $2, $1}' | sed 's/, $//')
echo "- unit and component: $((TOTAL - INTEG - E2EF)) test files${byext:+ (by extension: $byext — more than one language means more than one runner)}"
echo "- integration: $INTEG test files"
SQLT=$(cd "$APP" && ff \( -path '*/tests/*.sql' -o -path '*/test/*.sql' \) | wc -l | tr -d ' ')
[ "$SQLT" -gt 0 ] && echo "- SQL test files: $SQLT (database tests; not counted in the levels above, and they need a database to run)"
GOLD=$(tg 'matchesGoldenFile|[A-Za-z]+Golden[A-Za-z]*\(|toMatchSnapshot|toMatchInlineSnapshot|toMatchImageSnapshot|toHaveScreenshot|assert_match_snapshot')
GDIR=$(cd "$APP" && find . \( $PRUNE \) -prune -o -type d \( -name goldens -o -name __snapshots__ -o -name '__image_snapshots__' \) -print 2>/dev/null | cnt)
echo "- golden or snapshot: $GOLD files with assertions, $GDIR reference folders"
e2e=""
for f in playwright.config.ts playwright.config.js cypress.config.ts cypress.config.js .detoxrc.js .detoxrc.json wdio.conf.js; do [ -e "$APP/$f" ] && e2e="$e2e $f"; done
for d in .maestro maestro "$APP/.maestro" "$APP/maestro"; do [ -d "$d" ] && { e2e="$e2e $d/"; break; }; done
[ -f "$APP/pubspec.yaml" ] && grep -qE '^\s+patrol:' "$APP/pubspec.yaml" && e2e="$e2e patrol"
[ -d "$APP/integration_test" ] && e2e="$e2e integration_test/(Flutter, runs on a device — its files are counted here)"
echo "- end-to-end: $E2EF test files; tools:${e2e:- none}"
LOADF=$( { cd "$APP" && ff \( -name 'locustfile*.py' -o -name '*.jmx' -o -name '*.k6.js' -o -name 'artillery*.y*ml' \); } | cnt)
LOADK=$(tg "from ['\"]k6(/|['\"])|from locust import|import locust")
ldir=""; for d in load loadtest load-test load_tests k6 perf performance stress; do [ -d "$APP/$d" ] && ldir="$ldir $d/"; done
lcli=""; for c in k6 locust artillery jmeter; do command -v "$c" >/dev/null 2>&1 && lcli="$lcli $c"; done
echo "- load or stress: $((LOADF + LOADK)) script files; folders:${ldir:- none}; CLIs on this machine (not repo evidence):${lcli:- none}"
cov=""
for f in .nycrc .nycrc.json .coveragerc codecov.yml .codecov.yml coverage/lcov.info lcov.info; do [ -e "$APP/$f" ] && cov="$cov $f"; done
for f in "$APP/package.json" "$APP"/jest.config.* "$APP"/vitest.config.* "$APP/pyproject.toml" "$APP/pubspec.yaml"; do
  [ -f "$f" ] && grep -qE 'coverageThreshold|"coverage"|--coverage|pytest-cov|fail_under|@vitest/coverage|thresholds' "$f" && cov="$cov $(basename "$f")(coverage settings)"
done
ls .github/workflows/*.y*ml >/dev/null 2>&1 && grep -lE -- '--coverage|lcov|codecov|coverage report' .github/workflows/*.y*ml >/dev/null 2>&1 && cov="$cov CI"
echo "- coverage signals:${cov:- none}"

# Evidence for the database module. Names, counts, and paths only — never a connection string value.
sec "Database"
DBN=0
dbl() { echo "- $*"; DBN=$((DBN+1)); }
mig() { # label dir pattern
  [ -d "$2" ] || return 0
  n=$(find "$2" -type f -name "$3" 2>/dev/null | wc -l | tr -d ' ')
  [ "$n" -gt 0 ] && dbl "$1: $2/ ($n files, latest: $(find "$2" -type f -name "$3" 2>/dev/null | sort | tail -1 | sed 's|.*/||' | cut -c1-70))"
}
for r in . "$APP"; do
  mig "supabase migrations" "$r/supabase/migrations" '*.sql'
  [ -f "$r/supabase/config.toml" ] && dbl "supabase config: $r/supabase/config.toml"
  for f in firestore.rules firestore.indexes.json database.rules.json storage.rules; do [ -f "$r/$f" ] && dbl "firebase file: $r/$f"; done
  if [ -f "$r/prisma/schema.prisma" ]; then dbl "prisma schema: $r/prisma/schema.prisma ($(awk '/^datasource/{on=1} on && /provider/{print; exit}' "$r/prisma/schema.prisma" | tr -d ' ' | cut -c1-40))"; fi
  mig "prisma migrations" "$r/prisma/migrations" 'migration.sql'
  for f in drizzle.config.ts drizzle.config.js knexfile.js knexfile.ts ormconfig.json alembic.ini flyway.conf liquibase.properties; do [ -f "$r/$f" ] && dbl "migration tool config: $r/$f"; done
  for d in drizzle migrations db/migrate db/migration db/migrations database/migrations alembic/versions src/migrations Migrations sql; do
    mig "migrations folder" "$r/$d" '*.sql'; mig "migrations folder" "$r/$d" '*.py'; mig "migrations folder" "$r/$d" '*.cs'; mig "migrations folder" "$r/$d" '*.ts'; mig "migrations folder" "$r/$d" '*.rb'; mig "migrations folder" "$r/$d" '*.php'
  done
  [ "$APP" = . ] && break
done
DJ=$(cd "$APP" && ff -path '*/migrations/0*.py' | wc -l | tr -d ' '); [ "$DJ" -gt 0 ] && dbl "django-style migrations: $DJ files"
EF=$(cd "$APP" && ff -name '*.csproj' | tr '\n' '\0' | xargs -0 grep -lE 'EntityFrameworkCore|Microsoft\.Data\.SqlClient|System\.Data\.SqlClient|Npgsql|Dapper' 2>/dev/null | head -3 | tr '\n' ' '); [ -n "$EF" ] && dbl ".NET data access in: $EF"
CS=$(cd "$APP" && ff \( -name 'appsettings*.json' -o -name 'web.config' -o -name 'Web.config' \) | tr '\n' '\0' | xargs -0 grep -liE 'ConnectionStrings|<connectionStrings' 2>/dev/null | head -4 | tr '\n' ' '); [ -n "$CS" ] && dbl "connection strings declared in (values not read): $CS"
drv=""
for m in "$APP/pubspec.yaml" "$APP/package.json" "$APP/pyproject.toml" "$APP/requirements.txt" "$APP/go.mod" "$APP/Cargo.toml" "$APP/composer.json" "$APP/Gemfile"; do
  [ -f "$m" ] && drv="$drv $(grep -vE '^[[:space:]]*(#|//)' "$m" | grep -oE '(^|[^A-Za-z0-9_-])(supabase_flutter|firebase_core|@supabase/supabase-js|supabase|cloud_firestore|firebase_database|firebase-admin|firebase|sqflite|drift|isar|hive|objectbox|realm|"pg"|postgres|psycopg[0-9]?|asyncpg|pgx|"mssql"|tedious|pyodbc|pymssql|go-mssqldb|mysql2?|pymysql|mongoose|mongodb|pymongo|redis|sqlalchemy|typeorm|sequelize|drizzle-orm|@prisma/client|knex|gorm|sqlx|diesel|better-sqlite3|sqlite3)([^A-Za-z0-9_-]|$)' | sed -E 's/^[^A-Za-z@]+//; s/[^A-Za-z0-9]+$//' | sort -u | tr '\n' ' ')"
done
drv=$(echo $drv | tr ' ' '\n' | sort -u | tr '\n' ' ')
[ -n "${drv// /}" ] && dbl "data libraries in manifests: $drv"
FSU=$(tg "firebase/firestore|cloud_firestore|firebase-admin/firestore|firebase/database|firebase_database|getFirestore|FirebaseFirestore")
[ "$FSU" -gt 0 ] && dbl "Firestore or Realtime Database used in code: $FSU files"
for f in firebase.json .firebaserc; do [ -f "$f" ] && echo "- $f present (hosting or project config; not by itself a database)"; done
for e in .env.example .env.sample .env.template "$APP/.env.example" "$APP/.env.sample"; do
  [ "$APP" = . ] && case "$e" in ./*) continue ;; esac
  [ -f "$e" ] && { v=$(grep -oE '^[A-Z0-9_]*(DATABASE|DB_|SUPABASE|POSTGRES|PG|MSSQL|SQLSERVER|MYSQL|MONGO|FIREBASE|REDIS)[A-Z0-9_]*' "$e" | sort -u | head -10 | tr '\n' ' '); [ -n "$v" ] && dbl "env variable names in $e: $v"; }
done
if [ -f .mcp.json ] && command -v python3 >/dev/null 2>&1; then
  ms=$(python3 -c 'import json,re;print(", ".join(k for k in json.load(open(".mcp.json")).get("mcpServers",{}) if re.search("supabase|postgres|firebase|firestore|sql|mongo|db|database",k,re.I)))' 2>/dev/null)
  [ -n "$ms" ] && dbl "servers in .mcp.json that may reach a database: $ms (a firebase server counts only when Firestore or Realtime Database is used in code)"
fi
dcli=""; for c in supabase firebase psql sqlcmd mysql mongosh az; do command -v "$c" >/dev/null 2>&1 && dcli="$dcli $c"; done
echo "- database CLIs on this machine (not repo evidence):${dcli:- none}"
[ -f .claude/hooks/protected-paths.txt ] && echo "- protected paths already listed: $(grep -cvE '^\s*(#|$)' .claude/hooks/protected-paths.txt)"
[ "$DBN" -eq 0 ] && echo "- no database evidence found"

sec "Env and secret files (names only)"
for d in . "$APP"; do
  ls -a "$d" 2>/dev/null | grep -E '^\.env|key\.properties|service-account|adminsdk|\.jks$|\.keystore$' | sed "s|^|- $d/|"
  [ "$APP" = . ] && break
done
trk=$(git ls-files 2>/dev/null | grep -vE '\.(example|sample|template|dist)$' | grep -E '(^|/)(\.env(\.[A-Za-z0-9_.-]+)?|key\.properties|[^/]*service-account[^/]*\.json|[^/]*adminsdk[^/]*\.json|[^/]*\.jks|[^/]*\.keystore)$' | head -5 | tr '\n' ' ')
[ -n "$trk" ] && echo "- TRACKED IN GIT (values not read; ask the user whether this is intended): $trk"
if [ "$GIT" -eq 1 ]; then
  envs=$(ls -a 2>/dev/null | grep -E '^\.env' | grep -vE '\.(example|sample|template|dist)$')
  [ -n "$envs" ] || envs=.env
  printf '%s\n' "$envs" | while IFS= read -r e; do
    [ -e "$e" ] && what="$e" || what="$e (no such file yet)"
    git check-ignore -q --no-index "$e" 2>/dev/null && echo "- $what ignored by git: yes" || echo "- $what ignored by git: NO (check with the user before assuming this is a mistake)"
  done
  rules=$(grep -hE '^[^#]*\.env' .gitignore 2>/dev/null | head -4 | tr '\n' ' ')
  [ -n "$rules" ] && echo "- .gitignore rules that name env files: $rules"
fi

sec "Invariant markers in code (count)"
N=$(grep -rIiE '(^|[^A-Za-z])(NEVER|JANGAN|WAJIB|DO NOT|MUST NOT|HACK|WORKAROUND)([^A-Za-z]|$)' --exclude-dir=dist --include='*.dart' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' --include='*.py' --include='*.go' --include='*.rs' --include='*.kt' --include='*.swift' --include='*.php' --include='*.gd' --include='*.cs' --include='*.java' --exclude='*.min.js' --exclude='._*' --exclude-dir=addons --exclude-dir=.venv --exclude-dir=venv --exclude-dir=.godot --exclude-dir=__pycache__ --exclude-dir=vendor --exclude-dir=target --exclude-dir=node_modules --exclude-dir=build --exclude-dir=.dart_tool --exclude-dir=.claude . 2>/dev/null | wc -l | tr -d ' ')
echo "- $N lines (text inside prompts or messages can match too); list them with: grep -rnIiwE '(NEVER|JANGAN|WAJIB|DO NOT|MUST NOT|HACK|WORKAROUND)' <src dir> | head -40"

# Evidence for the optional operations pieces (deploy, crash triage). Names and paths only.
sec "Release and operations signals"
ops() {
[ -f "$APP/pubspec.yaml" ] && grep -m1 -nE '^version:' "$APP/pubspec.yaml" | sed "s|^|- $APP/pubspec.yaml:|"
if [ -d "$APP/android" ]; then
  [ -f "$APP/android/key.properties" ] && echo "- android: release signing file present ($APP/android/key.properties)" || echo "- android: folder present, no key.properties (no release signing found)"
  for g in "$APP/android/app/build.gradle.kts" "$APP/android/app/build.gradle"; do
    [ -f "$g" ] && { echo "- $g:"; grep -nE 'applicationId|key\.properties' "$g" | head -3 | cut -c1-140 | sed 's/^/    /'; }
  done
fi
if [ -d "$APP/ios" ]; then
  P="$APP/ios/Runner.xcodeproj/project.pbxproj"
  echo "- ios: folder present$([ -f "$P" ] && grep -m1 -oE 'PRODUCT_BUNDLE_IDENTIFIER = [^;]+' "$P" | sed 's/^/, /')"
fi
for d in fastlane "$APP/fastlane" "$APP/android/fastlane" "$APP/ios/fastlane"; do [ -d "$d" ] && echo "- fastlane folder: $d/"; done
if [ -d "$APP/android" ] || [ -d "$APP/ios" ]; then command -v fastlane >/dev/null 2>&1 && echo "- fastlane CLI: installed" || echo "- fastlane CLI: not installed"; fi
for m in "$APP/pubspec.yaml" "$APP/package.json" "$APP/pyproject.toml" "$APP/requirements.txt"; do
  [ -f "$m" ] && grep -nE 'firebase_crashlytics|sentry|bugsnag' "$m" | head -2 | cut -c1-120 | redact | sed "s|^|- crash SDK in $m:|"
done
if [ -f .mcp.json ] && command -v python3 >/dev/null 2>&1; then
  echo "- .mcp.json servers: $(python3 -c 'import json;print(", ".join(json.load(open(".mcp.json")).get("mcpServers",{}).keys()) or "none")' 2>/dev/null)"
fi
[ -f project.godot ] && grep -m1 -nE '^config/version=' project.godot | sed 's/^/- project.godot:/'
[ -f export_presets.cfg ] && echo "- godot export presets: $(grep -E '^(name|platform)=' export_presets.cfg | sed -E 's/^[a-z]+="?//; s/"$//' | paste -sd' ' - | cut -c1-160)"
for d in scripts tool tools ci tools/ci "$APP/scripts" "$APP/tool"; do
  [ -d "$d" ] && ls "$d" 2>/dev/null | grep -iE 'release|deploy|gate|build|check|lint|^ci' | grep -vE '\.(gd|uid|import)$' | head -6 | sed "s|^|- script: $d/|"
  [ "$APP" = . ] && [ "$d" = tools/ci ] && break
done
[ -f "$APP/package.json" ] && grep -m1 -nE '^\s*"version":' "$APP/package.json" | tr -s ' ' | sed "s|^|- $APP/package.json:|"
if [ -d .github/workflows ]; then
  grep -nE 'uses:.*(deploy|hosting|pages|vercel|netlify|upload-google-play|testflight)|(firebase|vercel|netlify|wrangler|flyctl|gcloud app) deploy' .github/workflows/*.y*ml 2>/dev/null | head -4 | cut -c1-170 | sed 's/^/- deploy in CI: /'
fi
}
OPS=$(ops)
[ -n "$OPS" ] && printf '%s\n' "$OPS" || echo "- none found"

sec "Existing Claude setup"
for f in CLAUDE.md AGENTS.md .mcp.json; do [ -e "$f" ] && echo "- $f ($(wc -l < "$f" | tr -d ' ') lines)"; done
if [ -d .claude ]; then
  for d in agents commands workflows hooks .agent; do [ -d ".claude/$d" ] && echo "- .claude/$d/: $(ls ".claude/$d" | tr '\n' ' ')"; done
  if [ -d .claude/skills ]; then
    sk=""; nosk=""
    for s in .claude/skills/*; do [ -e "$s" ] || continue
      if [ -f "$s/SKILL.md" ]; then sk="$sk$(basename "$s") "; else nosk="$nosk$(basename "$s") "; fi
    done
    echo "- .claude/skills/: $sk"
    [ -n "$nosk" ] && echo "- entries in .claude/skills/ without a SKILL.md (not skills; a broken link?): $nosk"
  fi
  [ -f .claude/settings.json ] && { grep -q '"hooks"' .claude/settings.json && echo "- settings.json: has hooks" || echo "- settings.json: no hooks"; }
  oth=$(ls -A .claude | grep -vE '^(agents|skills|commands|workflows|hooks|\.agent|kit\.json|\.DS_Store|\._.*)$' | tr '\n' ' '); [ -n "$oth" ] && echo "- other entries in .claude/: $oth"
  if [ -f .claude/kit.json ]; then echo "- kit record: $(tr -d '\n' < .claude/kit.json | cut -c1-300)"
  elif [ -d .claude/agents ] || [ -d .claude/skills ] || [ -d .claude/commands ]; then echo "- kit record: none (set up by hand or by an older kit — use the adoption rules in update mode)"
  else echo "- no agents, skills, or commands: treat as a fresh setup and keep the files already in .claude/"; fi
else echo "- no .claude/ folder (fresh setup)"; fi
wf=""; for d in .specify .bmad-core _bmad openspec; do [ -d "$d" ] && wf="$wf $d/"; done
[ -n "$wf" ] && echo "- workflow framework folders:$wf (see the pipeline module)"
# Evidence for the spec module: the root folders it would write into.
sp=""
kitmade() { [ -f "$1/README.md" ] && grep -q 'process-spec' "$1/README.md" 2>/dev/null && printf ', made by this kit'; }
[ -d specs ] && sp="$sp specs/ ($(find specs -name spec.md ! -name '._*' 2>/dev/null | wc -l | tr -d ' ') spec.md files$(kitmade specs))"
[ -d changes ] && sp="$sp changes/ ($(find changes -mindepth 1 -maxdepth 1 -type d ! -name archive 2>/dev/null | wc -l | tr -d ' ') active, $(find changes/archive -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' ') archived$(kitmade changes))"
[ -n "$sp" ] && echo "- spec folders:$sp (see the spec module)"

sec "Git"
if git rev-parse --git-dir >/dev/null 2>&1; then
  echo "- branch: $(git branch --show-current 2>/dev/null), commits: $(git rev-list --count HEAD 2>/dev/null), head: $(git rev-parse --short HEAD 2>/dev/null)"
  def=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||')
  [ -z "$def" ] && for b in main master develop; do git show-ref --verify --quiet "refs/heads/$b" && { def=$b; break; }; done
  echo "- default branch: ${def:-unknown}"
  pre=$(git for-each-ref --format='%(refname:short)' refs/heads refs/remotes 2>/dev/null | sed 's|^origin/||' | grep / | cut -d/ -f1 | sort | uniq -c | sort -rn | head -5 | awk '{printf "%s/ (%s) ", $2, $1}')
  echo "- branch name prefixes: ${pre:-none}"
  echo "- recent subjects:"; git log -8 --format='    %s' 2>/dev/null
  # Evidence for the git-flow module (last 200 commits).
  an=$(git log -200 --format='%an' 2>/dev/null | tr 'A-Z' 'a-z' | sort -u)
  echo "- human commit authors by name (last 200): $(printf '%s\n' "$an" | grep -vciE '^$|claude|\[bot\]|dependabot|github-actions|copilot|renovate'); automated authors: $(printf '%s\n' "$an" | grep -ciE 'claude|\[bot\]|dependabot|github-actions|copilot|renovate')"
  ls200=$(git log -200 --format='%s' 2>/dev/null)
  echo "- 'Merge pull request #N' commits (last 200): $(printf '%s\n' "$ls200" | grep -cE '^Merge pull request #')"
  echo "- subjects ending in '(#N)' (last 200; a squash-merged PR or a ticket number — check against the Tickets section): $(printf '%s\n' "$ls200" | grep -cE '\(#[0-9]+\)$')"
  echo "- local branch merges, 'Merge branch ...' (last 200): $(printf '%s\n' "$ls200" | grep -cE "^Merge (remote-tracking )?branch ")"
  host=$(git remote get-url origin 2>/dev/null | sed -E 's|^[a-z+]+://||; s|^[^@/]*@||; s|[:/].*$||')
  echo "- remote host: ${host:-none}"
  cli=""; for c in gh glab az; do command -v "$c" >/dev/null 2>&1 && cli="$cli $c"; done
  echo "- PR CLIs installed:${cli:- none}"
  for t in .github/pull_request_template.md .github/PULL_REQUEST_TEMPLATE.md docs/pull_request_template.md .gitlab/merge_request_templates; do [ -e "$t" ] && echo "- PR template: $t"; done

  # Evidence for the ticket module (last 200 commit subjects and branch names).
  sec "Tickets"
  subj=$(git log -200 --format='%s' 2>/dev/null)
  echo "- subjects with 'Trello #N': $(printf '%s\n' "$subj" | grep -ciE 'trello ?#[0-9]+')"
  keys=$(printf '%s\n' "$subj" | grep -oE '(^|[^A-Za-z0-9])[A-Z][A-Z0-9]{1,9}-[0-9]+' | sed -E 's/^[^A-Z]//; s/-[0-9]+$//' | sort | uniq -c | sort -rn | head -3 | awk '{printf "%s×%s ", $2, $1}')
  echo "- subjects with a KEY-123 code: $(printf '%s\n' "$subj" | grep -cE '(^|[^A-Za-z0-9])[A-Z][A-Z0-9]{1,9}-[0-9]+')${keys:+ — keys: $keys}$([ -n "$keys" ] && echo " (a key defined in the repo's own docs, such as a decision or requirement id, is not a ticket)")"
  body=$(git log -200 --format='%b' 2>/dev/null)
  echo "- tracker links in commit bodies: trello.com $(printf '%s\n' "$body" | grep -c 'trello\.com/c/'), atlassian.net $(printf '%s\n' "$body" | grep -c 'atlassian\.net/browse/'), github issues $(printf '%s\n' "$body" | grep -cE 'github\.com/[^ ]+/issues/[0-9]+'), linear.app $(printf '%s\n' "$body" | grep -c 'linear\.app/')"
  echo "- subjects with a bare #N (not Trello, not a PR merge): $(printf '%s\n' "$subj" | grep -viE 'trello ?#|^Merge pull request' | grep -cE '#[0-9]+')"
  # Branch names: live refs plus the names kept in merge subjects (merged branches are often deleted).
  bn=$( { git for-each-ref --format='%(refname:short)' refs/heads refs/remotes 2>/dev/null | sed 's|^origin/||'; printf '%s\n' "$subj" | sed -nE "s/^Merge (remote-tracking )?branch '([^']+)'.*/\2/p; s|^Merge pull request #[0-9]+ from [^/ ]+/(.+)$|\1|p" | sed 's|^origin/||'; } | grep -vxE 'main|master|develop|HEAD' | sort -u)
  echo "- branch names with a ticket code (live and merged): $(printf '%s\n' "$bn" | grep -cE '[A-Z][A-Z0-9]+-[0-9]+|/[0-9]+-|(^|/)[a-z]?[0-9]{3,}($|[-_/])')$(printf '%s\n' "$bn" | grep -E '[A-Z][A-Z0-9]+-[0-9]+|/[0-9]+-|(^|/)[a-z]?[0-9]{3,}($|[-_/])' | head -2 | tr '\n' ' ' | sed 's/^/ — for example: /')"
  mpre=$(printf '%s\n' "$subj" | sed -nE "s/^Merge (remote-tracking )?branch '([^']+)'.*/\2/p; s|^Merge pull request #[0-9]+ from [^/ ]+/(.+)$|\1|p" | sed 's|^origin/||' | grep / | cut -d/ -f1 | sort | uniq -c | sort -rn | head -5 | awk '{printf "%s/ (%s) ", $2, $1}')
  echo "- merged branch name prefixes (from merge subjects): ${mpre:-none}"
  ex=$(printf '%s\n' "$subj" | grep -vE '^Merge pull request' | grep -E '[Tt]rello ?#[0-9]+|(^|[^A-Za-z0-9])[A-Z][A-Z0-9]{1,9}-[0-9]+|#[0-9]+' | head -2 | cut -c1-160 | sed 's/^/    /')
  [ -n "$ex" ] && { echo "- examples:"; echo "$ex"; }
else
  echo "- not a git repository: no branch, no commit, no history (see \"Not a git repository\" in the generation rules)"
  sec "Tickets"
  echo "- no git history to read ticket codes from"
fi
exit 0
