#!/bin/bash
# Checks that need no Mac: no price typed into the app, every link opens, and the pose file is whole.
set -uo pipefail
FAILED=0
if grep -rnE '[0-9]\.99' App --include=*.swift; then echo "A PRICE IS TYPED INTO THE APP"; FAILED=1; fi
for url in $(grep -rhoE 'https?://[^"]+' App --include=*.swift | sort -u); do
  # Apple's page with everybody's plans asks to sign in first, and that page refuses anything but a real browser.
  if [ "$url" = "https://apps.apple.com/account/subscriptions" ]; then
    case "$(curl -so /dev/null --retry 2 -w '%{redirect_url}' "$url")" in https://account.apple.com/*) echo "link works: $url" ;; *) echo "LINK FAILS: $url"; FAILED=1 ;; esac
    continue
  fi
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
plan = json.load(open('App/Store.storekit'))['subscriptionGroups'][0]['subscriptions'][0]['localizations'][0]
rows = [r.strip(' |\n').split(' | ')[1:] for r in open('design/store-listing-languages.md', encoding='utf-8').read().split('## The plan in App Store Connect')[1].splitlines() if r.startswith('| ')][1:]
assert [plan['displayName'], plan['description']] == rows[0] and len(rows) == 11
assert all(len(name) <= 30 and len(text) <= 45 for name, text in rows), 'Apple allows 30 and 45 characters'
import glob, os
sets = [json.load(open(f)) for f in sorted(glob.glob('next-poses/*.json'))]
inside = json.load(open('App/Resources/added.json')) if os.path.exists('App/Resources/added.json') else []
assert all(len(d['poses']) == 10 and not any(p['free'] for p in d['poses']) for d in sets + inside)
every = poses + [p for d in inside + sets for p in d['poses']]
assert all(len({p[k] for p in every}) == len(every) for k in ('id', 'title', 'outline'))
assert all(re.fullmatch(r'[MCLZ0-9 .\-]+', p['outline']) for p in every)
print(f'monthly poses: {len(inside)} sets inside the app, {len(sets)} waiting for their update')
assert len(sets) >= 2, 'ADD MORE MONTHLY POSES before the promise runs out'
P
python3 scripts/words.py || FAILED=1
python3 scripts/every_line.py --list > /dev/null || FAILED=1
python3 scripts/every_if.py list | tail -1 || FAILED=1
exit $FAILED
