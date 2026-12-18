// qr.mjs - a QR Code Model 2 encoder: byte mode, error correction level M, versions 1 to 6 ( architect decision of 2026-12-09, item 6).
// It follows the approach of the encoder the jqit.com.au site already ships (its tools/site-build/src/qr.mjs, JQiT's own code), copied and not packaged.
// Zero dependencies, so the build keeps its no-package property. The page build draws the code from the product's landing page address only, and
// qr.selftest.mjs reads every matrix back with an independent check before the page is accepted.

// version: [total codewords, error-correction codewords per block, blocks, alignment centre]
const VERSIONS = {
  1: [26, 10, 1, 0], 2: [44, 16, 1, 18], 3: [70, 26, 1, 22],
  4: [100, 18, 2, 26], 5: [134, 24, 2, 30], 6: [172, 16, 4, 34],
};

// multiplication in GF(256) with the primitive polynomial 0x11d
function gfMul(x, y) {
  let z = 0;
  for (let i = 7; i >= 0; i--) {
    z = (z << 1) ^ ((z >>> 7) * 0x11d);
    z ^= ((y >>> i) & 1) * x;
  }
  return z & 0xff;
}

// the Reed-Solomon generator polynomial of the given degree
function rsDivisor(degree) {
  const result = new Array(degree).fill(0);
  result[degree - 1] = 1;
  let root = 1;
  for (let i = 0; i < degree; i++) {
    for (let j = 0; j < result.length; j++) {
      result[j] = gfMul(result[j], root);
      if (j + 1 < result.length) result[j] ^= result[j + 1];
    }
    root = gfMul(root, 0x02);
  }
  return result;
}

// the error-correction words for one block of data
function rsRemainder(data, divisor) {
  const result = divisor.map(() => 0);
  for (const b of data) {
    const factor = b ^ result.shift();
    result.push(0);
    divisor.forEach((coef, i) => { result[i] ^= gfMul(coef, factor); });
  }
  return result;
}

// Returns { size, version, mask, modules }: modules[y][x] is true for a dark module. Throws one plain line when the text is too long for version 6.
export function encode(text) {
  const bytes = Array.from(new TextEncoder().encode(text));
  let version = 0;
  for (const v of [1, 2, 3, 4, 5, 6]) {
    const [total, ec, blocks] = VERSIONS[v];
    if (bytes.length <= total - ec * blocks - 2) { version = v; break; }
  }
  if (!version) throw new Error('qr: text too long for version 6-M: ' + bytes.length + ' bytes');
  const [total, ecLen, blocks, align] = VERSIONS[version];
  const dataLen = total - ecLen * blocks;

  // 1. the bit stream: mode 0100, an 8-bit count, the bytes, the terminator, the pad bytes
  const bits = [];
  const push = (val, len) => { for (let i = len - 1; i >= 0; i--) bits.push((val >>> i) & 1); };
  push(0b0100, 4);
  push(bytes.length, 8);
  for (const b of bytes) push(b, 8);
  push(0, Math.min(4, dataLen * 8 - bits.length));
  while (bits.length % 8) bits.push(0);
  const data = [];
  for (let i = 0; i < bits.length; i += 8) data.push(parseInt(bits.slice(i, i + 8).join(''), 2));
  for (let pad = 0xec; data.length < dataLen; pad ^= 0xec ^ 0x11) data.push(pad);

  // 2. blocks, error correction, interleave
  const divisor = rsDivisor(ecLen);
  const per = dataLen / blocks;
  const dataBlocks = [];
  const ecBlocks = [];
  for (let b = 0; b < blocks; b++) {
    const chunk = data.slice(b * per, (b + 1) * per);
    dataBlocks.push(chunk);
    ecBlocks.push(rsRemainder(chunk, divisor));
  }
  const codewords = [];
  for (let i = 0; i < per; i++) for (const blk of dataBlocks) codewords.push(blk[i]);
  for (let i = 0; i < ecLen; i++) for (const blk of ecBlocks) codewords.push(blk[i]);

  // 3. the matrix and its function patterns
  const size = 17 + 4 * version;
  const mod = Array.from({ length: size }, () => new Array(size).fill(false));
  const fn = Array.from({ length: size }, () => new Array(size).fill(false));
  const setFn = (x, y, dark) => { mod[y][x] = dark; fn[y][x] = true; };
  for (let i = 0; i < size; i++) { setFn(6, i, i % 2 === 0); setFn(i, 6, i % 2 === 0); }
  const finder = (cx, cy) => {
    for (let dy = -4; dy <= 4; dy++) for (let dx = -4; dx <= 4; dx++) {
      const x = cx + dx, y = cy + dy;
      if (x < 0 || x >= size || y < 0 || y >= size) continue;
      const dist = Math.max(Math.abs(dx), Math.abs(dy));
      setFn(x, y, dist !== 2 && dist !== 4);
    }
  };
  finder(3, 3); finder(size - 4, 3); finder(3, size - 4);
  if (align) {
    for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) {
      setFn(align + dx, align + dy, Math.max(Math.abs(dx), Math.abs(dy)) !== 1);
    }
  }
  const drawFormat = (mask) => {
    const d = (0b00 << 3) | mask; // level M is 00
    let rem = d;
    for (let i = 0; i < 10; i++) rem = (rem << 1) ^ ((rem >>> 9) * 0x537);
    const f = ((d << 10) | rem) ^ 0x5412;
    const bit = (i) => ((f >>> i) & 1) !== 0;
    for (let i = 0; i <= 5; i++) setFn(8, i, bit(i));
    setFn(8, 7, bit(6)); setFn(8, 8, bit(7)); setFn(7, 8, bit(8));
    for (let i = 9; i < 15; i++) setFn(14 - i, 8, bit(i));
    for (let i = 0; i < 8; i++) setFn(size - 1 - i, 8, bit(i));
    for (let i = 8; i < 15; i++) setFn(8, size - 15 + i, bit(i));
    setFn(8, size - 8, true);
  };
  drawFormat(0); // reserves the format area before the data is placed

  // 4. the data, in the zigzag order
  let k = 0;
  for (let right = size - 1; right >= 1; right -= 2) {
    if (right === 6) right = 5;
    for (let vert = 0; vert < size; vert++) {
      for (let j = 0; j < 2; j++) {
        const x = right - j;
        const upward = ((right + 1) & 2) === 0;
        const y = upward ? size - 1 - vert : vert;
        if (!fn[y][x] && k < codewords.length * 8) {
          mod[y][x] = ((codewords[k >>> 3] >>> (7 - (k & 7))) & 1) !== 0;
          k++;
        }
      }
    }
  }

  // 5. the mask with the lowest penalty
  const maskFn = [
    (x, y) => (x + y) % 2 === 0, (x, y) => y % 2 === 0, (x, y) => x % 3 === 0,
    (x, y) => (x + y) % 3 === 0, (x, y) => (Math.floor(x / 3) + Math.floor(y / 2)) % 2 === 0,
    (x, y) => ((x * y) % 2) + ((x * y) % 3) === 0, (x, y) => (((x * y) % 2) + ((x * y) % 3)) % 2 === 0,
    (x, y) => (((x + y) % 2) + ((x * y) % 3)) % 2 === 0,
  ];
  const applyMask = (m) => {
    for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
      if (!fn[y][x] && maskFn[m](x, y)) mod[y][x] = !mod[y][x];
    }
  };
  const penalty = () => {
    let score = 0;
    const lines = [];
    for (let i = 0; i < size; i++) {
      lines.push(mod[i].map((v) => (v ? '1' : '0')).join(''));
      lines.push(mod.map((row) => (row[i] ? '1' : '0')).join(''));
    }
    for (const line of lines) {
      for (const run of line.match(/0+|1+/g)) if (run.length >= 5) score += run.length - 2;
      for (const pat of ['10111010000', '00001011101']) {
        let at = line.indexOf(pat);
        while (at >= 0) { score += 40; at = line.indexOf(pat, at + 1); }
      }
    }
    for (let y = 0; y < size - 1; y++) for (let x = 0; x < size - 1; x++) {
      const c = mod[y][x];
      if (c === mod[y][x + 1] && c === mod[y + 1][x] && c === mod[y + 1][x + 1]) score += 3;
    }
    let dark = 0;
    for (const row of mod) for (const v of row) if (v) dark++;
    score += Math.floor(Math.abs((dark * 100) / (size * size) - 50) / 5) * 10;
    return score;
  };
  let best = 0, bestScore = Infinity;
  for (let m = 0; m < 8; m++) {
    applyMask(m); drawFormat(m);
    const s = penalty();
    if (s < bestScore) { bestScore = s; best = m; }
    applyMask(m); // the same mask twice puts the data back
  }
  applyMask(best); drawFormat(best);
  return { size, version, mask: best, modules: mod };
}

// One SVG made of one path: the dark modules, a quiet zone of 4 modules. No style attribute and no image: the colours come from the page's style sheet
// (the path's fill, and the background of the SVG box), and the label is the text alternative.
export function toSvg(text, label) {
  const { size, modules } = encode(text);
  const q = 4;
  let d = '';
  for (let y = 0; y < size; y++) {
    let x = 0;
    while (x < size) {
      if (!modules[y][x]) { x++; continue; }
      let w = 1;
      while (x + w < size && modules[y][x + w]) w++;
      d += `M${x + q} ${y + q}h${w}v1h-${w}z`;
      x += w;
    }
  }
  const n = size + q * 2;
  const alt = String(label).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');
  return `<svg class="qr-svg" viewBox="0 0 ${n} ${n}" role="img" aria-label="${alt}" shape-rendering="crispEdges"><path class="qr-fg" d="${d}"/></svg>`;
}
