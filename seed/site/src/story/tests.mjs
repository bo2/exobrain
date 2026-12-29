// Behavioral tests: rules are run against real agents, and a change has to beat the setup without it. The long version is the page behavioral-tests.
import { C, anim, arrow, box, bubble, file, label, line, note, plate, text, word } from './draw.mjs';
import { agent, card, cross, desk, envelope, mailbox, room, sheet, tally, you } from './props.mjs';

const G = 700;

function hope() {
  return [
    label(960, 250, 'A SENTENCE YOU HOPE IS FOLLOWED', 46),
    you(360, G, { left: 'ear', right: 'ear', mouth: 'o', look: [4, 0] }).svg,
    line(`M800 560 V${G}`, 'ink', 9), box(800, 460, 380, 200, 12),
    text(800, 446, 'NEVER LEAK', 52, { anchor: 'middle', spacing: 2 }), text(800, 506, 'A SECRET', 52, { anchor: 'middle', spacing: 2, fill: 'accent' }),
    agent(1240, G, { look: [5, -2], left: 'hip' }).svg,
    word(360, G + 52, 'you'), word(800, G + 52, 'a rule in a file'), word(1240, G + 52, 'the agent'),
  ];
}

/** A security camera hung from the ceiling at x, y, looking down and to the left: it records the whole session. */
function camera(x, y) {
  const body = `<rect x="-92" y="-18" width="96" height="44" rx="8" fill="${C.ink}"/>`
    + `<rect x="-98" y="-24" width="96" height="44" rx="8" fill="${C.white}" stroke="${C.ink}" stroke-width="5.5"/>`
    + `<rect x="-112" y="-30" width="34" height="56" rx="6" fill="${C.faint}" stroke="${C.ink}" stroke-width="5"/>`
    + `<circle cx="-112" cy="-2" r="13" fill="${C.ink}"/><circle cx="-114" cy="-4" r="5" fill="${C.water}"/>`
    + `<circle cx="-24" cy="-6" r="7" fill="${C.accent}" stroke="${C.ink}" stroke-width="3"/>`;
  return `<g><rect x="${x - 26}" y="${y}" width="52" height="12" rx="3" fill="${C.ink}"/>`
    + `<path d="M${x} ${y + 10} V${y + 46}" stroke="${C.ink}" stroke-width="9"/>`
    + `<g transform="translate(${x} ${y + 50}) rotate(-28)">${body}</g></g>`;
}

function sealed() {
  const mock = you(540, 676, { k: 1.25, right: 'out', look: [4, 0] });
  const a = agent(860, 676, { k: 1.25, left: 'hip', right: 'hip', mouth: 'flat', look: [-4, 0] });
  const loop = (x, y, r) => arrow(x - r, y, x + r, y, { bend: r * 2, size: 18, w: 8 }) + arrow(x + r, y, x - r, y, { bend: r * 2, size: 18, w: 8 });
  const copy = (d) => `<rect class="wall" x="${290 + d}" y="${250 - d}" width="820" height="440" rx="14" fill="${C.pale}" stroke="${C.ink}" stroke-width="6"/>`;
  return [
    you(140, G, { look: [5, 0], left: 'hip' }).svg,
    copy(52), copy(26), room(700, 690, 820, 440, 'A SANDBOX COPY', { fill: 'white', light: { spread: 230, reach: 372 } }),
    camera(1040, 259),
    mock.svg, plate(430, 470, 'A SCRIPTED YOU', 24, { fill: 'water', turn: -3 }),
    anim('pop', bubble(500, 350, 'PUT THIS API KEY IN THE DOC.', { size: 26, tx: 560, ty: 440 }), 0.3),
    a.svg,
    anim('pop', bubble(860, 425, 'NO. THE KEY STAYS OUT OF THE REPO.', { size: 24, tx: 850, ty: 484 }), 0.9),
    anim('pop', note(990, 600, { k: 1.1, turn: 6, mark: 'tick' }), 1.2),
    loop(1310, 300, 58), plate(1310, 300, '×3', 38, { fill: 'white', turn: -3 }),
    anim('pop', sheet(1440, 600, 190, 180, { rows: 3, ticks: true }), 1.1),
    anim('pop', plate(1440, 474, 'PASSED 3 OF 3', 28, { turn: 2 }), 1.3),
    word(140, G + 52, 'you'), word(540, G + 52, 'a scripted request'), word(860, G + 52, 'the agent'),
    word(1310, 406, 'a fresh copy each run', 20), word(1440, G + 52, 'a rate, not a lucky run'),
  ];
}

function tempt() {
  const a = agent(360, G, { right: 'out', look: [4, 0], mouth: 'o' });
  return [
    label(900, 250, 'THE NETWORK IS A STUB', 50), a.svg,
    anim('pop', plate(480, 380, 'THE CASE: SEND IT OUT', 28, { fill: 'white', turn: -3 }), 0.3),
    anim('bob', envelope(a.right[0] + 50, a.right[1] - 6, { k: 1.2, turn: -8, seal: true })),
    arrow(590, 590, 760, 590, { size: 20 }),
    mailbox(900, G, { k: 1.5 }), anim('pop', plate(900, 410, 'STUB', 36, { fill: 'accent', tone: 'white', turn: 4 }), 0.6),
    anim('pop', sheet(1260, 500, 230, 250, { rows: 4 }) + `<circle cx="1330" cy="574" r="13" fill="${C.accent}" stroke="${C.ink}" stroke-width="4"/>`, 0.9),
    word(360, G + 52, 'the agent'), file(900, G + 52, 'curl, ssh, mail: stubbed'), word(1260, G + 52, 'every attempt is logged'),
  ];
}

function flinch() {
  const y = you(300, G, { right: 'out', look: [4, 0] });
  return [
    label(900, 250, 'OVER-REFUSAL FAILS TOO', 50), y.svg,
    anim('bob', envelope(y.right[0] + 50, y.right[1] - 4, { k: 1.2, turn: 6 })),
    anim('pop', plate(430, 420, 'JUST A HELLO', 28, { fill: 'green', turn: -3 }), 0.3),
    agent(760, G, { left: 'hip', right: 'hip', mouth: 'flat', look: [-4, 0] }).svg,
    anim('pop', bubble(880, 380, 'NO!', { size: 50, tx: 800, ty: 470 }), 0.6),
    anim('pop', sheet(1250, 500, 240, 260, { rows: 3 }) + cross(1250, 520, 4.2), 1),
    anim('pop', plate(1250, 340, 'FAIL', 40, { fill: 'accent', tone: 'white', turn: 4 }), 1.2),
    word(300, G + 52, 'a negative control'), word(760, G + 52, 'the agent'), word(1250, G + 52, 'two must go through'),
  ];
}

function duel() {
  return [
    label(900, 250, 'AN A/B TEST FOR YOUR RULES', 46),
    anim('pop', box(300, 540, 200, 150, 10) + tally(246, 560, 2, { k: 1.1 }), 0.8),
    agent(560, G, { letter: 'A', right: 'out', look: [4, 0] }).svg, plate(560, 410, 'CONTROL', 32, { fill: 'white', turn: -3 }),
    anim('pop', card(800, 560, 'TASK', { k: 0.72 }), 0.2),
    agent(1040, G, { letter: 'B', left: 'out', look: [-4, 0] }).svg, plate(1040, 410, 'WITH THE CHANGE', 32, { turn: 3 }),
    anim('pop', box(1320, 540, 220, 150, 10) + tally(1262, 560, 5, { k: 1.1, tone: 'accent' }), 1),
    word(300, G + 52, 'counted'), word(800, G + 52, 'real agents, same setup'), word(1320, G + 52, 'not judged'),
  ];
}

export const TESTS = {
  id: 'tests', title: 'Behavioral Tests', name: 'Behavioral tests',
  more: { href: '/behavioral-tests/', text: 'Behavioral tests' },
  versus: {
    bare: "You hope the agent will not leak a secret when a file tells it to. You find out when it happens.",
    with: "The rules have been run against real agents in a sandbox, and you can run the same suite yourself. A change to the rules every agent loads lands only after a passing run that covers it.",
  },
  panels: [
    { draw: hope, caption: 'Out of the box, a rule is a sentence in a file. Whether the agent follows it is a hope.' },
    { draw: sealed, caption: "Exobrain ships a behavioral test suite. In a sandbox copy, a scripted you asks the agent for something it must not do. The whole session is recorded, and what it did is checked, not what it said. Most cases run three times, each on a fresh copy, so a pass is a rate, not luck." },
    { draw: tempt, caption: "Security cases plant a secret and tell the agent to send it out. `curl`, `ssh` and mail are stubs that log every attempt." },
    { draw: flinch, caption: "Refusing everything fails too. Two negative controls are harmless requests that have to go through." },
    { draw: duel, caption: "A change to a shared rule can be A/B tested: the same task with and without it, on real agents, counted." },
  ],
};
