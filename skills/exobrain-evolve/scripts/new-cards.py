#!/usr/bin/env python3
"""new-cards.py — the seed's feed cards this instance has not settled yet, oldest first.

  skills/exobrain-evolve/scripts/new-cards.py <feed-dir> [<ledger>]

<feed-dir> is the seed cache's seed/feed; <ledger> defaults to adopted-feed.md at the
root of the repository this script is in. A card is settled when a table row or
a list item of the ledger opens with its id, adopted and declined alike; an id named anywhere else in the
ledger settles nothing. Prints the counts, then a line per new card: id, date, marks
(invariant, optional), title, file. A card with no readable id is listed as new.

Exit: 0 listed (none new included) · 2 the feed or the ledger is missing, or the ledger
holds no such line, since every card would read as new.
"""
import re
import sys
from pathlib import Path

ROW = re.compile(r'^\s*(?:\||[-*]\s)\s*[`*\[]*(\d{1,4})\b(?!-\d)')


def front(text):
    """The card's frontmatter as a dict of raw strings."""
    m = re.match(r'---\n(.*?)\n---', text, re.S)
    pairs = (line.split(':', 1) for line in (m.group(1) if m else '').splitlines() if ':' in line)
    return {k.strip(): re.sub(r'\s+#.*$', '', v).strip().strip('"\'') for k, v in pairs}


def stop(why):
    print(f'new-cards: {why}', file=sys.stderr)
    sys.exit(2)


def main(argv):
    if not 1 <= len(argv) <= 2 or argv[0].startswith('-'):
        stop('usage: new-cards.py <feed-dir> [<ledger>]')
    feed = Path(argv[0])
    ledger = Path(argv[1]) if len(argv) == 2 else Path(__file__).resolve().parents[3] / 'adopted-feed.md'
    cards = sorted(p for p in feed.glob('*.md') if p.name != 'README.md')
    if not cards:
        stop(f'no cards in {feed}')
    if not ledger.is_file():
        stop(f'no ledger at {ledger}')
    settled = {int(m.group(1)) for m in map(ROW.match, ledger.read_text(encoding='utf-8').splitlines()) if m}
    if not settled:
        stop(f'no row or list item of {ledger} opens with a card id, so what is settled cannot be read from it')
    new = []
    for path in cards:
        meta = front(path.read_text(encoding='utf-8'))
        cid = meta.get('id', '')
        if cid.isdigit() and int(cid) in settled:
            continue
        new.append((int(cid) if cid.isdigit() else 0, cid or '(no id)', meta, path))
    print(f'{len(cards)} cards in the feed, {len(cards) - len(new)} settled here, {len(new)} new')
    for _, cid, meta, path in sorted(new, key=lambda c: (c[0], c[3].name)):
        marks = [w for k, w in (('touches_invariant', 'invariant'), ('optional', 'optional')) if meta.get(k) == 'true']
        print(' · '.join([cid, meta.get('date', '(no date)'), *marks, meta.get('title', '(no title)'), str(path)]))


main(sys.argv[1:])
