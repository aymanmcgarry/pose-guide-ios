"""Puts the three mistakes back that the tests missed on December 28, exactly as somebody else had planted them.
Only for a throwaway copy on the test Mac (check.sh planted), never commit the result."""
MISTAKES = [
    ('App/Views/CameraScreen.swift', 'ForEach(Array(model.row.enumerated())', 'ForEach(Array((model.row + model.heartPoses.filter { !model.row.contains($0) }).enumerated())'),
    ('App/Views/PaywallView.swift', 'Subscribe for \\($0.displayPrice) a month', 'Subscribe for \\($0.price.formatted()) a month'),
    ('App/Views/SettingsView.swift', 'ShareLink(item: file, preview', 'ShareLink(item: files[0], preview'),
]
for file, old, new in MISTAKES:
    text = open(file, encoding='utf-8').read()
    assert text.count(old) == 1, (file, old)
    open(file, 'w', encoding='utf-8').write(text.replace(old, new))
print(len(MISTAKES), 'mistakes planted')
