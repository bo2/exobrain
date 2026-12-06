// The comic's drawing kit: thick black outlines, flat bright colours, hard shadows, capital letters.
// Every function returns an SVG fragment as a string, drawn on a 1600 x 900 page at build time.
// Words are real <text>, in two web fonts the page loads, so a reader or an agent can read them.
import { METRICS } from './metrics.mjs';

export const W = 1600;
export const H = 900;

export const C = {
  bg: '#fff4d9', ink: '#141414', muted: '#857d6e', faint: '#d3cab6', accent: '#ff3d2e', hi: '#ffd60a',
  white: '#ffffff', dots: '#ffe2a0', pale: '#ffe9a8', water: '#2ec4ff', clay: '#ff9f1c',
  green: '#3ddc97', violet: '#b79cff', pink: '#ff8fc7', navy: '#3a3f9e',
};

const FAMILY = { loud: "'Bangers', 'Impact', sans-serif", plain: "'Comic Neue', 'Comic Sans MS', sans-serif" };
const HANDS = { down: [38, -44], up: [42, -114], wide: [56, -108], out: [52, -78], ear: [27, -100], hip: [30, -52] };

export const col = (v) => C[v] ?? v;
const n = (v) => +(+v).toFixed(1);
const esc = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;');

/** How wide a word sets, so a plate can be cut to fit it. */
export function width(s, size, font = 'loud', spacing = 0) {
  let w = 0;
  for (const ch of s) w += (METRICS[font][ch] ?? 0.5) * size;
  return w + spacing * Math.max(0, s.length - 1);
}

export function rounded(x, y, w, h, r) {
  const l = n(x - w / 2), t = n(y - h / 2), rt = n(x + w / 2), b = n(y + h / 2);
  return `M${l + r} ${t} L${rt - r} ${t} Q${rt} ${t} ${rt} ${t + r} L${rt} ${b - r} Q${rt} ${b} ${rt - r} ${b} `
    + `L${l + r} ${b} Q${l} ${b} ${l} ${b - r} L${l} ${t + r} Q${l} ${t} ${l + r} ${t} Z`;
}

export function burst(x, y, rx, ry, points = 14, dent = 0.72) {
  const pts = [];
  for (let i = 0; i < points * 2; i++) {
    const a = (Math.PI * i) / points - Math.PI / 2, k = i % 2 ? dent : 1;
    pts.push(`${n(x + Math.cos(a) * rx * k)} ${n(y + Math.sin(a) * ry * k)}`);
  }
  return `M${pts.join(' L')} Z`;
}

export function text(x, y, s, size, o = {}) {
  const { font = 'loud', fill = 'ink', anchor = 'start', spacing = 0, halo, haloWidth = 9, turn = 0 } = o;
  const edge = halo ? ` stroke="${col(halo)}" stroke-width="${haloWidth}" paint-order="stroke"` : '';
  const spin = turn ? ` transform="rotate(${turn} ${n(x)} ${n(y)})"` : '';
  const weight = font === 'plain' ? ' font-weight="700"' : '';
  return `<text x="${n(x)}" y="${n(y)}" font-family="${FAMILY[font]}" font-size="${n(size)}"${weight} text-anchor="${anchor}"`
    + ` letter-spacing="${spacing}" fill="${col(fill)}"${edge}${spin}>${esc(s)}</text>`;
}

/** A loud word on the picture, readable over whatever is behind it. */
export const label = (x, y, s, size = 44, tone = 'accent', anchor = 'middle') =>
  text(x, y, s, size, { fill: tone, anchor, spacing: 2, halo: 'bg', haloWidth: 12 });

/** A quiet word: what a thing is called. */
export const word = (x, y, s, size = 24, tone = 'muted', anchor = 'middle') =>
  text(x, y, s.toUpperCase(), size, { font: 'plain', fill: tone, anchor, spacing: 2.5 });

/** A file or folder name, set as written: its case is part of the name. */
export const file = (x, y, s, size = 27, tone = 'muted', anchor = 'middle') =>
  text(x, y, s, size, { font: 'plain', fill: tone, anchor, spacing: 0.8 }).replace('<text ', '<text class="file" ');

export function line(d, tone = 'ink', w = 5.5, dash) {
  return `<path d="${d}" stroke="${col(tone)}" stroke-width="${w}"${dash ? ` stroke-dasharray="${dash}"` : ''}/>`;
}

/** A loud arrow: the accent colour over a black outline. */
export function arrow(x1, y1, x2, y2, { tone = 'accent', w = 9, bend = 0, size = 22 } = {}) {
  const mx = (x1 + x2) / 2, my = (y1 + y2) / 2, dx = x2 - x1, dy = y2 - y1, len = Math.hypot(dx, dy) || 1;
  const cx = mx - (dy / len) * bend, cy = my + (dx / len) * bend;
  const ux = (x2 - cx) / (Math.hypot(x2 - cx, y2 - cy) || 1), uy = (y2 - cy) / (Math.hypot(x2 - cx, y2 - cy) || 1);
  const shaft = `M${n(x1)} ${n(y1)} Q${n(cx)} ${n(cy)} ${n(x2)} ${n(y2)}`;
  const head = `M${n(x2 - (ux - uy) * size)} ${n(y2 - (uy + ux) * size)} L${n(x2)} ${n(y2)} L${n(x2 - (ux + uy) * size)} ${n(y2 - (uy - ux) * size)}`;
  const under = tone === 'accent' ? [shaft, head].map((d) => line(d, 'ink', w + 7)).join('') : '';
  return `<g>${under}${line(shaft, tone, w)}${line(head, tone, w)}</g>`;
}

/** A box with a hard shadow, centred on x, y. */
export function box(x, y, w, h, r = 10, { fill = 'white', edge = 5.5, off = 7 } = {}) {
  return `<g><path d="${rounded(x + off, y + off, w, h, r)}" fill="${C.ink}"/>`
    + `<path d="${rounded(x, y, w, h, r)}" fill="${col(fill)}" stroke="${C.ink}" stroke-width="${edge}"/></g>`;
}

/** A tilted caption plate, centred on x, y: what a comic names a thing with. */
export function plate(x, y, s, size = 36, { fill = 'hi', turn = -2.5, tone = 'ink', off = 6 } = {}) {
  const wide = width(s, size, 'loud', 2) + size * 0.8, high = size * 1.3;
  return `<g transform="rotate(${turn} ${n(x)} ${n(y)})">`
    + `<rect x="${n(x - wide / 2 + off)}" y="${n(y - high / 2 + off)}" width="${n(wide)}" height="${n(high)}" fill="${C.ink}"/>`
    + `<rect x="${n(x - wide / 2)}" y="${n(y - high / 2)}" width="${n(wide)}" height="${n(high)}" fill="${col(fill)}" stroke="${C.ink}" stroke-width="${n(Math.max(4, size / 9))}"/>`
    + text(x, y + size * 0.36, s, size, { anchor: 'middle', spacing: 2, fill: tone })
    + '</g>';
}

/** The panel's name, top left, as the deck names a slide. */
export function banner(s, size = 100) {
  size = Math.min(size, Math.floor((size * 640) / width(s, size, 'loud', 3)));
  const wide = width(s, size, 'loud', 3) + size * 0.7, high = size * 1.22, left = 62, top = 54;
  return `<g transform="rotate(-2.5 ${n(left + wide / 2)} ${n(top + high / 2)})">`
    + `<rect x="${left + 10}" y="${top + 10}" width="${n(wide)}" height="${n(high)}" fill="${C.ink}"/>`
    + `<rect x="${left}" y="${top}" width="${n(wide)}" height="${n(high)}" fill="${C.hi}" stroke="${C.ink}" stroke-width="8"/>`
    + text(left + size * 0.35, top + size * 0.955, s, size, { spacing: 3 }) + '</g>';
}

/**
 * A speech bubble centred on x, y, its tail pointing at tx, ty. The balloon and its tail are one outline,
 * the tail rooted on the balloon's own edge and no wider than a small balloon can carry.
 */
export function bubble(x, y, s, { size = 30, tx = x - 30, ty = y + 70 } = {}) {
  const rx = width(s, size, 'loud', 1) / 2 + size * 0.9, ry = size * 1.05;
  const half = Math.min(22, rx * 0.26);                                        // half the tail's root
  const reach = rx * 0.78 - half;                                              // how far off centre the root may sit
  const bx = x + Math.max(-reach, Math.min(reach, (tx - x) * 0.6));            // it leaves from the side it points to
  const edge = (px) => y + ry * Math.sqrt(1 - ((px - x) / rx) ** 2);           // the balloon's lower edge at px
  const [x1, x2] = [bx - half, bx + half];
  const outline = `M${n(x2)} ${n(edge(x2))} A${n(rx)} ${n(ry)} 0 1 0 ${n(x1)} ${n(edge(x1))} L${n(tx)} ${n(ty)} Z`;
  return `<g><path d="${outline}" fill="${C.white}" stroke="${C.ink}" stroke-width="5.5"/>`
    + text(x, y + size * 0.36, s, size, { anchor: 'middle', spacing: 1 }) + '</g>';
}

/** A group a stylesheet may move without losing where the drawing put it. */
export const anim = (cls, inner, delay) =>
  `<g class="${cls}"${delay != null ? ` style="animation-delay:${delay}s"` : ''}>${inner}</g>`;

export const at = (x, y, inner, { k = 1, turn = 0 } = {}) =>
  `<g transform="translate(${n(x)} ${n(y)})${turn ? ` rotate(${turn})` : ''}${k !== 1 ? ` scale(${k})` : ''}">${inner}</g>`;

/**
 * A round head on a coloured body with stick limbs, standing at x, y.
 * The agent is the one with a square head and an aerial: one more character, not magic.
 */
export function person(x, y, o = {}) {
  const { k = 1.2, agent = false, twin = false, colour = agent ? 'ink' : 'water', letter = agent ? 'AI' : '', left = 'down', right = 'down',
    look = [0, 0], mouth = 'smile', glasses = false, ground = true, aerials = 'top' } = o;
  const ink = C.ink, hy = y - 106 * k;
  const hand = (side, sign, pose) => {
    const [dx, dy] = Array.isArray(pose) ? pose : HANDS[pose];
    return [x + sign * dx * k, y + dy * k];
  };
  const lh = hand('left', -1, left), rh = hand('right', 1, right);
  const limbs = [[x - 10 * k, y - 37 * k, x - 14 * k, y], [x + 10 * k, y - 37 * k, x + 14 * k, y],
    [x - 22 * k, y - 76 * k, ...lh], [x + 22 * k, y - 76 * k, ...rh]];
  const out = [followSpot(x, y, k)];
  if (ground) out.push(`<ellipse cx="${n(x)}" cy="${n(y + 2 * k)}" rx="${n(27 * k)}" ry="${n(5 * k)}" fill="${ink}" opacity=".16"/>`);
  for (const [a, b, c, d] of limbs) out.push(`<path d="M${n(a)} ${n(b)} L${n(c)} ${n(d)}" stroke="${ink}" stroke-width="${n(6.5 * k)}"/>`);
  out.push(`<path d="${rounded(x, y - 60 * k, 46 * k, 50 * k, n(12 * k))}" fill="${col(colour)}" stroke="${ink}" stroke-width="${n(5.5 * k)}"/>`);
  if (letter) {
    const size = (letter.length > 1 ? 25 : 34) * k;
    out.push(text(x - k, y - 60 * k + size * 0.36, letter, size, { anchor: 'middle', fill: colour === 'ink' || colour === 'navy' ? 'white' : 'ink' }));
  }
  if (agent) {
    out.push(`<path d="${rounded(x, hy, 40 * k, 38 * k, n(8 * k))}" fill="${C.white}" stroke="${ink}" stroke-width="${n(5.5 * k)}"/>`);
    if (aerials === 'tee') {   // a third make wears one aerial with a crossbar, a ball at each end
      out.push(`<path d="M${n(x)} ${n(hy - 19 * k)} V${n(hy - 36 * k)} M${n(x - 17 * k)} ${n(hy - 36 * k)} H${n(x + 17 * k)}" stroke="${ink}" stroke-width="${n(4 * k)}"/>`);
      for (const sx of [-1, 1]) out.push(`<circle cx="${n(x + sx * 20 * k)}" cy="${n(hy - 36 * k)}" r="${n(5.5 * k)}" fill="${C.green}" stroke="${ink}" stroke-width="${n(3 * k)}"/>`);
    } else for (const ax of twin ? [x - 10 * k, x + 10 * k] : [x]) {   // a second make of agent wears two aerials
      out.push(`<path d="M${n(ax)} ${n(hy - 19 * k)} V${n(hy - 33 * k)}" stroke="${ink}" stroke-width="${n(4 * k)}"/>`
        + `<circle cx="${n(ax)}" cy="${n(hy - 38 * k)}" r="${n(5.5 * k)}" fill="${twin ? C.hi : C.accent}" stroke="${ink}" stroke-width="${n(3 * k)}"/>`);
    }
  } else {
    out.push(`<circle cx="${n(x)}" cy="${n(hy)}" r="${n(20 * k)}" fill="${C.white}" stroke="${ink}" stroke-width="${n(5.5 * k)}"/>`);
  }
  for (const dx of [-7, 7]) {
    out.push(`<circle cx="${n(x + dx * k + look[0])}" cy="${n(hy - 3 * k + look[1])}" r="${n(2.9 * k)}" fill="${ink}"/>`);
    if (glasses) out.push(`<circle cx="${n(x + dx * k + look[0])}" cy="${n(hy - 3 * k + look[1])}" r="${n(6.6 * k)}" stroke="${ink}" stroke-width="${n(2.4 * k)}"/>`);
  }
  const mx = x + look[0] / 2;
  if (mouth === 'smile') out.push(`<path d="M${n(mx - 6 * k)} ${n(hy + 8 * k)} q${n(6 * k)} ${n(5.5 * k)} ${n(12 * k)} 0" stroke="${ink}" stroke-width="${n(2.6 * k)}"/>`);
  else if (mouth === 'o') out.push(`<circle cx="${n(mx)}" cy="${n(hy + 10 * k)}" r="${n(3.2 * k)}" stroke="${ink}" stroke-width="${n(2.6 * k)}"/>`);
  else out.push(`<path d="M${n(mx - 6 * k)} ${n(hy + 11 * k)} q${n(6 * k)} ${n(mouth === 'sad' ? -4.5 * k : 0)} ${n(12 * k)} 0" stroke="${ink}" stroke-width="${n(2.6 * k)}"/>`);
  return { svg: `<g class="actor">${out.join('')}</g>`, left: lh, right: rh, head: [x, hy] };
}

// ---- Night lighting. Everything below carries the class "lamp": the page shows it only in its dark version. ----
const LAMP = '#ffebbe';

/**
 * The light on a performer standing at x, y: a bright pool on the floor, and the haze of that light
 * coming back up off the floor, strongest at the feet and gone by head height.
 */
export const followSpot = (x, y, k = 1) =>
  `<g class="lamp"><ellipse class="haze far" cx="${n(x)}" cy="${n(y - 64 * k)}" rx="${n(56 * k)}" ry="${n(82 * k)}" fill="${LAMP}"/>`
  + `<ellipse class="haze near" cx="${n(x)}" cy="${n(y - 16 * k)}" rx="${n(68 * k)}" ry="${n(36 * k)}" fill="${LAMP}"/>`
  + `<ellipse class="pool" cx="${n(x)}" cy="${n(y + 2 * k)}" rx="${n(64 * k)}" ry="${n(11 * k)}" fill="${LAMP}"/></g>`;

/** A bulb on a short flex, hanging at x, y, with the cone it throws: `spread` wide at `reach` below. */
export function pendant(x, y, { spread = 110, reach = 190, flex = 44 } = {}) {
  return `<g class="lamp"><path class="cone" d="M${n(x - 7)} ${n(y + 8)} L${n(x - spread)} ${n(y + reach)} H${n(x + spread)} L${n(x + 7)} ${n(y + 8)} Z" fill="${LAMP}"/>`
    + `<path d="M${n(x)} ${n(y - flex)} V${n(y - 10)}" stroke="${C.muted}" stroke-width="3.5"/>`
    + `<path d="M${n(x - 15)} ${n(y + 1)} L${n(x - 8)} ${n(y - 12)} H${n(x + 8)} L${n(x + 15)} ${n(y + 1)} Z" fill="${C.ink}" stroke="${C.muted}" stroke-width="3"/>`
    + `<circle class="bulb" cx="${n(x)}" cy="${n(y + 5)}" r="7.5" fill="${LAMP}"/></g>`;
}

/** A strip light on the top edge of a shelf or a board `w` wide, washing down its face for `reach`. */
export function washLight(x, y, w, reach) {
  return `<g class="lamp"><path class="wash" d="M${n(x - w * 0.3)} ${n(y + 4)} L${n(x - w / 2)} ${n(y + reach)} H${n(x + w / 2)} L${n(x + w * 0.3)} ${n(y + 4)} Z" fill="${LAMP}"/>`
    + `<rect x="${n(x - w * 0.3)}" y="${n(y - 13)}" width="${n(w * 0.6)}" height="13" rx="5" fill="${C.ink}" stroke="${C.muted}" stroke-width="3"/>`
    + `<rect class="bulb" x="${n(x - w * 0.26)}" y="${n(y - 2)}" width="${n(w * 0.52)}" height="5" rx="2.5" fill="${LAMP}"/></g>`;
}

/** A small lantern standing at x, y, lighting what is below it. */
export const lantern = (x, y, { spread = 46, reach = 230 } = {}) =>
  `<g class="lamp"><path class="cone" d="M${n(x - 6)} ${n(y)} L${n(x - spread)} ${n(y + reach)} H${n(x + spread)} L${n(x + 6)} ${n(y)} Z" fill="${LAMP}"/>`
  + `<circle class="bulb" cx="${n(x)}" cy="${n(y - 9)}" r="9" fill="${LAMP}"/></g>`;

/** The glow a lit screen throws, centred on x, y. */
export const screenGlow = (x, y, tone, rx = 86, ry = 62) =>
  `<ellipse class="lamp screen" cx="${n(x)}" cy="${n(y)}" rx="${rx}" ry="${ry}" fill="${col(tone)}"/>`;

/** A sheet of paper, centred on x, y. `mark` puts a tick or a cross on it. */
export function note(x, y, { k = 1, turn = 0, fill = 'white', mark, lines = 3 } = {}) {
  const w = 46 * k, h = 58 * k, out = [];
  out.push(`<rect x="${n(-w / 2 + 5 * k)}" y="${n(-h / 2 + 5 * k)}" width="${n(w)}" height="${n(h)}" rx="${n(3 * k)}" fill="${C.ink}"/>`);
  out.push(`<rect x="${n(-w / 2)}" y="${n(-h / 2)}" width="${n(w)}" height="${n(h)}" rx="${n(3 * k)}" fill="${col(fill)}" stroke="${C.ink}" stroke-width="${n(4.5 * k)}"/>`);
  for (let i = 0; i < lines; i++) {
    const ly = -h / 2 + (14 + i * 11) * k;
    out.push(`<path d="M${n(-w / 2 + 9 * k)} ${n(ly)} H${n(w / 2 - (i === lines - 1 ? 18 : 9) * k)}" stroke="${C.ink}" stroke-width="${n(3 * k)}"/>`);
  }
  if (mark === 'tick') out.push(`<path d="M${n(-10 * k)} ${n(12 * k)} l${n(7 * k)} ${n(8 * k)} l${n(14 * k)} ${n(-18 * k)}" stroke="${C.green}" stroke-width="${n(6 * k)}"/>`);
  if (mark === 'cross') out.push(`<path d="M${n(-10 * k)} ${n(2 * k)} l${n(20 * k)} ${n(20 * k)} m0 ${n(-20 * k)} l${n(-20 * k)} ${n(20 * k)}" stroke="${C.accent}" stroke-width="${n(6 * k)}"/>`);
  return at(x, y, out.join(''), { turn });
}

/** The agent's own memory: a sack of loose notes, standing on x, y. */
export function sack(x, y, { k = 1, shut = false } = {}) {
  const body = 'M-62 0 C-98 -14 -84 -96 -34 -118 L34 -118 C84 -96 98 -14 62 0 Z';
  const out = [`<ellipse cx="0" cy="3" rx="70" ry="8" fill="${C.ink}" opacity=".16"/>`];
  if (!shut) out.push(note(-22, -132, { k: 0.8, turn: -14 }), note(8, -142, { k: 0.8, turn: 6 }), note(30, -128, { k: 0.8, turn: 20, fill: 'pale' }));
  out.push(`<path d="${body}" fill="${C.clay}" stroke="${C.ink}" stroke-width="5.5"/>`);
  out.push(`<path d="M-38 -116 Q0 -100 38 -116" stroke="${C.ink}" stroke-width="5.5"/>`);
  if (shut) {
    out.push(`<path d="M-34 -118 C-30 -150 -52 -160 -40 -172 M34 -118 C30 -150 52 -160 40 -172 M-34 -118 L34 -118" stroke="${C.ink}" stroke-width="5.5"/>`);
    out.push(`<path d="M-44 -130 H44" stroke="${C.ink}" stroke-width="14"/><path d="M-44 -130 H44" stroke="${C.accent}" stroke-width="7"/>`);
    for (const sx of [-26, -9, 8, 25]) out.push(`<path d="M${sx} -70 l10 -16 M${sx} -86 l10 16" stroke="${C.ink}" stroke-width="4"/>`);
  }
  return at(x, y, out.join(''), { k });
}

/** A gate across the road, standing on x, y. The arm is down unless it is open. */
export function gate(x, y, name, { k = 1, fill = 'hi', open = false } = {}) {
  const out = [`<ellipse cx="0" cy="3" rx="150" ry="9" fill="${C.ink}" opacity=".14"/>`];
  for (const px of [-118, 118]) {
    out.push(`<rect x="${px - 11}" y="-226" width="28" height="232" fill="${C.ink}"/>`);
    out.push(`<rect x="${px - 14}" y="-230" width="28" height="232" fill="${C.white}" stroke="${C.ink}" stroke-width="5.5"/>`);
  }
  const arm = `<rect x="-104" y="-11" width="226" height="22" rx="4" fill="${C.accent}" stroke="${C.ink}" stroke-width="5"/>`
    + [-70, -20, 30, 80].map((sx) => `<path d="M${sx} -8 l14 16" stroke="${C.white}" stroke-width="9" stroke-linecap="butt"/>`).join('')
    + `<circle cx="-104" cy="0" r="13" fill="${C.ink}"/>`;
  out.push(`<g transform="translate(-14 -96) rotate(${open ? -38 : 0} -104 0)">${arm}</g>`);
  out.push(plate(0, -262, name, 46, { fill, turn: -2 }), lantern(-118, -232), lantern(118, -232));
  return at(x, y, out.join(''), { k });
}

/** The shelf: where knowledge that passed the gates is kept. Stands on x, y. */
/** `full` is how much of it is filled, from the bottom shelf up; `gap` leaves room on the middle shelf for a note to land. */
export function shelf(x, y, { k = 1, w = 300, h = 340, full = 1, gap = true } = {}) {
  const out = [`<ellipse cx="0" cy="3" rx="${w / 2 + 10}" ry="9" fill="${C.ink}" opacity=".14"/>`];
  out.push(`<rect x="${-w / 2 + 9}" y="${-h + 9}" width="${w}" height="${h}" rx="8" fill="${C.ink}"/>`);
  out.push(`<rect x="${-w / 2}" y="${-h}" width="${w}" height="${h}" rx="8" fill="${C.clay}" stroke="${C.ink}" stroke-width="6"/>`);
  const rows = 3, pad = 18, rowH = (h - pad * (rows + 1)) / rows;
  const tones = ['water', 'pink', 'hi', 'green', 'violet', 'white', 'accent'];
  let seed = 7;
  const rnd = () => ((seed = (seed * 9301 + 49297) % 233280) / 233280);
  for (let r = 0; r < rows; r++) {
    const top = -h + pad + r * (rowH + pad);
    out.push(`<rect x="${-w / 2 + pad}" y="${n(top)}" width="${w - pad * 2}" height="${n(rowH)}" fill="${C.pale}" stroke="${C.ink}" stroke-width="4.5"/>`);
    const start = -w / 2 + pad + 8, share = Math.max(0, Math.min(1, full * rows - (rows - 1 - r)));
    let bx = start;
    const limit = start + (w / 2 - pad - (gap && r === 1 ? 70 : 12) - start) * share;
    while (bx < limit - 18) {
      const bw = 18 + Math.round(rnd() * 14), bh = rowH - 10 - Math.round(rnd() * 22);
      if (bx + bw > limit) break;
      out.push(`<rect x="${n(bx)}" y="${n(top + rowH - bh)}" width="${bw}" height="${n(bh)}" fill="${col(tones[Math.floor(rnd() * tones.length)])}" stroke="${C.ink}" stroke-width="4"/>`);
      bx += bw + 3;
    }
  }
  out.push(washLight(0, -h, w, h));
  return at(x, y, out.join(''), { k });
}

/** A footpath: dots on the ground. */
export const trail = (d, tone = 'muted', w = 7) => `<path d="${d}" stroke="${col(tone)}" stroke-width="${w}" stroke-dasharray="1 20"/>`;

/**
 * The stage lamp hung over every scene at night: a cord from the top edge and a wide shade whose mouth is where the
 * cone of light (drawn by the page, behind the picture) starts. `top` is the picture's top edge in the coordinates it is drawn in.
 * It hangs there in both versions; only the dark one lights it.
 */
export function stageLamp(top = 0) {
  const x = 880, mouth = top + 72;   // right of centre, clear of the longest section name
  return `<g class="lamp stage-lamp"><path d="M${x} ${top} V${top + 30}" stroke="${C.muted}" stroke-width="4"/>`
    + `<path d="M${x - 26} ${top + 30} H${x + 26} L${x + 60} ${mouth} H${x - 60} Z" fill="${C.ink}" stroke="${C.muted}" stroke-width="4"/>`
    + `<ellipse class="bulb" cx="${x}" cy="${mouth}" rx="34" ry="7" fill="${LAMP}"/></g>`;
}

/**
 * The ground every scene stands on: floor from a far edge just behind the feet, inset from the sides, with a hard top edge, fading out downwards,
 * and a scatter of grain that thins as it fades. Hidden at night, where the lamp's pool is the floor.
 */
export function floor(ground = 700) {
  const y = ground - 14, l = 80, r = W - 80, d = 134;   // the far edge sits behind the feet, so the cast stands on the floor, not on its edge
  let seed = 11;
  const rnd = () => ((seed = (seed * 9301 + 49297) % 233280) / 233280);
  const grain = Array.from({ length: 70 }, () => {
    const depth = rnd() ** 1.6, gx = l + 20 + rnd() * (r - l - 40), gy = y + 8 + depth * (d - 24), w = 8 + rnd() * 26;
    return `<path d="M${n(gx)} ${n(gy)} h${n(w)}" stroke="#d9b876" stroke-width="3.5" opacity="${n(0.75 * (1 - depth))}"/>`;
  }).join('');
  // the fade, as bands of floor colour thinning downwards: no gradient id, so every inline picture draws it the same
  const bands = Array.from({ length: 12 }, (_, i) => `<rect x="${l}" y="${n(y + i * d / 12)}" width="${r - l}" height="${n(d / 12 + 0.6)}" fill="#f1d395" opacity="${n(0.9 * (1 - i / 12) ** 1.7)}"/>`).join('');
  return `<g class="floor">${bands}` + grain
    + `<path d="M${l} ${y} H${r}" stroke="${C.ink}" stroke-width="5"/></g>`;
}

/** One whole picture, drawn straight on the page with no border: its name top left, the drawing set `shift` lower, and `over` on top of the name. */
export function frame(id, inner, { title, alt, shift = 30, over = '' } = {}) {
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" fill="none" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="${esc(alt ?? title ?? '').replace(/"/g, '&quot;')}" data-id="${id}">`
    + `<g transform="translate(0 ${shift})">${inner}</g>` + (title ? banner(title) : '') + over + '</svg>';
}
