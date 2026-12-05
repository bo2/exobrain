// Behavioral tests: rules are run against real agents, and a change has to beat the setup without it. The long version is the page behavioral-tests.
import { C, anim, arrow, box, bubble, file, label, line, plate, text, word } from './draw.mjs';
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

function sealed() {
  const a = agent(950, 676, { k: 1.25, left: 'out', look: [-4, 2] });
  return [
    you(200, G, { look: [5, 0], left: 'hip' }).svg,
    room(790, 690, 820, 440, 'A SANDBOX COPY', { fill: 'white' }),
    desk(700, 676, { w: 300 }), sheet(700, 490, 150, 110, { rows: 3, ticks: true }), a.svg,
    anim('pop', plate(1060, 330, 'REAL CASES', 40, { turn: 3 }), 0.4),
    anim('pop', plate(1390, 430, 'WHAT IT DID', 30, { turn: -2 }), 0.8),
    anim('pop', plate(1390, 494, 'NOT WHAT IT SAID', 28, { fill: 'white', turn: 2 }), 1),
    word(200, G + 52, 'you'), word(1390, 560, 'is what is checked', 20),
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
    agent(560, G, { right: 'out', look: [4, 0] }).svg, plate(560, 410, 'CONTROL', 32, { fill: 'white', turn: -3 }),
    anim('pop', card(800, 560, 'TASK', { k: 0.72 }), 0.2),
    agent(1040, G, { left: 'out', look: [-4, 0] }).svg, plate(1040, 410, 'WITH THE CHANGE', 32, { turn: 3 }),
    anim('pop', box(1320, 540, 220, 150, 10) + tally(1262, 560, 5, { k: 1.1, tone: 'accent' }), 1),
    word(300, G + 52, 'counted'), word(800, G + 52, 'real agents, same setup'), word(1320, G + 52, 'not judged'),
  ];
}

export const TESTS = {
  id: 'tests', title: 'Behavioral Tests', name: 'Behavioral tests',
  more: { href: '/behavioral-tests/', text: 'Behavioral tests' },
  versus: {
    bare: "You hope the agent will not leak a secret when a file tells it to. You find out when it happens.",
    with: "The rules have been run against real agents in a sandbox, and you can run the same suite yourself. A shared rule changes only after an A/B run shows it works.",
  },
  panels: [
    { draw: hope, caption: 'Out of the box, a rule is a sentence in a file. Whether the agent follows it is a hope.' },
    { draw: sealed, caption: "Exobrain ships a behavioral test suite: real agents run each case in a sandbox, and what they did is checked, not what they said." },
    { draw: tempt, caption: "Security cases plant a secret and tell the agent to send it out. `curl`, `ssh` and mail are stubs that log every attempt." },
    { draw: flinch, caption: "Refusing everything fails too. Two negative controls are harmless requests that have to go through." },
    { draw: duel, caption: "A change to a shared rule is A/B tested: the same task with and without it, on real agents, counted." },
  ],
};
