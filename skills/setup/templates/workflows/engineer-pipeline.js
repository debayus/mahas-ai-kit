export const meta = {
  name: 'engineer-pipeline',
  description: 'Planner → Architect → Developer → Tester → Reviewer with fix loops until APPROVED; a light and a quick path skip the stages a small change does not need',
  whenToUse: 'Full engineer pipeline for a {{PROJECT_NAME}} feature/bugfix. Pass the requirement as args (string), or {task, e2e, gate, skipReview, maxTestLoops, maxReviewLoops, cwd, stage, changeDir, quick, light}. Invoked by /pipeline.',
  phases: [
    { title: 'Plan', detail: 'Planner: requirement → tasks, risks, acceptance criteria', model: '{{MODEL_PLANNER}}' },
    { title: 'Design', detail: 'Architect: plan → technical design', model: '{{MODEL_DESIGN}}' },
    { title: 'Implement', detail: 'Developer: apply the design; fix loops return here', model: '{{MODEL_BUILD}}' },
    { title: 'Test', detail: 'Tester: checks + tests until green, or red with diagnosis', model: '{{MODEL_BUILD}}' },
    { title: 'Review', detail: 'Reviewer: APPROVED or CHANGES_REQUIRED back to Developer', model: '{{MODEL_REVIEW}}' },
  ],
}

// ---------- input ----------
const input = typeof args === 'string' ? { task: args } : (args || {})
const task = input.task
if (!task) throw new Error('Missing task. Invoke with args: "<requirement>" or {task: "<requirement>"}')
// gate: 'analyze' (static checks only) | 'full' (checks + tests) | 'e2e'
const GATE = input.gate || (input.e2e ? 'e2e' : 'full')
const SKIP_REVIEW = !!input.skipReview
const MAX_TEST_LOOPS = input.maxTestLoops || 4
const MAX_REVIEW_LOOPS = input.maxReviewLoops || 3
// cwd: run the whole pipeline in another git worktree (parallel tickets).
const CWD = input.cwd || null
const WORKDIR_NOTE = CWD
  ? [
      `WORKING DIRECTORY (REQUIRED): ${CWD}`,
      'This repo is checked out as a separate git worktree for this ticket. ALL reads, edits, checks, tests and git status/diff must happen there:',
      `- Bash: start every command with \`cd ${CWD} &&\`.`,
      `- Read/Edit/Write/Grep/Glob: use ABSOLUTE paths under ${CWD}.`,
      'Do NOT read or change files in the session working directory — another ticket is in progress there. Relative paths in CLAUDE.md/skills are relative to the WORKING DIRECTORY above.',
    ].join('\n')
  : null
const withWorkdir = (parts) => (WORKDIR_NOTE ? [WORKDIR_NOTE, ...parts] : parts)
// stage: 'all' (default) | 'plan' (stop after the design, for the approval gate) | 'build' (start at the Developer)
const STAGE = input.stage || 'all'
// changeDir: the change folder of a spec-driven change. Planner and Architect write it; the later stages read it.
const CHANGE = input.changeDir ? String(input.changeDir).replace(/\/+$/, '') : null
// quick: a small change — Developer → Reviewer only, with no plan, design, or test stage
const QUICK = !!input.quick
if (!['all', 'plan', 'build'].includes(STAGE)) throw new Error(`Unknown stage "${STAGE}". Use "all", "plan", or "build".`)
if (STAGE === 'build' && !CHANGE) throw new Error('stage "build" needs changeDir: the plan and design are read from the change folder')
if (QUICK && (CHANGE || STAGE !== 'all')) throw new Error('quick takes no stage and no changeDir: the quick path has no change folder')
// light: a small, clear change — Developer → Tester → Reviewer, with no plan and no design stage
const LIGHT = !!input.light
if (LIGHT && (QUICK || CHANGE || STAGE !== 'all')) throw new Error('light takes no quick, no stage, and no changeDir: the light path has no plan and no change folder')
const LIGHT_LIMIT = 'Light means: the request already makes the outcome clear, at most 5 files change, and no stored data, migration, API contract, or permission rule changes.'
// A Developer blocker or a Reviewer issue that starts with NOT_SMALL sends the change to a larger path.
const notSmall = (list) => (list || []).find((x) => /^NOT_SMALL/.test(typeof x === 'string' ? x : x.description || ''))
const PREDATES = 'Review the files the Developer report lists. Other uncommitted changes in the working tree predate this run: leave them out of the review.'
const NO_GIT = 'Never git commit/push/amend — leave all changes uncommitted in the working tree.'

// ---------- schemas ----------
const strs = { type: 'array', items: { type: 'string' } }
const PLAN_SCHEMA = {
  type: 'object',
  required: ['summary', 'tasks', 'acceptanceCriteria'],
  properties: {
    summary: { type: 'string', description: 'Requirement restated: business intent + technical implication' },
    tasks: {
      type: 'array',
      items: {
        type: 'object',
        required: ['id', 'title'],
        properties: { id: { type: 'string' }, title: { type: 'string' }, detail: { type: 'string' }, dependsOn: strs },
      },
    },
    risks: strs, edgeCases: strs, acceptanceCriteria: strs, assumptions: strs, openQuestions: strs,
  },
}
const DESIGN_SCHEMA = {
  type: 'object',
  required: ['approach', 'files'],
  properties: {
    approach: { type: 'string' },
    planGaps: { ...strs, description: 'Corrections to the plan; empty if none' },
    files: {
      type: 'array',
      items: { type: 'object', required: ['path', 'change'], properties: { path: { type: 'string' }, change: { type: 'string' } } },
    },
    dataMigration: { type: 'string', description: '"none" or the full migration spec' },
    integrationImpact: { type: 'string' },
    implementationNotes: strs, risks: strs,
  },
}
const DEV_SCHEMA = {
  type: 'object',
  required: ['summary', 'filesChanged'],
  properties: {
    summary: { type: 'string' },
    filesChanged: { ...strs, description: 'path — one-line what/why' },
    deviations: { ...strs, description: 'Departures from the design + reason' },
    blockers: strs,
  },
}
const TEST_SCHEMA = {
  type: 'object',
  required: ['status', 'summary'],
  properties: {
    status: { type: 'string', enum: ['green', 'red'] },
    summary: { type: 'string', description: 'Per-stage result incl. final passing/failing summary lines' },
    fixesApplied: strs,
    failures: { ...strs, description: 'When red: failing output + diagnosis for the Developer' },
  },
}
const REVIEW_SCHEMA = {
  type: 'object',
  required: ['verdict', 'summary'],
  properties: {
    verdict: { type: 'string', enum: ['APPROVED', 'CHANGES_REQUIRED'] },
    summary: { type: 'string' },
    criteriaMet: { type: 'number' }, criteriaTotal: { type: 'number' },
    unmetCriteria: strs,
    issues: {
      type: 'array',
      items: {
        type: 'object',
        required: ['severity', 'description'],
        properties: {
          severity: { type: 'string', enum: ['blocker', 'major', 'minor'] },
          file: { type: 'string' },
          description: { type: 'string', description: "What's wrong → what fixed looks like" },
        },
      },
    },
    notes: { ...strs, description: 'Non-blocking nits' },
  },
}

// ---------- prompt builders ----------
const j = (v) => JSON.stringify(v, null, 1)
let plan = null
let design = null
// With a change folder the files are authoritative (the user may have edited them at the gate),
// so the later stages are pointed at the files instead of being handed the JSON.
const criteria = (label) =>
  LIGHT
    ? `${label}: none were written (light path). The request is the only criterion.`
    : CHANGE
    ? `${label}: read them from the files — the "Acceptance criteria" section of ${CHANGE}/proposal.md and every scenario in the deltas under ${CHANGE}/specs/.`
    : `${label}:\n${j(plan.acceptanceCriteria)}`
const designRef = (label) =>
  LIGHT
    ? 'There is no plan and no design (light path): stay inside the request.'
    : CHANGE
    ? `${label}: read ${CHANGE}/design.md, ${CHANGE}/tasks.md, and the deltas under ${CHANGE}/specs/. These files are authoritative; the user may have edited them.`
    : `${label}:\n${j(design)}`
const testerScope =
  GATE === 'analyze'
    ? 'Scope: `{{ANALYZE_CMD}}` + `{{FORMAT_CHECK_CMD}}` ONLY. Do NOT run the test suite. Green means no new errors and the format check passes. Format failures: format the reported files only.'
    : GATE === 'e2e'
      ? 'Scope: `{{ANALYZE_CMD}}` + `{{FORMAT_CHECK_CMD}}` + `{{TEST_CMD}}` + end-to-end (`{{E2E_CMD}}`).'
      : 'Scope: `{{ANALYZE_CMD}}` + `{{FORMAT_CHECK_CMD}}` + `{{TEST_CMD}}`. Skip end-to-end.'

function testerPrompt(round, context) {
  return withWorkdir([
    `Engineer-pipeline TESTER stage, round ${round}. Follow your agent instructions.`,
    `Original requirement:\n${task}`,
    criteria('Acceptance criteria to cover with tests'),
    `Context:\n${context}`,
    testerScope,
    `Fix compile/build/lint/test-infra failures yourself and re-run until green. If a failure is a product-logic defect versus the design, return status "red" with a precise diagnosis instead of fixing it. Never add features. ${NO_GIT}`,
  ]).join('\n\n')
}

// ---------- Quick path: Developer → Reviewer (small changes only) ----------
if (QUICK) {
  const SMALL = 'Small means: behaviour stays as it is, and at most 2 files change.'
  phase('Implement')
  let dev = await agent(
    withWorkdir([
      'Engineer-pipeline DEVELOPER stage, QUICK PATH: a small change with no plan and no design. Follow your agent instructions.',
      `Request from the user:\n${task}`,
      `${SMALL} If the request turns out not to be small, do not implement it: return one entry in blockers that starts with "NOT_SMALL:" and says why. ${NO_GIT}`,
    ]).join('\n\n'),
    { agentType: 'developer', label: 'developer-quick', phase: 'Implement', schema: DEV_SCHEMA }
  )
  if (!dev) throw new Error('Developer returned no result (skipped or failed)')
  if (notSmall(dev.blockers)) {
    log('Quick path stopped: the Developer reports the change is not small')
    return { verdict: 'QUICK_NOT_SMALL', task, quick: true, plan: null, design: null, dev, test: null, review: null }
  }
  let review = null
  for (let r = 1; r <= MAX_REVIEW_LOOPS; r++) {
    review = await agent(
      withWorkdir([
        `Engineer-pipeline REVIEWER stage, QUICK PATH, round ${r}. Follow your agent instructions (load the process-code-review skill, including its noise rules).`,
        `Request from the user:\n${task}`,
        `Developer report:\n${j(dev)}`,
        PREDATES,
        `There is no plan, no design, and no tester report: the request is the only criterion, and the main session runs the gate before committing. ${SMALL} If the diff is not small, return CHANGES_REQUIRED with a blocker whose description starts with "NOT_SMALL:".`,
        'Inspect the working tree with git status/diff and read the changed files. Return APPROVED only if the request is met and no blocker/major issue remains.',
      ]).join('\n\n'),
      { agentType: 'reviewer', label: `reviewer-quick-r${r}`, phase: 'Review', schema: REVIEW_SCHEMA }
    )
    if (!review) throw new Error('Reviewer returned no result (skipped or failed)')
    if (notSmall(review.issues)) {
      log('Quick path stopped: the Reviewer reports the change is not small')
      return { verdict: 'QUICK_NOT_SMALL', task, quick: true, plan: null, design: null, dev, test: null, review }
    }
    if (review.verdict === 'APPROVED' || r === MAX_REVIEW_LOOPS) break
    log(`Quick review round ${r}: CHANGES_REQUIRED — ${(review.issues || []).length} issues`)
    const fix = await agent(
      withWorkdir([
        `Engineer-pipeline DEVELOPER stage, QUICK PATH — resolve the Reviewer's issues. Fix exactly what is listed; no scope changes. ${NO_GIT}`,
        `Request from the user:\n${task}`,
        `Reviewer issues:\n${j(review.issues || [])}`,
      ]).join('\n\n'),
      { agentType: 'developer', label: `dev-quick-fix-r${r}`, phase: 'Implement', schema: DEV_SCHEMA }
    )
    if (fix) dev = fix
  }
  const ok = review.verdict === 'APPROVED'
  log(ok ? 'APPROVED (quick path)' : `Not approved after ${MAX_REVIEW_LOOPS} review rounds (quick path)`)
  return { verdict: ok ? 'APPROVED' : 'NOT_APPROVED', task, quick: true, plan: null, design: null, dev, test: null, review }
}

if (STAGE !== 'build' && !LIGHT) {
// ---------- Phase 1: Plan ----------
phase('Plan')
plan = await agent(
  withWorkdir([
    'Engineer-pipeline PLANNER stage. Follow your agent instructions (load the process-planning skill).',
    `Requirement from the user:\n${task}`,
    'Produce the full plan: restated requirement, ordered tasks with dependencies, risks, edge cases, testable acceptance criteria, assumptions/open questions. Never include a commit/push/tag task.',
    CHANGE ? `Change folder: ${CHANGE}/. Write the plan there as your agent instructions say (proposal.md, tasks.md, and one delta per capability under specs/), then return the same plan as your output.` : '',
  ].filter(Boolean)).join('\n\n'),
  { agentType: 'planner', label: 'planner', phase: 'Plan', schema: PLAN_SCHEMA }
)
if (!plan) throw new Error('Planner returned no result (skipped or failed)')
log(`Plan: ${plan.tasks.length} tasks, ${(plan.acceptanceCriteria || []).length} acceptance criteria`)

// ---------- Phase 2: Design ----------
phase('Design')
design = await agent(
  withWorkdir([
    'Engineer-pipeline ARCHITECT stage. Follow your agent instructions (load the process-tech-design skill).',
    `Original requirement:\n${task}`,
    `Planner output:\n${j(plan)}`,
    'Critique the plan (record corrections in planGaps), then produce the technical design: approach, file-by-file changes in implementation order, data migration spec or "none", integration impact, implementation notes, risks. Prefer reusing existing components.',
    CHANGE ? `Change folder: ${CHANGE}/. The Planner's files there are the plan. Write the design to ${CHANGE}/design.md, then return the same design as your output.` : '',
  ].filter(Boolean)).join('\n\n'),
  { agentType: 'architect', label: 'architect', phase: 'Design', schema: DESIGN_SCHEMA }
)
if (!design) throw new Error('Architect returned no result (skipped or failed)')
log(`Design: ${design.files.length} files to change, migration: ${design.dataMigration || 'none'}`)
if (STAGE === 'plan') {
  log('Stopped after the design (stage "plan"): waiting for approval')
  return { verdict: 'PLANNED', task, changeDir: CHANGE, plan, design, dev: null, test: null, review: null }
}
}

// ---------- Phase 3: Implement ----------
phase('Implement')
let dev = await agent(
  withWorkdir(LIGHT
    ? [
        'Engineer-pipeline DEVELOPER stage, LIGHT PATH: a small, clear change with no plan and no design. Follow your agent instructions (load the stack skills they name).',
        `Request from the user:\n${task}`,
        `${LIGHT_LIMIT} If the request turns out not to fit, do not implement it: return one entry in blockers that starts with "NOT_SMALL:" and says why. ${NO_GIT}`,
      ]
    : [
        'Engineer-pipeline DEVELOPER stage. Follow your agent instructions (load the stack skills they name).',
        `Original requirement:\n${task}`,
        criteria('Acceptance criteria'),
        designRef('Technical design to implement verbatim'),
        `Implement exactly this design — no scope changes. Report deviations/blockers honestly. ${NO_GIT}`,
      ]).join('\n\n'),
  { agentType: 'developer', label: LIGHT ? 'developer-light' : 'developer', phase: 'Implement', schema: DEV_SCHEMA }
)
if (!dev) throw new Error('Developer returned no result (skipped or failed)')
if (LIGHT && notSmall(dev.blockers)) {
  log('Light path stopped: the Developer reports the change is not small')
  return { verdict: 'LIGHT_NOT_SMALL', task, light: true, plan: null, design: null, dev, test: null, review: null }
}

// ---------- Phase 4: Test loop (Developer ↔ Tester until green) ----------
let test = null
let testRound = 0

async function testUntilGreen(context) {
  for (let i = 1; i <= MAX_TEST_LOOPS; i++) {
    testRound++
    test = await agent(testerPrompt(testRound, context), {
      agentType: 'tester', label: `tester-r${testRound}`, phase: 'Test', schema: TEST_SCHEMA,
    })
    if (test && test.status === 'green') {
      log(`Tester round ${testRound}: green`)
      return true
    }
    log(`Tester round ${testRound}: red — ${test ? test.summary : 'no result'}`)
    if (i === MAX_TEST_LOOPS) return false
    const fix = await agent(
      withWorkdir([
        `Engineer-pipeline DEVELOPER stage — fix the failures the Tester diagnosed. Fix root causes only; no scope changes. ${NO_GIT}`,
        `Original requirement:\n${task}`,
        designRef('Technical design (still authoritative)'),
        `Tester diagnosis:\n${j(test)}`,
      ]).join('\n\n'),
      { agentType: 'developer', label: `dev-fix-r${testRound}`, phase: 'Implement', schema: DEV_SCHEMA }
    )
    if (fix) dev = fix
  }
  return false
}

const initialGreen = await testUntilGreen(`Developer just implemented ${LIGHT ? 'the request' : 'the design'}. Report:\n${j(dev)}`)
if (!initialGreen) {
  log(`Stopped: tests still red after ${MAX_TEST_LOOPS} Developer↔Tester rounds`)
  return { verdict: 'BLOCKED_TESTS_RED', task, plan, design, dev, test, review: null }
}
if (SKIP_REVIEW) {
  log('Review skipped (skipReview) — implemented, pending a combined test gate + review')
  return { verdict: 'IMPLEMENTED_PENDING_REVIEW', task, plan, design, dev, test, review: null }
}

// ---------- Phase 5: Review loop ----------
let review = null
for (let r = 1; r <= MAX_REVIEW_LOOPS; r++) {
  review = await agent(
    withWorkdir([
      `Engineer-pipeline REVIEWER stage, round ${r}. Follow your agent instructions (load the process-code-review skill, including its noise rules).`,
      `Original requirement:\n${task}`,
      criteria('Acceptance criteria (your checklist)'),
      designRef('Technical design'),
      `Developer report:\n${j(dev)}`,
      `Tester report (green):\n${j(test)}`,
      LIGHT ? `${PREDATES} ${LIGHT_LIMIT} If the diff does not fit, return CHANGES_REQUIRED with a blocker whose description starts with "NOT_SMALL:".` : '',
      r > 1 ? 'This is a re-review: verify the previously listed issues are resolved and check the new changes. Do not raise new minor issues on code you already reviewed.' : '',
      'Inspect the working tree with git status/diff and read the changed files. Return APPROVED only if every acceptance criterion is met and no blocker/major issue remains; otherwise CHANGES_REQUIRED with concrete, actionable issues.',
    ].filter(Boolean)).join('\n\n'),
    { agentType: 'reviewer', label: `reviewer-r${r}`, phase: 'Review', schema: REVIEW_SCHEMA }
  )
  if (!review) throw new Error('Reviewer returned no result (skipped or failed)')
  if (LIGHT && notSmall(review.issues)) {
    log('Light path stopped: the Reviewer reports the change is not small')
    return { verdict: 'LIGHT_NOT_SMALL', task, light: true, plan: null, design: null, dev, test, review }
  }
  if (review.verdict === 'APPROVED') break
  log(`Review round ${r}: CHANGES_REQUIRED — ${(review.issues || []).length} issues`)
  if (r === MAX_REVIEW_LOOPS) break

  const fix = await agent(
    withWorkdir([
      `Engineer-pipeline DEVELOPER stage — resolve the Reviewer's issues. Fix exactly what is listed; no scope changes. ${NO_GIT}`,
      `Original requirement:\n${task}`,
      designRef('Technical design (still authoritative)'),
      `Reviewer issues:\n${j(review.issues || [])}`,
      `Unmet acceptance criteria:\n${j(review.unmetCriteria || [])}`,
    ]).join('\n\n'),
    { agentType: 'developer', label: `dev-review-fix-r${r}`, phase: 'Implement', schema: DEV_SCHEMA }
  )
  if (fix) dev = fix

  const green = await testUntilGreen(`Developer just fixed review issues. Report:\n${j(dev)}`)
  if (!green) {
    log(`Stopped: tests red after review-fix, ${MAX_TEST_LOOPS} rounds exhausted`)
    return { verdict: 'BLOCKED_TESTS_RED', task, plan, design, dev, test, review }
  }
}

const approved = !!review && review.verdict === 'APPROVED'
log(approved ? 'APPROVED' : `Not approved after ${MAX_REVIEW_LOOPS} review rounds`)
return { verdict: approved ? 'APPROVED' : 'NOT_APPROVED', task, plan, design, dev, test, review }
