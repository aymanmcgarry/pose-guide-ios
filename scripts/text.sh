#!/bin/bash
# Checks that need no Mac: no price typed into the app, every link opens, and the pose file is whole.
set -uo pipefail
FAILED=0
if grep -rnE '[0-9]\.99' App --include=*.swift; then echo "A PRICE IS TYPED INTO THE APP"; FAILED=1; fi
for url in $(grep -rhoE 'https?://[^"]+' App --include=*.swift | sort -u); do
  if curl -sfLo /dev/null --retry 2 "$url"; then echo "link works: $url"; else echo "LINK FAILS: $url"; FAILED=1; fi
done
python3 - <<'P' || FAILED=1
import json, re, sys
poses = json.load(open('App/Resources/poses.json'))
count = lambda g, free=None: sum(p['group'] == g and (free is None or p['free'] == free) for p in poses)
assert len(poses) == 100 and len({p['id'] for p in poses}) == 100 and len({p['title'] for p in poses}) == 100
assert [count(g) for g in ('standing', 'sitting', 'moving', 'two')] == [46, 22, 20, 12]
assert [count(g, True) for g in ('standing', 'sitting', 'moving', 'two')] == [5, 2, 2, 1]
assert all(re.fullmatch(r'[MCLZ0-9 .\-]+', p['outline']) for p in poses)
print('poses: 100, 10 of them free')
P
exit $FAILED
