// Compounding knowledge: everything a team learns lands in one repo and adds up. The long version is the page compounding-knowledge.
import { anim, arrow, bubble, file, label, note, person, plate, sack, shelf, word } from './draw.mjs';
import { agent } from './props.mjs';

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

function weekOne() {
  const a = agent(380, G, { right: 'up', look: [4, -2] });
  const first = [[600, 520, -14, 'A COMMAND', 0], [760, 420, 10, 'AN ADDRESS', 0.5], [900, 540, 22, 'A GOTCHA', 1]];
  return [
    label(880, 250, 'WEEK ONE', 56), a.svg,
    ...first.map(([x, y, t, s, d]) => anim('toss', note(x, y, { turn: t }) + plate(x + 6, y + 58, s, 24, { fill: 'white', turn: t / 4, off: 4 }), d)),
    shelf(1240, G, { k: 1.1, full: 0.12 }),
    word(380, G + 52, 'the agent'), file(1240, G + 52, 'knowledge/'),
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
    { draw: weekOne, caption: 'With an exobrain, each small thing lands in one repo as it comes up: a command, an address, a gotcha.' },
    { draw: monthThree, caption: 'It adds up: pitfalls, workarounds, contacts, legacy quirks, weird rules. Nobody has to learn them twice.' },
    { draw: yearOne, caption: "A year in, a new teammate's agent knows all of it on day one. It belongs to the team, and it keeps compounding." },
  ],
};
