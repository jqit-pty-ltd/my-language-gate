# What the Checker Does and Does Not Cover

Read this when you are reading a finding and need to know whether the checker owns the rule, how
the en-AU dictionary decides, what the client-quote exemption covers, or which rules are judgement
and so yours alone. The split is deliberate and comes from published evidence, not from convenience.
The full rule table is in the deterministic-subset reference, linked from `SKILL.md`.

**The escape hatch is `<!-- language-ok -->`, in two shapes** (C292; the full rule, including the
carry-over boundary, lives in the deterministic-subset reference): alone on its own line it carries
FORWARD over the block that follows, every line up to and including the next blank line, its natural
position right after an owner quotation, while inline, alongside other content, it exempts only that
one line.

- **Mechanised, and gated in CI:** American spellings, the persona's banned-phrase list, em and en
  dashes, semicolons, curly quotes, emoji in prose, sentence length, paragraph length, heading case,
  first/second-person mixing, the repo glossary's `_Avoid_:` substitutions, double negation, and (for
  `concise` only) a whole-message word count: a target that warns and a cap that fails. **For
  `executive` only**, four structural rules with no equivalent in any other register: a bold one-line
  headline capped at 30 words, a `Details:` marker within two lines of it, bullets excluded from the
  2-sentence paragraph cap (the mandated body IS bullets, never a prose paragraph), and a bullet capped
  at two lines / 240 characters, plus a WARNING (never a fail) on a heading named `Session log`,
  `Narrative`, `History` or `Gotchas`, since the fix there is a filing decision only the author can
  make.

  **The en-AU rule is a real Australian dictionary** (cspell with `@cspell/dict-en-au`), not the list
  of nine regexes it was until 2026-09-04. Two things follow from that, and both matter when you read
  a finding:
  - **A dictionary alone cannot see American spelling.** It flags non-words, and about a third of the
    US/AU pairs are real words in en-AU: `organization`, `catalog`, `gray`, `analog`. Those live in
    `assets/flagwords-en-au.txt`, a short forbidden list beside the dictionary. Two thirds
    (`organize`, `behavior`, `center`, `defense`) the dictionary rejects on its own and are
    deliberately not listed.

  - **A word it does not know is not always a mistake.** A capitalised unknown word is reported as a
    likely NAME and only warns, because a dictionary cannot judge whether `Tamsin` is spelt right,
    only that it has not met it. A correct term of art goes on `assets/words-jqit.txt` (estate-wide)
    or the repo's own `cspell.json`. A misspelling gets fixed. An American spelling never goes on
    either list.
- **A directly quoted client answer is exempt from every rule above (C191), and the
  gate says how many spans it skipped rather than staying silent.** A gate that corrects a client's
  own spelling or sentence length is a defect in the gate, not in the client. Four EXPLICIT marks
  only, because a bare quote character would silence our own quoted headings estate-wide: a Markdown
  blockquote block, a fenced code block, a whole line carrying the `<!-- client-text -->` marker
  (table rows included), or an inline `<q>...</q>` span (only the span, never the rest of that
  line). The report line always names the count: `skipped N client-quoted spans (M lines)`, zero
  included, so a reader never has to wonder whether the exemption ran.
- **Judgement, and yours alone:** passive voice, reading level, noun-cluster length, single negation
  in an instruction, tone, and whether a term of art belongs. ⚠ Passive-voice detection is regex
  approximation whose own vendors concede it *"will never be … 100% right"*, and readability formulas
  score *"The haughty zealot observed that the hovel was pristine"* as fifth-grade. **Neither is ever
  a gate.** A check that misfires on correct prose teaches people to bypass it.
