// Multi-agent: one repo every agent reads, plain files you own, with no fork to keep in sync. The long version is the page multi-agent.
import { anim, arrow, bubble, label, line, note, person, plate, sack, text, word } from './draw.mjs';
import { agent, cabinet, card, cross, you } from './props.mjs';

const G = 700;
const other = (x, o = {}) => agent(x, G, { twin: true, colour: 'navy', ...o });
const claw = (x, o = {}) => agent(x, G, { aerials: 'tee', colour: 'violet', ...o });

function anyAgent() {
  const sidecars = [[400, 'CLAUDE.MD'], [1170, 'CODEX.MD'], [1400, 'OPENCLAW.MD']];
  return [
    label(880, 250, 'ONE AGENTS.MD, ANY AGENT', 50),
    agent(400, G, { right: 'out', look: [4, 0] }).svg,
    cabinet(780, G, { k: 0.95 }), plate(780, 300, 'AGENTS.MD', 30, { fill: 'white', turn: -2 }),
    other(1170, { left: 'out', look: [-4, 0] }).svg,
    claw(1400, { left: 'out', look: [-4, 0] }).svg,
    ...sidecars.map(([x, s], i) => anim('pop', plate(x, 448, s, 22, { fill: 'white', turn: i % 2 ? 3 : -3, off: 4 }), 0.3 + i * 0.2)),
    word(400, G + 52, 'Claude Code'), word(780, G + 52, 'one repo'), word(1170, G + 52, 'Codex'), word(1400, G + 52, 'OpenClaw'),
  ];
}

function pack() {
  return [
    label(880, 250, 'PLAIN FILES YOU OWN', 50),
    you(360, G, { right: 'out', look: [4, 0] }).svg,
    cabinet(800, G, { k: 1 }), anim('pop', plate(590, 370, '.MD', 34, { fill: 'white', turn: -6 }), 0.3),
    agent(1220, G, { left: 'out', look: [-4, 0] }).svg,
    anim('pop', plate(1330, 380, 'NO ACCOUNT', 30, { fill: 'white', turn: 3 }), 0.4),
    anim('pop', plate(1390, 440, 'NO SERVICE', 30, { fill: 'white', turn: -2 }), 0.7),
    word(360, G + 52, 'you'), word(800, G + 52, 'markdown in a git repo'), word(1220, G + 52, 'the agent'),
  ];
}

function nostrings() {
  const a = agent(600, G, { left: 'out', right: 'out', look: [-5, -1] });
  const tabs = [[392, 'KNOWLEDGE'], [512, 'SKILLS, TOOLS'], [632, 'WORKSPACES']];
  return [
    label(900, 250, 'NOT A FORK: NOTHING TO MERGE', 48),
    cabinet(240, G, { k: 0.85, seed: true }), plate(240, 322, 'EXOBRAIN', 28, { fill: 'white', turn: -2 }),
    arrow(390, 650, 500, 650, { size: 18, w: 8 }), word(445, 688, 'reads', 20),
    arrow(700, 650, 830, 650, { size: 18, w: 8 }), word(765, 688, 'builds', 20),
    line('M390 400 H960', 'faint', 7, '4 18'), anim('pop', cross(680, 400, 2.2), 0.4),
    anim('pop', plate(680, 336, 'NO GIT REMOTE', 30, { fill: 'white', turn: -3 }), 0.6),
    a.svg, anim('bob', note(a.right[0] + 28, a.right[1] - 8, { k: 1.1, turn: 8 })),
    cabinet(1140, G, { k: 0.95 }),
    ...tabs.map(([y, s]) => plate(900, y, s, 20, { fill: 'white', turn: 0, off: 4 })),
    you(1440, G, { look: [-4, 0], left: 'hip' }).svg,
    word(240, G + 52, 'seed repo'), word(600, G + 52, 'your agent'), word(1140, G + 52, 'your own repo'), word(1440, G + 52, 'you'),
  ];
}

function cards() {
  const a = agent(1000, G, { left: 'up', look: [-4, -2] });
  return [
    label(900, 250, 'ADOPT, DON\'T MERGE', 48),
    cabinet(260, G, { k: 0.85, seed: true }), plate(260, 322, 'EXOBRAIN', 28, { fill: 'white', turn: -2 }),
    anim('toss', card(560, 480, 'CHANGE', { k: 0.42 }), 0), anim('toss', card(700, 400, 'CHANGE', { k: 0.42 }), 0.5), anim('toss', card(820, 470, 'CHANGE', { k: 0.42 }), 1),
    a.svg, arrow(1070, 560, 1150, 560, { size: 20 }),
    cabinet(1320, G, { k: 0.9 }),
    anim('pop', plate(1320, 310, 'TAKE IT OR LEAVE IT', 30, { fill: 'white', turn: 3 }), 0.7),
    word(260, G + 52, 'dated change notes'), word(1140, G + 52, 'your agent rewrites each to fit your repo'),
  ];
}

export const MULTI_AGENT = {
  id: 'multi-agent', title: 'Multi-Agent', name: 'Multi-agent',
  more: { href: '/multi-agent/', text: 'Multi-agent' },
  versus: {
    bare: "Trying another agent means starting from nothing. What the old one learned stays in its own folder, where the new one never looks.",
    with: "A new agent reads the same files on day one. There is no fork to keep in sync, and if this project vanished tomorrow, your exobrain would work as it does today.",
  },
  panels: [
    { draw: anyAgent, caption: "Out of the box, what an agent learns stays in its own folder; try another and you start over. With an exobrain, every agent reads the same repo: shared context in `AGENTS.md`, plus a small sidecar file per agent. Run two at once if you like." },
    { draw: pack, caption: 'An exobrain is plain markdown in a git repo you own. No account, no service.' },
    { draw: nostrings, caption: "You don't fork this project. Your agent reads the seed and builds your own repo from it, with your names and your structure, and no remote back. There is nothing to merge." },
    { draw: cards, caption: "Updates are adopted, not merged: each ships as a dated note describing a pattern, and your agent rewrites it to fit your repo." },
  ],
};
