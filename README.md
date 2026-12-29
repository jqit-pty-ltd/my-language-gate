<div align="center">

<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="logo-dark.svg">
    <img src="logo.svg" height="96" alt="">
  </picture><br>
  My Language Gate
</h1>

<p align="center">
  <a href="https://github.com/jqit-pty-ltd/my-language-gate/releases/latest"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/github/v/release/jqit-pty-ltd/my-language-gate?label=release&labelColor=F4F2FB&color=7C3AED" /><img alt="Release" src="https://img.shields.io/github/v/release/jqit-pty-ltd/my-language-gate?label=release&labelColor=0B0B14&color=7C3AED"></picture></a>
  <a href="LICENSE"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/badge/licence-MIT-5B21B6?labelColor=F4F2FB" /><img alt="Licence: MIT" src="https://img.shields.io/badge/licence-MIT-5B21B6?labelColor=0B0B14"></picture></a>
  <a href="https://github.com/jqit-pty-ltd/my-secure-by-design"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/badge/classification-Public-C4CAD6?labelColor=F4F2FB" /><img alt="Classification: Public" src="https://img.shields.io/badge/classification-Public-C4CAD6?labelColor=0B0B14"></picture></a>
  <a href="https://github.com/jqit-pty-ltd/my-language-gate"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/github/stars/jqit-pty-ltd/my-language-gate?style=flat&label=stars&labelColor=F4F2FB&color=2563EB" /><img alt="GitHub stars" src="https://img.shields.io/github/stars/jqit-pty-ltd/my-language-gate?style=flat&label=stars&labelColor=0B0B14&color=2563EB"></picture></a>
  <a href="#install"><img alt="Works with Claude Code, Codex and the Claude app" src="https://img.shields.io/badge/Claude%20Code%20%7C%20Codex%20%7C%20Claude%20app-7C3AED"></a>
</p>

<p align="center"><b>Set the output style and the writing style of any AI chat session.</b></p>

<!-- language-gate-hero:start -->
<a href="https://jqit.com.au/products/language-gate/"><picture><source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="https://jqit.com.au/assets/imagery/hero/language-gate-readme-hero-narrow-dark.png?v=150a98b2"><source media="(max-width: 600px)" srcset="https://jqit.com.au/assets/imagery/hero/language-gate-readme-hero-narrow-light.png?v=913a3bbb"><source media="(prefers-color-scheme: dark)" srcset="https://jqit.com.au/assets/imagery/hero/language-gate-readme-hero-dark.png?v=08304874"><img src="https://jqit.com.au/assets/imagery/hero/language-gate-readme-hero-light.png?v=f883dac7" alt="My Language Gate · by JQiT. The right voice for every reader. Live: My Language Gate is a free, open-source writing tool. It rewrites or checks your text in the voice of the reader you pick. It keeps every fact, number and warning. A checker then tests the rules it can count, and you read the result. It changes how your text reads, never what it says. Six styles, one for each kind of reader. Open source, under the MIT licence. Terminal, my language gate: $ /mylg -enterprise proposal.docx; 01 style · enterprise, from your flag OK; 02 reads the enterprise rules · your glossary, if any OK; 03 rewrites to a new copy · your original stays OK; 04 checks the rewrite · spelling, phrases, punctuation OK; 05 lists what only you can judge · tone, passive voice OK; ✓ your rewrite is ready · 0 findings. The terminal is our own drawing of the skill in use, not a photo of a screen. Real output may differ."></picture></a>

<a href="https://jqit-pty-ltd.github.io/my-language-gate/"><img src="https://jqit.com.au/assets/imagery/hero/language-gate-readme-button-1.png?v=2baaa814" alt="Try Public (Online) Version" height="49"></a> <a href="#install"><img src="https://jqit.com.au/assets/imagery/hero/language-gate-readme-button-2.png?v=65647089" alt="Install Skill - Private (Offline)" height="49"></a>

[Product Page](https://jqit.com.au/products/language-gate/) · [Report a Problem](https://github.com/jqit-pty-ltd/my-language-gate/issues/new/choose) · [Watch the terminal run](https://jqit.com.au/assets/imagery/hero/language-gate-terminal.gif?v=ea4b5175)

</div>
<!-- language-gate-hero:end -->

## Features

| Prompt page (online) | Skill (offline) |
|---|---|
| Nothing to install. Open the [prompt page](https://jqit-pty-ltd.github.io/my-language-gate/), choose a style and copy its prompt. Paste it at the start of a new chat in any assistant. The page makes no request and stores nothing. | One step installs it for Claude Code and Codex. It writes or reviews your copy in the style you name. Its checker script proves the result on your own machine. |

## Also in the box

| The checker | The security layer |
|---|---|
| A PowerShell script that checks the rules a machine can check. It fails closed, so a finding stops the copy. | An optional layer on the prompt page. It adds the security terms to the style you choose. |

## Install

Install it for Claude Code and Codex in one step.

### 1. Get the skill

<details open>
<summary>Windows (PowerShell)</summary>

```powershell
irm https://github.com/jqit-pty-ltd/my-language-gate/releases/latest/download/install.ps1 | iex
```

</details>

<details>
<summary>macOS and Linux</summary>

```sh
curl -fsSL \
https://github.com/jqit-pty-ltd/\
my-language-gate/releases/\
latest/download/install.sh \
| sh
```

</details>

<details>
<summary>Claude app</summary>

Download the zip, named `mylg-` and the version, from the [latest release](https://github.com/jqit-pty-ltd/my-language-gate/releases/latest). Upload it on the app's skill upload screen. It is one folder, `mylg`, with `SKILL.md` at its top.

</details>

Want to check the script first? Download it from the [release page](https://github.com/jqit-pty-ltd/my-language-gate/releases/latest). Compare its SHA-256 with the `SHA256SUMS` list there. Then run it.

### 2. Choose a style

Name it with a flag, such as `-enterprise`. You can also bind it once for the repository.

### 3. You're ready

## What it does

Copy reads differently for each reader. A client, a child and a teammate in a chat each need a different voice. One generic voice for all of them relaxes copy that a client is paying for.

The gate rewrites or reviews copy against the style that belongs to its reader. The style governs how the copy reads. It never changes what the copy says. You keep every claim, every number and every caveat.

## The six styles

| Style | Who reads it |
|---|---|
| Enterprise | Clients, auditors, partners and formal email. |
| Executive | Overview documents, where the reader acts on the headline alone. |
| Concise | Chat messages, short email replies and comments. |
| Young Readers | Young readers, in short plain sentences. |
| Game | Game copy. |
| Simple | Explains everything as if to a five-year-old. |

The style is never guessed. You name it, or the repository names it once. With neither, the skill refuses and asks you in one line.

## How it works

1. **You choose the style.** Name it with a flag, such as `-enterprise`, or bind it once for the repository.

2. **It rewrites or reviews your copy.** It applies that style's rules and keeps every claim.

3. **The checker confirms the result.** The same script runs on your machine and in a pipeline. A clean local run gives the pipeline's verdict.

### What the checker covers

The checker enforces the mechanical rules and fails closed. It covers:

- American spellings, checked against an Australian English dictionary.

- Each style's banned phrases.

- Em dashes, en dashes, semicolons, curly quotes and emoji in prose.

- Sentence length, paragraph length and heading case.

- Mixed first and second person, and double negation.

It leaves some things to you. Passive voice, reading level, tone and whether a term of art belongs are judgement calls. No readability score is ever a gate. A check that misfires on correct prose teaches people to bypass it.

## Use it

### Copy the prompt

The [prompt page](https://jqit-pty-ltd.github.io/my-language-gate/) works in any chat assistant. It writes one prompt for each style. An optional security layer adds the security rules. Choose a style, copy the prompt and paste it into your chat.

The page is static and works offline. It makes no network request and stores nothing.

### Run the checker

The checker needs PowerShell 7.6 or later, called `pwsh`. Run this command in PowerShell.

```powershell
pwsh -File `
scripts/check-language.ps1 `
-Persona enterprise `
-Path <file> -ListText
```

Read the whole output on every run. A filter on the output has swallowed a real finding before.

## Not for

This is not a code tool, and the only translation it does is from Simplified Chinese into English. It never decides what to say. It also does not suit internal prose that you write for yourself, such as task notes or commit messages.

## Attribution and licence

The pattern catalogue comes from the `humanizer` skill by blader (MIT). That skill is based on the Wikipedia page [Signs of AI writing](https://en.wikipedia.org/wiki/Wikipedia:Signs_of_AI_writing). The sentence mechanics are the rules of ASD-STE100 (Simplified Technical English), not its dictionary. The full list is in [NOTICE](NOTICE).

My Language Gate is released under the [MIT licence](LICENSE).

Made by [JQiT](https://jqit.com.au/) · [JQiT on GitHub](https://github.com/jqit-pty-ltd).
