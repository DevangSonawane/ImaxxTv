/* QR codes for "Scan to sign in / subscribe" (no library: plain ES5, no build step).
   Byte mode, error correction L, versions 1-6: up to 134 bytes, enough for an activate URL.
   Qr.matrix(text) → rows of 0/1, or null when the text is too long. Qr.svg(text) → markup. */
(function () {
  'use strict';

  // Per version: data codewords, error-correction codewords per block, blocks.
  var SIZES = [[19, 7, 1], [34, 10, 1], [55, 15, 1], [80, 20, 1], [108, 26, 1], [136, 18, 2]];
  var FORMAT = 0x77C4; // level L, mask 0

  function gfMul(a, b) {
    var r = 0;
    while (b) {
      if (b & 1) r ^= a;
      a <<= 1;
      if (a & 256) a ^= 0x11D;
      b >>= 1;
    }
    return r;
  }

  /* Reed-Solomon remainder of [data], [n] codewords. */
  function ecc(data, n) {
    var gen = [1], root = 1, i, j;
    for (i = 0; i < n; i++) {
      var next = gen.concat([0]);
      for (j = 0; j < gen.length; j++) next[j + 1] ^= gfMul(gen[j], root);
      gen = next;
      root = gfMul(root, 2);
    }
    var rem = [];
    for (i = 0; i < n; i++) rem.push(0);
    data.forEach(function (d) {
      var f = d ^ rem.shift();
      rem.push(0);
      for (j = 0; j < n; j++) rem[j] ^= gfMul(gen[j + 1], f);
    });
    return rem;
  }

  function codewords(bytes, size) {
    var n = bytes.length, data = [0x40 | (n >> 4)], carry = n & 15, i, b;
    bytes.forEach(function (x) { data.push((carry << 4) | (x >> 4)); carry = x & 15; });
    data.push(carry << 4);
    for (i = 0; data.length < size[0]; i++) data.push(i % 2 ? 0x11 : 0xEC);
    var per = size[0] / size[2], blocks = [], out = [];
    for (b = 0; b < size[2]; b++) blocks.push(data.slice(b * per, (b + 1) * per));
    var checks = blocks.map(function (x) { return ecc(x, size[1]); });
    for (i = 0; i < per; i++) for (b = 0; b < blocks.length; b++) out.push(blocks[b][i]);
    for (i = 0; i < size[1]; i++) for (b = 0; b < blocks.length; b++) out.push(checks[b][i]);
    return out;
  }

  function matrix(text) {
    var utf8 = unescape(encodeURIComponent(text)), bytes = [], v = 0, i, x, y;
    for (i = 0; i < utf8.length; i++) bytes.push(utf8.charCodeAt(i));
    while (v < SIZES.length && SIZES[v][0] < bytes.length + 2) v++;
    if (v === SIZES.length) return null;
    var n = 21 + 4 * v, m = [], fixed = [];
    for (y = 0; y < n; y++) { m.push([]); fixed.push([]); for (x = 0; x < n; x++) { m[y].push(0); fixed[y].push(false); } }

    function set(px, py, on) { if (px >= 0 && py >= 0 && px < n && py < n) { m[py][px] = on ? 1 : 0; fixed[py][px] = true; } }
    /* Square rings around a centre: dark unless the distance is in [light]. */
    function rings(cx, cy, r, light) {
      for (var dy = -r; dy <= r; dy++) for (var dx = -r; dx <= r; dx++) {
        set(cx + dx, cy + dy, light.indexOf(Math.max(Math.abs(dx), Math.abs(dy))) < 0);
      }
    }
    for (i = 0; i < n; i++) { set(6, i, i % 2 === 0); set(i, 6, i % 2 === 0); }
    rings(3, 3, 4, [2, 4]);
    rings(n - 4, 3, 4, [2, 4]);
    rings(3, n - 4, 4, [2, 4]);
    if (v > 0) rings(n - 7, n - 7, 2, [1]);
    for (i = 0; i < 15; i++) {
      var bit = (FORMAT >> i) & 1;
      if (i < 6) set(8, i, bit); else if (i < 8) set(8, i + 1, bit); else if (i === 8) set(7, 8, bit); else set(14 - i, 8, bit);
      if (i < 8) set(n - 1 - i, 8, bit); else set(8, n - 15 + i, bit);
    }
    set(8, n - 8, 1);

    var words = codewords(bytes, SIZES[v]), k = 0, up = true;
    for (var right = n - 1; right > 0; right -= 2) {
      if (right === 6) right = 5;
      for (i = 0; i < n; i++) {
        y = up ? n - 1 - i : i;
        for (x = right; x > right - 2; x--) {
          if (fixed[y][x]) continue;
          var on = k < words.length * 8 ? (words[k >> 3] >> (7 - (k & 7))) & 1 : 0;
          k++;
          m[y][x] = on ^ ((x + y) % 2 === 0 ? 1 : 0);
        }
      }
      up = !up;
    }
    return m;
  }

  function svg(text) {
    var m = matrix(text);
    if (!m) return '';
    var d = '', size = m.length + 8;
    m.forEach(function (row, y) { row.forEach(function (on, x) { if (on) d += 'M' + (x + 4) + ' ' + (y + 4) + 'h1v1h-1z'; }); });
    return '<svg viewBox="0 0 ' + size + ' ' + size + '" shape-rendering="crispEdges"><rect width="' + size + '" height="' + size +
      '" fill="#fff"/><path d="' + d + '" fill="#000"/></svg>';
  }

  window.Qr = { matrix: matrix, svg: svg };
})();
