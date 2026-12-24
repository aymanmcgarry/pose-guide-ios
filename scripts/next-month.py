"""Moves the oldest waiting set of ten poses into the app, for this month's update."""
import glob, json, os

waiting = sorted(glob.glob('next-poses/*.json'))
assert len(waiting) > 2, 'Make more poses first: two sets must stay ready after this update'
path = 'App/Resources/added.json'
added = json.load(open(path)) if os.path.exists(path) else []
new = json.load(open(waiting[0]))
added.append({'theme': new['theme'], 'poses': new['poses']})
json.dump(added, open(path, 'w'), ensure_ascii=False, separators=(',', ':'))
os.remove(waiting[0])
spec = open('project.yml').read()
if 'ADDED_POSES' not in spec:
    old = '        ENABLE_USER_SCRIPT_SANDBOXING: YES\n'
    assert old in spec
    open('project.yml', 'w').write(spec.replace(old, old + '        SWIFT_ACTIVE_COMPILATION_CONDITIONS: $(inherited) ADDED_POSES\n', 1))
print(f"Added {new['theme']}: {', '.join(p['title'] for p in new['poses'])}. {len(waiting) - 1} sets still wait.")
