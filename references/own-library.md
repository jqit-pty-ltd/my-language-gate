# Your Own Library

This utility ships with no library, and it reads none by default. This page says where a library of your own would go and what shape it takes. Nothing in this release reads it.

## What a Library Is

A library is your own list of writing rules, kept as plain words. Each rule names a term you want used and the words you want refused in its place. The utility holds no such list of its own beyond the registers and the layers it ships. A user who wants house rules builds a library from their own work.

## Where It Goes

Make a folder named `own-library` beside the `scripts` folder of the utility. Put one file in it, named `library.md`. The folder is not there when you get the utility, and the utility does not create it.

An update replaces the utility's folders. Keep a copy of your library outside the utility, and never commit it to a public repository.

## Its Plain Shape

The file uses the same glossary form as a layer, such as the security layer. A term sits on its own line in bold with a colon after it. The next lines give a short meaning and then one `_Avoid_` line. The `_Avoid_` line lists the words to refuse, separated by commas.

```
**Patch group**:
The set of machines patched together.
_Avoid_: cohort, batch
```

## What the Utility Does With It

Nothing, in this release. The place can be absent, empty or hold a file, and every result is the same. The checker and the prompt generator each say so in one plain line:

> No library is in use: this utility ships none and reads none by default (references/own-library.md).

A file you add there is not read. No word in it is refused, and none of it reaches a prompt.

## How It Would Be Read Later

A later release may let you turn your library on. You would turn it on yourself, in a way that release documents, and never by default. The checker would then read each `_Avoid_` line as a glossary substitution, the same way it reads a layer.

The prompt generator and the prompt page would still not read it. They take no library input at all, so your words can never end up in a prompt you share.
