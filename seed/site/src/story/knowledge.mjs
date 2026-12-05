// Knowledge and workspaces: what is true now, kept apart from what you are doing. The long version is the page knowledge-and-workspaces.
import { C, anim, arrow, bubble, file, label, line, note, plate, shelf, word } from './draw.mjs';
import { agent, bin, calendar, cross, desk, laptop, pile, you } from './props.mjs';

const G = 700;

function onePile() {
  const a = agent(430, G, { right: 'up', look: [4, -1] });
  return [
    label(960, 250, 'ONE PILE', 54), a.svg,
    anim('bob', note(a.right[0] + 8, a.right[1] - 34, { k: 1.15, turn: 8, fill: 'pale' })),
    pile(800, G, { k: 1.7, old: true }),
    you(1230, G, { mouth: 'flat', left: 'hip', look: [-4, 0] }).svg,
    anim('pop', bubble(600, 330, 'HERE IS YOUR SETUP!', { size: 34, tx: 480, ty: 440 }), 0.4),
    anim('pop', bubble(1290, 400, 'THAT WAS LAST YEAR.', { size: 34, tx: 1250, ty: 490 }), 1.1),
    word(430, G + 52, 'the agent'), word(800, G + 52, 'old and new, mixed'), word(1230, G + 52, 'you'),
  ];
}

function twoPlaces() {
  const a = agent(800, G, { left: 'wide', right: 'wide' });
  return [
    shelf(430, G, { k: 1.05 }), anim('pop', plate(430, 300, 'KNOWLEDGE/', 42, { turn: -2 }), 0.3),
    a.svg,
    desk(1190, G, { w: 380 }), laptop(1110, G - 128), note(1250, G - 148, { turn: -12 }), note(1290, G - 150, { turn: 10, fill: 'pale' }),
    anim('pop', plate(1190, 440, 'WORKSPACES/', 42, { turn: 2, fill: 'water' }), 0.6),
    word(430, G + 52, 'what is true now'), word(1190, G + 52, 'what you are doing'),
  ];
}

function stale() {
  const web = 'M560 572 L640 572 M560 572 L560 650 M560 572 L620 636 M582 572 Q586 596 560 598 M610 572 Q612 620 560 626';
  return [
    label(900, 260, 'ALLOWED TO GO STALE', 50),
    desk(800, G, { w: 520 }), line(web, 'muted', 3.5),
    note(660, G - 150, { k: 1.1, turn: -8, fill: 'pale' }), note(740, G - 152, { k: 1.1, turn: 6, fill: 'pale' }), note(840, G - 150, { k: 1.1, turn: -4, fill: 'pale' }), laptop(960, G - 128, { fill: 'faint' }),
    anim('toss', calendar(1150, 420, 'MAR', { k: 0.8, turn: -12 }), 0), anim('toss', calendar(1290, 350, 'APR', { k: 0.8, turn: 8 }), 0.5), anim('toss', calendar(1420, 440, 'MAY', { k: 0.8, turn: 18 }), 1),
    you(330, G, { left: 'wide', right: 'wide', look: [4, 0] }).svg,
    word(330, G + 52, 'you'), file(800, G + 52, 'workspaces/2026/05/migration/'),
  ];
}

function inPlace() {
  const a = agent(480, G, { right: 'out', look: [4, 0] });
  const book = (x, y, tone, t) => `<g transform="rotate(${t} ${x} ${y})"><rect x="${x - 17}" y="${y - 48}" width="34" height="96" fill="${C[tone]}" stroke="${C.ink}" stroke-width="5"/></g>`;
  return [
    label(900, 260, 'CHANGED IN PLACE', 50), a.svg,
    shelf(900, G, { k: 1.1 }),
    anim('land', book(680, 560, 'hi', 0), 0.3), arrow(600, 560, 650, 560, { size: 16, w: 7 }),
    anim('bounce', book(1200, 470, 'pale', 24) + cross(1200, 470, 1.3), 0.7), arrow(1090, 500, 1160, 480, { size: 16, w: 7 }),
    bin(1330, G),
    word(480, G + 52, 'the agent'), word(900, G + 52, 'edited, not appended'), word(1330, G + 52, 'still in git log'),
  ];
}

function promote() {
  const a = agent(830, G, { right: 'up', look: [4, -2] });
  return [
    label(900, 250, 'PROMOTED, NOT LINKED', 50),
    desk(420, G, { w: 360 }), laptop(350, G - 128), note(470, G - 148, { turn: -10, fill: 'pale' }), note(520, G - 150, { turn: 8, fill: 'pale' }),
    a.svg, shelf(1240, G, { k: 1.05 }),
    arrow(560, 470, 1070, 430, { bend: -90, w: 10, size: 24 }),
    anim('land', note(1330, 500, { k: 1.15, turn: 6, fill: 'hi', mark: 'tick' }), 0.6),
    file(420, G + 52, 'workspaces/: the story stays'), file(1240, G + 52, 'knowledge/: the conclusion'),
  ];
}

export const KNOWLEDGE = {
  id: 'knowledge', title: 'Knowledge and Workspaces', name: 'Knowledge and workspaces',
  more: { href: '/knowledge-and-workspaces/', text: 'Knowledge and workspaces' },
  versus: {
    bare: "The agent reports last year's setup with full confidence, because an old note looks exactly like a current one.",
    with: "Stale notes sit in `workspaces/`, where everyone expects them to be stale. Facts come from `knowledge/`, which is kept true.",
  },
  panels: [
    { draw: onePile, caption: "Out of the box, old notes and current facts share one pile. The agent reports last year's setup as today's." },
    { draw: twoPlaces, caption: "An exobrain has two folders. `knowledge/` holds what is true now. `workspaces/` holds what you are doing." },
    { draw: stale, caption: "A workspace is a dated record of one piece of work: an investigation, a migration, a spike. It is allowed to go stale." },
    { draw: inPlace, caption: "When a fact changes, the knowledge file is edited in place. Git keeps the old version, so the file does not have to." },
    { draw: promote, caption: "When the work ends, its conclusion is promoted into `knowledge/`. Knowledge never links back to a workspace." },
  ],
};
