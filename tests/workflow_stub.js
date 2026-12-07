// Runs the pipeline workflow template with stub agents, to check which stages run for which arguments.
// Usage: node workflow_stub.js <workflow.js> '<args as JSON>' [not-small]
// Prints one JSON line: {verdict, labels, prompts}, or {error} when the workflow throws.
const fs = require('fs')
const src = fs.readFileSync(process.argv[2], 'utf8').replace(/^export /gm, '')
const args = JSON.parse(process.argv[3])
const notSmall = process.argv[4] === 'not-small'
const calls = []
const agent = async (prompt, opts) => {
  calls.push({ label: opts.label, prompt })
  switch (opts.agentType) {
    case 'planner': return { summary: 's', tasks: [{ id: 'T1', title: 't' }], acceptanceCriteria: ['criterion one'] }
    case 'architect': return { approach: 'a', files: [{ path: 'lib/a', change: 'c' }] }
    case 'developer': return { summary: 'd', filesChanged: ['lib/a'], blockers: notSmall ? ['NOT_SMALL: touches the data layer'] : [] }
    case 'tester': return { status: 'green', summary: 'all green' }
    default: return { verdict: 'APPROVED', summary: 'fine' }
  }
}
const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor
new AsyncFunction('args', 'agent', 'phase', 'log', src)(args, agent, () => {}, () => {})
  .then((r) => console.log(JSON.stringify({ verdict: r.verdict, labels: calls.map((c) => c.label), prompts: calls.map((c) => c.prompt) })))
  .catch((e) => console.log(JSON.stringify({ error: e.message })))
