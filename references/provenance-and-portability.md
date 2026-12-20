# Provenance, Portability and Attribution

Read this when you need the history of why this skill replaced `humanizer`, the evidence that the
`-game` flag reaches Codex intact, or the full attribution and licence notes.

## Why This Skill Replaced Humanizer

This replaced the `humanizer` skill on 2026-08-20 (owner decision, ADF **v3.67** Rule 1). The reason
is worth carrying, because it is the failure this skill exists to prevent: **one generic voice applied
to every audience relaxed enterprise copy a client was paying for**, and guardi had to carve its
a client's workbook out of the rule the same week it was applied. The humanizer's 35-pattern
catalogue survives inside these registers. It is MIT and it is a good baseline. What is retired is
the assumption that one pass fits every reader.

## Portability

Cross-vendor by construction: **one body, no vendor variants.** The skill reaches Codex through the
`~/.agents/skills/` surface that `jqit:readycheck` seeds.

✅ **Codex argument passing is observed, not assumed** (reference machine, `codex-cli 0.148.0-alpha.9`,
2026-08-20). A deliberate validation run passed `-game` on the shared `~/.agents/skills/` surface. The
skill reported *"Resolved register: `game`. Explicit persona argument received: yes (`-game`)"*, applied
the game register, and **correctly left `Unlock the floating island` alone**. The literal mechanic the
old `humanizer-gate` used to fail. The negative control passed too: with no flag and no binding it
replied *"Which register should I use: `enterprise`, `game`, or `young`?"* and rewrote nothing.

That pair is what portability tier 2 asks for: the positive case **and** the refusal, because a
silently-dropped flag would resolve to the binding without saying so, which is the one failure this
skill's precedence design exists to make impossible.

## Attribution

The pattern catalogue these registers are weighted against is the **`humanizer` skill** by blader,
**MIT licensed**, itself based on Wikipedia's *[Signs of AI writing](https://en.wikipedia.org/wiki/Wikipedia:Signs_of_AI_writing)*
maintained by WikiProject AI Cleanup. The 35 patterns are reused with attribution. The per-persona
verdicts on them are ours.

The sentence mechanics are **ASD-STE100 (Simplified Technical English)**: its **rules**, deliberately
not its ~900-word approved dictionary. The per-repo glossary is our substitute for that dictionary,
and STE's own Technical Names and Technical Verbs rules are what make that legitimate rather than a
fudge.
