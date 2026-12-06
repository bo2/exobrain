// Skills and tools: skills with visibility levels that keep a shared space uncluttered, and tools that script the routine. The long version is the page skills-and-tools.
import { C, anim, arrow, bubble, file, label, plate, text, word } from './draw.mjs';
import { agent, card, cross, gear, key, lockbox, machine, sheet, you } from './props.mjs';

const G = 700;

function clutter() {
  const a = agent(1180, G, { left: 'wide', right: 'wide', mouth: 'o', look: [-4, -1] });
  const heap = [[640, 640, -14], [760, 650, 8], [880, 645, -6], [700, 560, 12], [820, 565, -10], [940, 590, 16], [760, 480, -4], [880, 500, 9], [820, 410, -12]];
  return [
    label(880, 250, 'EVERY SKILL, FOR EVERYONE', 50),
    ...heap.map(([x, y, t], i) => anim('pop', `<g transform="rotate(${t} ${x} ${y})">${card(x, y, 'SKILL', { k: 0.42, fill: i % 3 ? 'white' : 'pale' })}</g>`, 0.1 + i * 0.08)),
    a.svg, anim('pop', bubble(1310, 380, 'WHICH ONE?', { size: 40, tx: 1220, ty: 470 }), 1),
    you(300, G, { right: 'out', look: [4, 0] }).svg,
    word(300, G + 52, 'everyone adds one'), word(780, G + 52, 'a shared folder'), word(1200, G + 52, 'loads all of it'),
  ];
}

function levels() {
  const kinds = [['ALWAYS', 'hi', 'every session'], ['OPTIONAL', 'white', 'when relevant'], ['OFF', 'faint', 'not loaded']];
  return [
    label(880, 250, 'EVERY SKILL HAS A LEVEL', 50),
    agent(280, G, { right: 'out', look: [4, 0] }).svg,
    ...kinds.map(([name, fill, how], i) => anim('pop', card(620 + i * 300, 500, name, { k: 0.9, fill, done: i === 2 ? 0 : 4 - i * 2 }) + (i === 2 ? cross(1220, 520, 3.4) : ''), 0.3 + i * 0.25) + word(620 + i * 300, G + 52, how)),
    word(280, G + 52, 'the agent'),
  ];
}

function reach() {
  const people = [[330, 'water', 'you'], [800, 'pink', 'a teammate'], [1270, 'green', 'a teammate']];
  return [
    label(880, 250, 'FORCED FOR THE TEAM, OR JUST YOURS', 46),
    anim('pop', card(800, 390, 'DEPLOY', { k: 0.62, fill: 'hi', done: 2 }), 0.2),
    anim('pop', plate(920, 300, 'FORCED', 28, { fill: 'accent', tone: 'white', turn: 4 }), 0.4),
    arrow(700, 400, 420, 500, { bend: 40, w: 8, size: 18 }), arrow(900, 400, 1180, 500, { bend: -40, w: 8, size: 18 }),
    ...people.map(([x, colour, w], i) => {
      const p = you(x, G, { colour, right: 'out', look: [i ? -3 : 3, -2] });
      return p.svg + anim('bob', card(p.right[0] + 34, p.right[1] - 20, i === 2 ? 'OFF' : 'MINE', { k: 0.3, rows: 2, fill: i === 2 ? 'faint' : 'white' })) + word(x, G + 52, w);
    }),
    anim('pop', plate(470, 420, 'JUST YOURS', 24, { fill: 'white', turn: -3 }), 0.8),
  ];
}

function tool() {
  const a = agent(220, G, { right: 'out', look: [4, 0] });
  return [
    label(880, 250, 'A TOOL: A SPEC AND A SCRIPT', 50), a.svg,
    anim('pop', sheet(500, 520, 170, 210, { rows: 5, fill: 'white' }), 0.2),
    arrow(605, 540, 690, 540, { size: 18 }),
    anim('pop', gear(780, 540, { k: 1.2 }), 0.4),
    anim('pop', plate(780, 410, 'SAME STEPS EVERY TIME', 26, { fill: 'white', turn: -3 }), 0.6),
    arrow(870, 520, 1080, 470, { size: 18, bend: -20 }), arrow(870, 560, 1300, 600, { size: 18, bend: 20 }),
    machine(1190, 560, 'WAREHOUSE', { k: 0.62 }), machine(1420, G, 'BLOG', { k: 0.72, fill: 'green' }),
    word(220, G + 52, 'the agent'), file(500, G + 52, 'tools/<name>.md'), word(780, G + 52, 'a script'), word(1300, G + 52, 'pull data, publish a post'),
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

export const SKILLS = {
  id: 'skills', title: 'Skills and Tools', name: 'Skills and tools',
  more: { href: '/skills-and-tools/', text: 'Skills and tools' },
  versus: {
    bare: "A skill committed to a shared repo loads for everyone, so the list only grows. Routine jobs like pulling data or publishing a post are improvised by the model each time.",
    with: "Each skill has a level and reaches only the people who need it. Routine jobs are tools: a spec and a script that do them the same way every time, with the key kept out of the context.",
  },
  panels: [
    { draw: clutter, caption: "Out of the box, a skill committed to a shared repo loads for everyone who works there. The list only grows, and every agent carries all of it." },
    { draw: levels, caption: "With an exobrain, each skill has a level: always loaded, optional and read only when relevant, or off. An unlisted skill runs only when someone names it." },
    { draw: reach, caption: "A skill reaches only its owner until it is forced for the whole team. Anyone can opt in to a colleague's skill or switch a forced one off, so the shared space stays uncluttered." },
    { draw: tool, caption: "A tool is a lighter kind of skill: a spec and, usually, a script for a routine job such as pulling data or publishing a post. The script does it the same way every time; the agent only decides when to run it." },
    { draw: keys, caption: "Secrets stay outside the repo. The script reads the key at runtime, so it never enters the agent's context." },
  ],
};
