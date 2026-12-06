// Quality gates: the path a fact takes from "the agent noticed something" to "it is in knowledge/".
// The long version is the page quality-gates.
import { C, anim, arrow, box, bubble, burst, gate, label, line, note, person, plate, sack, shelf, text, trail, word } from './draw.mjs';

const GROUND = 700;

function outOfTheBox() {
  const you = person(190, GROUND, { k: 1.5, colour: 'water', mouth: 'flat', look: [4, 0], left: 'hip' });
  const a = person(480, GROUND, { agent: true, k: 1.65, right: 'out', look: [4, 0] });
  // the same kind of note as it ages: fainter, more askew, then wrong
  const aging = [[1080, 560, -4, 'white', 1, 'week 1'], [1250, 590, 12, 'pale', 0.72, 'month 3'], [1420, 625, 28, 'faint', 0.45, 'month 9']];
  const inner = [
    label(820, 280, 'MEMORY THAT WRITES ITSELF', 50),
    you.svg,
    anim('pop', bubble(250, 400, '?', { size: 60, tx: 220, ty: 480 }), 0.9),
    a.svg,
    sack(800, GROUND, { k: 1.4 }),
    anim('toss', note(620, 520, { turn: -18 }), 0), anim('toss', note(690, 440, { turn: 12, fill: 'pale' }), 0.5),
    note(905, GROUND - 18, { k: 0.8, turn: 74 }),
    arrow(950, 500, 1030, 500, { tone: 'muted', w: 6, size: 15, bend: -18 }),
    ...aging.map(([x, y, t, fill, o, w], i) => `<g opacity="${o}">${note(x, y, { k: 1.3, turn: t, fill, mark: i === 2 ? 'cross' : undefined })}</g>` + word(x, y + 72, w, 20)),
    anim('pop', plate(1250, 480, 'STALE', 28, { fill: 'white', turn: -4 }), 1.1),
    anim('pop', plate(1430, 520, 'WRONG NOW', 28, { fill: 'accent', tone: 'white', turn: 4 }), 1.4),
    word(190, GROUND + 52, 'you'), word(480, GROUND + 52, 'the agent'), word(800, GROUND + 52, 'its own notes'), word(1250, GROUND + 52, 'nobody keeps them true'),
  ];
  return inner;
}

function theRoad() {
  const a = person(210, GROUND, { agent: true, k: 1.35, right: 'up', look: [3, -1] });
  const stops = [[520, 'VALIDATOR', 'hi'], [820, 'REVIEW', 'violet'], [1120, 'PULL REQUEST', 'water']];
  const inner = [
    label(820, 250, 'A FACT LANDS THE WAY CODE DOES', 50),
    trail(`M290 ${GROUND - 4} H1300`),
    ...stops.map(([x, name, fill], i) => anim('pop', gate(x, GROUND, name, { k: 0.62, fill }), 0.25 + i * 0.25)),
    anim('pop', shelf(1420, GROUND, { k: 0.72 }), 1.05),
    a.svg,
    anim('bob', note(a.right[0] + 6, a.right[1] - 30, { k: 1.05, turn: 8 })),
    anim('pop', plate(1420, GROUND - 290, 'KNOWLEDGE/', 38, { turn: 2 }), 1.2),
    arrow(330, GROUND - 150, 410, GROUND - 150, { size: 18 }),
    word(210, GROUND + 52, 'the agent'), word(820, GROUND + 52, 'every change to the repo'), word(1420, GROUND + 52, 'markdown in git'),
  ];
  return inner;
}

function theChecker() {
  const a = person(300, GROUND, { agent: true, k: 1.6, left: 'wide', right: 'wide', mouth: 'o', look: [4, -1] });
  const list = [['NAMING', true], ['REGISTRY', true], ['PATHS', false]];
  const board = [box(1255, 430, 290, 250, 12)];
  list.forEach(([s, ok], i) => {
    const y = 380 + i * 62;
    board.push(text(1150, y, s, 40, { spacing: 2 }));
    board.push(ok
      ? `<path d="M1326 ${y - 20} l12 14 l24 -30" stroke="${C.green}" stroke-width="9"/>`
      : `<path d="M1328 ${y - 34} l30 30 m0 -30 l-30 30" stroke="${C.accent}" stroke-width="9"/>`);
  });
  const inner = [
    a.svg,
    gate(800, GROUND, 'THE VALIDATOR', { k: 1.15 }),
    anim('pop', board.join('') + line('M1255 555 V640', 'ink', 7), 0.3), word(1255, 278, 'a pre-push hook', 24),
    // one note is thrown back
    anim('bounce', `<path d="${burst(480, 400, 120, 76)}" fill="${C.hi}" stroke="${C.ink}" stroke-width="6"/>` + text(480, 418, 'REFUSED!', 46, { anchor: 'middle', fill: 'accent', halo: 'ink', haloWidth: 7, spacing: 2 }), 0.7),
    anim('bounce', note(500, 590, { k: 1.25, turn: -24, mark: 'cross' }), 0.5),
    line('M640 610 Q600 560 566 590', 'ink', 5, '2 14'),
    // one gets through
    anim('pop', note(1010, 610, { k: 1.25, turn: 8, mark: 'tick' }), 1.1),
    word(300, GROUND + 52, 'the agent'), word(800, GROUND + 52, 'runs on every push'),
  ];
  return inner;
}

function theReader() {
  const a = person(300, GROUND, { agent: true, k: 1.6, mouth: 'flat', look: [4, 0], left: 'hip' });
  const r = person(1010, GROUND, { agent: true, k: 1.6, colour: 'violet', glasses: true, left: [34, -62], right: [34, -62], look: [-2, 3], mouth: 'flat' });
  const inner = [
    a.svg,
    gate(760, GROUND, 'THE REVIEW', { k: 1.15, fill: 'violet' }),
    r.svg,
    note(1010, GROUND - 92, { k: 1.35, turn: -4 }),
    anim('pop', bubble(1270, 420, 'WHO IS THIS FOR?', { size: 40, tx: 1080, ty: 520 }), 0.5),
    // what goes back: writing that serves its author
    anim('pop', note(470, 570, { k: 1.1, turn: -14, mark: 'cross' }) + arrow(600, 560, 520, 580, { size: 16, w: 7 }), 1),
    word(300, GROUND + 52, 'the agent'), word(1040, GROUND + 52, 'a second model'), word(700, GROUND + 52, 'reads the changed files'),
  ];
  return inner;
}

function theDiff() {
  const a = person(300, GROUND, { agent: true, k: 1.6, right: 'out', look: [4, 0] });
  const you = person(1230, GROUND, { k: 1.6, colour: 'water', left: 'ear', look: [-5, -2] });
  const sheet = [box(1000, 410, 330, 300, 12)];
  const rows = [['+', 'green', 190], ['+', 'green', 150], ['-', 'accent', 170], ['+', 'green', 120]];
  rows.forEach(([sign, tone, w], i) => {
    const y = 318 + i * 62;
    const sign2 = sign === '-' ? `M876 ${y} H904` : `M876 ${y} H904 M890 ${y - 14} V${y + 14}`;
    sheet.push(`<path d="${sign2}" stroke="${C.ink}" stroke-width="15"/><path d="${sign2}" stroke="${C[tone]}" stroke-width="8"/>`);
    sheet.push(`<path d="M920 ${y} H${920 + w}" stroke="${C.ink}" stroke-width="20"/><path d="M920 ${y} H${920 + w}" stroke="${C[tone]}" stroke-width="12"/>`);
  });
  const inner = [
    a.svg,
    gate(660, GROUND, 'PULL REQUEST', { k: 1.15, fill: 'water', open: true }),
    anim('pop', sheet.join('') + line('M1000 560 V640', 'ink', 7), 0.3),
    you.svg,
    anim('pop', plate(1000, 222, 'READ IT. REJECT IT. REVERT IT.', 40, { turn: 2, fill: 'white' }), 0.8),
    anim('bob', note(a.right[0] + 26, a.right[1] - 6, { k: 1.2, turn: 10, mark: 'tick' })),
    word(300, GROUND + 52, 'the agent'), word(660, GROUND + 52, 'squash-merged'), word(1230, GROUND + 52, 'you'),
  ];
  return inner;
}

function theShelf() {
  const a = person(560, GROUND, { agent: true, k: 1.6, left: 'wide', right: 'wide', look: [4, -1] });
  const you = person(820, GROUND, { k: 1.5, colour: 'water', right: 'up', look: [5, -2] });
  const inner = [
    label(700, 300, 'ONE MEMORY, NOT TWO', 54),
    sack(250, GROUND, { k: 1.3, shut: true }),
    anim('pop', plate(250, GROUND - 270, 'AUTO-MEMORY: OFF', 32, { fill: 'white', turn: -4 }), 0.7),
    a.svg, you.svg,
    shelf(1240, GROUND, { k: 1.15 }),
    anim('pop', `<path d="${burst(1330, 478, 78, 62, 12)}" fill="${C.hi}" stroke="${C.ink}" stroke-width="5.5"/>`, 0.4),
    anim('land', note(1330, 478, { k: 1.1, turn: 6, mark: 'tick' }), 0.2),
    anim('pop', plate(1240, 230, 'KNOWLEDGE/', 44, { turn: 2 }), 0.2),
    word(250, GROUND + 52, 'built-in memory'), word(1240, GROUND + 52, 'markdown + git log'),
  ];
  return inner;
}

export const GATES = {
  id: 'gates', title: 'Quality Gates', name: 'Quality gates',
  more: { href: '/quality-gates/', text: 'Quality gates' },
  versus: {
    bare: "A wrong note goes straight into memory. You find out weeks later, when the agent acts on it, and nothing shows what it replaced.",
    with: "A wrong note is refused before it lands, or removed afterwards with one `git revert`. `git log` shows what you believed and when you stopped.",
  },
  panels: [
    { draw: outOfTheBox, caption: 'Out of the box, the agent writes itself notes you never read. Nothing keeps them current: they go stale, and you meet them only when it acts on them.' },
    { draw: theRoad, caption: "With an exobrain, a fact lands the way code does: a validator, a second model's review, then a pull request." },
    { draw: theChecker, caption: "First, a validator runs as a pre-push hook. A bad file name or a laptop-only path in a shared file is refused, every time." },
    { draw: theReader, caption: "Then a second model reviews the changed files. Text that only makes sense inside the session that wrote it goes back." },
    { draw: theDiff, caption: "Then a pull request. The change arrives as a diff you can read, reject, or revert later." },
    { draw: theShelf, caption: "It lands as markdown in your repo, with `git log` for history. The agent's built-in memory is off: one memory, not two." },
  ],
};
