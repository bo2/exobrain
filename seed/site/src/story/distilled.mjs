// Distilled knowledge: a knowledge area is built by a skill, not jotted down. The long version is the page distilled-knowledge.
import { C, anim, arrow, bubble, label, line, note, plate, sack, shelf, text, word } from './draw.mjs';
import { agent, bin, calendar, monitor, pile, sheet, sieve, tick, you } from './props.mjs';

const G = 700;

function whatever() {
  const a = agent(470, G, { k: 1.7, right: 'out', look: [3, 0] });
  const tossed = [[690, 540, -16, 'A TYPO FIX', 0], [740, 400, 10, 'A ONE-OFF HACK', 0.5], [600, 330, 24, 'A FLAKY BUILD', 1]];
  return [
    label(900, 270, 'WHATEVER CAME UP', 50), a.svg, sack(940, G, { k: 1.55 }),
    ...tossed.map(([x, y, t, s, d]) => anim('toss', note(x, y, { turn: t }) + plate(x + 6, y + 56, s, 22, { fill: 'white', turn: t / 4, off: 4 }), d)),
    you(1300, G, { k: 1.55, mouth: 'flat', left: 'hip', look: [-4, 0] }).svg,
    word(470, G + 52, 'the agent'), word(940, G + 52, 'its own notes'), word(1300, G + 52, 'you'),
  ];
}

function gather() {
  const a = agent(260, G, { left: 'wide', right: 'wide', look: [4, 0] });
  return [
    label(880, 270, 'FIRST, GATHER THE SOURCES', 50), a.svg,
    anim('pop', pile(560, G, { k: 1.25 }), 0.2),
    anim('pop', bubble(850, 500, '. . .', { size: 34, tx: 800, ty: 590 }) + bubble(900, 610, '. . .', { size: 34, tx: 960, ty: 690 }), 0.45),
    anim('pop', sheet(1130, 590, 150, 190, { rows: 4 }) + sheet(1150, 570, 150, 190, { rows: 4, fill: 'pale' }) + sheet(1170, 550, 150, 190, { rows: 4 }), 0.7),
    anim('pop', monitor(1400, G, { k: 1.1 }) + text(1400, G - 86, '</>', 44, { anchor: 'middle' }), 0.95),
    word(560, G + 52, 'notes'), word(870, G + 52, 'threads'), word(1150, G + 52, 'documents'), word(1400, G + 52, 'code'),
  ];
}

function sift() {
  const a = agent(300, G, { right: 'up', look: [4, -2] });
  return [
    label(880, 250, 'WILL IT MATTER IN THREE MONTHS?', 48), a.svg,
    line(`M1080 418 V${G}`, 'ink', 9),
    // what stays
    note(730, 398, { k: 1.25, turn: -10, fill: 'hi', mark: 'tick' }), note(840, 404, { k: 1.15, turn: 9, mark: 'tick' }),
    sieve(790, 448, { k: 1.25 }),
    anim('toss', note(450, 420, { turn: -20 }), 0), anim('toss', note(560, 350, { turn: 14, fill: 'pale' }), 0.6),
    anim('pop', plate(900, 318, 'NEW DEPLOY TARGET', 28, { fill: 'white', turn: 3, off: 5 }), 0.5),
    // what falls through
    bin(790, G, { k: 0.95 }),
    anim('land', note(790, 588, { k: 0.85, turn: 20, mark: 'cross' }), 0.8),
    anim('pop', plate(1000, 640, 'A FLAKY BUILD', 28, { fill: 'white', turn: 3, off: 5 }), 1),
    word(300, G + 52, 'the agent'), word(790, G + 52, 'routine falls through'),
  ];
}

function rewrite() {
  const a = agent(1380, G, { left: 'wide', right: 'wide', look: [-4, 0] });
  const six = [0, 1, 2, 3, 4, 5].map((i) => note(390 + (i % 3) * 90, 460 + Math.floor(i / 3) * 110, { k: 1.2, turn: [-8, 5, -3, 7, -6, 4][i], fill: i % 2 ? 'pale' : 'white' }));
  return [
    label(880, 260, 'SYNTHESIZED, NOT TRANSCRIBED', 50), ...six,
    arrow(700, 520, 880, 520, { w: 11, size: 26 }),
    anim('pop', sheet(1080, 520, 250, 290, { fill: 'hi', rows: 5 }), 0.4),
    anim('pop', plate(1080, 348, 'TRUE NOW', 34, { fill: 'white', turn: 3 }), 0.7),
    a.svg,
    word(480, G + 52, 'six chat threads'), word(1080, G + 52, 'one paragraph'),
  ];
}

function ask() {
  const a = agent(600, G, { right: 'out', look: [4, 0] });
  const y = you(1180, G, { left: 'ear', look: [-4, -1] });
  return [
    label(880, 250, 'ONLY WHAT NEEDS YOUR JUDGMENT', 48),
    anim('pop', sheet(290, 520, 220, 250, { rows: 4, ticks: true }), 0.2),
    a.svg, y.svg,
    anim('pop', bubble(820, 380, 'A OR B? I PICKED B.', { size: 36, tx: 660, ty: 470 }), 0.5),
    anim('pop', bubble(1330, 420, 'B HOLDS.', { size: 36, tx: 1230, ty: 500 }), 1.2),
    word(290, G + 52, 'looked up, not asked'), word(600, G + 52, 'the agent'), word(1180, G + 52, 'you'),
  ];
}

function keep() {
  const a = agent(720, G, { right: 'out', look: [4, 0] });
  return [
    label(880, 250, 'KEPT CURRENT, ON A SCHEDULE', 48),
    line(`M400 500 V${G}`, 'ink', 9), calendar(400, 440, 'MON', { k: 1.3 }),
    a.svg, shelf(1200, G, { k: 1 }),
    anim('bob', note(a.right[0] + 30, a.right[1] - 8, { k: 1.1, turn: 8 })),
    arrow(880, 560, 1010, 560, { size: 20 }),
    anim('pop', plate(1200, 316, 'FLAGGED, NEVER DELETED', 30, { fill: 'white', turn: 2 }), 0.6),
    anim('pop', `<circle cx="1332" cy="470" r="30" fill="${C.hi}" stroke="${C.ink}" stroke-width="5.5"/>` + text(1332, 486, '?', 46, { anchor: 'middle' }), 0.9),
    word(400, G + 52, 'a scheduled run'), word(720, G + 52, 'the agent'), word(1200, G + 52, 'the knowledge area'),
  ];
}

export const DISTILLED = {
  id: 'distilled', title: 'Distilled Knowledge', name: 'Distilled knowledge',
  more: { href: '/distilled-knowledge/', text: 'Distilled knowledge' },
  versus: {
    bare: "Memory fills with whatever came up: a flaky build, a one-off hack, the same fact said three ways. The agent treats all of it as equally true.",
    with: "Each area is a short account of what is true now, built from your sources and checked with you. The agent answers from that.",
  },
  panels: [
    { draw: whatever, caption: "Out of the box, memory keeps whatever came up in a session, in whatever words it came." },
    { draw: gather, caption: "With an exobrain, a skill builds each knowledge area. First it sweeps your sources: notes, chat threads, docs, code." },
    { draw: sift, caption: "Then one test per item: will it matter in three months? A new deploy target stays. Yesterday's flaky build does not." },
    { draw: rewrite, caption: "What stays is synthesized, not pasted: six chat threads become one paragraph saying what is true now." },
    { draw: ask, caption: "It looks up what it can, and asks you only what needs your judgment, one question at a time." },
    { draw: keep, caption: "Later, a scheduled run sweeps the same sources for changes, and flags what it is unsure of instead of deleting." },
  ],
};
