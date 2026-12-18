#!/usr/bin/env node
// spell-check — jqit:language's en-AU rule, as a real dictionary check (C128).
//
// WHAT THIS REPLACED, and why the replacement is not simply "better". Until 2026-09-04 the estate's
// only en-AU check was a list of nine regexes in check-language.ps1. That was honest about being a
// regex and dishonest about being a spell checker: it knew `color` and knew nothing else, so a
// document could pass it and still be full of American English. This runs the Australian dictionary
// over the same text.
//
// ⚠ THE MEASUREMENT THAT SHAPED THIS FILE. A dictionary alone does NOT catch American spelling, and
// believing it does is the trap. Measured over 254 US/AU pairs on 2026-09-04: the dictionary rejects
// about two thirds of them on its own (`organize`, `behavior`, `center`, `defense`) because those are
// not words in en-AU. The other third are REAL WORDS the trie accepts and no dictionary will ever
// report — `organization`, `catalog`, `gray`, `analog`. Those need a forbidden-word list, which is
// assets/flagwords-en-au.txt. So the engine is a dictionary AND a short forbidden list, and saying
// only the first half would misrepresent what the gate can see.
//
// ⚠ THE SECOND MEASUREMENT. cspell does NOT strip Markdown code by itself, at least not through
// spellCheckDocument. Measured the same day: an invented word inside a fenced block, inside an inline
// span and inside a four-space indent was reported in all three positions, and the documented pattern
// names `Markdown_CodeBlock` / `Markdown_CodeSpan` changed nothing (an unknown pattern name is
// silently ignored, which is how that looked like it worked). The exclusions in IGNORE_REGEXPS below
// are therefore ours, hand-written and selftested. Without them the gate would fail CSS `color` in a
// code fence, which is the exact false positive the language-gate workflow header spends a screen
// warning against - and a gate that fails what its own standard exempts is not strict, it is wrong.
//
// node spell-check.mjs <path...> ONE line of JSON counts (the same line as --counts): no word, line or file name ( counts only is the default
//                                             of the text a person reads; a client folder is still refused, below)
//   node spell-check.mjs --list <path...>     the words, one per line, with the file and position: the text, only on request
//   node spell-check.mjs --json <path...>     the findings as JSON on stdout (unchanged: the explicit machine mode a calling script parses)
//   node spell-check.mjs --counts <path...>   ONE line of JSON counts (unknown, distinct, properNoun, files): no word, line or file
// name, for a console a model session reads when the text is a client's 
//   node spell-check.mjs --words <file> ...   add a word list (repeatable) on top of the shared one
//   node spell-check.mjs --no-suggest ...     skip suggestions (faster; used by the Stop hook)
//
// EXIT CODES - three states, never a silent pass:
//   0  clean
//   1  at least one finding
//   2  could not run (cspell-lib not installed). The caller decides: check-language.ps1 warns and
//      falls back to the old regex list, CI treats it as a failed job. Never a pass.

import { readFileSync, existsSync, statSync, realpathSync } from 'node:fs'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { dirname, join, resolve, extname } from 'node:path'

const here = dirname(fileURLToPath(import.meta.url))
const skillRoot = join(here, '..')
const ASSETS = join(skillRoot, 'assets')

// ---------------------------------------------------------------------------------------------
// Argument parsing
// ---------------------------------------------------------------------------------------------
const argv = process.argv.slice(2)
const opts = { json: false, counts: false, list: false, suggest: true, warnNames: false, words: [], paths: [] }
for (let i = 0; i < argv.length; i++) {
  const a = argv[i]
  if (a === '--json') opts.json = true
  else if (a === '--counts') opts.counts = true
  else if (a === '--list') opts.list = true
  else if (a === '--no-suggest') opts.suggest = false
  else if (a === '--warn-names') opts.warnNames = true
  else if (a === '--words') opts.words.push(argv[++i])
  else if (a === '--help' || a === '-h') {
    console.log('usage: spell-check.mjs [--json | --list | --counts] [--no-suggest] [--warn-names] [--words <file>] <path...>')
    process.exit(0)
  } else if (a.startsWith('--')) {
    console.error(`spell-check: unknown option '${a}'. A gate that ignores an option it does not understand is a gate you cannot trust.`)
    process.exit(2)
  } else opts.paths.push(a)
}

const inClientFolder = (p) => {
  const test = (q) => {
    const segs = String(q).split(/[\\/]+/)
    // a colon past the drive letter names a stream or another form of the folder (copies::$INDEX_ALLOCATION opens as copies): the path is judged client
    if (segs.some((seg, i) => seg.includes(':') && !(i === 0 && /^[A-Za-z]:$/.test(seg)))) return true
    return segs.some((seg, i) => /^copies$/i.test(seg) ||
      (/^lens$/i.test(seg) && /^run-/i.test(segs[i - 1] ?? '')))
  }
  // A path under the clients share is judged on the string alone, before the file system is asked anything.
  if (test(p)) return true
  const abs = resolve(String(p))
  let real = abs
  try { real = realpathSync(abs) } catch { /* a missing file is judged by its absolute path */ }
  return test(p) || test(abs) || test(real)
}
// (decision of 2026-11-28 item 1): the list flag is refused for client work even with --counts beside it, so the test is `!counts || list`.
if ((!opts.counts || opts.list) && opts.paths.some(inClientFolder)) {
  console.error('spell-check: a client folder is never listed word by word on the console. Use --counts (one line of numbers).')
  process.exit(2)
}

if (opts.paths.length === 0) {
  console.error('spell-check: no paths given. A check that scans nothing reports clean, which is worse than no check.')
  process.exit(2)
}

// ---------------------------------------------------------------------------------------------
// The engine. A missing cspell-lib is exit 2, never a pass.
// ---------------------------------------------------------------------------------------------
let spellCheckDocument
try {
  ;({ spellCheckDocument } = await import('cspell-lib'))
} catch (err) {
  console.error(`spell-check: cspell-lib is not installed - run: npm ci --no-audit --no-fund in ${skillRoot}`)
  console.error(`  (${err && err.message ? err.message : err})`)
  process.exit(2)
}

// ---------------------------------------------------------------------------------------------
// Word lists
// ---------------------------------------------------------------------------------------------
function readList(file) {
  if (!existsSync(file)) return []
  return readFileSync(file, 'utf8')
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l && !l.startsWith('#'))
}

const sharedWords = readList(join(ASSETS, 'words-jqit.txt'))
const extraWords = opts.words.flatMap(readList)

// `us>au` pairs become cspell's own `us:au` flagWord syntax, which puts the replacement first in the
// suggestion list. A malformed line is a refusal, not a silent skip - a forbidden list that quietly
// drops half its entries is the failure mode this whole file exists to avoid.
const flagWords = []
const seenFlag = new Map()
for (const line of readList(join(ASSETS, 'flagwords-en-au.txt'))) {
  const m = /^([A-Za-z'-]+)>([A-Za-z' -]+)$/.exec(line)
  if (!m) {
    console.error(`spell-check: malformed line in flagwords-en-au.txt: '${line}' (expected 'us>au').`)
    process.exit(2)
  }
  // A word listed twice is a refusal, not a last-one-wins. Two entries for the same word means two
  // people disagreed about the replacement, and the list should say which one won - not decide it
  // by file order. Found once already, on `analogs`, while building this list.
  const key = m[1].toLowerCase()
  if (seenFlag.has(key)) {
    console.error(`spell-check: '${m[1]}' is listed twice in flagwords-en-au.txt ('${seenFlag.get(key)}' and '${m[2]}'). Pick one.`)
    process.exit(2)
  }
  seenFlag.set(key, m[2])
  flagWords.push(`${m[1]}:${m[2]}`)
}

// platform tokens are exact spellings someone else fixed (the Windows ACL right names).
// They are read before the flag test and matched CASE-SENSITIVELY: a token passes only as written,
// so lower-case `synchronize` in prose still reaches the flag list. A malformed line is a refusal.
const platformTokens = []
for (const line of readList(join(ASSETS, 'platform-tokens.txt'))) {
  if (!/^[A-Za-z][A-Za-z0-9]*$/.test(line)) {
    console.error(`spell-check: malformed line in platform-tokens.txt: '${line}' (expected one token of letters and digits).`)
    process.exit(2)
  }
  platformTokens.push(line)
}
const platformTokenSet = new Set(platformTokens)

// The same word cannot be both allowed and forbidden. Left unchecked, the word list silently wins
// over the forbidden list on some cspell versions and loses on others, which is a gate whose
// behaviour depends on a dependency bump. A listed platform token, spelled exactly so, is the one
// exception: its spelling is the platform's, and the flag list still governs every other spelling.
for (const w of [...sharedWords, ...extraWords]) {
  if (platformTokenSet.has(w)) continue
  if (seenFlag.has(w.toLowerCase())) {
    console.error(`spell-check: '${w}' is on the word list AND in flagwords-en-au.txt. It cannot be both correct and forbidden.`)
    process.exit(2)
  }
}

// ---------------------------------------------------------------------------------------------
// What is not prose. Order matters: fenced blocks are removed before inline spans, so a backtick
// inside a fence never opens a span. Every one of these is covered by a selftest case.
// ---------------------------------------------------------------------------------------------
const IGNORE_REGEXPS = [
  // a listed platform token, exact case, whole word. cspell's flagWords is case-insensitive,
  // so the token is removed by shape before the flag test runs; no /i flag, so `synchronize` and
  // `SYNCHRONIZE` are untouched. An empty list adds no rule.
  ...(platformTokens.length > 0 ? [String.raw`/(?<![A-Za-z0-9])(?:` + platformTokens.join('|') + String.raw`)(?![A-Za-z0-9])/g`] : []),
  // A line the author marked as a deliberate exception, exactly as check-language.ps1 honours it.
  String.raw`/^.*language-ok.*$/gm`,
  // A cspell inline directive, so an author can allow one word in one file the standard way.
  String.raw`/^.*cspell:(disable-line|ignore|words|disable|enable).*$/gm`,
  // C191 (guardi): a directly quoted client answer, marked the same way check-language.ps1
  // recognises it - a whole line carrying the `<!-- client-text -->` marker (table rows included),
  // a Markdown blockquote line, or a `<q>...</q>` span. Never a bare quote character - that would
  // silence our own quoted headings across the whole estate.
  String.raw`/^.*client-text.*$/gm`,
  String.raw`/^[ \t]*>.*$/gm`,
  String.raw`/<q\b[^>]*>[\s\S]*?<\/q>/gi`,
  // YAML frontmatter at the very top of the file.
  String.raw`/\A---\r?\n[\s\S]*?\r?\n---\r?\n/`,
  // Fenced code blocks, both fence characters.
  String.raw`/^[ \t]*` + '```' + String.raw`[\s\S]*?^[ \t]*` + '```' + String.raw`/gm`,
  String.raw`/^[ \t]*~~~[\s\S]*?^[ \t]*~~~/gm`,
  // Inline code spans, including the double-backtick form.
  //
  // ⚠ AN INLINE SPAN MAY WRAP ONE LINE, and refusing to allow that produced real false positives.
  // CommonMark lets a code span contain a newline, and hard-wrapped prose uses that constantly:
  // qa-ui's audit-rubric.md wraps `prefers-color-scheme: dark` across two lines, and modeltune's
  // SKILL.md wraps a long repo path the same way. With the close required on the SAME line, neither
  // span was excluded at all and the gate reported `color` inside a CSS token - exactly the failure
  // the exclusions exist to prevent. ONE newline is allowed and no more: unbounded would let a
  // single stray backtick swallow the rest of the file, which fails silent and open.
  String.raw`/` + '``' + String.raw`[^\n]*?(?:\r?\n[^\n]*?)?` + '``' + String.raw`/g`,
  String.raw`/` + '`' + String.raw`[^` + '`' + String.raw`\n]*(?:\r?\n[^` + '`' + String.raw`\n]*)?` + '`' + String.raw`/g`,
  // C901 (main red, qa-skills run 36393409090): a session name is an identifier, not prose, and is
  // removed BY SHAPE before the text is split into words - never a growing word list (owner ruling
  // 2026-09-28: "by shape"). The changelog bake spliced "s10-<host>'s ... folded" into a skill's
  // CHANGELOG.md, no PR may edit that file (C189), and the checker read the host code as a name. The
  // shapes, lower case only, with an optional possessive:
  //   w|qa|sh NN(N) - host - model - effort   e.g. w15-<host>-opus-high
  //   s|ps NN - host [- N]                    e.g. s10-<host>, ps17-<host>-2
  //   cl|co|ap|or|sh|lh|ih HHMM [b-z] - model - host   a worker, the orchestrator or a helper (N-worker-naming, the owner's table of 18 October 2026),
  //                                           e.g. cl1436-sonnet-<host>, co1437b-luna-<host>, or1436-opus-<host>, sh1440-sonnet-<host>
  // o MMDD - HH - host [- N] the orchestrator before it, e.g. o1007-20-<host>
  // l MMDD [b-z] - host [- N] a lead (; the letter after the date from 18 October), e.g. l1007-<host>, l1007b-<host>
  //   supervisor MMDD-HH                      the older form, still read
  // Every shape needs a run of digits that prose never carries. A `relay-<host>` shape was tried and
  // withdrawn (QA finding, seat ruling A2): it needed only an English word, so it swallowed compounds
  // like relay-launched and hid a misspelling after the hyphen. A relay's session name written in
  // prose goes inside a code span, like any other identifier.
  // Not preceded or followed by a letter, digit or hyphen, so `x-s10-<host>` and a longer hyphenated
  // run are NOT session names. Model and effort are any letters, so a new model needs no edit here.
  // A bare host code alone in prose is still reported: only a whole session name is a name. A word in
  // the host, model or effort slot of a digit-prefixed name is not checked, which is accepted because
  // prose does not carry such a token.
  String.raw`/(?<![A-Za-z0-9-])(?:(?:w|qa|sh|lh|ih)\d{2,3}-[a-z0-9]+-[a-z]+-[a-z]+|(?:cl|co|ap|or|sh|lh|ih)\d{4}[b-z]?-[a-z]+-[a-z0-9]+|(?:ps|s)\d{2}-[a-z0-9]+(?:-\d)?|o\d{4}-\d{2}-[a-z0-9]+(?:-\d)?|l\d{4}[b-z]?-[a-z0-9]+(?:-\d)?|supervisor\d{4}-\d{2})(?:['’]s)?(?![A-Za-z0-9-])/g`,
  // Indented code blocks - four spaces or a tab at the start of a line.
  String.raw`/^(?: {4}|\t).*$/gm`,
  // URLs, and the target half of a Markdown link or image (the visible label stays prose).
  String.raw`/https?:\/\/\S+/g`,
  String.raw`/\]\([^)]*\)/g`,
  String.raw`/^\[[^\]]+\]:\s*\S+$/gm`,
  // A bare file path or a dotted/slashed identifier - `src/lib/color.ts`, `docs/adr/0009-x.md`.
  //
  // ⚠ THE DRIVE-LETTER PREFIX NEEDS THE LOOKBEHIND, and without it this rule ATE A LETTER off the
  // word in front of a path. `[A-Za-z]:` matches any single letter followed by a colon, so in
  // `registry:docs/delivery/...` it matched starting at the final `y` - removing
  // `e:docs/delivery/...` and leaving `jqit-governanc`, which the gate then reported as a
  // misspelling of a word that was spelt correctly. Found by running this engine over the estate's
  // own prose, which is the only way a rule that damages its input ever shows up.
  String.raw`/(?:(?<![A-Za-z0-9])[A-Za-z]:)?[\w.@-]*[\\/][\w./\\@-]+/g`,
  // A Windows-style or POSIX env var, and a CLI flag.
  String.raw`/\$\{?\w+\}?|%\w+%/g`,
  String.raw`/(?<=\s|^)--?[A-Za-z][\w-]*/g`,
  // HTML and JSX tags with their attributes.
  String.raw`/<\/?[A-Za-z][^>]*>/g`,
  // An HTML entity.
  String.raw`/&[a-zA-Z]+;|&#\d+;/g`,
  // A hex colour, a hash, a version, a number with a unit.
  String.raw`/#[0-9a-fA-F]{3,8}\b/g`,
  String.raw`/\b[0-9a-f]{7,40}\b/g`,
]

// ⚠ THE THIRD MEASUREMENT, and the least obvious of the three. cspell loads EXTRA dictionaries for
// Markdown that it does not load for plain text - `html`, `npm` and `html-symbol-entities` - and the
// html one contains the CSS property names. So `color`, `center` and `catalog` are KNOWN WORDS in a
// .md file and unknown in a .txt file, and the en-AU check was silently weaker on exactly the file
// type the estate writes most of (1,361 tracked Markdown files, measured 2026-09-04). Disabling the
// three makes the two file types behave identically - verified as zero drift across 236 pairs. The
// cost is that `href`, `eslint`, `vite` and friends become unknown words, which is what
// words-jqit.txt is for; that is a list we can read, unlike a dictionary that silently excuses
// American spelling.
const MASKING_DICTIONARIES = ['!html', '!npm', '!html-symbol-entities']

const SETTINGS = {
  import: ['@cspell/dict-en-au/cspell-ext.json'],
  language: 'en-AU',
  dictionaries: MASKING_DICTIONARIES,
  words: [...sharedWords, ...extraWords],
  flagWords,
  ignoreRegExpList: IGNORE_REGEXPS,
  allowCompoundWords: false,
}

// ---------------------------------------------------------------------------------------------
// Checking
// ---------------------------------------------------------------------------------------------
const TEXT_EXT = new Set(['.md', '.markdown', '.txt', '.mdx'])

function languageIdFor(file) {
  const e = extname(file).toLowerCase()
  if (e === '.md' || e === '.markdown' || e === '.mdx') return 'markdown'
  return 'plaintext'
}

/** offset -> {line, col}, 1-based, computed once per file. */
function makeLocator(text) {
  const starts = [0]
  for (let i = 0; i < text.length; i++) if (text[i] === '\n') starts.push(i + 1)
  return (offset) => {
    let lo = 0, hi = starts.length - 1
    while (lo < hi) {
      const mid = (lo + hi + 1) >> 1
      if (starts[mid] <= offset) lo = mid
      else hi = mid - 1
    }
    return { line: lo + 1, col: offset - starts[lo] + 1 }
  }
}

/**
 * Is this unknown word a PROPER NOUN rather than a misspelling?
 *
 * ⚠ WHY THIS DISTINCTION EARNS ITS PLACE, measured 2026-09-04. Run against a real client
 * meeting-actions document - the one the old regex passed, and the honest test of whether a
 * dictionary is worth having - the checker produced 34 findings and NOT ONE was an American
 * spelling. Every one was a person's name (first names and surnames from the document), a library
 * (openpyxl, fitz) or a compound (signoffs). A gate that reports 34 things and is right about zero
 * of them is a gate people learn to merge past, which costs the estate the gate everywhere else.
 *
 * A capitalised word the dictionary does not know is overwhelmingly a name, and a dictionary is the
 * wrong instrument for a name anyway - it cannot know whether `Tamsin` is spelt right, only that it
 * has not seen it. So these are reported as their own kind and the caller decides the severity.
 *
 * The obvious refinement - only treat it as a name when it is NOT the first word of its sentence -
 * was built, measured and then removed. It classified `- **Tamsin Ferrow** agreed ...` as an ordinary
 * misspelling because the name opens the list item, which is exactly the commonest way a name
 * appears in meeting notes. And it buys nothing: every American spelling worth blocking a merge for
 * is on the forbidden list, and a forbidden word never reaches this function. So the sentence
 * position was carrying risk without carrying signal.
 */
function classify(issue) {
  if (issue.isFlagged) return 'spelling'
  return /^[A-Z]/.test(issue.text) ? 'proper-noun' : 'spelling'
}

const findings = []
const checkedFiles = []
let hardError = null

// The per-skill CHANGELOG.md and the plugin-level one are BAKED, not authored: the merge-time bump
// writes each row from a changelog.d fragment, and the PR that carries the fragment is already
// checked, so reading the baked copy checks generated output. A past row cannot be hand-edited (C189),
// so a typo there would otherwise fail every prose PR with no legal way to clear it. Counted and
// printed, never silent.
const BAKED_CHANGELOG = /(^|\/)(plugins\/jqit-skills\/CHANGELOG\.md|skills\/[^/]+\/CHANGELOG\.md)$/
let bakedExcluded = 0

for (const p of opts.paths) {
  if (BAKED_CHANGELOG.test(p.split('\\').join('/'))) { bakedExcluded++; continue }
  const file = resolve(p)
  if (!existsSync(file) || !statSync(file).isFile()) {
    console.error(`spell-check: not a readable file: ${p}`)
    hardError = hardError ?? `unreadable path: ${p}`
    continue
  }
  const text = readFileSync(file, 'utf8')
  checkedFiles.push(p)
  const at = makeLocator(text)
  let result
  try {
    result = await spellCheckDocument(
      { uri: pathToFileURL(file).href, text, languageId: languageIdFor(file), locale: 'en-AU' },
      { generateSuggestions: opts.suggest, noConfigSearch: true },
      SETTINGS,
    )
  } catch (err) {
    console.error(`spell-check: cspell threw on ${p}: ${err && err.message ? err.message : err}`)
    hardError = hardError ?? `cspell threw on ${p}`
    continue
  }
  if (result.errors && result.errors.length) {
    console.error(`spell-check: cspell reported an error on ${p}: ${result.errors.map(String).join('; ')}`)
    hardError = hardError ?? `cspell error on ${p}`
    continue
  }
  const seen = new Set()
  for (const issue of result.issues) {
    const { line, col } = at(issue.offset)
    // One report per word per line. The same misspelling twice on one line is one thing to fix.
    const key = `${line}:${issue.text.toLowerCase()}`
    if (seen.has(key)) continue
    seen.add(key)
    findings.push({
      file: p,
      line,
      col,
      word: issue.text,
      flagged: Boolean(issue.isFlagged),
      kind: classify(issue),
      suggestion: (issue.suggestions ?? [])[0] ?? null,
      suggestions: (issue.suggestions ?? []).slice(0, 3),
    })
  }
}

// A path we were told to check and could not read is exit 2, not a clean pass.
if (hardError && findings.length === 0) {
  console.error(`spell-check: could not run cleanly - ${hardError}`)
  process.exit(2)
}

// ---------------------------------------------------------------------------------------------
// Output
// ---------------------------------------------------------------------------------------------
// counts are the default of the text a person reads; the words are printed only behind --list. The json mode is unchanged.
if (opts.counts || (!opts.json && !opts.list)) {
  console.log(JSON.stringify({
    unknown: findings.length,
    distinct: new Set(findings.map((f) => f.word.toLowerCase())).size,
    properNoun: findings.filter((f) => f.kind === 'proper-noun').length,
    files: checkedFiles.length,
  }))
} else if (opts.json) {
  console.log(JSON.stringify({ findings, files: checkedFiles.length, bakedExcluded }, null, 2))
} else {
  for (const f of findings) {
    const arrow = f.suggestion ? `  ->  ${f.suggestion}` : '  ->  (no suggestion)'
    const tag = f.kind === 'proper-noun' ? '  [name?]' : ''
    console.log(`${f.file}:${f.line}:${f.col}  ${f.word}${arrow}${tag}`)
  }
  const distinct = new Set(findings.map((f) => f.word.toLowerCase())).size
  const inFiles = new Set(findings.map((f) => f.file)).size
  const names = findings.filter((f) => f.kind === 'proper-noun').length
  const bakedNote = bakedExcluded > 0 ? ` (${bakedExcluded} baked CHANGELOGs excluded)` : ''
  if (findings.length === 0) {
    console.log(`OK spell-check [en-AU]: ${checkedFiles.length} file(s), no unknown words${bakedNote}.`)
  } else {
    const nameNote = names > 0 ? `, ${names} of them look like proper nouns` : ''
    console.log(`${findings.length} unknown words in ${inFiles} files (${distinct} distinct${nameNote}) across ${checkedFiles.length} checked${bakedNote}.`)
  }
}

// --warn-names makes the exit code follow the SPELLING findings only, which is what a CI gate wants:
// a name it has never met is reported so somebody adds it to a word list, and it does not block a
// merge on its own. Measured on the estate's own prose, this is not a small distinction - the nine
// findings that survive the plugin corpus are all names, and four of them are inside cited book
// titles (*Threat Modeling: Designing for Security*) which must NEVER be corrected. Without the
// flag, switching the gate on would have demanded we misquote a citation.
const blocking = opts.warnNames ? findings.filter((f) => f.kind !== 'proper-noun') : findings
process.exit(blocking.length > 0 ? 1 : 0)
