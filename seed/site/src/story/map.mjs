// The map: the agent at a crossroads, what the team knows piling up behind it, and seven paths to seven landmarks.
import { C, anim, arrow, at, burst, frame, rounded, label, note, person, plate, sack, text, trail, width, word } from './draw.mjs';
import { toolbox } from './props.mjs';

// Where the agent stands on the map: every path starts beside it.
const HERO = [738, 560];

// Each landmark is drawn standing on 0, 0 and fits roughly 160 wide by 150 high.
const ICONS = {
  gates() {
    const posts = [-58, 58].map((x) => `<rect x="${x - 9}" y="-128" width="18" height="128" fill="${C.white}" stroke="${C.ink}" stroke-width="5"/>`).join('');
    return posts
      + `<rect x="-78" y="-150" width="156" height="30" rx="4" fill="${C.hi}" stroke="${C.ink}" stroke-width="5"/>`
      + `<rect x="-52" y="-72" width="110" height="16" rx="3" fill="${C.accent}" stroke="${C.ink}" stroke-width="4.5"/>`
      + [-30, 0, 30].map((x) => `<path d="M${x} -70 l9 12" stroke="${C.white}" stroke-width="6" stroke-linecap="butt"/>`).join('');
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
  'multi-agent'() {
    // three makes of agent, head and shoulders: two aerials on top (Codex), a T-shaped aerial (OpenClaw), one aerial (Claude Code) in front
    const bust = (x, y, k, colour, kind) => {
      const hy = y - 46 * k, ink = C.ink, sw = (v) => +(v * k).toFixed(1);
      let out = `<path d="${rounded(x, y - 14 * k, 50 * k, 30 * k, sw(12))}" fill="${C[colour]}" stroke="${ink}" stroke-width="${sw(5)}"/>`
        + `<path d="${rounded(x, hy, 40 * k, 38 * k, sw(8))}" fill="${C.white}" stroke="${ink}" stroke-width="${sw(5)}"/>`;
      const ball = (cx, cy, fill) => `<circle cx="${cx}" cy="${cy}" r="${sw(5.5)}" fill="${C[fill]}" stroke="${ink}" stroke-width="${sw(3)}"/>`;
      if (kind === 'tee') out += `<path d="M${x} ${hy - 19 * k} V${hy - 36 * k} M${x - 17 * k} ${hy - 36 * k} H${x + 17 * k}" stroke="${ink}" stroke-width="${sw(4)}"/>` + ball(x - 20 * k, hy - 36 * k, 'green') + ball(x + 20 * k, hy - 36 * k, 'green');
      else for (const ax of kind === 'twin' ? [x - 10 * k, x + 10 * k] : [x]) out += `<path d="M${ax} ${hy - 19 * k} V${hy - 33 * k}" stroke="${ink}" stroke-width="${sw(4)}"/>` + ball(ax, hy - 38 * k, kind === 'twin' ? 'hi' : 'accent');
      for (const dx of [-7, 7]) out += `<circle cx="${x + dx * k}" cy="${hy - 3 * k}" r="${sw(2.9)}" fill="${ink}"/>`;
      return out + `<path d="M${x - 6 * k} ${hy + 8 * k} q${6 * k} ${5.5 * k} ${12 * k} 0" stroke="${ink}" stroke-width="${sw(2.6)}"/>`;
    };
    return bust(-58, -34, 1.35, 'navy', 'twin') + bust(58, -34, 1.35, 'violet', 'tee') + bust(0, 0, 1.6, 'ink', 'one');
  },
  collaboration() {
    return `<path d="M-30 -30 V0 M70 -30 V0" stroke="${C.ink}" stroke-width="7"/>`
      + `<rect x="-52" y="-146" width="144" height="110" rx="6" fill="${C.clay}" stroke="${C.ink}" stroke-width="5"/>`
      + `<rect x="-42" y="-136" width="124" height="90" fill="${C.pale}" stroke="${C.ink}" stroke-width="4"/>`
      + note(-12, -98, { k: 0.52, turn: -8, fill: 'water', lines: 2 }) + note(22, -86, { k: 0.52, turn: 6, fill: 'pink', lines: 2 }) + note(54, -100, { k: 0.52, turn: -3, fill: 'green', lines: 2 });
  },
};

// Clockwise from the left. No order is implied: any path can be walked first.
export const SPOTS = [
  { id: 'gates', name: 'QUALITY GATES', x: 420, y: 390, line: 'Every change passes a validator, a review and a pull request.' },
  { id: 'knowledge', name: 'KNOWLEDGE AND WORKSPACES', x: 1080, y: 370, line: 'What is true now, apart from what you are doing.' },
  { id: 'scopes', name: 'SCOPES', x: 1380, y: 480, line: 'The right context for this person on this machine.' },
  { id: 'skills', name: 'SKILLS AND TOOLS', x: 1370, y: 770, line: 'Skills with visibility levels, and tools that script the routine.' },
  { id: 'tests', name: 'BEHAVIORAL TESTS', x: 1000, y: 820, line: 'Rules are tested on real agents.' },
  { id: 'multi-agent', name: 'MULTI-AGENT', x: 590, y: 820, line: 'One repo every agent reads, with no fork to sync.' },
  { id: 'collaboration', name: 'COLLABORATION', x: 230, y: 660, line: 'Several people and their agents in one workspace.' },
];

export function mapScene() {
  const [hx, hy] = HERO;
  const paths = SPOTS.map((s) => {
    const from = [800, hy - 60], to = [s.x, s.y - 70];
    const len = Math.hypot(to[0] - from[0], to[1] - from[1]), ux = (to[0] - from[0]) / len, uy = (to[1] - from[1]) / len;
    const a = [from[0] + ux * 130, from[1] + uy * 120], b = [to[0] - ux * 125, to[1] - uy * 125];
    const mid = [(a[0] + b[0]) / 2 - uy * 26, (a[1] + b[1]) / 2 + ux * 26];
    return trail(`M${Math.round(a[0])} ${Math.round(a[1])} Q${Math.round(mid[0])} ${Math.round(mid[1])} ${Math.round(b[0])} ${Math.round(b[1])}`, 'muted', 7);
  });
  const spots = SPOTS.map((s, i) => {
    const inner = `<rect x="-100" y="-170" width="200" height="240" fill="${C.bg}" opacity="0"/>`
      + anim('icon', ICONS[s.id]())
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
    alt: 'A map: the agent and a person at a crossroads, with a growing pile of notes behind them and seven paths leading to seven landmarks.' });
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
