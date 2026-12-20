---
name: language
version: "3.4.17"
updated: "2026-10-15"
scope: agentkit
model: sonnet
effort: high
argument-hint: "[-enterprise|-game|-young|-concise|-executive|-simple] [-security] [file or pasted text]"
allowed-tools: Read, Grep, Glob, Bash(pwsh -File scripts/*), Bash(git diff:*), Bash(git status:*)
description: >-
  Applies JQiT's writing register to external-facing copy (UI text, site copy, email, GitHub issue). Registers: `enterprise` (default), `game`, `young` (repo-bound). Explicit-only: `concise` (chat), `executive` (overview), `simple` (own chat and documents, never client files). Use before copy ships outside JQiT. No flag reads the binding: it refuses, never guesses. NOT our prose, translation, code.
---

# JQiT:Language: The Register That Belongs to the Deliverable

Rewrite or review external-facing copy against **the register of the repo it belongs to**. Same facts,
same claims, same numbers. The register governs how it reads, never what it says.

This replaced the `humanizer` skill on 2026-08-20 (owner decision, ADF **v3.67** Rule 1) because
**one generic voice applied to every audience relaxed enterprise copy a client was paying for**.
The humanizer's 35-pattern catalogue survives inside these registers. The full history is in
[references/provenance-and-portability.md](references/provenance-and-portability.md): read it only
when you need the history, the Codex evidence or the attribution notice.

## When to Use / Not Use

- **Use when:** you are writing or reviewing anything a person outside JQiT will read, before it
  ships: product UI text, a client deliverable, site or store copy, an email, a GitHub issue, patch
  notes, an error or empty state. Also when a language gate reports a finding, when copy reads as
  machine-written, when drafting a chat or channel message (Teams, Slack, SMS, a short email reply, a
  GitHub comment) to a colleague, partner or client (`-concise`), or when an owner-facing OVERVIEW
  document (a delivery dashboard, a morning brief, a readiness check summary, a status page, a board pack)
  needs cutting down to a headline plus `Details:` (`-executive`).
- **Do NOT use for:** internal prose we write for ourselves: standards, task files, research notes,
  commit messages, PR bodies. Those keep the evidence-dense house style, and the standing
  plain-language rule already governs them. ⚠ **A dashboard is split by section, not excluded
  wholesale**: its own working detail (delivery bars, task tables, session log) stays evidence-dense
  and out of scope, but the overview a human reads first is exactly what `-executive` exists to gate.
  Not for translation, not for code, and never for deciding
  *what* to say.

## The Invocation Contract

**The register is never guessed.** Applying the wrong one is the defect this skill exists to prevent,
so a silent default would reintroduce it.

| Form | Surface | Precedence |
|---|---|---|
| `/jqit:language -enterprise` \| `-game` \| `-young` \| `-concise` \| `-executive` \| `-simple`, then `-security` for [the security layer](references/layers/security.md) | Claude | **1 — an explicit flag always wins** |
| `$jqit-language -enterprise` | Codex | 1 — ⚠ see the portability note below |
| `scripts/check-language.ps1 -Persona <p> [-Layer security]` | CI, and hand runs | 1 |
| no parameter | any | **2 — read the repo's binding** (below) — one of the three DELIVERABLE registers only |
| no parameter, no binding | any | **3 — refuse, and ask in one line** |

⚠ **`-concise`, `-executive` and `-simple` are always explicit, never a repo binding.** A repo's `CLAUDE.md`
binding names its DELIVERABLE register, the thing it ships, and neither a chat message nor an
owner-facing overview document is the repo's deliverable, so case 2 above can only ever resolve to
`enterprise`, `game` or `young`. Draft a chat message and pass `-concise` yourself, or cut an overview
document and pass `-executive` yourself: there is no fallback path to either. `-simple` is the register of
the owner's own Simple Style text, for chat and our own working documents (it is also the machine's baseline session
voice). It is never a client deliverable's register, and the checker
**refuses** it on a client file.

**The repo binding** is one line in the repo's `CLAUDE.md`:

```
**This repo's persona binding is `enterprise`.**
```

Find it with `Grep` for `persona binding` in `CLAUDE.md`. If there is more than one match, or none,
you are in case 3: **stop and ask**, naming the three deliverable registers (never `concise` here:
it is not a binding candidate). Do not infer a register from the repo's name, its language, or what
its copy currently looks like: the copy is what you were asked to fix.

**The override earns its place in mixed repos.** jqit.com.au writes its site copy as `enterprise`, its
`products/paulie/` landing page as `game`, and its `reading/` pages as `young`. The binding names the
majority register: the flag handles the rest.

## Run It

1. **Resolve the register** by the table above. Refuse if you cannot.
2. **Read that register's reference file, and only the one you resolved:**
   [enterprise](references/enterprise.md), [game](references/game.md), [young](references/young.md),
   [concise](references/concise.md), [executive](references/executive.md) or [Simple Style](references/eli5.md).

3. **Read the repo's glossary** if it has one (`CONTEXT.md`, or the path the binding names). Its terms
   are protected: never simplify, rename or "improve" a word the glossary declares, and its `_Avoid_:`
   lists are hard substitutions.

   With `-security`, read the layer file too and pass `-Layer security` to the checker.

4. **Rewrite or review**, applying that register.
   - **Keep every claim.** You may split, merge, shorten or reorder. You may not add a fact, name,
     number, date, quote or citation that is not in the source, and you may not lose one.
   - **Keep every disclosure.** A measurement, a caveat, a confidence level or a statement that
     something is unverified is content, not hedging.
5. **Run the deterministic checker** on the result before you hand it back:
   ```
   pwsh -File scripts/check-language.ps1 -Persona <persona> -Path <file> -ListText
   ```
   It enforces the mechanical subset and fails closed. It is the same script CI runs, so a clean local
   run is the same verdict the gate will give. `-Persona <enterprise|executive|concise> [-Layer security] -Prompt` prints that register's copy-the-prompt text instead.
   `-ListText` prints each finding with its file and line, for our own text. Without it, the checker prints counts and rule ids only. `spell-check.mjs` prints one line of counts unless it is given `--list`: counts only is the default for every path, because a client's copy can sit anywhere.

   ⚠ **If the copy does not live in a prose file, extract it to prose first and check that.** The
   checker is a prose linter, so a `.json`, a spreadsheet source or a `.tsx` reports **its own
   structure** as prose (one real question bank: 380 findings raw, 22 after extraction). Read
   [references/running-the-checker.md](references/running-the-checker.md) before you check anything
   that is not a plain prose file: it has the measured case, the extraction recipe and the HTML rule.

   ⚠ **Never filter the checker's output.** No `grep`, no `Select-String`, no `head`. A filter in the
   checking command has already swallowed a real `en-AU` finding on this estate, and it was nearly
   recorded as resolved. Read the whole run, every time. If it is long, that is information.
6. **Return** the rewrite, plus a short list of anything the register flags that a script cannot
   check: those are the judgement rows, and they are yours, not the gate's.

## What the Checker Does and Does Not Cover

The split is deliberate and comes from published evidence
([references/deterministic-subset.md](references/deterministic-subset.md), the full rule table).

- **Mechanised, and gated in CI:** American spellings (a real Australian dictionary, plus a short
  forbidden list for the US spellings that are real words in en-AU), the persona's banned phrases, em
  and en dashes, semicolons, curly quotes, emoji in prose, sentence and paragraph length, heading
  case, first/second-person mixing, the repo glossary's `_Avoid_:` substitutions and double negation.
  `concise` adds a whole-message word count (a target that warns, a cap that fails). `executive` adds
  four structural rules: the bold headline, the `Details:` marker, bullets outside the paragraph cap
  and a bullet length cap.
- **Exempt:** a directly quoted client answer, marked in one of four explicit ways (a blockquote, a
  fenced code block, a `<!-- client-text -->` line or an inline `<q>` span). The report always names
  how many spans it skipped. `<!-- language-ok -->` is the escape hatch, in two shapes.
- **Judgement, and yours alone:** passive voice, reading level, noun-cluster length, single negation
  in an instruction, tone, and whether a term of art belongs. **Neither passive-voice detection nor
  a readability formula is ever a gate**: a check that misfires on correct prose teaches people to
  bypass it.

Read [references/checker-coverage.md](references/checker-coverage.md) when you are reading a finding:
it has the dictionary rules, the exact exemption marks and the escape-hatch shapes.

## Prerequisites

**PowerShell 7 only**: pwsh 7.6 or later, no npm and no pip. The
checker is a single script with no external dependencies.

## Verify

This is a **review skill with a script half**, so both verifiers apply.

- **Judgement half:** `evals/evals.json`, seeded from the conflict cases in the verdict table
  (where a generic humanising pass gets it wrong). Every case is a rule where
  a register **overrides** the catalogue, plus the refuse-rather-than-guess precedence cases.
- **Script half:** `pwsh -File scripts/check-language.selftest.ps1` (fail-closed, exit 1 on any
  failure). Run it on pwsh 7 before shipping. Every rule has a positive fixture and a negative one. Prompts: `make-prompt.selftest.ps1`.

## Portability

Cross-vendor by construction: **one body, no vendor variants.** The skill reaches Codex through the
`~/.agents/skills/` surface that `jqit:readycheck` seeds, and Codex argument passing is observed, not
assumed: the evidence is in
[references/provenance-and-portability.md](references/provenance-and-portability.md).

## Built to Evolve

**learn → fix → regression-test → propagate.** When a run misses (a register applied
wrongly, a glossary term simplified, a gate finding the skill should have caught), log it in
`LEARNINGS.md`, fold the fix into the reference file or the checker, and **add the eval case or the
selftest assertion that would have caught it.** A learning without a test is a note.


**Your own library:** none is shipped and none is read by default: [references/own-library.md](references/own-library.md).

## Star Line

[Star line](references/star-line.md): words and rule.

## Gotchas

[references/gotchas.md](references/gotchas.md) mirrors `LEARNINGS.md`, each gotcha paired with its
guard. Read it before you change the checker, a fixture or a selftest row.

## Attribution

The pattern catalogue is the **`humanizer` skill** by blader, **MIT licensed**, itself based on
Wikipedia's *[Signs of AI writing](https://en.wikipedia.org/wiki/Wikipedia:Signs_of_AI_writing)*.
The sentence mechanics are the rules of **ASD-STE100 (Simplified Technical English)**, not its
dictionary. The full notice is in
[references/provenance-and-portability.md](references/provenance-and-portability.md).

## Anchor

`standards/JQiT_Agentic_Delivery_Framework.md` §1.1 Rule 1 (jqit-internal) is the rule this skill
carries. The evidence behind every register row is
kept internally (jqit-internal), and the external citations behind that are in the evidence's companion research report.
