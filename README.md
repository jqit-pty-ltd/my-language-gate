# My Language Gate

**A writing register for the copy your reader sees, with a checker that holds the line.** You pick the reader. It applies one set of rules to match, and it keeps every claim you made.

Open source, MIT · Classification: **Public**

[Product Page](https://jqit.com.au/products/language-gate/) · [Report a Problem](../../issues/new/choose)

## What It Does

Copy reads differently for each reader. A client, a child and a teammate in a chat each need a different voice. One generic voice applied to all of them relaxes copy that a client is paying for.

The gate rewrites or reviews copy against the register that belongs to its reader. The register governs how the copy reads. It never changes what the copy says. You keep every claim, every number and every caveat.

## The Six Styles

| Style | Who reads it |
|---|---|
| Enterprise | Clients, auditors, partners and formal email. |
| Executive | Overview documents, where the reader acts on the headline alone. |
| Concise | Chat messages, short email replies and comments. |
| Young Readers | Young readers, in short plain sentences. |
| Game | Game copy. |
| Simple | Explains everything as if to a five-year-old. |

The register is never guessed. You name it, or the repository names it once. With neither, the skill refuses and asks you in one line.

## How It Works

1. **You choose the style.** Name it with a flag, such as `-enterprise`, or bind it once for the repository.
2. **It rewrites or reviews your copy.** It applies that style's rules and keeps every claim.
3. **The checker confirms the result.** The same script runs on your machine and in a pipeline. A clean local run gives the verdict the pipeline gives.

### What the Checker Covers

The checker enforces the mechanical rules and fails closed. It covers:

- American spellings, checked against an Australian English dictionary.
- Each style's banned phrases.
- Em dashes, en dashes, semicolons, curly quotes and emoji in prose.
- Sentence length, paragraph length and heading case.
- Mixed first and second person, and double negation.

It leaves some things to you. Passive voice, reading level, tone and whether a term of art belongs are judgement calls. No readability score is ever a gate, because a check that misfires on correct prose teaches people to bypass it.

## Use It

### Copy the Prompt

The prompt page works in any chat assistant. It writes one prompt for each style, and an optional security layer adds the security rules. Choose a style, copy the prompt and paste it into your chat. The page is static and works offline. It makes no network request and stores nothing.

### Run the Checker

The checker needs PowerShell 7.6 or later.

```
pwsh -File scripts/check-language.ps1 -Persona enterprise -Path <file> -ListText
```

Read the whole output on every run. A filter on the output has swallowed a real finding before.

## Not For

This is not a translator and not a code tool. It never decides what to say. It also does not suit internal prose that you write for yourself, such as task notes or commit messages.

## Attribution and Licence

The pattern catalogue comes from the `humanizer` skill by blader (MIT), which is itself based on the Wikipedia page [Signs of AI writing](https://en.wikipedia.org/wiki/Wikipedia:Signs_of_AI_writing). The sentence mechanics are the rules of ASD-STE100 (Simplified Technical English), not its dictionary. The full list is in [NOTICE](NOTICE).

My Language Gate is released under the [MIT licence](LICENSE).
