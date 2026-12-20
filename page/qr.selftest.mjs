#!/usr/bin/env node
// qr.selftest.mjs - the QR encoder's own rows ( row D, architect decision of 2026-12-09, item 6).
//
//   node qr.selftest.mjs > <log> 2>&1
//
// Each matrix the encoder draws is read back here by an independent check written in this file. It reads the two copies of the format bits, takes out the
// mask, reads the codewords in zigzag order, checks each block against its Reed-Solomon syndromes and reads the byte-mode payload. The check shares no code
// with qr.mjs: its field arithmetic is by logarithm tables and its masks are written again from the standard. The last line is "N assertions, F failures";
// the exit code is 1 when F is not 0. The module also exports readBack, which the page test uses on the matrix of the page's own code.
import { pathToFileURL } from 'node:url';
import { encode, toSvg } from './qr.mjs';

// The spec's block table for error correction level M: total codewords, error-correction codewords per block, blocks, and the alignment centre.
const SPEC = { 1: [26, 10, 1, 0], 2: [44, 16, 1, 18], 3: [70, 26, 1, 22], 4: [100, 18, 2, 26], 5: [134, 24, 2, 30], 6: [172, 16, 4, 34] };

// Field arithmetic over GF(256) by logarithm tables (primitive polynomial 0x11d).
const EXP = new Array(512);
const LOG = new Array(256);
{
  let x = 1;
  for (let i = 0; i < 255; i++) { EXP[i] = x; LOG[x] = i; x <<= 1; if (x & 0x100) x ^= 0x11d; }
  for (let i = 255; i < 512; i++) EXP[i] = EXP[i - 255];
}
const gmul = (a, b) => (a === 0 || b === 0 ? 0 : EXP[LOG[a] + LOG[b]]);

// The format word's error-correction BCH code: the remainder of the 15 bits by the generator 0x537 must be zero for a valid word.
function bchRemainder(v) {
  for (let i = 14; i >= 10; i--) if ((v >> i) & 1) v ^= 0x537 << (i - 10);
  return v;
}

// The mask, written again from the standard (row and column counted from the top left).
function maskBit(m, row, col) {
  switch (m) {
    case 0: return (row + col) % 2 === 0;
    case 1: return row % 2 === 0;
    case 2: return col % 3 === 0;
    case 3: return (row + col) % 3 === 0;
    case 4: return (Math.floor(row / 2) + Math.floor(col / 3)) % 2 === 0;
    case 5: return ((row * col) % 2) + ((row * col) % 3) === 0;
    case 6: return (((row * col) % 2) + ((row * col) % 3)) % 2 === 0;
    case 7: return (((row + col) % 2) + ((row * col) % 3)) % 2 === 0;
    default: throw new Error('no such mask');
  }
}

// A module that is not data: the finder patterns with their separators and the format areas, the timing lines, and the alignment patterns.
function isFunction(size, version, x, y) {
  if ((x < 9 && y < 9) || (x >= size - 8 && y < 9) || (x < 9 && y >= size - 8)) return true;
  if (x === 6 || y === 6) return true;
  const last = version >= 2 ? SPEC[version][3] : 0;
  if (last) {
    for (const a of [6, last]) for (const b of [6, last]) {
      if ((a === 6 && b === 6) || (a === 6 && b === last) || (a === last && b === 6)) continue;
      if (Math.abs(x - a) <= 2 && Math.abs(y - b) <= 2) return true;
    }
  }
  return false;
}

// The two copies of the 15 format bits, most significant bit first, in the standard's order.
function readFormatWords(modules, size) {
  const first = [[0, 8], [1, 8], [2, 8], [3, 8], [4, 8], [5, 8], [7, 8], [8, 8], [8, 7], [8, 5], [8, 4], [8, 3], [8, 2], [8, 1], [8, 0]];
  const second = [];
  for (let y = size - 1; y >= size - 7; y--) second.push([8, y]);
  for (let x = size - 8; x < size; x++) second.push([x, 8]);
  const word = (list) => list.reduce((v, [x, y]) => (v << 1) | (modules[y][x] ? 1 : 0), 0);
  return [word(first), word(second)];
}

// Reads one matrix back. Returns what it found; it throws only when the matrix is not a QR symbol of versions 1 to 6.
export function readBack(modules) {
  const size = modules.length;
  const version = (size - 17) / 4;
  if (!Number.isInteger(version) || version < 1 || version > 6 || modules.some((r) => r.length !== size)) throw new Error('not a version 1 to 6 symbol');
  const [total, ec, blocks] = SPEC[version];

  const [copyA, copyB] = readFormatWords(modules, size);
  const formatBits = copyA ^ 0x5412;
  const ecBits = (formatBits >> 13) & 3;
  const mask = (formatBits >> 10) & 7;
  const formatOk = copyA === copyB && bchRemainder(formatBits) === 0 && ecBits === 0;

  // the codewords, zigzag from the bottom right, two columns at a time, skipping the timing column
  const bits = [];
  let col = size - 1;
  let up = true;
  while (col > 0) {
    if (col === 6) col--;
    for (let k = 0; k < size; k++) {
      const row = up ? size - 1 - k : k;
      for (const c of [col, col - 1]) {
        if (!isFunction(size, version, c, row)) bits.push((modules[row][c] ? 1 : 0) ^ (maskBit(mask, row, c) ? 1 : 0));
      }
    }
    up = !up;
    col -= 2;
  }
  const codewords = [];
  for (let i = 0; i < total; i++) {
    let v = 0;
    for (let j = 0; j < 8; j++) v = (v << 1) | bits[i * 8 + j];
    codewords.push(v);
  }

  // back from the interleaved order to the blocks: data first, then the error-correction words
  const perBlock = (total - ec * blocks) / blocks;
  const data = Array.from({ length: blocks }, () => []);
  const ecc = Array.from({ length: blocks }, () => []);
  let at = 0;
  for (let i = 0; i < perBlock; i++) for (let b = 0; b < blocks; b++) data[b].push(codewords[at++]);
  for (let i = 0; i < ec; i++) for (let b = 0; b < blocks; b++) ecc[b].push(codewords[at++]);

  // each block, data and error correction together, must have zero at every root of the generator
  let syndromesOk = true;
  for (let b = 0; b < blocks; b++) {
    const word = data[b].concat(ecc[b]);
    for (let j = 0; j < ec; j++) {
      let s = 0;
      for (const c of word) s = gmul(s, EXP[j]) ^ c;
      if (s !== 0) syndromesOk = false;
    }
  }

  // the payload: mode 0100, an 8-bit count, the bytes
  const stream = [];
  for (const block of data) for (const c of block) for (let j = 7; j >= 0; j--) stream.push((c >> j) & 1);
  let p = 0;
  const take = (n) => { let v = 0; for (let i = 0; i < n; i++) v = (v << 1) | stream[p++]; return v; };
  const mode = take(4);
  const len = take(8);
  const bytes = [];
  for (let i = 0; i < len; i++) bytes.push(take(8));
  const payload = mode === 0b0100 ? new TextDecoder('utf-8', { fatal: true }).decode(Uint8Array.from(bytes)) : null;
  return { version, mask, formatOk, syndromesOk, payload };
}

// The rows run only when this file is run on its own. The page test imports readBack and does not run these rows again.
const self = process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href;
if (self) {
  let total = 0, failures = 0;
  const ok = (cond, name, detail = '') => {
    total++;
    if (cond) console.log(`OK   ${name}`);
    else { failures++; console.log(`FAIL ${name}${detail ? ' :: ' + detail : ''}`); }
  };
  // made-up addresses of exact byte lengths, one for each of versions 1 to 6 at level M (the byte capacities 14, 26, 42, 62, 84 and 106)
  const base = 'https://example.invalid/' + 'abcdefghijklmnopqrstuvwxyz0123456789'.repeat(4);
  const cases = [[5, 1], [17, 2], [40, 3], [60, 4], [80, 5], [100, 6]];

  console.log('--- Done When 3: each made-up address encodes, reads back with the independent check, and is the version the capacity calls for ---');
  for (const [len, want] of cases) {
    const text = base.slice(0, len);
    let r = null, err = null;
    try { const m = encode(text); r = { ...readBack(m.modules), size: m.size }; } catch (e) { err = String(e.message); }
    ok(r !== null && r.payload === text && r.version === want && r.formatOk && r.syndromesOk,
      `a ${len}-byte address encodes as version ${want}, and reads back to the same text with its format, masks and checks correct`,
      err ?? JSON.stringify({ version: r && r.version, formatOk: r && r.formatOk, syndromesOk: r && r.syndromesOk, payload: r && r.payload }));
  }

  console.log('--- Done When 3: an address too long for version 6 is refused with one plain line and never drawn wrong ---');
  {
    let msg = null, drawn = null;
    try { drawn = encode(base.slice(0, 107)); } catch (e) { msg = String(e.message); }
    ok(msg !== null && !msg.includes('\n') && /too long/.test(msg) && drawn === null, `a 107-byte address is refused with one plain line (${msg ?? 'no error'})`);
  }

  console.log('--- Done When 3: the SVG is one path, with no style attribute, no image and no address ---');
  {
    const svg = toSvg(base.slice(0, 40), 'QR code that links to the product page');
    ok(/^<svg class="qr-svg" viewBox="0 0 \d+ \d+" role="img" aria-label="QR code that links to the product page"/.test(svg), 'the SVG carries its class, its size and a text alternative');
    ok((svg.match(/<path /g) || []).length === 1 && !/<rect|<image|<g[ >]/.test(svg), 'the SVG is one path, with no rectangle, no image and no group');
    ok(!/style\s*=/.test(svg) && !/https?:|\/\//.test(svg), 'the SVG has no style attribute and no web address');
  }

  console.log(`${total} assertions, ${failures} failures`);
  process.exit(failures === 0 ? 0 : 1);
}
