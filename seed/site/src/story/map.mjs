// The map: the agent at a crossroads, what the team knows piling up behind it, and eight paths to eight landmarks.
import { C, anim, arrow, at, burst, frame, label, note, person, plate, sack, text, trail, width, word } from './draw.mjs';
import { backpack, toolbox } from './props.mjs';

// Where the agent stands on the map (every path starts beside it), and where the main landmark sits below.
const HERO = [738, 560];
const HUB = [800, 822];

// Each landmark is drawn standing on 0, 0 and fits roughly 160 wide by 150 high.
const ICONS = {
  // what the team knows, growing
  compounding() {
    const stacks = [[-62, 1], [0, 3], [62, 5]].map(([x, count]) =>
      Array.from({ length: count }, (_, i) => note(x, -22 - i * 24, { k: 0.66, turn: (i % 2 ? 5 : -5), fill: i % 2 ? 'pale' : 'white', lines: 2 })).join('')).join('');
    return stacks + arrow(-96, -70, 96, -168, { w: 8, size: 18 });
  },
  gates() {
    const posts = [-58, 58].map((x) => `<rect x="${x - 9}" y="-128" width="18" height="128" fill="${C.white}" stroke="${C.ink}" stroke-width="5"/>`).join('');
    return posts
      + `<rect x="-78" y="-150" width="156" height="30" rx="4" fill="${C.hi}" stroke="${C.ink}" stroke-width="5"/>`
      + `<rect x="-52" y="-72" width="110" height="16" rx="3" fill="${C.accent}" stroke="${C.ink}" stroke-width="4.5"/>`
      + [-30, 0, 30].map((x) => `<path d="M${x} -70 l9 12" stroke="${C.white}" stroke-width="6" stroke-linecap="butt"/>`).join('');
  },
  distilled() {
    return note(-34, -138, { k: 0.62, turn: -16 }) + note(4, -150, { k: 0.62, turn: 8, fill: 'pale' }) + note(40, -134, { k: 0.62, turn: 24 })
      + `<path d="M-66 -84 Q0 -6 66 -84 Z" fill="${C.pale}" stroke="${C.ink}" stroke-width="5"/>`
      + `<ellipse cx="0" cy="-84" rx="66" ry="20" fill="${C.white}" stroke="${C.ink}" stroke-width="5"/>`
      + [-40, -14, 12, 38].map((x) => `<path d="M${x} -100 V-68" stroke="${C.faint}" stroke-width="3.5"/>`).join('')
      + `<path d="M-60 -84 H60" stroke="${C.faint}" stroke-width="3.5"/>`
      + `<path d="M64 -86 L112 -104" stroke="${C.ink}" stroke-width="9"/>`
      + note(0, -12, { k: 0.5, fill: 'hi', lines: 2 });
  },
  knowledge() {
    const spines = [['water', -70, 16, 34], ['pink', -52, 14, 40], ['hi', -36, 18, 30], ['green', -70, 20, 36], ['violet', -48, 14, 42], ['accent', -32, 14, 32]];
    return `<rect x="-82" y="-146" width="84" height="146" rx="5" fill="${C.clay}" stroke="${C.ink}" stroke-width="5"/>`
      + `<rect x="-74" y="-138" width="68" height="60" fill="${C.pale}" stroke="${C.ink}" stroke-width="4"/>`
      + `<rect x="-74" y="-70" width="68" height="62" fill="${C.pale}" stroke="${C.ink}" stroke-width="4"/>`
      + spines.map(([tone, x, w, h], i) => `<rect x="${x}" y="${(i < 3 ? -78 : -8) - h}" width="${w}" height="${h}" fill="${C[tone]}" stroke="${C.ink}" stroke-width="3.5"/>`).join('')
      + `<path d="M22 -56 H96 M30 -56 V0 M88 -56 V0" stroke="${C.ink}" stroke-width="6"/>`
      + note(48, -70, { k: 0.5, turn: -8, fill: 'pale' }) + note(66, -74, { k: 0.5, turn: 10 });
  },
  scopes() {
    return [[160, 140, 'violet'], [116, 104, 'pink'], [72, 68, 'hi']]
      .map(([w, h, tone]) => `<path d="M${-w / 2} 0 V${-h + 14} Q${-w / 2} ${-h} ${-w / 2 + 14} ${-h} H${w / 2 - 14} Q${w / 2} ${-h} ${w / 2} ${-h + 14} V0 Z" fill="${C[tone]}" stroke="${C.ink}" stroke-width="5"/>`).join('')
      + `<path d="M-14 0 V-40 H14 V0 Z" fill="${C.white}" stroke="${C.ink}" stroke-width="4.5"/><circle cx="6" cy="-20" r="3.5" fill="${C.ink}"/>`;
  },
  skills: () => toolbox(0, 0),
  tests() {
    const rows = [-112, -82, -52];
    return `<rect x="-49" y="-143" width="110" height="146" rx="5" fill="${C.ink}"/>`
      + `<rect x="-55" y="-149" width="110" height="146" rx="5" fill="${C.white}" stroke="${C.ink}" stroke-width="5"/>`
      + rows.map((y) => `<path d="M-40 ${y} l8 9 l15 -19" stroke="${C.accent}" stroke-width="6"/><path d="M-6 ${y - 2} H38" stroke="${C.ink}" stroke-width="5"/>`).join('')
      + `<path d="M-40 -24 H38" stroke="${C.faint}" stroke-width="5"/>`
      + `<circle cx="58" cy="-142" r="27" fill="${C.hi}" stroke="${C.ink}" stroke-width="5"/>` + text(58, -130, 'A+', 32, { anchor: 'middle' });
  },
  portability: () => backpack(0, 0),
  collaboration() {
    return `<path d="M-30 -30 V0 M70 -30 V0" stroke="${C.ink}" stroke-width="7"/>`
      + `<rect x="-52" y="-146" width="144" height="110" rx="6" fill="${C.clay}" stroke="${C.ink}" stroke-width="5"/>`
      + `<rect x="-42" y="-136" width="124" height="90" fill="${C.pale}" stroke="${C.ink}" stroke-width="4"/>`
      + note(-12, -98, { k: 0.52, turn: -8, fill: 'water', lines: 2 }) + note(22, -86, { k: 0.52, turn: 6, fill: 'pink', lines: 2 }) + note(54, -100, { k: 0.52, turn: -3, fill: 'green', lines: 2 });
  },
};

// Clockwise from the left. No order is implied: any path can be walked first.
export const SPOTS = [
  { id: 'compounding', name: 'COMPOUNDING KNOWLEDGE', x: HUB[0], y: HUB[1], centre: true, line: 'Everything the team learns, in one repo, adding up.' },
  { id: 'gates', name: 'QUALITY GATES', x: 270, y: 440, line: 'Every change passes a validator, a review and a pull request.' },
  { id: 'distilled', name: 'DISTILLED KNOWLEDGE', x: 570, y: 350, line: 'Knowledge is built and kept current by a skill.' },
  { id: 'knowledge', name: 'KNOWLEDGE AND WORKSPACES', x: 1050, y: 360, line: 'What is true now, apart from what you are doing.' },
  { id: 'scopes', name: 'SCOPES', x: 1360, y: 430, line: 'The right context for this person on this machine.' },
  { id: 'skills', name: 'SKILLS AND TOOLS', x: 1380, y: 720, line: 'Procedures and tool docs, each with a visibility level.' },
  { id: 'tests', name: 'BEHAVIORAL TESTS', x: 1150, y: 770, line: 'Rules are tested on real agents.' },
  { id: 'portability', name: 'PORTABILITY', x: 450, y: 780, line: 'Plain files you own, for any agent.' },
  { id: 'collaboration', name: 'COLLABORATION', x: 220, y: 720, line: 'Several people and their agents in one workspace.' },
];

export function mapScene() {
  const [hx, hy] = HERO;
  const paths = SPOTS.map((s) => {
    if (s.centre) return '';
    const from = [800, hy - 60], to = [s.x, s.y - 70];
    const len = Math.hypot(to[0] - from[0], to[1] - from[1]), ux = (to[0] - from[0]) / len, uy = (to[1] - from[1]) / len;
    const a = [from[0] + ux * 130, from[1] + uy * 120], b = [to[0] - ux * 125, to[1] - uy * 125];
    const mid = [(a[0] + b[0]) / 2 - uy * 26, (a[1] + b[1]) / 2 + ux * 26];
    return trail(`M${Math.round(a[0])} ${Math.round(a[1])} Q${Math.round(mid[0])} ${Math.round(mid[1])} ${Math.round(b[0])} ${Math.round(b[1])}`, 'muted', 7);
  });
  const spots = SPOTS.map((s, i) => {
    const inner = `<rect x="-100" y="-170" width="200" height="240" fill="${C.bg}" opacity="0"/>`
      + anim('icon', s.centre ? at(0, 0, ICONS[s.id](), { k: 1.05 }) : ICONS[s.id]())
      + plate(0, 40, s.name, s.name.length > 16 ? 25 : 32, { turn: i % 2 ? 2 : -2.5 })
      + `<g class="stamp" transform="translate(84 -150) rotate(-14)"><rect x="-44" y="-19" width="88" height="38" rx="6" fill="${C.bg}" stroke="${C.accent}" stroke-width="5"/>${text(0, 11, 'SEEN', 28, { anchor: 'middle', fill: 'accent', spacing: 3 })}</g>`;
    const body = at(s.x, s.y, inner);
    return `<a class="spot" href="#${s.id}" data-path="${s.id}" data-x="${s.x}" data-y="${s.y}" aria-label="${s.name}: ${s.line}"><title>${s.line}</title>${body}</a>`;
  });
  // "DIY", splashed on the corner of the title the way a cover shouts "NEW!"
  const corner = 62 + width('Exobrain', 100, 'loud', 3) + 70;
  const sx = corner + 62, sy = 98;
  const diy = anim('splash', `<g transform="rotate(12 ${sx} ${sy})"><path d="${burst(sx + 6, sy + 6, 84, 68, 14, 0.74)}" fill="${C.ink}"/>`
    + `<path d="${burst(sx, sy, 84, 68, 14, 0.74)}" fill="${C.accent}" stroke="${C.ink}" stroke-width="7"/>`
    + text(sx, sy + 22, 'DIY', 62, { anchor: 'middle', fill: 'white', halo: 'ink', haloWidth: 9, spacing: 3 }) + '</g>');
  const agent = person(hx, hy, { agent: true, k: 1.12, right: 'up', look: [3, -1] });
  const you = person(866, hy, { k: 1.05, colour: 'water', left: 'ear', look: [-3, -1] });
  const inner = [
    label(1540, 102, "YOUR AGENT'S WORKPLACE, TOOLKIT AND PLAYBOOK", 34, 'ink', 'end'),
    label(1540, 148, 'EVERYTHING YOUR TEAM LEARNS, IN ONE REPO', 34, 'accent', 'end'),
    ...paths, ...spots, you.svg,
    `<g id="hero"><g class="hero-body">${agent.svg}${at(hx - 88, hy, sack(0, 0, { k: 0.5 }))}</g></g>`,
    word(hx, hy + 38, 'the agent', 19), word(866, hy + 38, 'you', 19),
  ];
  return frame('map', inner.join(''), { title: 'Exobrain', shift: 0, over: diy,
    alt: 'A map: the agent and a person at a crossroads, with a growing pile of notes behind them and eight paths leading to eight landmarks.' });
}

export const MAP = {
  caption: "Every command, gotcha, workaround and weird rule your team learns lands in one repo, and it compounds. Pick a section.",
  versus: {
    bare: "What it learns is scattered: one agent's notes on one laptop, the rest in people's heads and old chat threads. When someone leaves, it leaves with them.",
    with: "Commands, addresses, contacts, pitfalls, legacy quirks, workarounds: all of it accumulates in one repo every agent reads. It belongs to the team, and it compounds.",
  },
};

export { HERO };

/** A landmark's drawing on its own, for the list a narrow screen shows in place of the map. */
export const spotIcon = (id) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-115 -185 230 195" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONS[id]()}</svg>`;
