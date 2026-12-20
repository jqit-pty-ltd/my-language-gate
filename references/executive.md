**The executive register defines short owner-facing summaries and their shape.**
Details:

# The Executive Register

**Contents**

- The shape
- Action titles
- Why the headline and `Details:` are mechanical, not stylistic
- No narrative: the fourth reader this register refuses
- The morning brief
- A Board Pack: Slide Text and the Lens Run
- The pattern verdicts
- The glossary
- Worked example

**Who reads it:** the owner reading an overview, dashboard, brief, or status page.

A client's board may read a board pack.

**Where it applies:** owner-facing overviews and a client's board pack. It never applies to chat
or a repo's default deliverable.

**The one-line test:** can the reader act on the headline alone, and only open `Details:` if they need
the reasoning?

This register governs words. Brand profiles govern typeface, colour, and symbols.

The `qa-ui` and `ppt` checks enforce those brand rules.

⚠ **This file is never a PERSONA scan target.** The en-AU dictionary in `qa-skills.yml` still scans
every `references/*.md` file. This file must avoid American spellings and misspellings.

It demonstrates the executive shape and quotes the owner's wording. Its worked example shows bad
"Before" text.

The persona checker would report findings here, as it would for a repo's own `CLAUDE.md`.

No gate scans this file with its persona, just as no gate scans the `enterprise` reference file.

⚠ **Owner ruling, 2026-09-05 13:2x, shape ruled live on a preview (C150).** Trigger: *"A decision you
must make, one line of concise summary, but ele5 language style description, so from executive
perspective, i can focus on the concise summary, but if i dont understand, i can read the ele5 style <!-- language-ok -->
explanation"*, refined the same sitting: *"i agree with the executive output style, build it like a
combination of ele5 and concise."* This register is that shape, word for word.

It began as the `jqit:executive` output style for owner updates.

On 2026-09-05 it became a document register too. ⚠ **Owner ruling, 17:5x:** "language -executive use
same as executive outputstyle." One body has no audience, heading, or deck variants.

⚠ **Owner ruling, 2026-09-11 17:5x**, on a Guardi
Pulse screenshot in sentence case: *"sentence case in heading or title does not looks professional"*,
then *"1 and re-run on Guardi UI"*. Option 1 applies enterprise Title Case to headings.

It adds no new mode. A client's board pack is the second audience.

The owner said it would use this register (17:5x: *"also the language -executive is helpful, and will
be used for a client's board pack"*).

Keep each term of art and explain it on first use.

"Essential Eight" stays with a same-line explanation.

## The Shape

| Mechanic | Value |
|---|---|
| Headline | line one, **bold**, one sentence, the numbers in it, the pick if there is one |
| Headline cap | **30 words** |
| `Details:` | its own line, within two lines of the headline |
| Diff scan (`-Base`) | the headline and `Details:` rules judge the scan only when the added lines include the document's own first prose line. A bullet added mid-page is not a headline |
| Body | bullets and small tables only — **never a prose paragraph** |
| Sentence cap (body) | **20 words** |
| Paragraph cap (outside a bullet, table row or heading) | **2 sentences** |
| Bullet cap | **two lines** (240 characters on a wrapped line) |
| Term of art | explained in plain words right after its first use |
| History or narrative | not here — it belongs in a log file the overview links to |
| Semicolons | **banned** — a comma, or two sentences |
| Em and en dashes | **banned** — a comma, a colon, a full stop, or parentheses |
| Quotes | straight, never curly |
| Heading case | Title Case in headings, labels, section titles and tab names — the enterprise rule (small words lower unless they close the phrase; acronyms kept); body prose stays sentence case |
| Voice | active; explicit subject |
| First mention of an id | a task id, PR number, session name or C-number carries a short plain-words tag in brackets on first mention — `w145 (the paperwork gate before QA)` (C313) |
| Action title | sentence case, one finding sentence, under 20 words - see Action titles |

## Action Titles

Owner ruling, 2026-09-11 18:5x: *"we dont have any defination in executive lanauge for <!-- language-ok -->
Action titles? if not, add it in"*.

Labels use Title Case. Action titles stay sentences.

**Definition.** An action title states a finding in a full sentence.

The deck standard `jqit:ppt` calls it an assertion title. It has a subject, a verb, and usually a
number.

Examples include "0 of 6 controls have not been assessed" and "7 decisions requested".

**Rule.** An action title is body prose. Use sentence case and one sentence under 20 words.

End without a full stop and include the number.

Use Title Case for labels, such as section names and table headers. A label has no verb or finding.

**The test:** a title that could be false is an action title. A title that only names something is a
label.

See `jqit:ppt`'s `SKILL.md` (its assertion-title rule) for the deck-authoring side of the same rule.

## Why the Headline and `Details:` Are Mechanical, Not Stylistic

The other checks in this skill judge prose. This register checks the document's **shape** first.

C150 addressed the owner who must read the whole file to find the key line.

The headline must carry the decision, loss, milestone, or ask. `Details:` introduces the working for
readers who need it.

A headline over 30 words breaks this pattern. A missing `Details:` marker breaks it too.

## No Narrative: The Fourth Reader This Register Refuses

A **`Session log`**, **`Narrative`**, **`History`**, or **`Gotchas`** heading belongs in a working file.
Overview documents and working logs should be separate.

C150 says: *"no narration of steps taken, no tool-by-tool commentary, nothing that belongs on the board
instead of in front of the owner."*

The checker warns on those headings. Authors can link to the log.

A hard gate could stop a document mid-edit for a reason a script cannot judge.

## The Morning Brief

The morning brief uses one versioned template at `docs/templates/morning-brief-template.md` in the
governance repo. That template defines its shape.

The owner's rule of 2026-10-21 says to use the latest template each day.

This section names the checks. The template wins if details differ.

A template change takes effect on the next render.

Run `check-language.ps1 -Persona executive -MorningBrief -Prep <prep> -Governance <repo> -Path <brief.md> -ListText`.

This switch checks the whole brief's shape and its summary bullets.

A brief opens with a summary, not a headline and `Details:` pair.

Without `-Prep`, the check warns that it skipped the prep comparison. Without `-Governance`, it warns
that it skipped the template version check.

Other executive documents are unchanged.

| Mechanic | Value |
|---|---|
| Template line | line 1 is `<!-- template: morning-brief v<version> -->` and the version is the one on governance `origin/main`, read with `git show` at gate time (`brief-template`). A governance template that cannot be read fails; a missing `-Governance` warns |
| Template screening | the shared reader refuses a template over 64 KiB or carrying a control character other than tab, CR and LF; the render refuses a raw HTML tag or a `javascript:` link outside a comment, a `{{placeholder}}` and a code span, because the template's lines reach the owner's preview. A refused template throws and no brief is written |
| Bone Status | a bare lozenge only on a bone a generated check measured; the caller passes that set (`-MeasuredBones a,c`, from the bone map and the prep file, never from the brief) and every other bone must say `(lead's judgement)`. With no set given the label is not judged (library use) |
| Sections | four `##` headings, in this order: Executive Summary, Rate Card, Decisions, Actions. No appendix (`brief-no-appendix`). Nothing, and no table, sits before the summary (`brief-order`) |
| Section 1 | three parts in order: the **High-level summary** (two or three bullets, one sentence and **12 words at most** each, no machinery names), the **five-bone table** `Bone, What it is, Status, Where it stands` (rows `a` to `e`), and the **ladder** with the six columns `P, C (2a), C (2b), U, Q, S` and the rows `Status, What happened, Remediation` (`summary-*`, `brief-bones`, `brief-ladder`) |
| Lozenge | every status is one lozenge in a code span: `🟢 ON TRACK`, `🟡 AT RISK`, `🔴 OFF TRACK`. A circle or the words outside a code span, or a pair that does not match, fails (`brief-lozenge`). A bone's Status is a measured check, or the lead's judgement and says so: the lozenge followed by `(lead's judgement)` |
| Ladder remediation | an on-track column reads `None needed.`; a column that is not on track carries one action as `action (who, when)` (`brief-remediation`) |
| Names the check | with `-Prep`, every non-green row of the prep file (a `## <row name>` section, a status table row or a `name: RED` line; the service maps to its default column and an explicit trailing tag `[P]`, `[2a]`, `[2b]`, `[U]`, `[Q]` or `[S]` wins, `[UX]` reads U and the old joint `[Q&S]` reads Q) sits in a column that reads the same or worse, and that column's "What happened" or "Remediation" names it, with a remediation in the column (`brief-names-check`). A row with none of the generator's status words, or a `-Prep` file with no readable row, warns |
| Rate Card | parts (a) to (d) in the template's words and order. Part (a) opens with the Azure startup credit row and every Verdict cell opens with a lozenge; part (c) is three bullets, the last `Advice:` (`brief-rate-card`) |
| Runner pools | from template v0.3, a table whose header starts `Pool` sits in the Rate Card, one row per pool; every cell is a figure or `not measured: <why>`, never blank (`brief-runner-pools`). A template that carries the table and a brief that lost it fails too |
| Decisions | the count line, then a table `# · Lead decision · Why it matters`, or the one sentence "No overnight decisions." (`brief-decisions`) |
| Actions | the opening line `n items need you. Rationale reads: ...`, a table with the four columns `# · Action · Rationale (target · P C U Q S) · Recommendation`, a Rationale cell that **opens with a target tag** (`bone a` to `bone e`, `plumbing a` to `plumbing e`, or `delete`, then a middle dot: `brief-target`), a Recommendation that opens with a bold Yes, No, Hold, Defer or Noted, the reply line, and the Since block (`brief-actions`, `brief-since`) |
| Placeholders | every `{{...}}` is filled before print. The Azure helper's fail `brief-fill-azure`, the lead's fail `brief-lead-remediation` (and the generator hints block, which the lead deletes), and one only the generator owes fails `brief-generator-gap`: a render defect, not the lead's. A freshly rendered brief fails the first two by design and nothing else |
| Machinery names | none in the summary bullets: say "the fleet", "a worker", "the start gate" (function names, file names, lane, hook, orchestrator and tick words all fail; a check's own name passes) |
| Numbers | live in the tables; a percentage, decimal or currency figure in a summary bullet warns |
| Template v0.4 | the brief's own template line picks the rules (owner, 22 October 2026): v0.4 or later is judged by the rows below, v0.3 by the rows above for one release. Section 1 is two tables in ONE layout, `Description, Status, Risk, Remediation`: the **six bones** Cross-platform, Scalable (named Hybrid in v0.4, which keeps that name), Anytime, Anywhere, Any device, Foundation (`Bone`), and the six ladder rows P, C (2a), C (2b), U, Q, S (`Ladder`), both with the exact header (`brief-bones`, `brief-ladder`). A Status is exactly one lozenge, and no cell repeats `(lead's judgement)`: the line above the table says it once. Remediation is judged per row: an on-track row reads `None needed.`, any other row carries bullets (`brief-remediation`) |
| Cell register (v0.4) | every table in the brief: a cell with two or more sentences and no `• ` bullet is a paragraph in a table, and a sentence over 20 words in a cell fails (`brief-cell-prose`). A lozenge stands first in its cell on its own line (`lozenge<br>• ...`) and is never split (`brief-lozenge`); a no-break space (U+00A0) between the circle and the words, or between the words, is accepted so a lozenge can be made unbreakable |
| Actions (v0.4) | the Rationale header reads `Rationale (bone · P C U Q S)`; a Rationale cell opens with one of the six bone names or `Delete`, then the middle dot and the readings that are not none. A letter a to e, `bone x` and `plumbing x` are findings: no engineering tag reaches the brief (`brief-target`). An Action cell opens with one bold line, then bullets (`brief-actions`) |

**The lozenge** is a coloured circle with capital words in a code span.

Confluence and VS Code show it as a rounded box. The terminal highlights it.

There are three states. Use `🟡 AT RISK` when a value is not measured, and explain why.

Judgement rows are not gated because the checker cannot read meaning.

They include outcome-first wording, no narrative, and plain Simple Style in Actions.

The 72-hour recall before a recommendation is judged too. Generic rules still apply to summary bullets.

## The Pattern Verdicts

**Keep, as written, same as `enterprise`:** inflated importance claims · sales language · avoiding
*is*/*are* · false *from X to Y* ranges · em and en dashes · curly quotes · emoji outside the status
glyphs (`✅`/`❌`/`⚠`, per SKILL.md's `Get-JqitAllowedStatusGlyphs`) · chatbot leftovers · filler phrases
· generic positive endings · announcing the next point · forced punchlines · formulaic sayings ·
fake-candid openings.

**Kept, and load-bearing:** measurements, caveats, confidence, and uncertainty are content.

Dropping them to clean up a headline is the defect this style catches. Every other style keeps them too.

**Overridden (the shape rule that has no equivalent elsewhere in this skill):**

- **Prose paragraphs are refused.** Use bullets or table rows instead.
  A two-sentence run between bullets is the ceiling, not a target.
- **Explain each term of art on first use.** The second reader may not know it.
  Keep "Essential Eight" and explain it in plain words on the same line.

## The Glossary

Same rule as every other register: the repo declares its terms in `CONTEXT.md`, and a term already on
that glossary is never simplified out. It is kept, and explained the moment it appears, per the
override above.

## Worked Example

**Before** (a reply in the house evidence-dense style, not this register)

> The worker dontAsk hook landed today. Previously, when a launched worker hit a permission gate with
> nobody watching, it would ask and then sit frozen until someone noticed and clicked through — this
> happened overnight on 2026-09-04 and cost roughly five hours across two workers. The fix denies the
> tool call outright with a reason printed to the transcript, so the worker can read the denial and
> route around it instead of freezing. This is now the default for every worker session regardless of
> terminal type, and the PR (#950) also updates the supervisor skill's brief template and adds a
> roll-call check. Twenty-three merges landed today in total across all lanes.

**After** (`executive`)

> **Merged #950: the worker "never ask, deny with a reason" hook is in, so last night's freeze cannot
> recur, with 23 merges landing today.**
>
> Details:
>
> - Last night: a worker asked a question and nobody answered. Two workers sat frozen for hours.
> - Now: a worker is never asked. It gets a **no** with a reason and keeps going.
> - Proof: the exact command that froze last night was run again. Refused in 18 seconds. No question
>   on screen.
>
> | Before | After |
> |---|---|
> | Asks, waits for a click | Says no with a reason |
> | Frozen till morning | Worker carries on |
> | Only in a terminal | Every window type |

The headline carries the outcome and count in bold, under 30 words. `Details:` sits on its own line.

Three short bullets replace the walkthrough.

A small table compares before and after.
The example keeps the PR number and merge count because they support the decision.

The tool-by-tool narration is dropped.

The PR body records which files changed. The owner sees only the outcome.
