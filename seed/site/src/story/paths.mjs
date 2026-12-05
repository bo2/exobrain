// Every path on the map, in the order the map lays them out. A path is a short run of pictures, each with one line of words.
import { frame } from './draw.mjs';
import { COMPOUNDING } from './compounding.mjs';
import { GATES } from './gates.mjs';
import { DISTILLED } from './distilled.mjs';
import { KNOWLEDGE } from './knowledge.mjs';
import { SCOPES } from './scopes.mjs';
import { SKILLS } from './skills.mjs';
import { TESTS } from './tests.mjs';
import { PORTABILITY } from './portability.mjs';
import { COLLABORATION } from './collaboration.mjs';

/** A sentence for the page: escaped, with `backticked` names set as code. */
export const rich = (t) => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/`([^`]+)`/g, '<code>$1</code>');
const plain = (t) => t.replace(/`/g, '');

// A path gives each picture as a drawing function and one sentence, which the page sets under the picture.
const build = (p) => ({
  ...p,
  versus: { bare: rich(p.versus.bare), with: rich(p.versus.with) },
  panels: p.panels.map((s, i) => ({
    html: rich(s.caption),
    svg: frame(`${p.id}${i}`, s.draw().join(''), { title: p.title, alt: plain(s.caption) }),
  })),
});

export const PATHS = [COMPOUNDING, GATES, DISTILLED, KNOWLEDGE, SCOPES, SKILLS, TESTS, PORTABILITY, COLLABORATION].map(build);
