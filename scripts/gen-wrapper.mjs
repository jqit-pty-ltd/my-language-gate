#!/usr/bin/env node
// gen-wrapper.mjs — writes assets/words-jqit.cspell.json from the two committed word lists (C171).
//
// WHY GENERATED, NEVER HAND-TYPED. cspell's own `flagWords` wants each US/AU pair as one string
// `"us:au"`; `assets/flagwords-en-au.txt` already carries that same pair as `us>au`, one per line,
// so hand-typing a second copy in the wrapper JSON would be a second place the 79 pairs can drift
// out of step with the file that is actually reviewed. This script is the only writer of that array.
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const scriptDir = path.dirname(fileURLToPath(import.meta.url));
const assetsDir = path.join(scriptDir, '..', 'assets');
const flagWordsPath = path.join(assetsDir, 'flagwords-en-au.txt');
const outPath = path.join(assetsDir, 'words-jqit.cspell.json');

const lines = readFileSync(flagWordsPath, 'utf8').split(/\r?\n/);
const flagWords = [];
for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const m = trimmed.match(/^([^>\s]+)>([^>\s]+)$/);
    if (!m) continue;
    flagWords.push(`${m[1]}:${m[2]}`);
}

if (flagWords.length === 0) {
    throw new Error(`no us>au pairs found in ${flagWordsPath} — refusing to write an empty flagWords array`);
}

const wrapper = {
    version: '0.2',
    dictionaryDefinitions: [
        { name: 'jqit-words', path: './words-jqit.txt', addWords: true },
    ],
    dictionaries: ['jqit-words'],
    flagWords,
};

writeFileSync(outPath, JSON.stringify(wrapper, null, 2) + '\n', 'utf8');
console.log(`wrote ${outPath} (${flagWords.length} flagWords pairs)`);
