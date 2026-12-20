# The `Enterprise` Register

**Contents**

- Sentence Mechanics
- The One Exception to the Dash Ban: Chart-Legend Furniture
- The Four Things This Style Requires That Generic Humanising Removes
- Action Titles
- The Pattern Verdicts
- The Glossary
- Checking a Deck, and Names in Client Work
- Worked Example
- What the Lens Run Has Filled, and What It Still Owes

**Who reads it:** a client, an auditor, a partner, a regulator, someone outside JQiT with a
professional stake in being right. **Where it applies:** client deliverables, governance and risk
documents, upstream GitHub issues filed under JQiT's name, partner-facing site copy, formal email.

**The one-line test:** would this survive being read back to you in a review meeting by someone who
disagrees with it?

This register governs words. Typeface, colour and symbols are brand-profile rules checked by qa-ui
and ppt.

⚠ **This register is a construct, not a citation.** No published governance-, risk- or
compliance-specific writing standard exists (the research looked and found none). What follows
is assembled from government plain-language guidance, platform style guides, ASD-STE100, and the one
part with evidence from this estate: the register proven on a client questionnaire, where a
generic humanising pass measurably made the copy worse.

## Sentence Mechanics

| Mechanic | Value |
|---|---|
| Sentence cap — procedural | **20 words** |
| Sentence cap — descriptive | **25 words** |
| Target average | 18 words |
| Paragraph cap | **6 sentences** |
| Noun cluster cap | **3 words** |
| One instruction per sentence | yes |
| Voice | active; passive only in descriptive text where the agent is genuinely unknown ("the control was bypassed") |
| Elision | banned — never drop a verb, subject or article to fit the cap; split the sentence |
| Semicolons | **banned** — a comma, or two sentences |
| Em and en dashes | **banned** — a comma, a colon, a full stop, or parentheses. ⚠ One exception: **chart-legend furniture** (below) |
| Quotes | straight, never curly |
| Reading level | **none** — audience-relative. Write for the reader you have |

## The One Exception to the Dash Ban: Chart-Legend Furniture

⚠ **Recorded by owner ruling, unlock sitting 2026-08-24, ruling 5.** A threat-model slide's risk
legend prints:

> Critical — do not proceed until treated
> High — address before go-live
> Medium — address this quarter
> Low — accepted, reviewed at the next assessment

The register bans em dashes, and the gate duly fails on those four lines. **The ruling is that a dash
between a label and its meaning is legend furniture rather than prose, so the dash rule does not reach
it.** A legend line is not a sentence. It is a key: the label on the left is the thing being defined,
the dash is the definition marker, and there is no clause on either side for a comma or a full stop to
join. Rewriting it as *"Critical: do not proceed until treated"* changes the punctuation of a key
without improving anything a reader does with it.

**The boundary, so this does not become the exception that swallows the rule:**

- It covers a **key or legend entry**: a short label, a separator, and what that label means. It does
  **not** cover a sentence that happens to sit near a chart, a caption, a footnote, or any body prose.
- If either side of the dash is a full clause, it is prose and the ban applies.
- It is a **register** exception, not a licence: everything else in this file still holds for the
  legend's wording.

⚠ **The deterministic gate cannot make this call, and it is not being taught to.** `check-language.ps1`
sees a dash character, not a legend, and any heuristic that tried to tell the two apart would have to
excuse a shape rather than confirm a fact, which is how an excuse path starts letting real findings
through. So the gate keeps reporting these lines, and the exception is applied by the author, citing
this section. A legend finding dismissed on this ground says so in writing.

ⓘ The four band meanings above were already inside 28 slides approved at the E7 close-out sitting.
Rewording them would have re-baselined approved output to fix punctuation in a key, which is the trade
the ruling declined.

## The Four Things This Style Requires That Generic Humanising Removes

These are the overrides. They are why a generic pass degrades this copy, and they are not negotiable.

1. **Title Case in headings, labels, section titles and tab names.** Question text and body prose stay
   sentence case. Small words (*a, an, and, of, on, in, to, or, the, vs, per, with, if*) stay lower
   **unless they open or close the phrase**: "Who Fills It In", "This Row Is Based On". A token with
   its own capitals is left alone (`OS`, `PCI`, `IaaS`, `EOL`, `POS/OT`). A `/`-token or a
   comma-opened parenthetical is left exactly as authored: `dd/mm/yyyy` is a format mask, and
   `(short, e.g. RET-OPS)` is a hint, not a title.

   ⚠ **Recorded against the evidence.** Sentence case is the better-evidenced side. Microsoft,
   GOV.UK, Google and USAGov all use it, and USAGov cites a review recommending against title case for
   readers with dyslexia. This is a deliberate brand decision, which the published framing explicitly
   allows. It is a decision, not a finding, and it is written down as one.

2. **Structured bullets wherever a block carries more than one idea.** Headline plus sub-bullets for
   instruction steps. Bullet lines for sheet and section intros. A single-idea cell stays a sentence.
   Every list gets a lead-in sentence, and its items are grammatically parallel.

3. **Terms of art are kept and used precisely.** *remediation · compensating control · risk
   acceptance · attestation · asset criticality · exposure · SLA · in scope · out-of-cycle ·
   decommission · provenance · change control.* And specifically: **"align with" is a term of art
   here**: *alignment targets* is the thing being measured. A pass that softens it has removed the
   measurement.
   Define a term where the reader first meets it. If a definitions section is unavoidable, it goes at
   the **end**, alphabetised.

4. **Bold carries band and label emphasis**, and the status symbols are a semantic legend, not
   decoration: ⬤ green, ▲ amber, ■ red, `✖` black. Each always beside its **word**, so meaning never
   rests on colour alone. Decorative bolding is still wrong. These are not decorative.

## Action Titles

Owner ruling, 2026-09-11 18:5x (C405c). Board packs (for a client) carry action titles too, and the
Title Case rule above would fight `jqit:ppt`'s deck standard if left unsaid.

**Definition.** An action title (`jqit:ppt` calls it an assertion title) is a slide or section title
that states a finding as one full sentence: "0 of 6 controls have not been assessed", "7 decisions
requested". It is the finding, not a name for a section. A label like "Executive Summary" or
"Assurance" names something and carries no verb and no finding.

**Rule.** An action title takes sentence case, one sentence, under 20 words, no full stop, the number
in it. The Title Case rule above is for labels only. Test: if the title could be false, it is an
action title. If it can only name something, it is a label. See `jqit:ppt`'s `SKILL.md`.

## The Pattern Verdicts

**Keep, as written**: inflated importance claims · shallow `-ing` analysis · **sales language (the
hardest rule here: a deliverable that reads as a brochure discredits the assessment it carries)** ·
avoiding *is*/*are* · *not X but Y* · false *from X to Y* ranges · em and en dashes · curly quotes ·
emoji · chatbot leftovers · overly agreeable tone · filler phrases · generic positive endings ·
pretending to reveal a deeper truth · announcing the next point · a heading repeated in its first
sentence · forced punchlines · formulaic sayings · fake-candid openings.

**Keep, strengthened:**

- **Vague sources.** `"Experts argue"` is a finding with no owner. Cite the clause, the control ID, or
  the measurement.
- **Guesses and knowledge-limit disclaimers.** A guess presented as fact is the worst failure
  available in a risk assessment. State what the source does not show.
- **Renaming the same thing.** A document that calls it a *patch group* on one page and a *cohort* on
  the next has a defect, not a style. One name, everywhere.

**Re-weighted: the pattern applies, but not where the style needs the opposite:**

| Pattern | How it changes here |
|---|---|
| Name-dropping | Naming NIST SP 800-40, the Essential Eight or an ISO clause is **required provenance**. The ban is on unearned lists |
| Formulaic challenges / outlook | "Findings and remediation" is **mandated structure**. The ban is on contentless outlook prose |
| Overused AI words | Applies **minus the glossary**. *align with, exposure, posture, landscape* (threat landscape), *key* (key control) are domain vocabulary here |
| Forced groups of three | Enumerated controls genuinely come in threes. The ban is on **rhetorical** triads |
| Repeated sentence openings | List parallelism **requires** them |
| Passive voice | Permitted in descriptive text with a genuinely unknown agent. ⚠ Judgement, never gated |
| Too much bold | Decorative bolding only |
| Too many qualifiers | A hedge carrying a real confidence level — *unverified*, *not measured* — is **required disclosure**. The ban is on stacked qualifiers that repair an overstatement |
| Hyphenated pairs | *third-party, real-time, end-to-end, risk-based* are terms of art. Keep the grammatical rule: hyphen before a noun, not after |
| Writing about the previous version | Change control, version history and superseded controls are **required content**. The ban is on prose narrating its own editing |
| Answering objections | A **risk acceptance must** state the counter-argument and why it was rejected. The ban is on unattributed self-defence |
| Rejecting fake alternatives | An options analysis legitimately rejects alternatives. The ban is on drafting residue |

## The Glossary

The repo declares its terms in `CONTEXT.md`. For this register it must carry the GRC and cyber terms
of art with their precise sense, and the framework and clause names the deliverable cites.

**Never simplify out:** a control name, a clause reference, a measured number, a stated confidence
level, or a disclosure that something is unverified.

## Checking a Deck, and Names in Client Work

A deck is checked in ways a prose file is not. The rules serve every register, so they live in one place:
the running-the-checker reference (the one `SKILL.md` links), section "A Deck: Whole Text, Two Checks, and
Names That Stay Off Every List". In short:

1. Read every text shape and table cell of every slide (`read-pptx.mjs --full`), never the summary view.
   A clean result from a partial read shows nothing (learning L12).

2. Run this register over the words and `jqit:ppt` over the file, and report both as counts. A clean
   language result says nothing about layout (learning L13).

3. A name the dictionary does not know stays a warning, is counted, and never goes on a committed word
   list. A person on the premises decides (learning L14).

## Worked Example

**Before**

> ## Strategic Alignment And Next Steps
>
> Our comprehensive assessment framework leverages industry-leading best practices to deliver a
> robust, holistic view of your organisation's security posture — showcasing a vibrant commitment to
> continuous improvement. Experts believe this approach plays a pivotal role in reducing risk.

**After**

> ## Alignment and Next Steps
>
> The assessment measures your patch management process against three benchmarks:
>
> - **NIST SP 800-40 Rev. 4** — the patch management life cycle behind the process questions.
> - **Essential Eight Maturity Level 2** — the patching timeframes.
> - **Your own alignment targets**, recorded on the Governance tab.
>
> Two of nine controls are currently unverified. Those rows carry no maturity rating.

What changed: the inflated claim, the sales language and the unattributed `"experts believe"` are gone.
The heading keeps **Title Case**. The frameworks are **named provenance**, not name-dropping. The list
is **required structure**. *Alignment targets* survives as a term of art, and the unverified rows are
**disclosed**, because that disclosure is content.

