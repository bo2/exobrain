// Compounding knowledge: everything a team learns lands in one repo and adds up. The long version is the page compounding-knowledge.
import { C, anim, arrow, bubble, file, label, note, person, plate, sack, shelf, word } from './draw.mjs';
import { agent, bin, desk } from './props.mjs';

const G = 700;

function scattered() {
  return [
    label(900, 250, 'SCATTERED, AND IT WALKS AWAY', 48),
    person(280, G, { k: 1.4, colour: 'pink', look: [3, -2] }).svg,
    anim('pop', bubble(400, 400, 'THE DEPLOY TRICK', { size: 28, tx: 320, ty: 480 }), 0.3),
    agent(610, G, { k: 1.3 }).svg, sack(750, G, { k: 0.8 }),
    anim('pop', bubble(990, 510, '. . .', { size: 34, tx: 950, ty: 600 }) + bubble(1050, 610, '. . .', { size: 34, tx: 1100, ty: 690 }), 0.6),
    person(1320, G, { k: 1.4, colour: 'clay', look: [5, 0], right: 'out' }).svg, sack(1450, G, { k: 0.7 }),
    arrow(1400, 500, 1520, 500, { size: 20 }),
    word(280, G + 52, 'in a head'), word(680, G + 52, "in one agent's notes"), word(1020, G + 52, 'in old threads'), word(1400, G + 52, 'out the door'),
  ];
}

/** A magnifying glass held at x, y, its lens up and to the right. */
const lens = (x, y) => `<path d="M${x} ${y} L${x + 28} ${y - 28}" stroke="${C.ink}" stroke-width="12"/>`
  + `<circle cx="${x + 52}" cy="${y - 52}" r="34" fill="${C.white}" fill-opacity=".45" stroke="${C.ink}" stroke-width="7"/>`;

function weekOne() {
  const a = agent(170, G, { right: 'out', look: [4, -1] });
  const c = agent(600, G, { colour: 'green', left: 'out', right: [60, -92], look: [5, 3] });
  const tossed = [[330, 470, -14, 'A COMMAND', 0], [440, 360, 10, 'A GOTCHA', 0.5]];
  const tabs = [[428, 'DEPLOY'], [536, 'STAGING'], [644, 'CONTACTS']];
  return [
    label(820, 250, 'WEEK ONE: CHECKED, THEN KEPT', 52), a.svg,
    ...tossed.map(([x, y, t, s, d]) => anim('toss', note(x, y, { turn: t }) + plate(x + 6, y + 56, s, 22, { fill: 'white', turn: t / 4, off: 4 }), d)),
    desk(840, G, { w: 260 }), bin(1020, G, { k: 0.8 }),
    note(770, G - 160, { k: 0.95, turn: -4 }), anim('pop', note(860, G - 160, { k: 0.95, turn: 5, mark: 'tick' }), 0.6),
    c.svg, lens(...c.right),
    anim('pop', bubble(720, 330, 'THE CODE SAYS 8443, NOT 8080.', { size: 26, tx: 630, ty: 425 }), 0.9),
    anim('land', note(1020, 590, { k: 0.85, turn: 18, mark: 'cross' }), 1.2),
    arrow(1070, 520, 1170, 520, { w: 10, size: 24 }),
    anim('pop', plate(1115, 466, 'REVIEWED', 24, { fill: 'violet', turn: -3 }), 1.4),
    shelf(1330, G, { k: 1, full: 0.2 }),
    ...tabs.map(([y, s]) => plate(1410, y, s, 20, { fill: 'white', turn: 0, off: 4 })),
    word(170, G + 52, 'the agent'), word(720, G + 52, 'the knowledge skill'), word(1020, G + 52, 'caught'), file(1330, G + 52, 'knowledge/'),
  ];
}

function monthThree() {
  const kinds = [[390, 400, 'PITFALLS', -3], [330, 500, 'WORKAROUNDS', 2], [400, 600, 'CONTACTS', -2], [1210, 400, 'LEGACY QUIRKS', 3], [1280, 500, 'WEIRD RULES', -2], [1200, 600, 'TRICKS', 2]];
  return [
    label(880, 250, 'MONTH THREE', 56),
    shelf(800, G, { k: 1.2, full: 0.6 }),
    ...kinds.map(([x, y, s, t], i) => anim('pop', plate(x, y, s, 30, { fill: 'white', turn: t }), 0.2 + i * 0.15)),
    word(800, G + 52, 'each one cost somebody an hour, once'),
  ];
}

function yearOne() {
  const b = agent(1160, G, { twin: true, colour: 'navy', left: 'out', look: [-4, 0] });
  return [
    label(820, 250, 'A YEAR IN', 56),
    shelf(480, G, { k: 1.3, full: 1, gap: false }),
    person(1000, G, { k: 1.4, colour: 'violet', look: [-4, 0] }).svg, b.svg,
    anim('pop', plate(1000, 410, 'DAY ONE', 34, { turn: -3 }), 0.4),
    anim('pop', bubble(1320, 370, 'I KNOW THE DEPLOY TRICK.', { size: 30, tx: 1190, ty: 460 }), 0.9),
    word(480, G + 52, "the team's knowledge"), word(1080, G + 52, 'a new teammate'),
  ];
}

export const COMPOUNDING = {
  id: 'compounding', title: 'Compounding Knowledge', name: 'Compounding knowledge',
  more: { href: '/compounding-knowledge/', text: 'Compounding knowledge' },
  versus: {
    bare: "Every lesson is learned once per person. The fix someone found in March is rediscovered in June, and it leaves when they do.",
    with: "Every lesson is learned once per team. What anyone's agent wrote down, everyone's agent knows, and the pile only grows.",
  },
  panels: [
    { draw: scattered, caption: "Out of the box, what a team learns is scattered: in heads, in one agent's notes, in old chat threads. When someone leaves, it leaves too." },
    { draw: weekOne, caption: 'With an exobrain, nothing is just jotted down. A skill checks each thing against its source and against what is already written, fixes what is wrong, and files it on the right page. A review reads it before it lands.' },
    { draw: monthThree, caption: 'It adds up: pitfalls, workarounds, contacts, legacy quirks, weird rules. Nobody has to learn them twice.' },
    { draw: yearOne, caption: "A year in, a new teammate's agent knows all of it on day one. It belongs to the team, and it keeps compounding." },
  ],
};
