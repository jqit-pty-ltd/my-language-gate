# Running the Checker: The Cases That Go Wrong

Read this when you are about to run `scripts/check-language.ps1` on anything that is not a plain
prose file, or when a run is long or red and you are tempted to trim the output. The command itself
is in `SKILL.md` step 5.

⚠ **If the copy does not live in a prose file, extract it to prose first and check that.**
The checker is a prose linter: it treats a run of non-blank lines as a paragraph, so a `.json`, a
spreadsheet source or a `.tsx` reports **its own structure** as prose. Measured on one real
question bank, both ways: **380 findings raw, 336 of them `paragraph-length`. 22 after extraction,
and none of them `paragraph-length`.** One flagged "paragraph" was the four-word option label
`"Yes, against ISA/IEC 62443-2-4"`. Pull the copy out: question text, option labels, headings,
notes, cover blocks. Put one string per paragraph into a scratch `.md`, and run the checker on that.
**A red gate on a non-prose file means nothing until you have done this**, and the 22 real findings
the extraction exposed included semicolons this register bans outright.

ⓘ **HTML source is prose to the checker, and since 1.3.0 it is counted as prose.** A hard-wrapped
`<p>` is one paragraph however many physical lines it spans, and a closing block tag ends it the
way a blank line does. So a page's raw run and its extracted run should agree. If the raw run
reports `paragraph-length` on a three-sentence paragraph, that is a checker defect to report, not
a layout to change (L7: the first fix for this was to lay a page out one sentence per line, which
is mangling copy to satisfy a counter).

⚠ **Never filter the checker's output.** No `grep`, no `Select-String`, no `head`. A filter in the
checking command has already swallowed a real `en-AU` finding on this estate, and it was nearly
recorded as resolved. Read the whole run, every time. If it is long, that is information.

