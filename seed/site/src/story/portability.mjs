// Portability: plain files you own, for any agent, with no fork to keep in sync. The long version is the page portability.
import { anim, arrow, bubble, label, line, note, person, plate, sack, text, word } from './draw.mjs';
import { agent, backpack, booth, card, cross, you } from './props.mjs';

const G = 700;
const other = (x, o = {}) => agent(x, G, { twin: true, colour: 'navy', ...o });

function vault() {
  const old = agent(1060, G, { left: 'hip', right: 'out', look: [-4, 0] });
  return [
    label(880, 250, 'STUCK WITH ONE AGENT', 50),
    you(280, G, { left: 'hip', mouth: 'flat', look: [4, 0] }).svg,
    other(480, { left: 'wide', right: 'wide', mouth: 'o' }).svg,
    anim('pop', plate(480, 400, 'STARTS FROM ZERO', 30, { fill: 'white', turn: -3 }), 0.5),
    old.svg, sack(1260, G, { k: 1.45 }),
    anim('pop', bubble(1130, 370, 'MINE!', { size: 46, tx: 1090, ty: 460 }), 0.9),
    word(280, G + 52, 'you'), word(480, G + 52, 'a new agent'), word(1170, G + 52, 'what the old one learned'),
  ];
}

function pack() {
  const files = [[-60, -340, -12, 'white'], [0, -356, 4, 'pale'], [58, -338, 14, 'white']];
  return [
    label(880, 250, 'PLAIN FILES YOU OWN', 50),
    you(360, G, { right: 'out', look: [4, 0] }).svg,
    ...files.map(([dx, dy, t, fill]) => note(800 + dx, G + dy, { k: 1.5, turn: t, fill })),
    backpack(800, G, { k: 2.2 }), anim('pop', plate(650, 330, '.MD', 34, { fill: 'white', turn: -6 }), 0.3),
    agent(1220, G, { left: 'out', look: [-4, 0] }).svg,
    anim('pop', plate(1330, 380, 'NO ACCOUNT', 30, { fill: 'white', turn: 3 }), 0.4),
    anim('pop', plate(1390, 440, 'NO SERVICE', 30, { fill: 'white', turn: -2 }), 0.7),
    word(360, G + 52, 'you'), word(800, G + 52, 'markdown in a git repo'), word(1220, G + 52, 'the agent'),
  ];
}

function handover() {
  return [
    label(880, 250, 'ONE AGENTS.MD, ANY AGENT', 50),
    agent(420, G, { right: 'out', look: [4, 0] }).svg,
    arrow(600, 470, 1000, 470, { bend: -60, w: 10, size: 24 }),
    anim('bob', backpack(800, 640, { k: 1.15 })),
    other(1160, { left: 'out', look: [-4, 0] }).svg,
    person(1400, G, { agent: true, colour: 'violet', k: 1.3, look: [-4, 0] }).svg,
    word(420, G + 52, 'Claude Code'), word(1160, G + 52, 'Codex'), word(1400, G + 52, 'OpenClaw'),
  ];
}

function nostrings() {
  return [
    label(900, 250, 'NOT A FORK: NOTHING TO MERGE', 48),
    booth(320, G, 'EXOBRAIN SEED', { k: 1.1 }),
    line('M480 540 H1010', 'faint', 7, '4 18'), anim('pop', cross(745, 540, 2.6), 0.4),
    anim('pop', plate(745, 450, 'NO GIT REMOTE', 34, { fill: 'white', turn: -3 }), 0.6),
    backpack(1130, G, { k: 1.3 }), agent(1290, G, { look: [-4, 0] }).svg, you(1440, G, { look: [-4, 0] }).svg,
    word(320, G + 52, 'its repo'), word(1290, G + 52, 'your own repo'),
  ];
}

function cards() {
  const a = agent(1000, G, { left: 'up', look: [-4, -2] });
  return [
    label(900, 250, 'ADOPT, DON\'T MERGE', 48),
    booth(300, G, 'EXOBRAIN SEED', { k: 1.1 }),
    anim('toss', card(560, 480, 'CHANGE', { k: 0.42 }), 0), anim('toss', card(700, 400, 'CHANGE', { k: 0.42 }), 0.5), anim('toss', card(820, 470, 'CHANGE', { k: 0.42 }), 1),
    a.svg, arrow(1090, 560, 1190, 560, { size: 20 }),
    backpack(1300, G, { k: 1.5 }),
    anim('pop', plate(1220, 380, 'TAKE IT OR LEAVE IT', 30, { fill: 'white', turn: 3 }), 0.7),
    word(300, G + 52, 'dated change notes'), word(1140, G + 52, 'your agent rewrites each to fit your repo'),
  ];
}

export const PORTABILITY = {
  id: 'portability', title: 'Portability', name: 'Portability',
  more: { href: '/portability/', text: 'Portability' },
  versus: {
    bare: "Trying another agent means starting from nothing. What the old one learned stays in its own folder, where the new one never looks.",
    with: "A new agent reads the same files on day one. There is no fork to keep in sync, and if this project vanished tomorrow, your exobrain would work as it does today.",
  },
  panels: [
    { draw: vault, caption: 'Out of the box, what the agent learned stays in that agent’s own folder. Try another agent and you start over.' },
    { draw: pack, caption: 'An exobrain is plain markdown in a git repo you own. No account, no service.' },
    { draw: handover, caption: "Any agent can load it: shared context in `AGENTS.md`, plus a small sidecar file per agent. Run two at once if you like." },
    { draw: nostrings, caption: "You don't fork this project. Your agent reads it and builds your own repo, with no remote back to it. There is nothing to merge." },
    { draw: cards, caption: "Updates are adopted, not merged: each ships as a dated note describing a pattern, and your agent rewrites it to fit your repo." },
  ],
};
