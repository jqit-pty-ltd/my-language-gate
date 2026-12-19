# What the Checker Enforces, and Why the Rest Is Not Gated

`scripts/check-language.ps1` implements exactly this table. **It is also the CI gate spec**: the
language gates in the product repos call this same script, so a clean local run is the same verdict
the gate gives.

The split is not a matter of effort. It comes from published evidence about what deterministic prose
linting actually delivers, gathered in the internal research report (jqit-internal).

## Gated: Fourteen Shared Rule Classes, Plus Four Structural Ones `Executive` Alone Carries

| Rule | `enterprise` | `game` | `young` | `concise` | `executive` | Mechanism |
|---|---|---|---|---|---|---|
| American spellings — the **Australian dictionary** (cspell + `@cspell/dict-en-au`), with a short forbidden-word list beside it and the old regex list demoted to a fallback | fail | fail | fail | fail | fail | dictionary |
| A word the dictionary does not know that is **capitalised** — almost always a name | warn | warn | warn | warn | warn | dictionary |
| Persona banned-phrase list | fail | fail | fail | fail | fail | existence |
| Em and en dashes | fail | **warn** | fail | fail | fail | existence |
| Semicolons | fail | **warn** | fail | **off** | fail | existence |
| Curly quotes | fail | fail | fail | fail | fail | existence |
| Emoji in prose | fail | **warn** | **warn** | fail | fail | existence |
| Sentence over the word cap | fail (25) | fail (25) | fail (12) | fail (30) | fail (**20 body** — the headline has its own 30-word cap, below, and is exempt from this one) | metric |
| Paragraph over the sentence cap | fail (6) | fail (4) | fail (3) | fail (4) | fail (**2**, and a bullet, table row or heading never counts toward it — see `[bullet-length]` below) | occurrence |
| Heading case (Title for enterprise, sentence for the rest) | fail | fail | fail | fail | fail (sentence) | capitalisation |
| First/second-person mixing (*me/my* beside *you/your*) | fail | fail | fail | fail | fail | consistency |
| Glossary `_Avoid_:` substitutions | fail | fail | fail | fail | fail | substitution, per repo |
| Double negation | — | — | fail | — | — | existence |
| Whole-message word count | — | — | — | **target 120 warn, cap 200 fail** | — | metric |

**`executive` gates four more rule classes no other register has, because this register checks the
document's own SHAPE first (C150), not only its sentences:**

| Rule | Severity | Mechanism |
|---|---|---|
| `[headline]` — the first prose line must be bold (`**...**`), exactly one sentence, at most 30 words | fail | structure — the ONE line in the whole scan this applies to; see `Test-JqitExecutiveShape`. In a `-Base` diff scan it is judged only when the added lines include the document's own first prose line; a bullet added mid-page is not a headline |
| `[details-line]` — a line reading exactly `Details:` within two lines after the headline | fail | structure — same diff-scan rule as `[headline]` |
| `[bullet-length]` — a bullet runs at most two physical lines; a wrapped line counts by characters, cap 240 | fail | structure |
| `[narrative]` — a heading named exactly `Session log`, `Narrative`, `History` or `Gotchas` | **warn, never fail** | existence — the fix is a filing decision only the author can make |

These four are why `executive` needed its own function (`Test-JqitExecutiveShape`) rather than a new
row in the per-line pipeline: each one needs context a single line does not carry: which line is
first, a two-line lookahead, or a span across several physical lines (the same reason L2 and L7 exist
for the fence and paragraph rules).

**`warn` means reported and counted, but exit 0.** It is used where the rule is a house preference
rather than a register requirement, so a repo is told without being blocked. **`off`** (semicolons,
`concise` only) means the check does not run at all for that persona: a deliberate, owner-ruled
allowance (2026-09-04: "parentheticals and semicolons ALLOWED: they are how a packed sentence stays
one sentence"), not an omission. **The whole-message word count is the one rule with two severities
on the SAME persona**: the only register short enough, and read in one sitting often enough, that a
whole-message cap makes sense at all: crossing 120 words warns (exit 0, "trim before sending"),
crossing 200 fails. A dense but genuinely short message (a file name, a date, three names) can pass
120 without being wrong, which is why the lower number never gates on its own. See
the `concise` register's "Why the target and the cap are different numbers" for the reasoning, and
`evals/fixtures/concise-worked-example.md` for the measured proof: the `enterprise` draft of the
canonical worked example is 139 words (one warning, zero failures), and a synthetic fixture padded
with the register's own hardest-banned filler crosses 200 (one failure, plus a banned-phrase failure
from the same padding).

## Not Gated: Five Classes, and Each One Has a Reason

These belong to the skill at authoring time. **None of them is ever a gate**, and a future change that
adds one to CI should read this section first.

| Rule | Why not |
|---|---|
| **Passive voice** | Detection is regex approximation. The widely-deployed implementation is an auxiliary-verb pattern plus a catch-all `[\w]+ed` with **no part-of-speech tagging at all**, and the vendors that do apply linguistic analysis publish their failure modes and concede *"it will never be possible to get our analysis 100% right"*. A gate that fails correct prose gets bypassed, and then it protects nothing |
| **Reading-grade target** | The formulas score surface counts, not difficulty. *"The haughty zealot observed that the hovel was pristine"* scores as fifth-grade. And the US federal position is explicitly that reading level should follow the audience rather than a fixed number |
| **Noun-cluster cap** | Exact only with part-of-speech tagging. A capitalised-run heuristic misfires on every proper name, which in a game repo is most of the nouns |
| **Single negation in an instruction** | *"Do not share your password"* is correct and necessary. Only the **doubled** form is safely mechanical, and that is gated |
| **Tone, register fit, whether a term of art belongs** | No published mechanism exists. This is the judgement the skill is for |

## Design Rules the Checker Follows

- **Added lines only** in CI mode (`-Base <ref>`). A gate that fails on prose somebody else landed
  blocks unrelated work, and people learn to route around it.

- **Fail closed on an empty scan set.** A gate given no files and no globs **fails**, because a gate
  scanning nothing reports green and is worse than no gate.
- **Refuse an unknown or absent persona.** Never default. Applying the wrong register is the defect
  the whole skill exists to prevent, and a default would reintroduce it in the one place nobody looks.

- **An escape hatch, two shapes (C292):** `<!-- language-ok -->` alone on its own line (nothing
  else on it) carries FORWARD over the block that follows, every line up to and including the next
  blank line. This is the marker's natural position, right after an owner quotation, and a per-line-
  only rule there protected nothing but a blank line. `language-ok` appearing INLINE — alongside
  other content on the same line, exempts only that one line, as before. Deliberate exceptions
  exist, and the alternative to an escape hatch is a weakened rule.
- **Skip code.** Fenced code blocks, inline code spans, link targets, HTML attributes and YAML
  frontmatter are not prose and are not scanned. The rule governs the words we write, not the tokens a
  platform reserves.
- **`-WarnOnly` for staged rollout.** A repo with a backlog of existing violations gets the findings
  without the block, per the precedent that a warning never becomes a hard gate on an unrelated
  commit.
