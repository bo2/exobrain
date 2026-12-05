// Skills and tools: procedures in the repo, one tool doc per external system, and visibility levels. The long version is the page skills-and-tools.
import { C, anim, arrow, bubble, burst, file, label, plate, text, trail, word } from './draw.mjs';
import { agent, card, gear, key, lockbox, machine, pothole, sheet, warning, you } from './props.mjs';

const G = 700;

function again() {
  const a = agent(800, G + 104, { left: 'wide', right: 'wide', mouth: 'o', ground: false });
  const y = you(1260, G, { left: 'ear', mouth: 'flat', look: [-4, 0] });
  return [
    label(900, 250, 'THE SAME HOLE, AGAIN', 50),
    trail(`M300 ${G - 4} H650`, 'muted', 7), trail(`M950 ${G - 4} H1120`, 'muted', 7),
    pothole(800, G, { k: 1.35 }),
    // the agent, up to its shoulders in it
    `<clipPath id="sunk"><rect x="0" y="0" width="1600" height="${G + 4}"/></clipPath><g clip-path="url(#sunk)">${a.svg}</g>`,
    anim('pop', `<path d="${burst(510, 470, 120, 76)}" fill="${C.hi}" stroke="${C.ink}" stroke-width="6"/>`
      + text(510, 488, 'AGAIN!', 50, { anchor: 'middle', fill: 'accent', halo: 'ink', haloWidth: 7, spacing: 2 }), 0.4),
    y.svg, anim('pop', bubble(1320, 390, 'THAT ONE COST ME AN HOUR.', { size: 32, tx: 1290, ty: 480 }), 0.9),
    word(800, G + 52, 'an error you met last year'), word(1260, G + 52, 'you'),
  ];
}

function recipe() {
  const y = you(340, G, { right: 'up', look: [4, -1] });
  const a = agent(1250, G, { left: 'out', look: [-4, 0] });
  return [
    label(900, 250, 'WRITTEN ONCE', 52), y.svg,
    anim('pop', bubble(470, 360, 'SHIP IT!', { size: 44, tx: 390, ty: 470 }), 0.3),
    anim('pop', card(820, 510, 'SKILL', { k: 1.25, done: 3 }), 0.5),
    a.svg,
    word(340, G + 52, 'you'), file(820, G + 52, 'skills/ship/SKILL.md'), word(1250, G + 52, 'the agent'),
  ];
}

function hole() {
  const a = agent(330, G, { right: 'out', look: [4, 0] });
  return [
    label(820, 250, 'THE HOUR IS SPENT ONCE', 50), a.svg,
    trail(`M430 ${G - 4} H700`, 'muted', 7), trail(`M940 ${G - 4} H1180`, 'muted', 7),
    pothole(820, G), anim('pop', warning(620, G, { pole: 150 }), 0.3),
    anim('pop', plate(620, 400, 'A KNOWN ERROR', 30, { fill: 'white', turn: -3 }), 0.6),
    arrow(690, 640, 960, 640, { bend: -110, w: 10, size: 24 }),
    machine(1340, G, 'THE DEPLOY API', { k: 1.05 }),
    anim('pop', sheet(1080, 400, 150, 180, { rows: 4, fill: 'hi' }), 0.9),
    word(330, G + 52, 'the agent'), file(1080, 530, 'tools/deploy-api.md', 20),
  ];
}

function keys() {
  const a = agent(300, G, { left: 'hip', right: 'hip' });
  const [hx, hy] = a.head;
  return [
    label(880, 250, 'THE AGENT NEVER SEES THE KEY', 48), a.svg,
    `<rect x="${hx - 36}" y="${hy - 16}" width="72" height="22" rx="4" fill="${C.accent}" stroke="${C.ink}" stroke-width="5"/>`,
    anim('pop', sheet(560, 520, 230, 150, { rows: 0 }) + text(560, 534, 'KEY = ****', 40, { anchor: 'middle', spacing: 2 }), 0.3),
    lockbox(900, G, { k: 1.2 }), anim('bob', key(900, 500, { k: 1.4, turn: -20 })),
    arrow(1010, 540, 1110, 540, { size: 18 }),
    gear(1190, 540, { k: 1.1 }), anim('pop', plate(1190, 430, 'A SCRIPT', 30, { fill: 'white', turn: 3 }), 0.6),
    arrow(1270, 540, 1350, 540, { size: 18 }),
    machine(1450, G, 'THE API', { k: 0.8 }),
    word(300, G + 52, 'the agent'), word(560, G + 52, 'what the tool doc says'), file(900, G + 52, '.env, untracked'),
  ];
}

function levels() {
  const kinds = [['ALWAYS', 'hi', 'every session'], ['OPTIONAL', 'white', 'when relevant'], ['UNLISTED', 'faint', 'by name only']];
  return [
    label(880, 250, 'EVERY SKILL HAS A VISIBILITY LEVEL', 48),
    agent(300, G, { right: 'out', look: [4, 0] }).svg,
    ...kinds.map(([name, fill, how], i) => anim('pop', card(610 + i * 280, 500, name, { k: 0.9, fill }), 0.3 + i * 0.25) + word(610 + i * 280, G + 52, how)),
    you(1420, G, { left: 'ear', look: [-4, 0] }).svg,
    anim('pop', plate(1420, 400, 'YOURS UNTIL SHARED', 28, { fill: 'white', turn: 3 }), 1.1),
    word(300, G + 52, 'the agent'),
  ];
}

export const SKILLS = {
  id: 'skills', title: 'Skills and Tools', name: 'Skills and tools',
  more: { href: '/skills-and-tools/', text: 'Skills and tools' },
  versus: {
    bare: "It has skills, but the API's quirks live in your head. It hits the obscure error that cost you an hour last year, and your key ends up pasted into the chat.",
    with: "It reads the system's tool doc first, known failures included. It follows the written steps, and the key never enters its context.",
  },
  panels: [
    { draw: again, caption: "Out of the box, the agent falls into the same hole twice. The quirk that cost you an hour is written nowhere it looks." },
    { draw: recipe, caption: 'With an exobrain, procedures are skills in the repo: versioned, and the same on every machine and for every agent.' },
    { draw: hole, caption: "Each external system gets a tool doc: how to authenticate, the exact commands, and every failure you have already hit." },
    { draw: keys, caption: "Secrets stay in an untracked `.env`. A script reads the key at runtime, so it never enters the agent's context." },
    { draw: levels, caption: "Each skill has a visibility level: loaded every session, read when relevant, or run only by name. It stays yours until you share it." },
  ],
};
