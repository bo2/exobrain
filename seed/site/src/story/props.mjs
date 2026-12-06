// The things the cast stands beside. Each stands on x, y (or is centred there, where it says so).
import { C, at, box, col, lantern, note, pendant, person, plate, screenGlow, text, washLight, width } from './draw.mjs';

const P = (d, w = 5.5, tone = 'ink') => `<path d="${d}" stroke="${col(tone)}" stroke-width="${w}"/>`;
const R = (x, y, w, h, fill = 'white', r = 4, sw = 5.5) =>
  `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="${col(fill)}" stroke="${C.ink}" stroke-width="${sw}"/>`;
const shade = (rx) => `<ellipse cx="0" cy="3" rx="${rx}" ry="8" fill="${C.ink}" opacity=".14"/>`;

export const tick = (x, y, k = 1, tone = 'green') => P(`M${x} ${y} l${8 * k} ${10 * k} l${16 * k} ${-22 * k}`, 7 * k, tone);
export const cross = (x, y, k = 1) => P(`M${x - 11 * k} ${y - 11 * k} l${22 * k} ${22 * k} m0 ${-22 * k} l${-22 * k} ${22 * k}`, 7 * k, 'accent');

export const agent = (x, y, o = {}) => person(x, y, { agent: true, k: 1.5, ...o });
export const you = (x, y, o = {}) => person(x, y, { k: 1.45, colour: 'water', ...o });

/** A table. Its top is 128 above where it stands. */
export function desk(x, y, { k = 1, w = 280 } = {}) {
  const bx = -w / 2 + 34;   // a desk lamp at the left end, lit only at night
  const lamp = `<g class="lamp"><path class="cone" d="M${bx + 20} -186 L${bx - 26} -130 H${bx + 118} L${bx + 48} -186 Z" fill="#ffebbe"/>`
    + `<path d="M${bx} -128 V-176 Q${bx} -204 ${bx + 26} -200" stroke="${C.muted}" stroke-width="5"/>`
    + `<path d="M${bx + 16} -184 L${bx + 26} -206 H${bx + 44} L${bx + 54} -184 Z" fill="${C.ink}" stroke="${C.muted}" stroke-width="3"/>`
    + `<circle class="bulb" cx="${bx + 35}" cy="-181" r="6.5" fill="#ffebbe"/></g>`;
  return at(x, y, shade(w / 2) + P(`M${-w / 2 + 22} -112 V0 M${w / 2 - 22} -112 V0`, 8) + R(-w / 2, -128, w, 20, 'clay') + lamp, { k });
}

export function laptop(x, y, { k = 1, fill = 'water' } = {}) {
  return at(x, y, screenGlow(0, -42, fill) + R(-48, -74, 96, 66, fill, 5) + P('M-62 -3 H62', 10), { k });
}

export function monitor(x, y, { k = 1, fill = 'violet' } = {}) {
  return at(x, y, screenGlow(0, -90, fill, 120, 86) + P('M0 -40 V-6', 8) + P('M-34 -3 H34', 10) + R(-74, -140, 148, 100, fill, 6), { k });
}

/** A heap of loose notes. `old` yellows more of them. */
export function pile(x, y, { k = 1, old = false } = {}) {
  const spots = [[-70, -14, -80], [-30, -20, 12], [20, -16, -70], [64, -18, 80], [-48, -48, 24], [6, -52, -14], [44, -46, 60], [-10, -82, 8]];
  return at(x, y, shade(100) + spots.map(([px, py, t], i) =>
    note(px, py, { k: 0.8, turn: t, fill: (old ? i % 2 === 0 : i % 3 === 0) ? 'pale' : 'white' })).join(''), { k });
}

/** A sieve, its rim centred on x, y, the handle to the right. */
export function sieve(x, y, { k = 1 } = {}) {
  const holes = [[-80, 22], [-48, 40], [-16, 50], [16, 50], [48, 40], [80, 22], [-30, 62], [30, 62]];
  return at(x, y, `<path d="M-130 0 Q0 150 130 0 Z" fill="${C.pale}" stroke="${C.ink}" stroke-width="5.5"/>`
    + holes.map(([hx, hy]) => `<circle cx="${hx}" cy="${hy}" r="5" fill="${C.ink}"/>`).join('')
    + `<ellipse cx="0" cy="0" rx="130" ry="30" fill="${C.white}" stroke="${C.ink}" stroke-width="5.5"/>`
    + P('M128 -4 L236 -30', 12), { k });
}

export function bin(x, y, { k = 1 } = {}) {
  return at(x, y, shade(52) + `<path d="M-52 -92 L-40 0 H40 L52 -92 Z" fill="${C.faint}" stroke="${C.ink}" stroke-width="5.5"/>`
    + P('M-58 -92 H58', 8) + P('M-20 -70 L-16 -16 M20 -70 L16 -16', 4, 'muted'), { k });
}

/** A large sheet centred on x, y. `ticks` ticks each row; `pole` stands it on a post that long. */
export function sheet(x, y, w, h, { fill = 'white', rows = 4, pole = 0, ticks = false } = {}) {
  const out = [];
  if (pole) out.push(P(`M${x} ${y + h / 2} V${y + h / 2 + pole}`, 8));
  out.push(box(x, y, w, h, 10, { fill }));
  const gap = (h - 64) / Math.max(1, rows - 1);
  for (let i = 0; i < rows; i++) {
    const ly = Math.round(y - h / 2 + 32 + i * gap), left = x - w / 2 + (ticks ? 66 : 28);
    if (ticks) out.push(tick(x - w / 2 + 22, ly - 2, 0.8));
    out.push(P(`M${left} ${ly} H${x + w / 2 - (i === rows - 1 ? 70 : 28)}`, 6));
  }
  return `<g>${out.join('')}</g>`;
}

/** A room seen from the front: a coloured wall, named on its top edge. `door` is 'left' or 'right'. */
/** `light` overrides the ceiling bulb's { spread, reach }, for a room whose beam should fall to its floor. */
export function room(x, y, w, h, name, { fill = 'violet', size = 34, door, light = {} } = {}) {
  const out = [`<rect x="${x - w / 2 + 8}" y="${y - h + 8}" width="${w}" height="${h}" rx="14" fill="${C.ink}"/>`,
    `<rect class="wall" x="${x - w / 2}" y="${y - h}" width="${w}" height="${h}" rx="14" fill="${col(fill)}" stroke="${C.ink}" stroke-width="6"/>`];   // "wall": the night version darkens a room
  if (door) {
    const dx = door === 'left' ? x - w / 2 : x + w / 2;
    out.push(`<rect x="${dx - 10}" y="${y - 124}" width="20" height="110" fill="${C.bg}" stroke="${C.ink}" stroke-width="5"/>`);
  }
  out.push(pendant(x, y - h + 52, { spread: Math.min(170, w * 0.3), reach: Math.min(250, h * 0.66), flex: 50, ...light }));   // a bulb in the ceiling
  out.push(plate(x - w / 2 + 34 + (width(name, size, 'loud', 2) + size * 0.8) / 2, y - h, name, size, { fill: 'white', turn: -2 }));
  return `<g>${out.join('')}</g>`;
}

export function envelope(x, y, { k = 1, turn = 0, seal = false, fill = 'white' } = {}) {
  return at(x, y, `<rect x="-39" y="-23" width="88" height="56" rx="4" fill="${C.ink}"/>` + R(-44, -28, 88, 56, fill, 4, 5) + P('M-44 -26 L0 6 L44 -26', 5)
    + (seal ? `<circle cx="0" cy="6" r="11" fill="${C.accent}" stroke="${C.ink}" stroke-width="4"/>` : ''), { k, turn });
}

export function mailbox(x, y, { k = 1 } = {}) {
  return at(x, y, shade(44) + P('M0 -70 V0', 10)
    + `<path d="M-66 -70 V-120 Q-66 -160 -26 -160 H40 Q70 -160 70 -130 V-70 Z" fill="${C.water}" stroke="${C.ink}" stroke-width="5.5"/>`
    + P('M-44 -118 H6', 7) + P('M52 -150 V-196', 6) + `<rect x="52" y="-200" width="34" height="22" fill="${C.accent}" stroke="${C.ink}" stroke-width="4"/>`, { k });
}

export function lockbox(x, y, { k = 1 } = {}) {
  return at(x, y, shade(96) + R(-90, -120, 180, 120, 'faint', 10) + P('M-90 -82 H90') + R(-22, -100, 44, 40, 'hi', 6, 5)
    + `<circle cx="0" cy="-84" r="6" fill="${C.ink}"/>` + P('M0 -82 V-70', 5), { k });
}

export function key(x, y, { k = 1, turn = 0 } = {}) {
  const d = 'M0 0 H44 M30 0 V12 M42 0 V10';
  return at(x, y, `<circle cx="-14" cy="0" r="14" stroke="${C.ink}" stroke-width="13"/>` + P(d, 13)
    + `<circle cx="-14" cy="0" r="14" stroke="${C.hi}" stroke-width="6"/>` + P(d, 6, 'hi'), { k, turn });
}

export function pothole(x, y, { k = 1 } = {}) {
  return at(x, y, `<ellipse cx="0" cy="0" rx="92" ry="20" fill="${C.ink}"/>` + P('M-78 -6 l14 -10 l12 8 M46 -12 l12 -8 l16 10', 5), { k });
}

export function warning(x, y, { k = 1, pole = 120 } = {}) {
  return at(x, y, P(`M0 ${-pole} V0`, 8) + `<path d="M0 ${-pole - 112} L64 ${-pole} H-64 Z" fill="${C.hi}" stroke="${C.ink}" stroke-width="6"/>`
    + text(0, -pole - 16, '!', 66, { anchor: 'middle' }), { k });
}

/** A recipe card centred on x, y: a title and numbered steps, the first `done` of them ticked. */
export function card(x, y, title, { k = 1, rows = 4, fill = 'white', done = 0 } = {}) {
  const out = [box(0, 0, 220, 270, 10, { fill }), `<rect x="-110" y="-135" width="220" height="58" rx="10" fill="${C.hi}" stroke="${C.ink}" stroke-width="5.5"/>`,
    text(0, -92, title, 40, { anchor: 'middle', spacing: 2 })];
  for (let i = 0; i < rows; i++) {
    const ly = -44 + i * 42;
    out.push(text(-90, ly + 12, String(i + 1), 32), P(`M-58 ${ly} H${i === rows - 1 ? 10 : 44}`, 6));
    if (i < done) out.push(tick(62, ly - 2, 0.7));
  }
  return at(x, y, out.join(''), { k });
}

export function toolbox(x, y, { k = 1 } = {}) {
  return at(x, y, shade(84) + P('M-28 -88 V-112 H28 V-88', 7) + P('M40 -92 L86 -146', 12) + P('M40 -92 L86 -146', 5, 'faint')
    + `<circle cx="90" cy="-150" r="15" fill="${C.faint}" stroke="${C.ink}" stroke-width="5"/>`
    + R(-76, -90, 152, 90, 'accent', 8, 5) + P('M-76 -56 H76', 5) + R(-14, -68, 28, 24, 'hi', 3, 4.5), { k });
}

/** A noticeboard on two posts. */
export function board(x, y, { k = 1, w = 340, h = 230, notes = true, lift = 70 } = {}) {
  const top = -(h + lift);
  const out = [shade(w / 2), P(`M${-w / 2 + 34} ${-lift} V0 M${w / 2 - 34} ${-lift} V0`, 8),
    `<rect x="${-w / 2 + 8}" y="${top + 8}" width="${w}" height="${h}" rx="8" fill="${C.ink}"/>`, R(-w / 2, top, w, h, 'clay', 8, 6), R(-w / 2 + 14, top + 14, w - 28, h - 28, 'pale', 3, 4.5)];
  if (notes) {
    out.push(note(-w / 4, top + h / 2 - 10, { k: 1.1, turn: -7, fill: 'water', lines: 2 }), note(0, top + h / 2 + 14, { k: 1.1, turn: 5, fill: 'pink', lines: 2 }),
      note(w / 4, top + h / 2 - 8, { k: 1.1, turn: -3, fill: 'green', lines: 2 }));
  }
  out.push(washLight(0, top, w, h));
  return at(x, y, out.join(''), { k });
}

/** A calendar page centred on x, y. */
export function calendar(x, y, s, { k = 1, turn = 0 } = {}) {
  return at(x, y, box(0, 0, 124, 130, 8) + `<rect x="-62" y="-65" width="124" height="38" rx="8" fill="${C.accent}" stroke="${C.ink}" stroke-width="5.5"/>`
    + P('M-30 -76 V-56 M30 -76 V-56', 7) + text(0, 38, s, 48, { anchor: 'middle', spacing: 1 }), { k, turn });
}

export function clock(x, y, { k = 1 } = {}) {
  return at(x, y, `<circle cx="6" cy="6" r="52" fill="${C.ink}"/><circle cx="0" cy="0" r="52" fill="${C.white}" stroke="${C.ink}" stroke-width="6"/>` + P('M0 -30 V0 L22 14', 7), { k });
}

/** A cog: a script that runs by itself. Centred on x, y. */
export function gear(x, y, { k = 1, fill = 'hi' } = {}) {
  const teeth = [0, 45, 90, 135, 180, 225, 270, 315].map((a) =>
    `<rect x="-10" y="-54" width="20" height="26" rx="3" fill="${col(fill)}" stroke="${C.ink}" stroke-width="5" transform="rotate(${a})"/>`).join('');
  return at(x, y, teeth + `<circle cx="0" cy="0" r="36" fill="${col(fill)}" stroke="${C.ink}" stroke-width="5.5"/><circle cx="0" cy="0" r="12" fill="${C.bg}" stroke="${C.ink}" stroke-width="5"/>`, { k });
}

/** Tally marks, four upright and the fifth across. */
export function tally(x, y, count, { k = 1, tone = 'ink' } = {}) {
  const out = [];
  for (let i = 0; i < count; i++) {
    const g = Math.floor(i / 5) * 92, j = i % 5;
    out.push(j === 4 ? P(`M${g - 8} 4 L${g + 62} -44`, 7, tone) : P(`M${g + j * 18} -48 V8`, 7, tone));
  }
  return at(x, y, out.join(''), { k });
}

/** An elephant, facing left: big enough that nobody standing at it sees all of it. */
export function elephant(x, y, { k = 1 } = {}) {
  const grey = '#b9b2a4', trunk = 'M-268 -170 Q-338 -90 -312 -6';
  return at(x, y, shade(250)
    + P('M186 -190 Q244 -168 236 -92', 8) + `<circle cx="236" cy="-84" r="9" fill="${C.ink}"/>`
    + [-156, -92, 70, 134].map((lx) => `<rect x="${lx}" y="-84" width="52" height="86" rx="12" fill="${grey}" stroke="${C.ink}" stroke-width="5.5"/>`).join('')
    + `<ellipse cx="0" cy="-158" rx="196" ry="112" fill="${grey}" stroke="${C.ink}" stroke-width="5.5"/>`
    + P(trunk, 50) + P(trunk, 39, grey)
    + `<circle cx="-206" cy="-196" r="86" fill="${grey}" stroke="${C.ink}" stroke-width="5.5"/>`
    + `<ellipse cx="-150" cy="-206" rx="52" ry="76" fill="${C.faint}" stroke="${C.ink}" stroke-width="5.5"/>`
    + `<circle cx="-236" cy="-212" r="7" fill="${C.ink}"/>`
    + `<path d="M-258 -142 Q-296 -128 -300 -100" stroke="${C.ink}" stroke-width="15"/><path d="M-258 -142 Q-296 -128 -300 -100" stroke="${C.white}" stroke-width="7"/>`, { k });
}

/** A market stall: where the project hands things out. */
export function booth(x, y, name, { k = 1 } = {}) {
  return at(x, y, shade(120) + P('M-100 -200 V0 M100 -200 V0', 8) + R(-110, -90, 220, 90, 'clay', 6)
    + `<path d="M-130 -200 H130 L112 -252 H-112 Z" fill="${C.accent}" stroke="${C.ink}" stroke-width="5.5"/>`
    + P('M-56 -250 L-64 -202 M0 -250 V-202 M56 -250 L64 -202', 5, 'white') + plate(0, -284, name, 34, { fill: 'white', turn: -2 })
    + lantern(-62, -178, { spread: 40, reach: 84 }) + lantern(0, -178, { spread: 40, reach: 84 }) + lantern(62, -178, { spread: 40, reach: 84 }), { k });
}

/** An outside system: a box with a screen and dials. */
export function machine(x, y, name, { k = 1, fill = 'violet' } = {}) {
  return at(x, y, shade(110) + `<rect x="-92" y="-192" width="200" height="200" rx="12" fill="${C.ink}"/>` + R(-100, -200, 200, 200, fill, 12, 6)
    + R(-70, -170, 140, 70, 'white', 6, 5) + P('M-50 -136 h30 l12 -16 l14 30 l12 -14 h24', 5, 'accent')
    + [-50, 0, 50].map((cx) => `<circle cx="${cx}" cy="-56" r="14" fill="${C.hi}" stroke="${C.ink}" stroke-width="5"/>`).join('')
    + plate(0, -228, name, 32, { fill: 'white', turn: 2 }), { k });
}

export function door(x, y, name, { k = 1, fill = 'navy' } = {}) {
  return at(x, y, shade(80) + `<rect x="-62" y="-232" width="140" height="240" rx="6" fill="${C.ink}"/>` + R(-70, -240, 140, 240, fill, 6, 6)
    + `<circle cx="42" cy="-116" r="8" fill="${C.hi}" stroke="${C.ink}" stroke-width="4"/>` + plate(0, -270, name, 34, { fill: 'white', turn: -2 }), { k });
}

/**
 * An exobrain as a cabinet standing on x, y: books on the top shelf (knowledge), tools in the middle (skills and tool docs),
 * labelled boxes at the bottom. `seed` draws the seed's own cabinet: another colour, other tools, numbered change notes for boxes.
 */
export function cabinet(x, y, { k = 1, seed = false } = {}) {
  const w = 320, h = 400, pad = 18, rowH = (h - pad * 4) / 3, out = [shade(w / 2 + 10)];
  out.push(`<rect x="${-w / 2 + 9}" y="${-h + 9}" width="${w}" height="${h}" rx="8" fill="${C.ink}"/>`, R(-w / 2, -h, w, h, seed ? 'violet' : 'clay', 8, 6));
  const top = (r) => -h + pad + r * (rowH + pad);
  for (let r = 0; r < 3; r++) out.push(R(-w / 2 + pad, top(r), w - pad * 2, rowH, seed ? 'white' : 'pale', 0, 4.5));
  // books
  const tones = seed ? ['navy', 'water', 'green', 'white', 'water', 'navy', 'green', 'white'] : ['water', 'pink', 'hi', 'green', 'violet', 'white', 'accent', 'navy'];
  const widths = seed ? [26, 22, 30, 20, 26, 24, 22, 28, 20] : [22, 28, 20, 26, 24, 30, 20, 26, 22];
  const drops = seed ? [0, 10, 4, 14, 2, 8, 0, 12, 6] : [6, 0, 14, 4, 10, 2, 16, 0, 8];
  for (let i = 0, bx = -w / 2 + pad + 8; i < 9; i++) {
    const bh = rowH - 8 - drops[i];
    out.push(R(bx, top(0) + rowH - bh, widths[i], bh, tones[i % tones.length], 2, 4));
    bx += widths[i] + 3;
  }
  const base = top(1) + rowH;
  if (seed) {
    // a saw, a ruler, a paintbrush
    out.push(`<g transform="translate(-100 ${base - 12}) rotate(-50)">` + R(0, -10, 26, 20, 'accent', 6, 4)
      + `<path d="M26 -10 L92 -4 L92 6 ${[84, 76, 68, 60, 52, 44, 36].map((tx) => `L${tx} 12 L${tx - 4} 6`).join(' ')} L26 10 Z" fill="${C.faint}" stroke="${C.ink}" stroke-width="4"/></g>`);
    out.push(`<g transform="translate(-6 ${base - 8}) rotate(-75)">` + R(0, -9, 84, 18, 'hi', 2, 4) + [12, 24, 36, 48, 60, 72].map((tx) => P(`M${tx} -9 V${tx % 24 ? -2 : 1}`, 3)).join('') + '</g>');
    out.push(`<g transform="translate(78 ${base - 10}) rotate(-65)">` + R(0, -6, 52, 12, 'green', 4, 4) + R(52, -9, 10, 18, 'faint', 2, 4)
      + `<path d="M62 -10 Q84 -8 86 0 Q84 8 62 10 Z" fill="${C.navy}" stroke="${C.ink}" stroke-width="4"/></g>`);
  } else {
    // a hammer, a wrench, a screwdriver
    out.push(`<g transform="translate(-92 ${base - 10}) rotate(-62)">` + R(0, -6, 70, 12, 'clay', 3, 4) + R(62, -20, 22, 40, 'faint', 3, 4) + '</g>');
    out.push(`<g transform="translate(-10 ${base - 12}) rotate(-58)">` + P('M0 0 H64', 14) + P('M0 0 H64', 7, 'faint')
      + `<circle cx="72" cy="0" r="14" fill="${C.faint}" stroke="${C.ink}" stroke-width="4.5"/><circle cx="76" cy="0" r="6" fill="${C.pale}"/></g>`);
    out.push(`<g transform="translate(80 ${base - 10}) rotate(-70)">` + R(0, -8, 32, 16, 'accent', 5, 4) + P('M32 0 H74', 6) + '</g>');
  }
  // boxes: the seed's numbered change notes, or an instance's dated workspaces
  const t2 = top(2);
  (seed ? ['0062', '0063', '0064'] : ['12/01', '12/04', '12/05']).forEach((d, i) => {
    const bx = (i - 1) * 84;
    out.push(R(bx - 36, t2 + 14, 72, rowH - 14, 'white', 4, 4.5), R(bx - 26, t2 + 30, 52, 24, seed ? 'water' : 'hi', 2, 3.5));
    out.push(text(bx, t2 + 48, d, 17, { font: 'plain', anchor: 'middle' }));
  });
  out.push(washLight(0, -h, w, h));
  return at(x, y, out.join(''), { k });
}
