"""Breaks every decision and every action in the screens, one at a time, and lists the ones no test on the iPhone notices.

every_if.py list                        what would be broken
every_if.py apply                       puts a switch at each of them. Only for a throwaway copy on the test Mac, never commit the result
every_if.py drop <build.txt>            takes the switches out of lines that did not build. Prints how many
every_if.py plan <reached> <test.txt>   for each switch: its name and the tests that pass by it, the quickest first
every_if.py first                       for each switch: its name and the test from who_looks.txt

who_looks.txt says which test to ask first, screens_no_difference.txt what changes nothing, with the reason.
Nothing is chosen by hand: every `if`, every choice between two texts and every action in App/Views and PoseStencilApp.swift is used.
One build then holds every mistake, and BROKEN=<name> turns one of them on. See `check.sh screens`. The rules themselves are in every_line.py.
"""
import glob, json, os, re, sys
sys.argv, args = [sys.argv[0], '--list', 'none.swift'], sys.argv[1:]
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from every_line import closing, masked, split, values

STATE = 'every_if.json'
FILES = ['App/PoseStencilApp.swift'] + sorted(f for f in glob.glob('App/Views/*.swift') if not f.endswith(('SimulatorOnly.swift', 'Theme.swift', 'Figure.swift')))
# What an action looks like. Everything else in a screen describes how it looks.
ACTION = r'(?:_ = )?(?:await )?(?:[\w.]+(?: = (?!\{)[^;{}\n]+|\.toggle\(\))|(?:dismiss|close|finish|bought|restore|startPicking|requestReview)\(\)|(?:done|choose|make|openURL)\([^{}\n]*\)|(?:model|proxy)\.[\w.]+\([^{}\n]*\))'

# How something is drawn, and actions, which are left out above. A person looks at the pictures.
NOT_VALUES = r'(?:(?:geo|size|cell|start|value|look|proxy|withAnimation|firstLinks|lastLinks|drag|min|max)\b[^\n]*|[^\n]*(?:\.paid|\.isEmpty|\.canUse\([^\n]*|\.swapHint|\.flipped|\.thickLine|\.capturing|\.engine|\.offset|\.scale|\.magnification|\.edge|\.color|\.width|\.applying\([^\n]*)|context|drag\w*|pinch\w*|withAnimation|proxy|firstLinks|lastLinks|min|max|cell|height|controls|corners|words|working|start|moved|value|look|fill|ink|path|picture|shareWord|phone|app|busy|i|k|x|y|move|reading|\w+Row|\w+Rows|newPoses|openBanner|action|buy|model|swapping|managing|phase|picked|making|justPaid|tapped|deleting|data|nobody|\$0\.contains|\w+|(?:row|rowView|card|heart|dismiss|openURL|finish|bought|restore|done|make|choose|delete|stopMaking|startPicking)\([^\n]*|model\.(?:store|camera|placement)?\.?\w+\([^\n]*\)|[^\n]*\.toggle\(\))'
VALUES = {'item', 'pose', 'file', 'files', 'row', 'rows', 'newest', 'offer', 'locked', 'note', 'hint', 'zoomName', 'tipsRead', 'planLine', 'seconds', 'left', 'word', 'g', 'hero', 'result', 'url', 'shot', 'spoken', 'title', 'icon', 'points'}
LISTS = r'(?:poses|own|row|rows|sets|files|heartPoses|tips|points)\b(?!\.count|\[|\.first)'


def places(file):
    """(start, end, kind) for everything that can be broken in one file."""
    text = open(file, encoding='utf-8').read()
    code, found = masked(text), set()
    for m in re.finditer(r'\b(if|guard)\b ', code):
        depth, end = 0, m.end()
        while end < len(code):
            c = code[end]
            if c in '([': depth += 1
            elif c in ')]': depth -= 1
            elif c == '{':
                if depth == 0 and (m[1] == 'if' or code[m.end():end].rstrip().endswith('else')): break
                end = closing(code, end)
            end += 1
        if m[1] == 'guard': end = m.end() + code[m.end():end].rstrip().rfind('else')
        for a, b in split(code, m.end(), end, ','):
            piece = code[a:b]
            a, b = a + len(piece) - len(piece.lstrip()), b - (len(piece) - len(piece.rstrip()))
            given = re.match(r'let \w+ = (?!try)', code[a:b])
            if given: found.add((a + given.end(), b, 'none'))
            elif not re.match(r'(let|var|case)\b', code[a:b]): found.add((a, b, 'not'))
    # A choice between two texts, or whether something is marked as chosen or can be pressed.
    for m in re.finditer(r' \? ', code):
        line = code[m.end():code.find('\n', m.end())]
        if not re.match(r'(?:Text\()?"|\.isSelected|\w+ : String\(', line) and not re.match(r'[^:]* : (?:Text\()?"', line): continue
        a, depth = m.start(), 0
        while a > 0:
            c = code[a - 1]
            if c in ')]}': depth += 1
            elif c in '([{':
                if depth == 0: break
                depth -= 1
            elif depth == 0 and (code[a - 2:a] in (', ', ': ', '? ') or code[a - 3:a] == ' = ' or c == '\n'): break
            a -= 1
        a += len(code[a:m.start()]) - len(code[a:m.start()].lstrip())
        found.add((a, m.start(), 'not'))
    for m in re.finditer(r'\.disabled\(([^\n]+?)\)(?=\n|\.)', code): found.add((m.start(1), m.end(1), 'not'))
    # Actions: on a line of their own, or between brackets and semicolons.
    for m in re.finditer(r'(?:(?<=\n)[ \t]*|(?<=\{ )|(?<=; )|(?<=in )|(?<=else \{ ))(' + ACTION + r')(?= *(?:\n|;| \}))', code):
        if not re.match(r'(return|case|let|var|private|self\b|_\w+ =)', m[1]) and m[1].count('(') == m[1].count(')'): found.add((m.start(1), m.end(1), 'skip'))
    # Every value that is handed on. See other.swift for what it becomes.
    for a, b in values(text, code):
        piece = text[a:b]
        if re.fullmatch(NOT_VALUES, piece) and piece not in VALUES and not piece.startswith(('model.timerChoice', 'model.hint')): continue
        found.add((a, b, 'other'))
        if re.search(LISTS, piece): found.add((a, b, 'turned'))
    return text, sorted(found)


def every():
    out, seen = [], {}
    for file in FILES:
        text, found = places(file)
        for a, b, kind in found:
            base = f"{os.path.basename(file)[:-6]}:{re.sub(r'[^A-Za-z0-9]+', '-', text[a:b])[:50].strip('-')}:{kind}"
            seen[base] = seen.get(base, 0) + 1
            out.append(dict(name=base + (f':{seen[base]}' if seen[base] > 1 else ''), file=file, start=a, end=b, kind=kind, line=text.count('\n', 0, a) + 1, code=text[a:b]))
    return out


def write(todo, originals):
    for file, text in originals.items():
        out, done = text, []
        here = [t for t in todo if t['file'] == file]
        marks = []
        for t in here:
            if t['kind'] == 'turned': continue  # The switch beside it does both.
            before, after = {'not': (f'Broken.not("{t["name"]}", ', ')'), 'none': (f'Broken.none("{t["name"]}", ', ')'), 'other': (f'Broken.other("{t["name"]}", ', ')'), 'skip': (f'if !Broken.on("{t["name"]}") {{ ', ' }')}[t['kind']]
            marks += [(t['start'], 1, -t['end'], before), (t['end'], 0, -t['start'], after)]
        for at, _, _, mark in sorted(marks, key=lambda m: (m[0], m[1], m[2]), reverse=True): out = out[:at] + mark + out[at:]
        open(file, 'w', encoding='utf-8').write(out)


SWITCH = '''
enum Broken {
    private static let name = ProcessInfo.processInfo.environment["BROKEN"] ?? ""
    private static let folder = ProcessInfo.processInfo.environment["REACHED"] ?? ""
    nonisolated(unsafe) private static var seen: Set<String> = []
    static func on(_ this: String) -> Bool {
        if !folder.isEmpty, seen.insert(this).inserted {
            try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: folder + "/" + this, contents: nil)
        }
        return name == this
    }
    static func not(_ this: String, _ value: Bool) -> Bool { on(this) ? !value : value }
    static func none<T>(_ this: String, _ value: T?) -> T? { on(this) ? nil : value }
    /// Another value of the same kind, or the same list the other way round.
    static func other<T>(_ this: String, _ value: T) -> T {
        for (word, turned) in [(this, false), (this.replacingOccurrences(of: ":other", with: ":turned"), true)] {
            if name == word { return Other.value(value, turned: turned) ?? value }
            if !folder.isEmpty, !seen.contains(word) {
                if Other.value(value, turned: turned) != nil { _ = on(word) }
                else if seen.insert(word + ".same").inserted {
                    try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
                    FileManager.default.createFile(atPath: folder + "/" + word + ".same", contents: nil)
                }
            }
        }
        return value
    }
}
'''


def swap(file, old, new):
    text = open(file, encoding='utf-8').read()
    assert text.count(old) == 1, (file, old)
    open(file, 'w', encoding='utf-8').write(text.replace(old, new))


if args[0] == 'list':
    for t in every(): print(f"{t['file']}:{t['line']} {t['kind']}: {t['code']}")
    print(len(every()), 'switches')
elif args[0] == 'apply':
    todo, originals = every(), {f: open(f, encoding='utf-8').read() for f in FILES}
    json.dump([todo, originals], open(STATE, 'w'))
    write(todo, originals)
    open('App/Broken.swift', 'w').write('import Foundation\n' + SWITCH)
    open('App/Other.swift', 'w').write(open(HERE + '/other.swift').read().replace('static let sizes = true', 'static let sizes = false'))
    swap('UITests/Helpers.swift', 'app.launchEnvironment["SAMPLES"] = samples', '''app.launchEnvironment["SAMPLES"] = samples
        app.launchEnvironment["BROKEN"] = ProcessInfo.processInfo.environment["BROKEN"] ?? ""
        if let folder = ProcessInfo.processInfo.environment["REACHED"] { app.launchEnvironment["REACHED"] = folder + "/" + running }''')
    swap('UITests/Helpers.swift', 'static let folder =', 'nonisolated(unsafe) static var running = "testFromFirstOpenToFullSet"\n    static let folder =')
    swap('UITests/ExperienceTests.swift', 'override func setUp() {', 'override func setUp() {\n        Walk.running = String(name.split(separator: " ").last!.dropLast())\n        addTeardownBlock { Walk.running = "testFromFirstOpenToFullSet" }')
    print(len(todo), 'switches')
elif args[0] == 'drop':
    todo, originals = json.load(open(STATE))
    bad = {(f, int(n)) for f, n in re.findall(r'(App/[\w/]+\.swift):(\d+):\d+: error', open(args[1], errors='replace').read())}
    left = []
    for t in todo:
        # An error is reported where the expression begins, which can be a few lines above the switch.
        if any(f == t['file'] and (n == t['line'] or n <= t['line'] <= n + 1) for f, n in bad): print('no switch possible:', t['name'], file=sys.stderr)
        else: left.append(t)
    json.dump([left, originals], open(STATE, 'w'))
    write(left, originals)
    print(len(todo) - len(left))
elif args[0] in ('plan', 'first'):
    todo, _ = json.load(open(STATE))
    log = open(args[2], errors='replace').read() if args[0] == 'plan' else ''
    took = {n: float(s) for n, s in re.findall(r"Test Case '-\[([^\]]+)\]' passed \(([\d.]+) seconds\)", log)}
    limit = float(os.environ.get('SECONDS_EACH', '240'))
    rows = lambda f: dict(re.split(r' \| | ', l.strip(), maxsplit=1) for l in open(os.path.join(HERE, f)) if l.strip() and l[0] != '#')
    first, fine = rows('who_looks.txt'), rows('screens_no_difference.txt')
    for name in [n for n in [*first, *fine] if n not in {t['name'] for t in todo}]: print('no longer in the app:', name, file=sys.stderr)
    for t in todo:
        if t['name'] in fine: continue
        if args[0] == 'first':
            test = first.get(t['name'], '')
            print(t['name'], test and f"PoseStencilUITests/{'Walkthrough' if test == 'testFromFirstOpenToFullSet' else 'Experience'}Tests/{test}")
            continue
        tests, spent = [], 0
        for name in sorted((n for n in took if os.path.exists(f'{args[1]}/{n.split()[1]}/{t["name"]}')), key=lambda n: (n.split()[1] != first.get(t['name']), took[n])):
            if tests and spent + took[name] > limit: break
            tests.append(name.replace('.', '/').replace(' ', '/')); spent += took[name]
        # There was never another value to give, so there is nothing to notice.
        if not tests and glob.glob(f'{args[1]}/*/{glob.escape(t["name"])}.same'): continue
        print(t['name'], *tests)
