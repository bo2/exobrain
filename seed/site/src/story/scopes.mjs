// Scopes: which context loads for this person on this machine. The long version is the page scopes.
import { C, anim, arrow, bubble, file, label, person, plate, sack, text, trail, word } from './draw.mjs';
import { agent, desk, laptop, monitor, room, tick, you } from './props.mjs';

const G = 700;

function islands() {
  const a = agent(800, G, { mouth: 'o', left: 'wide', right: 'wide' });
  return [
    label(900, 250, 'EACH MACHINE, ITS OWN MEMORY', 48),
    desk(370, G), laptop(370, G - 128, { k: 1.2 }), sack(180, G, { k: 0.75 }),
    a.svg, anim('pop', bubble(800, 380, 'WHERE DID IT ALL GO?', { size: 34, tx: 800, ty: 470 }), 0.5),
    desk(1230, G), monitor(1230, G - 128, { k: 1 }), sack(1430, G, { k: 0.75 }),
    word(330, G + 52, 'what the laptop learned'), word(1270, G + 52, 'the desktop never heard'),
  ];
}

// Three rooms, one inside the other, each with a doorway on its left wall.
const nest = () => [
  room(860, 690, 1120, 460, 'REPO ROOT', { fill: 'violet', door: 'left' }),
  room(1000, 680, 800, 370, 'PEOPLE/YOU/', { fill: 'pink', door: 'left' }),
  room(1140, 670, 480, 280, 'HOSTS/LAPTOP/', { fill: 'hi', door: 'left' }),
];

function nested() {
  const a = person(170, G, { agent: true, k: 1.15, right: 'out', look: [4, 0] });
  return [
    ...nest(), trail('M250 640 H1010', 'ink', 7), a.svg,
    laptop(1280, 660, { k: 1.1 }),
    arrow(240, 560, 290, 560, { size: 16, w: 7 }),
    file(450, 520, 'AGENTS.md', 24, 'ink'), file(750, 560, 'AGENTS.md', 24, 'ink'), file(1130, 600, 'AGENTS.md', 24, 'ink'),
  ];
}

function innermost() {
  const a = person(1090, 664, { agent: true, k: 1.05, right: 'up', look: [3, -1] });
  return [
    label(800, 792, 'THE DEEPEST SCOPE WINS', 50), ...nest(),
    plate(455, 430, 'BRANCH: MAIN', 26, { fill: 'white', turn: -3, off: 4 }),
    anim('pop', plate(1190, 480, 'BRANCH: TRUNK', 30, { turn: 2 }) + tick(1300, 520, 1.3), 0.5),
    a.svg,
  ];
}

function otherMachine() {
  const a = person(420, 668, { agent: true, k: 1, right: 'out' }), b = person(990, 668, { agent: true, k: 1, right: 'out' });
  return [
    label(800, 792, 'ONLY THE HOST SCOPE DIFFERS', 50),
    room(800, 690, 1340, 450, 'REPO ROOT', { fill: 'violet' }), room(800, 680, 1200, 360, 'PEOPLE/YOU/', { fill: 'pink' }),
    room(510, 672, 500, 250, 'HOSTS/LAPTOP/', { fill: 'hi' }), room(1090, 672, 500, 250, 'HOSTS/DESKTOP/', { fill: 'water' }),
    a.svg, laptop(600, 664, { k: 1.1 }), b.svg, monitor(1190, 664, { k: 0.9, fill: 'white' }),
  ];
}

function otherPeople() {
  const a = person(520, 668, { agent: true, k: 1 }), y = person(390, 668, { k: 0.98, colour: 'water' });
  const b = person(1230, 668, { agent: true, twin: true, colour: 'navy', k: 1 }), o = person(1100, 668, { k: 0.98, colour: 'clay' });
  return [
    label(800, 792, "NOBODY'S CONTEXT LEAKS", 50),
    room(800, 690, 1340, 450, 'REPO ROOT', { fill: 'violet' }),
    room(480, 678, 560, 330, 'PEOPLE/YOU/', { fill: 'pink' }), room(1150, 678, 560, 330, 'PEOPLE/SAM/', { fill: 'green' }),
    y.svg, a.svg, o.svg, b.svg,
    `<rect x="800" y="470" width="30" height="150" fill="${C.ink}"/>`,
    anim('pop', `<circle cx="815" cy="420" r="44" fill="${C.white}" stroke="${C.accent}" stroke-width="11"/><path d="M786 448 L844 392" stroke="${C.accent}" stroke-width="11"/>`, 0.5),
  ];
}

export const SCOPES = {
  id: 'scopes', title: 'Scopes', name: 'Scopes',
  more: { href: '/scopes/', text: 'Scopes' },
  versus: {
    bare: "What it learned stays on the machine where it learned it. On the other laptop you teach the setup again.",
    with: "Each session loads the root `AGENTS.md`, then yours, then this machine's. A third machine is one small file.",
  },
  panels: [
    { draw: islands, caption: "Out of the box, each machine grows its own memory. What the laptop learned, the desktop never heard." },
    { draw: nested, caption: "A scope is a directory with an `AGENTS.md`. Scopes nest: repo root, `people/you/`, `hosts/laptop/`. The agent loads the whole chain." },
    { draw: innermost, caption: "Where two scopes disagree, the deepest one wins: this machine beats you, you beat the root." },
    { draw: otherMachine, caption: "On your other machine only the host scope differs. Everything above it is shared." },
    { draw: otherPeople, caption: "A teammate connects their own person scope from the same repo. Their context never loads in your session." },
  ],
};
