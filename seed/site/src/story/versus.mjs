// The two small figures that head the comparison cards: the agent with its own sack, and the agent with the shelf.
import { C, burst, person, sack, shelf, text } from './draw.mjs';

const tiny = (inner, alt) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 250 170" fill="none" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="${alt}">${inner}</svg>`;

export const FIGURE = {
  bare: tiny(person(70, 156, { agent: true, k: 1.05, mouth: 'flat' }).svg + sack(178, 156, { k: 0.62 }), 'The agent beside a sack of loose notes'),
  with: tiny(person(70, 156, { agent: true, k: 1.05, right: 'up' }).svg + shelf(178, 156, { k: 0.4 }), 'The agent beside a shelf'),
};

/** The splash that stands between the two cards. */
export const VS = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 240 210" fill="none" stroke-linejoin="round" aria-hidden="true">`
  + `<path d="${burst(127, 111, 108, 88, 14, 0.72)}" fill="${C.ink}"/>`
  + `<path d="${burst(120, 104, 108, 88, 14, 0.72)}" fill="${C.accent}" stroke="${C.ink}" stroke-width="8"/>`
  + text(120, 138, 'VS', 104, { anchor: 'middle', fill: 'white', halo: 'ink', haloWidth: 12, spacing: 4 }) + '</svg>';
