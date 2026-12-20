<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="logo-dark.svg">
    <img src="logo.svg" height="96" align="middle" alt="">
  </picture>
  My Language Gate
</h1>

<p align="center">
  <a href="https://github.com/jqit-pty-ltd/my-language-gate/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/jqit-pty-ltd/my-language-gate?label=release&labelColor=0B0B14&color=7C3AED"></a>
  <a href="LICENSE"><img alt="Licence: MIT" src="https://img.shields.io/badge/licence-MIT-5B21B6?labelColor=0B0B14"></a>
  <img alt="Classification: Public" src="https://img.shields.io/badge/classification-Public-C4CAD6?labelColor=0B0B14">
  <a href="https://github.com/jqit-pty-ltd/my-language-gate"><img alt="GitHub stars" src="https://img.shields.io/github/stars/jqit-pty-ltd/my-language-gate?style=flat&label=stars&labelColor=0B0B14&color=2563EB"></a>
  <a href="#install"><img alt="Works with Claude Code, Codex and the Claude app" src="https://img.shields.io/badge/Claude%20Code%20%7C%20Codex%20%7C%20Claude%20app-7C3AED"></a>
</p>

<p align="center"><b>Set the output style and the writing style of any AI chat session.</b></p>

<p align="center">
  <a href="https://jqit-pty-ltd.github.io/my-language-gate/"><b>Try the Prompt Page (Online)</b></a> ·
  <a href="#install"><b>Install the Skill (Offline)</b></a> ·
  <a href="#how-it-works">See How It Works</a> ·
  <a href="../../issues/new/choose">Report a Problem</a>
</p>

---

**My Language Gate by JQiT**

## Pick the reader. Keep every claim. Let the checker prove it.

<img alt="Prompt page: live" src="https://img.shields.io/badge/prompt%20page-live-7C3AED?labelColor=0B0B14">

My Language Gate is an open-source AI skill for the copy your reader sees. You pick the reader. It writes or reviews your copy in that reader's style.

The style changes how the copy reads. It never changes what the copy says. A checker script then proves the result. JQiT built it and released it under the MIT licence.

- Six styles, one for each kind of reader.

- Every claim, number and caveat you wrote stays in.

- The same checker runs on your machine and in a pipeline.

- Free and open source, with a prompt page that works offline.

[See How It Works](#how-it-works) · [Try the Prompt Page](https://jqit-pty-ltd.github.io/my-language-gate/) · [Install the Skill](#install)

Open source, MIT · Classification: **Public**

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
irm https://github.com/jqit-pty-ltd/my-language-gate/releases/download/v0.3.0/install.ps1 | iex
```

</details>

<details>
<summary>macOS and Linux</summary>

```sh
curl -fsSL https://github.com/jqit-pty-ltd/my-language-gate/releases/download/v0.3.0/install.sh | sh
```

</details>

<details>
<summary>Claude app</summary>

Download `language-0.3.0.zip` from the [0.3.0 release](https://github.com/jqit-pty-ltd/my-language-gate/releases/tag/v0.3.0). Upload it on the app's skill upload screen. It is one folder, `language`, with `SKILL.md` at its top.

</details>

Want to check the script first? Download it from the [release page](https://github.com/jqit-pty-ltd/my-language-gate/releases/tag/v0.3.0). Compare its SHA-256 with the `SHA256SUMS` list there. Then run it.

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

The checker needs PowerShell 7.6 or later.

```
pwsh -File scripts/check-language.ps1 -Persona enterprise -Path <file> -ListText
```

Read the whole output on every run. A filter on the output has swallowed a real finding before.

## Not for

This is not a translator and not a code tool. It never decides what to say. It also does not suit internal prose that you write for yourself, such as task notes or commit messages.

## Attribution and licence

The pattern catalogue comes from the `humanizer` skill by blader (MIT). That skill is based on the Wikipedia page [Signs of AI writing](https://en.wikipedia.org/wiki/Wikipedia:Signs_of_AI_writing). The sentence mechanics are the rules of ASD-STE100 (Simplified Technical English), not its dictionary. The full list is in [NOTICE](NOTICE).

My Language Gate is released under the [MIT licence](LICENSE).
