#!/usr/bin/env node
// Selftest for spell-check.mjs. Fail-closed: exit 1 on any failure.
//
// Every behaviour carries a POSITIVE case (it fires) and a NEGATIVE one (it stays quiet). A rule
// with only a positive case is indistinguishable from one that fires on everything, and a rule with
// only a negative one is indistinguishable from one that never fires at all.
//
// The three exit states each have their own case, because the whole point of this engine over the
// regex it replaced is that "could not run" is visible instead of looking like "clean".

import { spawnSync } from 'node:child_process'
import { mkdtempSync, writeFileSync, readFileSync, rmSync, mkdirSync, copyFileSync, existsSync, symlinkSync, unlinkSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const ENGINE = join(here, 'spell-check.mjs')

let pass = 0
let fail = 0
function check(condition, name, detail) {
  if (condition) {
    pass++
    console.log(`OK   ${name}`)
  } else {
    fail++
    console.log(`FAIL ${name}`)
    if (detail) console.log(`       ${String(detail).split('\n').join('\n       ')}`)
  }
}

const work = mkdtempSync(join(tmpdir(), 'spellselftest-'))
let n = 0
function fixture(text, ext = '.md') {
  const p = join(work, `f${n++}${ext}`)
  writeFileSync(p, text, 'utf8')
  return p
}

/** Runs the engine and returns { code, findings, stdout, stderr }. */
function run(args) {
  const r = spawnSync(process.execPath, [ENGINE, '--json', ...args], { encoding: 'utf8', windowsHide: true })
  let findings = null
  try { findings = JSON.parse(r.stdout).findings } catch { /* exit 2 prints no JSON, by design */ }
  return { code: r.status, findings, stdout: r.stdout, stderr: r.stderr }
}
function runWith(engine, args) {
  const r = spawnSync(process.execPath, [engine, '--json', ...args], { encoding: 'utf8', windowsHide: true })
  let findings = null
  try { findings = JSON.parse(r.stdout).findings } catch { /* exit 2 prints no JSON, by design */ }
  return { code: r.status, findings, stdout: r.stdout, stderr: r.stderr }
}
const words = (r) => (r.findings ?? []).map((f) => f.word.toLowerCase()).sort()
const has = (r, w) => words(r).includes(w.toLowerCase())

console.log('\n--- the three exit states, which is the whole reason this replaced a regex ---')
{
  const r = run([fixture('The organisation authorised the colour catalogue.\n')])
  check(r.code === 0, 'clean en-AU prose exits 0', r.stdout + r.stderr)
  check((r.findings ?? []).length === 0, 'clean en-AU prose reports nothing', words(r).join(' '))
}
{
  const r = run([fixture('We organize the color and the gray catalog.\n')])
  check(r.code === 1, 'American spelling exits 1', r.stdout + r.stderr)
}
{
  // "Could not run" is proven by running a COPY of the engine from a directory that cannot resolve
  // cspell-lib. Renaming the real node_modules would be a destructive test on a shared tree.
  const isolated = join(work, 'isolated')
  mkdirSync(isolated, { recursive: true })
  mkdirSync(join(isolated, 'assets'), { recursive: true })
  copyFileSync(ENGINE, join(isolated, 'spell-check.mjs'))
  const r = spawnSync(process.execPath, [join(isolated, 'spell-check.mjs'), fixture('Anything at all.\n')], { encoding: 'utf8', windowsHide: true })
  check(r.status === 2, 'a missing cspell-lib exits 2, never 0', `got ${r.status}: ${r.stderr}`)
  check(/cspell-lib is not installed/.test(r.stderr), 'exit 2 says WHY, so the caller can report it', r.stderr)
  // C226 (qa10): the fix has to be the EXACT command, not just a diagnosis - a reader who cannot run
  // cspell-lib is exactly the reader who cannot debug a vague hint either.
  check(/run: npm ci --no-audit --no-fund in /.test(r.stderr), 'exit 2 names the exact fix command', r.stderr)
}
{
  const r = run([])
  check(r.code === 2, 'no paths is exit 2, not a clean pass', r.stderr)
}
{
  const r = run(['--nonsense', fixture('x\n')])
  check(r.code === 2, 'an unrecognised option is refused, not ignored', r.stderr)
}
{
  const r = run([join(work, 'does-not-exist.md')])
  check(r.code === 2, 'an unreadable path is exit 2, not a clean pass', r.stderr)
}

console.log('\n--- the dictionary half: words that are simply not English ---')
{
  const r = run([fixture('The zzqqxword is not a word.\n')])
  check(has(r, 'zzqqxword'), 'an invented word is reported')
}
{
  const r = run([fixture('The organisation recognised the licence and the behaviour.\n')])
  check(!has(r, 'organisation') && !has(r, 'behaviour'), 'correct en-AU is NOT reported', words(r).join(' '))
}
{
  // unwire is a real domain term (the Product Release Standard's step 1). Before it joined the
  // estate list the checker reported it as an unknown word, so this row is red on main and green on the head.
  const r = run([fixture('Step 1 is unwire, then the rest runs.\n')])
  check(!has(r, 'unwire'), 'the estate term unwire is accepted, not reported as unknown', words(r).join(' '))
}
{
  // lifecycles and recallable are used by the layered rules page version 0.4. Before they
  // joined the estate list the checker reported both as unknown words, so this row is red on main and green on the head.
  const r = run([fixture('The layered rules page sets out lifecycles and recallable records.\n')])
  check(!has(r, 'lifecycles') && !has(r, 'recallable'), 'the estate words lifecycles and recallable are accepted, not reported as unknown', words(r).join(' '))
}

console.log('\n--- the forbidden half: real words that are the wrong English ---')
for (const [bad, good] of [['organization', 'organisation'], ['catalog', 'catalogue'], ['gray', 'grey'], ['analog', 'analogue']]) {
  const r = run([fixture(`We keep the ${bad} here.\n`)])
  const f = (r.findings ?? []).find((x) => x.word.toLowerCase() === bad)
  check(Boolean(f), `'${bad}' is reported even though the dictionary accepts it`)
  check(f && f.suggestion === good, `'${bad}' suggests '${good}', not another American spelling`, f && f.suggestion)
}
{
  // The regression this guards: cspell's own first suggestion for `recognized` was `recognize`.
  const r = run([fixture('We recognized the risk.\n')])
  const f = (r.findings ?? []).find((x) => x.word.toLowerCase() === 'recognized')
  check(f && f.suggestion === 'recognised', "'recognized' never suggests another -ize form", f && f.suggestion)
}
{
  const r = run([fixture('We keep the catalogue and the analogue dialogue here.\n')])
  check((r.findings ?? []).length === 0, 'the en-AU forms of the forbidden words pass', words(r).join(' '))
}

console.log('\n--- code is not prose: the false positive the workflow header forbids ---')
{
  const md = [
    'Prose says color here.',
    'A span `background-color: red` does not.',
    '```css',
    '.a { color: red; text-align: center; }',
    '```',
    '    color: indented four spaces',
    'A path src/lib/color.ts and a URL https://example.com/color/center.',
    'This one is deliberate. color language-ok',
    '<div class="color center">markup</div>',
  ].join('\n')
  const r = run([fixture(md)])
  const lines = (r.findings ?? []).map((f) => f.line)
  check(lines.includes(1), 'prose `color` IS reported')
  check(!lines.includes(2), 'an inline code span is not prose')
  check(!lines.includes(4), 'a fenced code block is not prose')
  check(!lines.includes(6), 'an indented code block is not prose')
  check(!lines.includes(7), 'a path and a URL are not prose')
  check(!lines.includes(8), 'a `language-ok` line is honoured, as check-language.ps1 honours it')
  check(!lines.includes(9), 'an HTML tag and its attributes are not prose')
  check((r.findings ?? []).length === 1, 'exactly one finding: only the prose line', JSON.stringify(r.findings))
}
{
  // MUTATION GUARD. If the exclusions were removed, the case above would report 8 findings rather
  // than 1. This asserts the fixture can actually go red, so a passing suite means something.
  const md = 'Prose says color here.\nAnd prose says color again.\n'
  const r = run([fixture(md)])
  check((r.findings ?? []).length === 2, 'two prose lines give two findings - the fixture can go red')
}

console.log('\n--- C191 (guardi): a directly quoted client answer is exempt, EXPLICIT marks only ---')
{
  const r = run([fixture('- **Part A - 1.3**: \'We organize the response.\' <!-- client-text -->\n')])
  check((r.findings ?? []).length === 0, 'a line carrying the client-text marker is not checked at all', words(r).join(' '))
}
{
  const r = run([fixture('- **Part A - 1.3**: \'We organize the response.\'\n')])
  check(has(r, 'organize'), 'the SAME line without the marker still fires - the discriminating pair')
}
{
  const r = run([fixture('> We organize the response in a blockquote.\n')])
  check((r.findings ?? []).length === 0, 'a Markdown blockquote line is not checked at all', words(r).join(' '))
}
{
  const r = run([fixture('We organize the response, no blockquote here.\n')])
  check(has(r, 'organize'), 'the SAME text without the blockquote marker still fires - the discriminating pair')
}
{
  const r = run([fixture('The client said <q>we organize the response</q> in their own words, then we color the report.\n')])
  check(!has(r, 'organize'), 'a <q>...</q> span is exempt', words(r).join(' '))
  check(has(r, 'color'), '...while text OUTSIDE the span, on the SAME line, still fires', words(r).join(' '))
}

console.log('\n--- two false positives the estate corpus found in this engine (C128 PR-2) ---')
{
  // A code span that wraps a line. CommonMark allows it and hard-wrapped prose does it constantly;
  // requiring the close on the same line meant the span was not excluded AT ALL.
  const r = run([fixture('Force dark (`prefers-color-scheme:\ndark`) and confirm the result.\n')])
  check((r.findings ?? []).length === 0, 'a code span wrapped across one line is still a code span', JSON.stringify(r.findings))
}
{
  // ...but only ONE line. Unbounded, a single stray backtick would swallow the rest of the file and
  // the gate would pass everything after it - silent and open, the worst failure a gate has.
  const r = run([fixture('An unclosed `span opens here.\nA second line.\nA third line says organize.\n')])
  check(has(r, 'organize'), 'a stray backtick cannot swallow the rest of the file', words(r).join(' '))
}
{
  // The drive-letter prefix ate the last letter of the word in front of a path: `[A-Za-z]:` matched
  // at the final `y` of `registry`, removed `y:docs/...`, and left `registr` to be reported
  // as a misspelling of a correctly spelt word.
  const r = run([fixture('Spec of record: registry:docs/delivery/adf-v4/tasks/.md is the one.\n')])
  check(!words(r).includes('registr'), 'a path does not eat the last letter of the word before it', words(r).join(' '))
  check((r.findings ?? []).length === 0, 'the whole path-after-a-word line is clean', words(r).join(' '))
}
{
  const r = run([fixture('The file C:/Users/x/color.ts and D:\\build\\center.js are paths.\n')])
  check((r.findings ?? []).length === 0, 'a real Windows drive letter IS still excluded', words(r).join(' '))
}

console.log('\n--- C901: a session name is not prose, by shape - never a growing word list ---')
{
  // Each whole session name is removed before the text is split into words, so the host code inside
  // it is never read as a misspelt name. Every case asserts the exact finding list.
  const quiet = [
    "s10-agenticht's rows",
    "s10-agenticht’s rows",
    'ps17-agenticht took the seat',
    // A host the dictionary does not know, so the ps and sh branches are load-bearing here.
    'ps17-agenticht took the seat',
    'w15-agenticht-opus-high and qa05-agenticht-opus-high',
    'sh42-agenticht-sonnet-medium finished',
    'sh20-agenticht-opus-high reported',
    // Ruling 82 (D-L2): the lead's and the infrastructure orchestrator's helpers.
    'lh01-agenticht-sonnet-high answered the lead',
    'ih02-agenticht-opus-high reported',
    'supervisor0927-02 was the seat',
    // the orchestrator and the lead, with and without a collision suffix.
    'o1007-20-agenticht took the fleet',
    "o1007-20-agenticht-2's rows",
    'l1007-agenticht opened',
    'l1007-agenticht-2 opened',
    // N-worker-naming (the owner's table of 18 October 2026): a worker, the orchestrator and a helper are named for their start minute, a second
    // start in the minute takes a letter, and the lead takes its letter after the date.
    'cl1436-sonnet-agenticht started',
    'co1437b-luna-agenticht reported',
    'ap1438c-opus-agenticht finished',
    'or1436-sonnet-agenticht took the fleet',
    'or1436b-sonnet-agenticht took the fleet',
    'sh1440-sonnet-agenticht answered',
    'lh1440b-haiku-agenticht answered the lead',
    'ih1440c-opus-agenticht reported',
    'l1018b-agenticht opened',
    'l1018c-agenticht opened',
  ]
  for (const text of quiet) {
    const r = run([fixture(`${text}\n`)])
    check(words(r).length === 0, `a session name reports nothing: ${text}`, words(r).join(' '))
  }
}
{
  // The positive control: the rule removes the NAME, not the line. A real misspelling beside it fires.
  const r = run([fixture('s10-agenticht found a mispelling\n')])
  check(words(r).join(' ') === 'mispelling', 'a real misspelling beside a session name still reports, and only it', words(r).join(' '))
}
{
  // D3: by shape only. A host code standing alone in prose is still a finding.
  const r = run([fixture('the agenticht host\n')])
  check(words(r).join(' ') === 'agenticht', 'a bare host code alone in prose is still reported', words(r).join(' '))
}
{
  // The boundaries hold: a leading hyphen or trailing words make it NOT a whole session name, so the
  // checker reports exactly what it reported before the rule existed.
  const lead = run([fixture('x-s10-agenticht\n')])
  check(words(lead).join(' ') === 'agenticht', 'a session name with a leading hyphen is not exempted', words(lead).join(' '))
  const orchLead = run([fixture('x-o1007-20-agenticht\n')])
  check(words(orchLead).join(' ') === 'agenticht', 'an orchestrator name with a leading hyphen is not exempted ', words(orchLead).join(' '))
  const leadTrail = run([fixture('l1007-agenticht-extra-word-here\n')])
  check(words(leadTrail).join(' ') === 'agenticht', 'a lead name with trailing hyphenated words is not exempted ', words(leadTrail).join(' '))
  const trail = run([fixture('s10-agenticht-extra-word-here\n')])
  check(words(trail).join(' ') === 'agenticht', 'a session name with trailing hyphenated words is not exempted', words(trail).join(' '))
  // A2: a relay name is NOT a shape - `relay-` plus a word is ordinary English, so a misspelling after
  // the hyphen must still report, and a compound of two real words stays quiet on its own merits.
  const relay = run([fixture('relay-agenticht restarted\n')])
  check(words(relay).join(' ') === 'agenticht', 'relay-<host> is not exempted, so the host is reported', words(relay).join(' '))
  const relayBad = run([fixture('relay-launcehd here\n')])
  check(words(relayBad).join(' ') === 'launcehd', 'a misspelling after relay- is reported, never hidden', words(relayBad).join(' '))
  const relayOk = run([fixture('relay-tree here\n')])
  check(words(relayOk).length === 0, 'relay-tree (both halves words) reports nothing', words(relayOk).join(' '))
  const upper = run([fixture('S10-agenticht\n')])
  check(has(upper, 'agenticht'), 'the shape is lower case only', words(upper).join(' '))
}

console.log('\n--- Markdown and plain text must behave identically ---')
{
  // The trap this guards: cspell loads the `html` and `npm` dictionaries for Markdown ONLY, and the
  // html one contains `color`, `center` and `catalog`. Left alone, the en-AU check was silently
  // weaker on the file type the estate writes most of.
  const text = 'We use the color and the center and the catalog.\n'
  const a = run([fixture(text, '.md')])
  const b = run([fixture(text, '.txt')])
  check(words(a).join(' ') === words(b).join(' '), 'a .md and a .txt file report the same words', `md=${words(a)} txt=${words(b)}`)
  check(has(a, 'color') && has(a, 'center'), 'the html dictionary does not excuse American spelling in Markdown', words(a).join(' '))
}

console.log('\n--- the word list ---')
{
  const r = run([fixture('The ACSC and the ISM and Guardi and readycheck are ours.\n')])
  check((r.findings ?? []).length === 0, 'estate terms of art on the shared list pass', words(r).join(' '))
}
{
  const extra = join(work, 'extra.txt')
  writeFileSync(extra, '# a local list\nzzqqxword\n', 'utf8')
  const before = run([fixture('The zzqqxword is here.\n')])
  const after = run(['--words', extra, fixture('The zzqqxword is here.\n')])
  check(has(before, 'zzqqxword'), 'without the extra list the word is unknown')
  check(!has(after, 'zzqqxword'), '--words adds a list on top of the shared one')
}
{
  const bad = join(work, 'clash.txt')
  writeFileSync(bad, 'gray\n', 'utf8')
  const r = run(['--words', bad, fixture('x\n')])
  check(r.code === 2, 'a word that is both allowed and forbidden is refused, not resolved silently', r.stderr)
}

console.log('\n--- a name is not a misspelling ---')
{
  const r = run([fixture('- **Tamsin Ferrow** agreed to review the report.\n')])
  const f = (r.findings ?? []).find((x) => x.word === 'Tamsin')
  check(Boolean(f), 'an unknown name is still reported')
  check(f && f.kind === 'proper-noun', 'an unknown capitalised word is classified as a name, not a spelling', f && f.kind)
}
{
  const r = run([fixture('We organize things.\n')])
  const f = (r.findings ?? []).find((x) => x.word === 'organize')
  check(f && f.kind === 'spelling', 'a lower-case American spelling stays a spelling finding', f && f.kind)
}
{
  // A forbidden word is a spelling finding even capitalised - otherwise `Organization` at the start
  // of a sentence would be downgraded to a name and stop blocking the merge.
  const r = run([fixture('Organization matters here.\n')])
  const f = (r.findings ?? []).find((x) => x.word === 'Organization')
  check(f && f.kind === 'spelling', 'a capitalised FORBIDDEN word is a spelling finding, not a name', f && f.kind)
}

console.log('\n--- --warn-names: a name is reported but does not block a merge ---')
{
  const f = fixture('- **Tamsin Ferrow** agreed to review it.\n')
  const strict = spawnSync(process.execPath, [ENGINE, f], { encoding: 'utf8', windowsHide: true })
  const lenient = spawnSync(process.execPath, [ENGINE, '--warn-names', '--list', f], { encoding: 'utf8', windowsHide: true })
  check(strict.status === 1, 'without the flag an unknown name still exits 1')
  check(lenient.status === 0, 'with --warn-names an unknown name exits 0', `got ${lenient.status}`)
  check(/Tamsin/.test(lenient.stdout), '--warn-names still REPORTS the name - quiet is not the same as ignored', lenient.stdout)
}
{
  // The flag must not soften spelling. This is the assertion that stops --warn-names from quietly
  // becoming --pass-everything the first time somebody capitalises an American spelling.
  const f = fixture('We organize the color here.\n')
  const lenient = spawnSync(process.execPath, [ENGINE, '--warn-names', f], { encoding: 'utf8', windowsHide: true })
  check(lenient.status === 1, '--warn-names does NOT excuse an American spelling', lenient.stdout)
}

console.log('\n--- --counts: counts only, for a console a model session reads ---')
{
  // A word nobody has, plus a name-shaped one: the output may say how many, never which.
  const f = fixture('We met Zqxwvbrand at the Qwzxplatform site, and zqxwvyle left.\n')
  const r = spawnSync(process.execPath, [ENGINE, '--counts', f], { encoding: 'utf8', windowsHide: true })
  let counts = null
  try { counts = JSON.parse(r.stdout) } catch { /* the shape row below fails */ }
  check(counts !== null && counts.unknown >= 1 && counts.distinct >= 1 && counts.files === 1, '--counts prints one JSON line of counts (unknown, distinct, properNoun, files)', r.stdout + r.stderr)
  check(!/zqxw|qwzx/i.test(r.stdout + r.stderr), '--counts prints no word, no line number and no file name on either stream', r.stdout + r.stderr)
  check(r.stdout.trim().split(/\r?\n/).length === 1, '--counts is a single line', r.stdout)
  check(r.status === 1, '--counts keeps the exit code: findings are exit 1', String(r.status))
}

console.log('\n--- the text a person reads is counts only by default; the words only behind --list; nothing else moves ---')
{
  // Every state has its own row, and each pins the output against what main prints for the same fixture (frozen from main's own run on this text).
  const body = 'We met Zqxwvbrand at the Qwzxplatform site, and zqxwvyle left.\n'
  const f = fixture(body)
  const clean = fixture('The organisation authorised the colour catalogue.\n')
  mkdirSync(join(work, 'copies'), { recursive: true })
  const inCopies = join(work, 'copies', 'deck-text.txt')
  writeFileSync(inCopies, body, 'utf8')
  const noMarker = { ...process.env }
  const go = (args, env) => spawnSync(process.execPath, [ENGINE, ...args], { encoding: 'utf8', windowsHide: true, env: env ?? noMarker })
  const REFUSAL = 'spell-check: a client folder is never listed word by word on the console. Use --counts (one line of numbers).\n'
  const finding = (word, col, kind) => ({ file: f, line: 1, col, word, flagged: false, kind, suggestion: null, suggestions: [] })
  const mainJson = JSON.stringify({ findings: [finding('Zqxwvbrand', 8, 'proper-noun'), finding('Qwzxplatform', 26, 'proper-noun'), finding('zqxwvyle', 49, 'spelling')], files: 1, bakedExcluded: 0 }, null, 2) + '\n'
  const mainList = `${f}:1:8  Zqxwvbrand  ->  (no suggestion)  [name?]\n${f}:1:26  Qwzxplatform  ->  (no suggestion)  [name?]\n${f}:1:49  zqxwvyle  ->  (no suggestion)\n3 unknown words in 1 files (3 distinct, 2 of them look like proper nouns) across 1 checked.\n`
  const mainCounts = '{"unknown":3,"distinct":3,"properNoun":2,"files":1}\n'
  const d = go([f])
  check(d.status === 1 && d.stdout === mainCounts && d.stderr === '', ' default, an ordinary path: one JSON line of counts, no word, no line number, no file name (exit 1)', d.stdout + d.stderr)
  const l = go(['--list', f])
  check(l.status === 1 && l.stdout === mainList && l.stderr === '', " --list, an ordinary path: the words and the file, byte for byte as main's default printed them (exit 1)", l.stdout + l.stderr)
  const c = go(['--counts', f])
  check(c.status === 1 && c.stdout === mainCounts, ' --counts, an ordinary path: unchanged, and the same line as the default (exit 1)', c.stdout)
  const j = go(['--json', f])
  check(j.status === 1 && j.stdout === mainJson && j.stderr === '', ' --json, an ordinary path: the findings JSON, byte for byte as on main (exit 1)', j.stdout + j.stderr)
  const j2 = go(['--json', '--warn-names', f])
  check(j2.status === 1 && j2.stdout === mainJson, ' --json --warn-names (the reply hook\'s call), an ordinary path: the findings JSON, byte for byte as on main (exit 1)', j2.stdout)
  const dClean = go([clean])
  const lClean = go(['--list', clean])
  check(dClean.status === 0 && lClean.status === 0 && dClean.stdout === '{"unknown":0,"distinct":0,"properNoun":0,"files":1}\n', ' a clean file: exit 0 with and without --list', `${dClean.status} ${lClean.status} ${dClean.stdout}`)
  const names = fixture('We met Zqxwvbrand at the site.\n')
  const wn = go(['--warn-names', names])
  const wl = go(['--warn-names', '--list', names])
  check(wn.status === 0 && wl.status === 0, ' --warn-names: exit 0 with and without --list (a name does not block)', `${wn.status} ${wl.status}`)
  // a client folder: every refusal as on main, byte for byte, for every mode but --counts
  for (const [label, args] of [['the default', [inCopies]], ['--json', ['--json', inCopies]], ['--list', ['--list', inCopies]], ['--no-suggest', ['--no-suggest', inCopies]]]) {
    const r = go(args)
    check(r.status === 2 && r.stdout === '' && r.stderr === REFUSAL, ` a client folder, ${label}: refused (exit 2) with main's own message, byte for byte`, r.stdout + r.stderr)
  }
  const cc = go(['--counts', inCopies])
  check(cc.status === 1 && cc.stdout === mainCounts, ' a client folder, --counts: unchanged', cc.stdout + cc.stderr)
  const oc = go(['--list', '--counts', f])
  check(oc.status === 1 && oc.stdout === mainCounts, ' an ordinary path, --list --counts: the counts line (exit 1), no word printed', oc.stdout + oc.stderr)
}

console.log('\n--- a client folder never gets a word list on the console ---')
{
  // Text under a folder called `copies`, or the lens folder of a `run-<name>` folder, is a client's: the checker refuses to list words for it, whatever the
  // flags, and says only how to get counts. A path outside such a folder behaves as it always did.
  for (const folder of ['run-client/lens', 'copies']) {
    mkdirSync(join(work, folder), { recursive: true })
    const f = join(work, folder, 'deck-text.txt')
    writeFileSync(f, 'We met Zqxwvbrand at the Qwzxplatform site.\n', 'utf8')
    for (const flags of [[], ['--json'], ['--no-suggest']]) {
      const r = spawnSync(process.execPath, [ENGINE, ...flags, f], { encoding: 'utf8', windowsHide: true })
      check(r.status === 2 && !/zqxw|qwzx/i.test(r.stdout + r.stderr) && !(r.stdout + r.stderr).includes('run-client') && !(r.stdout + r.stderr).includes('copies') && /--counts/.test(r.stderr), `a file in a folder called ${folder} is refused (exit 2) with no word and no path printed (${flags.join(' ') || 'default'})`, r.stdout + r.stderr)
    }
    const c = spawnSync(process.execPath, [ENGINE, '--counts', f], { encoding: 'utf8', windowsHide: true })
    check(c.status === 1 && /"unknown":/.test(c.stdout) && !/zqxw|qwzx/i.test(c.stdout + c.stderr), `--counts still works for a file in ${folder}`, c.stdout + c.stderr)
  }
  mkdirSync(join(work, 'run-b', 'lens'), { recursive: true })
  mkdirSync(join(work, 'run-b', 'x'), { recursive: true }) // a real folder to step through: Linux resolves x/.. on disk
  writeFileSync(join(work, 'run-b', 'lens', 'd.txt'), 'We met Zqxwvbrand at the Qwzxplatform site.\n', 'utf8')
  symlinkSync(join(work, 'copies'), join(work, 'via-link'), 'junction')
  const ownFile = fixture('We met Zqxwvbrand at the site.\n')
  const dodges = [
    ['a dot segment', {}, [join(work, 'run-b') + '/./lens/d.txt']],
    ['a dotdot segment', {}, [join(work, 'run-b') + '/x/../lens/d.txt']],
    ['a bare name with the working folder inside copies', { cwd: join(work, 'copies') }, ['deck-text.txt']],
    ['a junction into copies', {}, [join(work, 'via-link', 'deck-text.txt')]],
    // (independent read): Windows opens copies::$INDEX_ALLOCATION as the folder copies; a colon past the drive letter inside a segment is judged client
    ['a folder written copies::$INDEX_ALLOCATION', {}, [join(work, 'copies::$INDEX_ALLOCATION', 'deck-text.txt')]],
    ['a lens folder written lens::$INDEX_ALLOCATION', {}, [join(work, 'run-b', 'lens::$INDEX_ALLOCATION', 'd.txt')]],
    ['a folder written copies:stream', {}, [join(work, 'copies:stream', 'deck-text.txt')]],
    ['a run folder written run-b::$INDEX_ALLOCATION above lens', {}, [join(work, 'run-b::$INDEX_ALLOCATION', 'lens', 'd.txt')]],
  ]
  for (const [label, opts, args] of dodges) {
    const d = spawnSync(process.execPath, [ENGINE, ...args], { encoding: 'utf8', windowsHide: true, ...opts })
    check(d.status === 2 && !/zqxw|qwzx/i.test(d.stdout + d.stderr) && /--counts/.test(d.stderr), `${label}: the client-folder test still refuses to list words`, d.stdout + d.stderr)
  }
  const own = spawnSync(process.execPath, [ENGINE, '--list', fixture('We met Zqxwvbrand at the site.\n')], { encoding: 'utf8', windowsHide: true })
  check(own.status === 1 && /zqxwvbrand/i.test(own.stdout), 'a file outside a client folder still lists its words (the default is unchanged)', own.stdout)
}

console.log('\n--- reporting shape ---')
{
  const r = run([fixture('one\nWe organize two.\n')])
  const f = (r.findings ?? [])[0]
  check(f && f.line === 2, 'the line number points at the real line', f && f.line)
  check(f && f.col === 4, 'the column points at the word', f && f.col)
}
{
  const r = run([fixture('We organize and organize again on one line.\n')])
  check((r.findings ?? []).length === 1, 'the same word twice on one line is one thing to fix', (r.findings ?? []).length)
}

console.log('\n--- baked CHANGELOGs are generated output ---')
{
  const dir = join(work, 'plugins', 'jqit-skills', 'skills', 'x')
  mkdirSync(dir, { recursive: true })
  const baked = join(dir, 'CHANGELOG.md')
  writeFileSync(baked, 'A row with a misspeltt word.\n', 'utf8')
  const r = run([baked])
  check((r.findings ?? []).length === 0, 'a misspelt word in skills/<x>/CHANGELOG.md is not reported', JSON.stringify(r))
  const authored = join(dir, 'SKILL.md')
  writeFileSync(authored, 'A row with a misspeltt word.\n', 'utf8')
  const r2 = run([authored])
  check((r2.findings ?? []).length === 1, 'the same word in skills/<x>/SKILL.md IS still reported', JSON.stringify(r2))
  const out = spawnSync(process.execPath, [ENGINE, '--list', baked, fixture('Fine text.\n')], { encoding: 'utf8', windowsHide: true })
  check(/1 baked CHANGELOGs excluded/.test(out.stdout), 'the summary line prints the exclusion', out.stdout)
}

// N-codex-fill-language-gen-wrapper-drift: the committed cspell wrapper must remain generator output.
console.log('\n--- generated cspell wrapper ---')
{
  const generator = join(here, 'gen-wrapper.mjs')
  const assets = join(here, '..', 'assets')
  const sourceFlagWords = join(assets, 'flagwords-en-au.txt')
  const committedWrapper = join(assets, 'words-jqit.cspell.json')
  const gw = join(work, 'gw')
  const gwScripts = join(gw, 'scripts')
  const gwAssets = join(gw, 'assets')
  const gwGenerator = join(gwScripts, 'gen-wrapper.mjs')
  const gwFlagWords = join(gwAssets, 'flagwords-en-au.txt')
  const gwWrapper = join(gwAssets, 'words-jqit.cspell.json')
  const normaliseLf = (text) => text.replace(/\r\n/g, '\n')
  const readWrapper = (path) => existsSync(path) ? JSON.parse(readFileSync(path, 'utf8')) : {}
  const firstDifferingPair = (expected, actual) => {
    const length = Math.max(expected.length, actual.length)
    for (let i = 0; i < length; i++) {
      if (expected[i] !== actual[i]) return `first differing pair ${i + 1}: expected ${expected[i] ?? '(none)'}, got ${actual[i] ?? '(none)'}`
    }
    return 'wrapper JSON differs outside flagWords'
  }
  const prepareGenerator = (flagWords) => {
    rmSync(gw, { recursive: true, force: true })
    mkdirSync(gwScripts, { recursive: true })
    mkdirSync(gwAssets, { recursive: true })
    copyFileSync(generator, gwGenerator)
    if (flagWords !== undefined) writeFileSync(gwFlagWords, flagWords, 'utf8')
  }
  const runGenerator = () => spawnSync(process.execPath, [gwGenerator], { encoding: 'utf8', windowsHide: true })

  prepareGenerator(readFileSync(sourceFlagWords, 'utf8'))
  const drift = runGenerator()
  const generatedText = existsSync(gwWrapper) ? readFileSync(gwWrapper, 'utf8') : ''
  const committedText = readFileSync(committedWrapper, 'utf8')
  const generated = readWrapper(gwWrapper)
  const committed = JSON.parse(committedText)
  check(drift.status === 0 && existsSync(gwWrapper), 'the wrapper generator succeeds on the committed flag-word list', drift.stderr)
  check(
    normaliseLf(generatedText) === normaliseLf(committedText),
    'the committed wrapper matches generator output',
    firstDifferingPair(committed.flagWords, generated.flagWords ?? []),
  )
  check(
    generated.version === '0.2'
      && generated.dictionaryDefinitions?.length === 1
      && generated.dictionaryDefinitions[0].name === 'jqit-words'
      && generated.dictionaryDefinitions[0].path === './words-jqit.txt'
      && generated.dictionaryDefinitions[0].addWords === true
      && JSON.stringify(generated.dictionaries) === JSON.stringify(['jqit-words']),
    'the generated wrapper keeps its cspell dictionary shape',
  )
  check(
    Array.isArray(generated.flagWords)
      && generated.flagWords?.length > 0
      && generated.flagWords.every((pair) => /^[^:\s]+:[^:\s]+$/.test(pair)),
    'the generated wrapper has non-empty well-formed flagWords pairs',
  )
  const stdoutCount = (drift.stdout ?? '').match(/\((\d+) flagWords pairs\)/)
  check(stdoutCount && Number(stdoutCount[1]) === generated.flagWords?.length, 'generator stdout counts the generated flagWords pairs', drift.stdout)
  check(/[^\n]\n$/.test(generatedText) && !/\n\n$/.test(generatedText), 'the generated wrapper ends with exactly one newline')

  prepareGenerator('color>colour\r\nbad>two>parts\r\n  centre>center  \r\n# c>d\r\nspace >sep\r\norganize>organise\r\n\r\ncolor>colour\r\n')
  const parsedFixture = runGenerator()
  const parsedWrapper = readWrapper(gwWrapper)
  check(parsedFixture.status === 0, 'the generator accepts CRLF flag-word lists', parsedFixture.stderr)
  check(
    JSON.stringify(parsedWrapper.flagWords ?? []) === JSON.stringify(['color:colour', 'centre:center', 'organize:organise', 'color:colour']),
    'the generator trims valid pairs and keeps their duplicate order',
    `got ${parsedWrapper.flagWords?.length ?? 0} pairs`,
  )

  prepareGenerator('# comment\n\n   \n')
  writeFileSync(gwWrapper, '{"keep":1}', 'utf8')
  const beforeEmpty = readFileSync(gwWrapper, 'utf8')
  const empty = runGenerator()
  check(empty.status !== 0, 'an empty flag-word list fails closed', empty.stderr)
  check(/no us>au pairs found/.test(empty.stderr) && /refusing to write an empty flagWords array/.test(empty.stderr), 'an empty flag-word list explains why it was refused', empty.stderr)
  check(readFileSync(gwWrapper, 'utf8') === beforeEmpty, 'an empty flag-word list does not overwrite its existing wrapper')

  prepareGenerator()
  const missing = runGenerator()
  check(missing.status !== 0, 'a missing flag-word list fails', missing.stderr)
  check(!existsSync(gwWrapper), 'a missing flag-word list writes no wrapper')

  prepareGenerator(`${readFileSync(sourceFlagWords, 'utf8').replace(/\r?\n$/, '\n')}zzcolor>zzcolour\n`)
  const added = runGenerator()
  const addedWrapper = readWrapper(gwWrapper)
  const expectedAdded = [...committed.flagWords, 'zzcolor:zzcolour']
  check(added.status === 0, 'the generator accepts an added flag-word pair', added.stderr)
  check(
    JSON.stringify(addedWrapper.flagWords ?? []) === JSON.stringify(expectedAdded),
    'an added flag-word pair is the final generated pair',
    `expected final pair zzcolor:zzcolour, got ${addedWrapper.flagWords?.at(-1) ?? '(none)'}`,
  )
}

// N-codex-fill-language-spell-helper-rows: CLI coverage for word lists, language IDs, locators and flag-list parsing.
console.log('\n--- spell-check helper rows through the CLI ---')
{
  const list = join(work, 'read-list.txt')
  writeFileSync(list, '\ufeffzzaa\r\n  zzbb  \r\n# zzcc\r\n   # zzdd\r\n\r\n\tzzgg\r\n#zzhh\r\nzzee', 'utf8')
  const r = run(['--words', list, fixture('zzaa zzbb zzcc zzdd zzee zzff zzgg zzhh\n')])
  check(r.code === 1 && words(r).join(' ') === 'zzcc zzdd zzff zzhh', 'a padded CRLF word list trims entries and ignores every comment shape', words(r).join(' '))
}
{
  const missing = join(work, 'missing-list.txt')
  const r = run(['--words', missing, fixture('zzaa zzbb zzcc zzdd zzee zzff zzgg zzhh\n')])
  check(r.code === 1 && words(r).join(' ') === 'zzaa zzbb zzcc zzdd zzee zzff zzgg zzhh' && r.stderr === '', 'a missing --words list currently fails open without a warning', r.stderr || words(r).join(' '))
}
{
  const first = join(work, 'first-list.txt')
  const second = join(work, 'second-list.txt')
  writeFileSync(first, 'zzaa\n', 'utf8')
  writeFileSync(second, 'zzbb\n', 'utf8')
  const r = run(['--words', first, '--words', second, fixture('zzaa zzbb zzcc zzdd zzee zzff zzgg zzhh\n')])
  check(words(r).join(' ') === 'zzcc zzdd zzee zzff zzgg zzhh', 'two --words files combine their entries', words(r).join(' '))
}

{
  const text = 'We use the color and the center and the catalog and zzqqxword.\n'
  const paths = ['.md', '.markdown', '.mdx', '.MD', '.Markdown', '.txt', '', '.css', '.html', '.json', '.ps1'].map((ext) => fixture(text, ext))
  const r = run(paths)
  for (const path of paths) {
    check(
      (r.findings ?? []).filter((f) => f.file === path).map((f) => f.word.toLowerCase()).join(' ') === 'color center catalog zzqqxword',
      `language ID checks ${path.endsWith('.') ? '(no extension)' : path.split('.').at(-1)}`,
      JSON.stringify((r.findings ?? []).filter((f) => f.file === path)),
    )
  }
}

{
  const locatorCases = [
    ['zzqqxword here\n', 'zzqqxword', 1, 1],
    ['one\nzzqqxword here\n', 'zzqqxword', 2, 1],
    ['one\r\ntwo\r\n  zzqqxword here\r\n', 'zzqqxword', 3, 3],
    ['one\ntwo\nlast zzqqxword', 'zzqqxword', 3, 6],
    [Array.from({ length: 60 }, (_, i) => i === 36 ? 'abcdefgh zzqqxword' : `line ${i + 1}`).join('\n'), 'zzqqxword', 37, 10],
    [Array.from({ length: 2000 }, (_, i) => i === 1998 ? 'a zzqqxword' : 'x').join('\n'), 'zzqqxword', 1999, 3],
    ['\n\n\nzzqqxword\n', 'zzqqxword', 4, 1],
    ['😀 zzqqxword\n', 'zzqqxword', 1, 4],
    ['\ufeffzzqqxword\n', 'zzqqxword', 1, 2],
    ['one\rzzqqxword\r', 'zzqqxword', 1, 5],
    ['café zzqqxword\n', 'zzqqxword', 1, 6],
    ['x\tzzqqxword\n', 'zzqqxword', 1, 3],
    ['a\nb zzqqxwor', 'zzqqxwor', 2, 3],
  ]
  const paths = locatorCases.map(([text]) => fixture(text))
  const r = run(paths)
  for (let i = 0; i < locatorCases.length; i++) {
    const [, word, line, col] = locatorCases[i]
    const found = (r.findings ?? []).filter((f) => f.file === paths[i] && f.word.toLowerCase() === word)
    check(found.length === 1 && found[0].line === line && found[0].col === col, `locator case ${i + 1} is ${line}:${col}`, JSON.stringify(found))
  }
  const repeated = run([fixture('zzqqxword zzqqxword\nzzqqxword\n')])
  check(
    JSON.stringify((repeated.findings ?? []).map((f) => [f.line, f.col])) === JSON.stringify([[1, 1], [2, 1]]),
    'the locator retains one finding per word per line',
    JSON.stringify(repeated.findings),
  )
  const empty = run([fixture('')])
  check(empty.code === 0 && (empty.findings ?? []).length === 0, 'the locator accepts an empty file', JSON.stringify(empty))
}

{
  const isolatedCopy = (flagText, sharedText, includeGenerator, test) => {
    const root = mkdtempSync(join(work, 'iso-'))
    const scripts = join(root, 'scripts')
    const assets = join(root, 'assets')
    const link = join(root, 'node_modules')
    const engine = join(scripts, 'spell-check.mjs')
    let linked = false
    mkdirSync(scripts, { recursive: true })
    mkdirSync(assets, { recursive: true })
    copyFileSync(ENGINE, engine)
    if (includeGenerator) copyFileSync(join(here, 'gen-wrapper.mjs'), join(scripts, 'gen-wrapper.mjs'))
    if (flagText !== undefined) writeFileSync(join(assets, 'flagwords-en-au.txt'), flagText, 'utf8')
    if (sharedText !== undefined) writeFileSync(join(assets, 'words-jqit.txt'), sharedText, 'utf8')
    try {
      symlinkSync(join(here, '..', 'node_modules'), link, 'junction')
      linked = true
      return test({ root, scripts, assets, engine })
    } finally {
      if (linked) unlinkSync(link)
      rmSync(root, { recursive: true, force: true })
    }
  }

  isolatedCopy('# a comment\r\n\r\nzzcolor>zzcolour\r\n', '', false, ({ root, engine }) => {
    const path = join(root, 'flagged.md')
    writeFileSync(path, 'We keep zzcolor and zzcolour here.\n', 'utf8')
    const r = runWith(engine, [path])
    const found = (r.findings ?? []).find((f) => f.word.toLowerCase() === 'zzcolor')
    check(r.code === 1 && found?.flagged === true && found?.suggestion === 'zzcolour', 'a CRLF flag list marks its forbidden word and suggests its replacement', JSON.stringify(r))
  })
  isolatedCopy("zz-col'or>zzcolour\nzzword>zz colour\n", '', false, ({ root, engine }) => {
    const path = join(root, 'punctuation.md')
    writeFileSync(path, "We keep zz-col'or and zzword here.\n", 'utf8')
    const r = runWith(engine, [path])
    check(words(r).join(' ') === "zz-col'or zzword" && (r.findings ?? []).every((f) => f.flagged), 'flag pairs accept apostrophes, hyphens and a spaced replacement', JSON.stringify(r))
  })
  const refusals = [
    ['zzcolor>zzcolour\nbad>two>parts\n', '', "malformed line in flagwords-en-au.txt: 'bad>two>parts' (expected 'us>au')."],
    ['zzcolor > zzcolour\n', '', "malformed line in flagwords-en-au.txt: 'zzcolor > zzcolour'"],
    ['zz1color>zzcolour\n', '', "malformed line in flagwords-en-au.txt: 'zz1color>zzcolour'"],
    ['zzcolor>zzcolour\nzzcolor>zzcoloor\n', '', "'zzcolor' is listed twice in flagwords-en-au.txt ('zzcolour' and 'zzcoloor'). Pick one."],
    ['ZzColor>zzcolour\nzzcolor>zzcoloor\n', '', "'zzcolor' is listed twice in flagwords-en-au.txt ('zzcolour' and 'zzcoloor'). Pick one."],
    ['zzcolor>zzcolour\n', 'ZZCOLOR\n', "'ZZCOLOR' is on the word list AND in flagwords-en-au.txt. It cannot be both correct and forbidden."],
  ]
  for (let i = 0; i < refusals.length; i++) {
    const [flagText, sharedText, message] = refusals[i]
    isolatedCopy(flagText, sharedText, false, ({ root, engine }) => {
      const path = join(root, `refusal-${i}.md`)
      writeFileSync(path, 'zzcolor\n', 'utf8')
      const r = runWith(engine, [path])
      check(r.code === 2 && r.findings === null && r.stderr.includes(message), `flag-list refusal ${i + 1} explains its input error`, r.stderr)
    })
  }
  isolatedCopy(undefined, '', false, ({ root, engine }) => {
    const path = join(root, 'no-flag-list.md')
    writeFileSync(path, 'We keep zzcolor here.\n', 'utf8')
    const r = runWith(engine, [path])
    check(r.code === 1 && !(r.findings ?? []).some((f) => f.flagged), 'a missing flag list still checks without flagged findings', JSON.stringify(r))
  })
  isolatedCopy('zzcolor>zzcolour\n', undefined, false, ({ root, engine }) => {
    const path = join(root, 'no-shared-list.md')
    writeFileSync(path, 'We keep zzcolor here.\n', 'utf8')
    const r = runWith(engine, [path])
    check((r.findings ?? []).find((f) => f.word.toLowerCase() === 'zzcolor')?.flagged === true, 'a missing shared list still honours the flag list', JSON.stringify(r))
  })

  const sourceList = readFileSync(join(here, '..', 'assets', 'flagwords-en-au.txt'), 'utf8')
  const committed = JSON.parse(readFileSync(join(here, '..', 'assets', 'words-jqit.cspell.json'), 'utf8'))
  const sourcePairs = sourceList.split(/\r?\n/).map((line) => line.trim()).filter((line) => line && !line.startsWith('#')).map((line) => line.replace('>', ':'))
  check(JSON.stringify(sourcePairs) === JSON.stringify(committed.flagWords), 'every committed flagWords pair is the corresponding flag-list line in order', `list=${sourcePairs.length}, wrapper=${committed.flagWords.length}`)
  isolatedCopy('zzcolor>zz colour\nfoo>bar\n', '', true, ({ root, scripts, assets, engine }) => {
    const generated = spawnSync(process.execPath, [join(scripts, 'gen-wrapper.mjs')], { encoding: 'utf8', windowsHide: true })
    const wrapperPath = join(assets, 'words-jqit.cspell.json')
    const wrapper = existsSync(wrapperPath) ? JSON.parse(readFileSync(wrapperPath, 'utf8')) : {}
    check(generated.status === 0 && JSON.stringify(wrapper.flagWords) === JSON.stringify(['foo:bar']), 'the generator skips a flag replacement containing a space', generated.stderr)
    const path = join(root, 'grammar-gap.md')
    writeFileSync(path, 'We keep zzcolor and foo here.\n', 'utf8')
    const r = runWith(engine, [path])
    check(words(r).join(' ') === 'foo zzcolor' && (r.findings ?? []).every((f) => f.flagged), 'the engine accepts both pairs that the generator and engine parse differently', JSON.stringify(r))
  })
}

console.log('\n--- the case-sensitive platform token list, read before the flag test ---')
{
  // Row 1: each of the seven Windows ACL names passes inside a table row, exactly as Microsoft spells it.
  const tokens = ['Synchronize', 'ReadAndExecute', 'CreateFiles', 'WriteData', 'FullControl', 'ObjectInherit', 'InheritOnly']
  for (const t of tokens) {
    const r = run([fixture(`| Right | Meaning |\n| --- | --- |\n| ${t} | an access right name |\n`)])
    check(r.code === 0 && !has(r, t), `platform token '${t}' passes inside an ACL table row`, JSON.stringify(r.findings))
  }
  // Row 2: no blanket case rule. Lower case in prose still fails, and still names the en-AU form.
  const lower = run([fixture('We synchronize the share each night.\n')])
  const lf = (lower.findings ?? []).find((f) => f.word === 'synchronize')
  check(lower.code === 1 && Boolean(lf), "lower-case 'synchronize' in prose still fails", JSON.stringify(lower))
  check(lf && lf.flagged === true && lf.suggestion === 'synchronise', "lower-case 'synchronize' is named as 'synchronise'", lf && lf.suggestion)
  const upperProse = run([fixture('SYNCHRONIZE the share each night.\n')])
  check(has(upperProse, 'synchronize'), 'a different capitalisation of a listed token is not exempt', JSON.stringify(upperProse.findings))
  // The token is exact and whole: a longer word that merely contains it is not exempted.
  const longer = run([fixture('Synchronized shares are slow.\n')])
  check(has(longer, 'synchronized'), 'a longer word that starts with a listed token is not exempted', JSON.stringify(longer.findings))
  const both = run([fixture('Set Synchronize and then synchronize.\n')])
  check((both.findings ?? []).length === 1 && both.findings[0].word === 'synchronize', 'in one line only the lower-case word is reported', JSON.stringify(both.findings))

  // Row 3: the flag list is untouched and still a conflict source for any word that is not a listed token.
  const flagSource = readFileSync(join(here, '..', 'assets', 'flagwords-en-au.txt'), 'utf8')
  check(/^synchronize>synchronise$/m.test(flagSource), 'flagwords-en-au.txt still carries synchronize>synchronise')
  check(existsSync(join(here, '..', 'assets', 'platform-tokens.txt')), 'assets/platform-tokens.txt exists beside words-jqit.txt')
  const listed = readFileSync(join(here, '..', 'assets', 'platform-tokens.txt'), 'utf8').split(/\r?\n/).map((l) => l.trim()).filter((l) => l && !l.startsWith('#'))
  check(JSON.stringify(listed) === JSON.stringify(tokens), 'the shipped token list holds exactly the seven tokens, case as written', JSON.stringify(listed))
  const clean = run([fixture('The organisation recognised the licence.\n')])
  check(clean.code === 0, 'a clean tree still exits 0 with the token list loaded', clean.stdout + clean.stderr)

  const isolated = (flagText, sharedText, platformText, test) => {
    const root = mkdtempSync(join(work, 'iso-t1848-'))
    const scripts = join(root, 'scripts')
    const assets = join(root, 'assets')
    const link = join(root, 'node_modules')
    mkdirSync(scripts, { recursive: true })
    mkdirSync(assets, { recursive: true })
    copyFileSync(ENGINE, join(scripts, 'spell-check.mjs'))
    writeFileSync(join(assets, 'flagwords-en-au.txt'), flagText, 'utf8')
    writeFileSync(join(assets, 'words-jqit.txt'), sharedText, 'utf8')
    if (platformText !== undefined) writeFileSync(join(assets, 'platform-tokens.txt'), platformText, 'utf8')
    symlinkSync(join(here, '..', 'node_modules'), link, 'junction')
    try {
      return test({ root, engine: join(scripts, 'spell-check.mjs') })
    } finally {
      unlinkSync(link)
      rmSync(root, { recursive: true, force: true })
    }
  }
  // A word on both lists that is NOT a listed platform token is still the exit 2 conflict.
  isolated('zzcolor>zzcolour\n', 'zzcolor\n', '# none\nSynchronize\n', ({ root, engine }) => {
    const path = join(root, 'conflict.md')
    writeFileSync(path, 'We keep zzcolour here.\n', 'utf8')
    const r = runWith(engine, [path])
    check(r.code === 2 && r.stderr.includes("'zzcolor' is on the word list AND in flagwords-en-au.txt"), 'a real list conflict still exits 2', r.stderr)
  })
  // The same word on the word list and the flag list, but listed exactly as a platform token, is no conflict.
  isolated('zzright>zzrite\n', 'zzright\n', 'zzright\n', ({ root, engine }) => {
    const path = join(root, 'listed.md')
    writeFileSync(path, 'We keep zzright here.\n', 'utf8')
    const r = runWith(engine, [path])
    check(r.code === 0, 'a word on both lists that is an exact platform token is no conflict', r.stderr + r.stdout)
  })
  // Case-sensitive in the conflict test as well: a different capitalisation of the token is still a conflict.
  isolated('zzright>zzrite\n', 'ZZRIGHT\n', 'zzright\n', ({ root, engine }) => {
    const path = join(root, 'case.md')
    writeFileSync(path, 'We keep zzrite here.\n', 'utf8')
    const r = runWith(engine, [path])
    check(r.code === 2, 'a differently capitalised word on both lists is still a conflict', r.stderr + r.stdout)
  })
  // A malformed token line is a refusal, never a silent skip.
  isolated('zzcolor>zzcolour\n', '', 'Good\nbad token!\n', ({ root, engine }) => {
    const path = join(root, 'malformed.md')
    writeFileSync(path, 'Fine.\n', 'utf8')
    const r = runWith(engine, [path])
    check(r.code === 2 && r.stderr.includes('malformed line in platform-tokens.txt'), 'a malformed token line is exit 2 with a reason', r.stderr)
  })
  // A missing token list leaves every other word on its current path.
  isolated('zzcolor>zzcolour\n', '', undefined, ({ root, engine }) => {
    const path = join(root, 'missing.md')
    writeFileSync(path, 'We keep zzcolor here.\n', 'utf8')
    const r = runWith(engine, [path])
    check(r.code === 1 && (r.findings ?? []).some((f) => f.flagged), 'a missing token list still checks and still flags', JSON.stringify(r))
  })
}

rmSync(work, { recursive: true, force: true })
console.log(`\n${pass} passed, ${fail} failed.`)
if (!existsSync(ENGINE)) { console.log('the engine is missing entirely'); process.exit(1) }
process.exit(fail > 0 ? 1 : 0)
