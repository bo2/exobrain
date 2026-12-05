// Collaboration: several people and their agents in one workspace, in step through the repo. The long version is the page collaboration.
import { anim, arrow, bubble, gate, label, note, person, text, word } from './draw.mjs';
import { agent, board, clock, door, elephant as beast, room } from './props.mjs';

const G = 700;
const mate = (x, colour, o = {}) => person(x, G, { k: 1.4, colour, ...o });
const lead = (x, o = {}) => person(x, G, { k: 1.45, colour: 'navy', letter: 'L', ...o });

function queue() {
  const waiting = [[520, 'pink'], [740, 'green'], [960, 'clay']];
  return [
    label(880, 250, "A QUEUE AT THE LEAD'S DOOR", 48),
    clock(250, 470, { k: 1.2 }),
    ...waiting.map(([x, tone]) => mate(x, tone, { mouth: 'flat', look: [4, 0] }).svg),
    ...waiting.map(([x], i) => anim('pop', bubble(x + 60, 420, '?', { size: 40, tx: x + 20, ty: 490 }), 0.3 + i * 0.25)),
    door(1300, G, 'THE LEAD', { k: 1.2 }),
    word(250, G + 52, 'one answer at a time'), word(740, G + 52, 'everyone waits'),
  ];
}

function intent() {
  const l = lead(430, { right: 'out', look: [4, 0] });
  return [
    label(880, 250, 'WRITTEN ONCE, READ BY ALL', 48), l.svg,
    board(800, G, { w: 400, h: 260, notes: false }),
    text(800, 440, 'WHAT.', 46, { anchor: 'middle', spacing: 2 }), text(800, 500, 'WHY.', 46, { anchor: 'middle', spacing: 2, fill: 'accent' }), text(800, 560, 'FOR WHOM.', 46, { anchor: 'middle', spacing: 2 }),
    mate(1150, 'pink', { look: [-4, -1] }).svg, mate(1290, 'green', { look: [-4, -1] }).svg, mate(1430, 'clay', { look: [-4, -1] }).svg,
    word(430, G + 52, 'the lead'), word(800, G + 52, 'one shared workspace'), word(1290, G + 52, 'all at the same time'),
  ];
}

function parallel() {
  const lanes = [[370, '001-API', 'pink'], [800, '002-CHECKOUT', 'green'], [1230, '003-DOCS', 'clay']];
  return [
    room(800, 690, 1340, 430, 'WORKSPACES/2026/12/LAUNCH/', { fill: 'pale' }),
    ...lanes.map(([x, name, tone], i) => room(x, 676, 390, 270, name, { fill: 'white', size: 30 })
      + person(x - 70, 664, { k: 0.98, colour: tone }).svg
      + person(x + 60, 664, { agent: true, twin: i === 1, colour: i === 1 ? 'navy' : 'ink', k: 1, left: 'out', look: [-3, 0] }).svg),
    label(800, 792, 'ONE WORKSPACE, MANY WORKSTREAMS', 50),
  ];
}

function elephant() {
  return [
    label(800, 250, 'NOBODY HOLDS THE WHOLE PICTURE', 48),
    beast(760, G, { k: 1.1 }),
    mate(300, 'pink', { look: [4, -1], right: 'out' }).svg, anim('pop', bubble(250, 400, 'A SNAKE?', { size: 34, tx: 290, ty: 490 }), 0.3),
    mate(790, 'green', { look: [0, -3], right: 'up' }).svg, anim('pop', bubble(900, 330, 'A TREE?', { size: 34, tx: 830, ty: 470 }), 0.6),
    mate(1110, 'clay', { look: [-4, -2], left: 'up' }).svg, anim('pop', bubble(1170, 420, 'A ROPE?', { size: 34, tx: 1130, ty: 490 }), 0.9),
    agent(1420, G, { left: 'out', look: [-4, 0] }).svg, anim('pop', bubble(1380, 340, 'AN ELEPHANT.', { size: 36, tx: 1400, ty: 450 }), 1.4),
    word(700, G + 52, 'each writes down the part they see'), word(1420, G + 52, 'reads all of it'),
  ];
}

function trust() {
  const a = agent(280, G, { right: 'out', look: [4, 0] });
  return [
    label(880, 250, 'EVERY WRITE IS A DEPLOY', 50), a.svg,
    anim('bob', note(a.right[0] + 28, a.right[1] - 6, { k: 1.15, turn: 8, mark: 'tick' })),
    gate(640, G, 'PULL REQUEST', { k: 0.95 }),
    arrow(820, 560, 920, 560, { size: 20 }),
    board(1130, G, { w: 320, h: 220 }),
    mate(1420, 'pink', { look: [-4, -1], left: 'ear' }).svg,
    word(280, G + 52, 'the agent'), word(640, G + 52, 'validated and reviewed'), word(1250, G + 52, 'so everyone can trust it'),
  ];
}

export const COLLABORATION = {
  id: 'collaboration', title: 'Collaboration', name: 'Collaboration',
  more: { href: '/collaboration/', text: 'Collaboration' },
  versus: {
    bare: "Each person's agent knows only that person's history. Decisions wait in a queue for whoever holds the context.",
    with: "Several people and their agents work in one workspace, each on a workstream. Anyone's agent answers from the shared repo, so nobody has to ask twice.",
  },
  panels: [
    { draw: queue, caption: 'Out of the box, memory belongs to one person. A team still syncs through meetings and a queue at the lead’s door.' },
    { draw: intent, caption: "With a shared exobrain, the lead writes the intent once, into one workspace: what, why, for whom." },
    { draw: parallel, caption: "Several people work in that workspace at once. Each drives one workstream in its own folder, and the agents read each other's." },
    { draw: elephant, caption: "Nobody has to hold the whole picture. Each person writes down the part they see, and any agent can put the parts together." },
    { draw: trust, caption: "It only works if the repo can be trusted, so every write passes the same gates. What the work settles is promoted into `knowledge/`." },
  ],
};
