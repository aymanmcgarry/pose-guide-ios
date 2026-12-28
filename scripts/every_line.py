"""Breaks every line of the app's rules, one small change at a time, and lists the changes that no test notices.

every_line.py [-j 8] [--only Store.swift ...] [--list] [--values] [--like=<words>]

Nothing is chosen by hand: every line of every file that linux/App links to is used. Needs Swift (Linux or Mac), no simulator.
SWIFT_ROOT=<folder> uses the Swift for Linux that was unpacked there (the official Docker image).
A change that makes no difference is written in scripts/makes_no_difference.txt with the reason, so the list can end at zero.
"""
import glob, os, re, shutil, subprocess, sys, tempfile, threading, time
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FILES = sorted(os.path.basename(f) for f in glob.glob(ROOT + '/linux/App/*.swift') if os.path.islink(f))
FIRST = {'Store.swift': 'StoreTests', 'AppModel.swift': 'ModelTests', 'Camera.swift': 'ModelTests', 'Access.swift': 'ModelTests', 'PhotoSaver.swift': 'ModelTests', 'Says.swift': 'ModelTests'}
SUITES = ['ModelTests', 'FileTests', 'StoreTests']
SWAPS = [('&&', '||'), ('||', '&&'), ('==', '!='), ('!=', '=='), ('>=', '<'), ('<=', '>'), ('>', '<='), ('<', '>='), ('+', '-'), ('-', '+'), ('*', '/'), ('/', '*'), ('%', '/'), ('+=', '-=')]

# Leaves a note saying whether there was another value to give.
OF = '''
extension Other {
    nonisolated(unsafe) private static var noted: Set<String> = []
    static func of<T>(_ value: T, turned: Bool = false) -> T {
        let new = Other.value(value, turned: turned), word = new == nil ? "same" : "changed"
        if noted.insert(word).inserted { FileManager.default.createFile(atPath: ProcessInfo.processInfo.environment["HOME"]! + "/" + word, contents: nil) }
        return new ?? value
    }
}
'''


def masked(text):
    """The code with every text, comment and debug part blanked out, at the same places."""
    out = re.sub(r'//[^\n]*', lambda m: ' ' * len(m[0]), re.sub(r'https?://', 'https:##', text))
    out = re.sub(r'"(?:[^"\\\n]|\\.)*"', lambda m: '"' + '~' * (len(m[0]) - 2) + '"', out)
    # What the iPhone in the shop does: no test code, no simulator.
    keep, stack = [], []
    for line in out.split('\n'):
        s = line.strip()
        if s.startswith('#if'):
            on = not ('DEBUG' in s or s == '#if targetEnvironment(simulator)')
            stack.append(on); keep.append(' ' * len(line)); continue
        if s.startswith('#else'): stack[-1] = not stack[-1]; keep.append(' ' * len(line)); continue
        if s.startswith('#endif'): stack.pop(); keep.append(' ' * len(line)); continue
        keep.append(line if all(stack) else ' ' * len(line))
    return '\n'.join(keep)


def values(text, code):
    """(start, end) of every value that is handed on: to a function, a text, a list, a name. Not yes and no, and not a plain number or word."""
    # What stands inside a text, as in "Hearts, \\(count)", counts too.
    code = list(code)
    for m in re.finditer(r'\\\((?=[a-z$])', text):
        end = closing(text, m.end() - 1)
        if code[m.start()] == '~': code[m.end() - 1:end + 1] = text[m.end() - 1:end + 1]
    code = ''.join(code)
    word = r'(?:\$\d|[a-z]\w*)'
    out = []
    for m in re.finditer(r'(?:(?<=[(\[])|(?<=, )|(?<=: )|(?<= = )|(?<=\?\? )|(?<=return )|(?<= in )|(?<=\{ )|(?<=\? )|(?<=[-+*/] ))(?!(?:true|false|nil|self|if|let|var|case|return|guard|switch|await|try|throw|for|while|some|any|in|set|didSet|defaults\.set)\b)' + word, code):
        at = m.end()
        while at < len(code):
            if code[at] in '([': at = closing(code, at) + 1
            elif re.match(r'[?!]?\.\w', code[at:at + 3]): at += re.match(r'[?!]?\.\w+', code[at:])[0].__len__()
            elif re.match(r' \{ [^{}\n]* \}', code[at:]) and code[at - 1] != ')' and re.search(r'\.(?:map|filter|flatMap|compactMap)$', code[m.start():at]): at += re.match(r' \{ [^{}\n]* \}', code[at:]).end()
            else: break
        line = code[code.rfind('\n', 0, m.start()) + 1:m.start()]
        if re.match(r'\s*(?:enum .*\{ )?case [\w, ]+$', line): continue
        if re.match(r'\)|\]|,|\n| \?\? | \}| : | \{| else|;| [-+*/] ', code[at:at + 6]) and '\n' not in code[m.start():at] and not re.match(r' [-+*/%]?= ', code[at:at + 4]):
            if code[at:at + 5] == ') in ' or line.endswith('.onChange(of: '): continue
            # The list itself, before it is counted or turned.
            whole = re.fullmatch(r'(.+?)(?:\.(?:enumerated|reversed)\(\))+', code[m.start():at])
            out.append((m.start(), m.start() + len(whole[1]) if whole else at))
    return out


def closing(code, at):
    depth = 0
    for i in range(at, len(code)):
        if code[i] in '({[': depth += 1
        elif code[i] in ')}]':
            depth -= 1
            if depth == 0: return i
    return len(code)


def split(code, start, end, mark):
    """The parts of code[start:end] between marks that are not inside brackets."""
    parts, depth, at = [], 0, start
    for i in range(start, end):
        if code[i] in '({[': depth += 1
        elif code[i] in ')}]': depth -= 1
        elif depth == 0 and code.startswith(mark, i): parts.append((at, i)); at = i + len(mark)
    return parts + [(at, end)]


def changes(name):
    text = open(f'{ROOT}/App/Core/{name}', encoding='utf-8').read()
    code, found = masked(text), {}
    def add(start, end, new):
        if text[start:end] != new: found.setdefault((start, end, new), None)
    # 1. Leave out every statement: a whole line, or what stands between two brackets or semicolons.
    for m in re.finditer(r'(?:^|(?<=[{;]))[ \t]*((?:(?:_ = )?(?:try[?]? )?(?:await )?[\w.$?!\[\]]+(?:\([^\n]*?\))?(?:\.\w+)*(?: \{[^\n]*\})?(?: [-+]?= [^\n;]+?)?))[ \t]*(?=$|;| ?\})', code, re.M):
        part = m[1]
        if re.match(r'(case|return|break|continue|default|else|import|let|var|func|init|struct|enum|final|static|private|do|\.\w+$|\w+$|"|[A-Z]\w*\.\w+$)\b', part) and not part.endswith(')'): continue
        if '(' in part or '=' in part:
            end = m.start(1) + len(part)
            # A statement can go on over several lines.
            a, b = part.count('(') + part.count('{') + part.count('['), part.count(')') + part.count('}') + part.count(']')
            if a == b: add(m.start(1), end, '')
    for m in re.finditer(r'^[ \t]*((?:self\.)?\w+(?:\.\w+)*(?: = |\()[^\n]*[\[({])[ \t]*(?:\w+ in|\[[^\]]*\] \w* ?in)?[ \t]*$', code, re.M):
        opener = max(m[1].rfind(c) for c in '({[')
        end = closing(code, m.start(1) + opener) + 1
        while end < len(code) and code[end] == ')': end += 1
        if not re.match(r'(if|guard|for|while|switch|func|init|struct|enum|case|return|var|let|do)\b', m[1]): add(m.start(1), end, '')
    for m in re.finditer(r'\{ ([^{}\n]+) \}', code):
        for x, y in split(code, m.start(1), m.end(1), '; '):
            if re.search(r'\(| [-+]?= ', code[x:y]) and ' in ' not in code[x:y]: add(x, y, '')
    # 2. Every part of every condition: always true, always false.
    for m in re.finditer(r'\b(if|guard|while)\b ', code):
        depth, end = 0, m.end()
        while end < len(code):
            c = code[end]
            if c in '([': depth += 1
            elif c in ')]': depth -= 1
            elif c == '{':
                before = code[m.end():end]
                if depth == 0 and (m[1] != 'guard' or before.rstrip().endswith('else')): break
                end = closing(code, end)
            end += 1
        if m[1] == 'guard': end = m.end() + code[m.end():end].rstrip().rfind('else')
        for a, b in split(code, m.end(), end, ','):
            piece = code[a:b]
            a, b = a + len(piece) - len(piece.lstrip()), b - (len(piece) - len(piece.rstrip()))
            if re.match(r'(let|var|case)\b', code[a:b]):
                if ' else' not in code[a:b] and re.match(r'let \w+$', code[a:b]) is None: pass
                continue
            add(a, b, 'true'); add(a, b, 'false')
            for sign in ('&&', '||'):
                parts = split(code, a, b, sign)
                if len(parts) > 1:
                    for x, y in parts: add(x, y, ' true '); add(x, y, ' false ')
    # 3. Filters: `where` conditions and closures that answer yes or no.
    for m in re.finditer(r'\bwhere ([^\n{:]+?)(?= ?[{:])', code): add(m.start(1), m.end(1), 'true'); add(m.start(1), m.end(1), 'false')
    for m in re.finditer(r'\b(?:filter|contains|allSatisfy|removeAll|firstIndex|first)(?:\(where: )? ?\{ ', code):
        end = closing(code, code.index('{', m.start()))
        add(m.end(), end, '_ = $0; return true '); add(m.end(), end, '_ = $0; return false ')
        for sign in ('&&', '||'):
            parts = split(code, m.end(), end, sign)
            if len(parts) > 1:
                for x, y in parts: add(x, y, ' true '); add(x, y, ' false ')
    for m in re.finditer(r'\{ ([^{}\n;]*(?:&&|\|\|)[^{}\n;]*) \}', code):
        for sign in ('&&', '||'):
            parts = split(code, m.start(1), m.end(1), sign)
            if len(parts) > 1:
                for x, y in parts: add(x, y, ' true '); add(x, y, ' false ')
    # 4. Signs, numbers, yes and no, the two sides of a choice.
    for m in re.finditer(r'(?<= )(&&|\|\||==|!=|>=|<=|>|<|\+=|\+|-|\*|/|%)(?= )', code):
        for a, b in SWAPS:
            if m[1] == a: add(m.start(1), m.end(1), b)
    for m in re.finditer(r'(?<![\w.$#])(\d+(?:\.\d+)?)(?![\w.]*\w)', code):
        n = m[1]
        add(m.start(1), m.end(1), str(int(n) + 1) if '.' not in n else str(round(float(n) * 1.3, 6)))
        if n not in ('0', '0.0'): add(m.start(1), m.end(1), '0')
    for m in re.finditer(r'\b(true|false)\b', code): add(m.start(1), m.end(1), 'false' if m[1] == 'true' else 'true')
    for m in re.finditer(r'(?<=[ ({\[])!(?=[\w$(])', code): add(m.start(), m.end(), '')
    for m in re.finditer(r' \? ', code):
        at, depth = m.end(), 0
        while at < len(code) and not (depth == 0 and code.startswith(' : ', at)) and not (depth == 0 and code.startswith('\n', at) and ':' not in code[at:at + 60]):
            depth += (code[at] in '([{') - (code[at] in ')]}')
            if depth < 0: break
            at += 1
        if code.startswith(' : ', at) or ': ' in code[at:at + 60]:
            if not code.startswith(' : ', at): continue
            b0 = at + 3; b1, depth = b0, 0
            while b1 < len(code) and code[b1] != '\n':
                if code[b1] in '([{': depth += 1
                elif code[b1] in ')]}':
                    if depth == 0: break
                    depth -= 1
                elif code[b1] == ',' and depth == 0: break
                b1 += 1
            yes, no = text[m.end():at], text[b0:b1].rstrip()
            add(m.end(), b0 + len(no), f'{yes} : {yes}'); add(m.end(), b0 + len(no), f'{no} : {no}')
    # 5. What stands behind ??, and min and max.
    for m in re.finditer(r' \?\? ', code):
        pass
    for m in re.finditer(r'\b(min|max)\(', code): add(m.start(1), m.end(1), 'max' if m[1] == 'min' else 'min')
    # 6. Which answer goes with which case.
    for m in re.finditer(r'^[ \t]*(?:case [^\n:]+|default): (?!break)([^\n]+)$', code, re.M):
        nexts = re.search(r'\n[ \t]*(?:case [^\n:]+|default): ([^\n]+)', code[m.end():m.end() + 200])
        if nexts:
            start = m.end() + nexts.start(1)
            add(m.start(1), m.end(1), text[start:start + len(nexts[1])])
    # 7. Every word that is shown or used as a name.
    for m in re.finditer(r'"~+"', code):
        if '\\(' not in text[m.start():m.end()]: add(m.start(), m.end(), '"other"')
    # 8. Every value that is handed on: another one of the same kind. The type decides which, while the test runs (other.swift).
    for a, b in values(text, code):
        for turned in ('', ', turned: true') if re.search(r'(?i)poses|own|row|cards|sets|hearts|loved|all\b|outlines|files|found|loops|starts|bytes|points', text[a:b]) else ('',): add(a, b, f'Other.of({text[a:b]}{turned})')
    return text, code, sorted(found)


def known():
    path = ROOT + '/scripts/makes_no_difference.txt'
    if not os.path.exists(path): return {}
    rows = [line.rstrip('\n').split(' | ') for line in open(path, encoding='utf-8') if line.strip() and not line.startswith('#')]
    return {tuple(r[:3]): r[3] for r in rows}


def name_of(file, text, change):
    """How a change is written down: the file, its line as it is, and the line as it becomes. Line numbers would move."""
    start, end, new = change
    a, b = text.rfind('\n', 0, start) + 1, text.find('\n', end)
    flat = lambda s: re.sub(r'\s+', ' ', s).strip().replace(' | ', ' ¦ ')
    return file, flat(text[a:b]), flat(text[a:start] + new + text[end:b]) or '(left out)'


def main():
    args = sys.argv[1:]
    jobs = int(args[args.index('-j') + 1]) if '-j' in args else 8
    only = [a for a in args if a.endswith('.swift')] or FILES
    todo = []
    for file in only:
        text, _, found = changes(file)
        todo += [(file, text, c) for c in found]
    if '--values' in args: todo = [t for t in todo if t[2][2].startswith('Other.of(')]
    # --like=<words>: only the changes that look like this.
    for like in [a[7:] for a in args if a.startswith('--like=')]: todo = [t for t in todo if re.search(like, ' | '.join(name_of(*t)))]
    if '--list' in args:
        for file, text, c in todo: print(' | '.join(name_of(file, text, c)))
        return print(len(todo), 'changes')
    if '--values' in args: todo = [t for t in todo if t[2][2].startswith('Other.of(')]
    skip, free, lock, count = known(), [], threading.Lock(), dict(noticed=0, impossible=0, missed=0, known=0, unsure=0)
    root = os.environ.get('SWIFT_ROOT', '')
    base = tempfile.mkdtemp(prefix='lines-', dir=root + '/tmp' if root else None)
    inside = lambda path: path.removeprefix(root)
    call = lambda folder, *words: (['chroot', root] if root else []) + ['env', 'HOME=' + inside(folder), *words]
    building = threading.Semaphore(max(1, os.cpu_count() or 4))

    def run(folder, suites):
        exe = glob.glob(folder + '/build/debug/*.xctest')[0]
        for suite in suites:
            p = subprocess.Popen(call(folder, inside(exe), 'RuleTests.' + suite), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace')
            late = threading.Event()
            timer = threading.Timer(120, lambda: (late.set(), p.kill())); timer.start()
            bad = None
            for line in p.stdout:
                if ' error: ' in line: bad = line.split(' error: ')[1].strip()[:140]; p.kill(); break
            p.wait(); timer.cancel()
            if not bad and p.returncode == -9 and not late.is_set(): return 'killed'
            if bad or p.returncode: return bad or f'stopped ({p.returncode})'

    def setup(i):
        folder = f'{base}/{i}'
        os.makedirs(folder + '/App')
        shutil.copytree(ROOT + '/App/Core', folder + '/App/Core'); shutil.copytree(ROOT + '/App/Resources', folder + '/App/Resources')
        shutil.copytree(ROOT + '/linux', folder + '/linux', symlinks=True, ignore=shutil.ignore_patterns('.build'))
        shutil.copy(HERE + '/other.swift', folder + '/linux/App/Other.swift')
        open(folder + '/linux/App/Other.swift', 'a').write(OF)
        with building: p = build(folder)
        if p.returncode: sys.exit(p.stdout[-3000:])
        return folder

    def build(folder):
        return subprocess.run(call(folder, 'swift', 'build', '--build-tests', '--package-path', inside(folder) + '/linux', '--scratch-path', inside(folder) + '/build', '-j', '2'), capture_output=True, text=True)

    with ThreadPoolExecutor(jobs) as pool: free += pool.map(setup, range(jobs))
    whole = run(free[0], SUITES)
    if whole: sys.exit('A TEST FAILS WITHOUT ANY CHANGE: ' + whole)
    print(len(todo), 'changes, all tests pass without them', flush=True)

    def one(job):
        file, text, change = job
        name = name_of(*job)
        if name in skip:
            with lock: count['known'] += 1; used.add(name)
            return
        with lock: folder = free.pop()
        path = f'{folder}/App/Core/{file}'
        start, end, new = change
        try:
            for word in ('same', 'changed'):
                if os.path.exists(f'{folder}/{word}'): os.remove(f'{folder}/{word}')
            open(path, 'w', encoding='utf-8').write(text[:start] + new + text[end:])
            with building: made = build(folder)
            # Only what the compiler refuses is impossible. A build that was stopped, for example without memory, proves nothing.
            if made.returncode and 'error:' not in made.stdout + made.stderr: sys.stderr.write('A BUILD WAS STOPPED: ' + ' | '.join(name) + '\n'); result, note = 'unsure', ''
            elif made.returncode: result, note = 'impossible', ''
            else:
                first = FIRST.get(file, 'FileTests')
                note = run(folder, [first] + [s for s in SUITES if s != first])
                result = 'unsure' if note == 'killed' else 'noticed' if note else 'missed'
                # There was no other value of this kind to give.
                if result == 'missed' and os.path.exists(folder + '/same') and not os.path.exists(folder + '/changed'): result = 'impossible'
                if result == 'unsure': sys.stderr.write('A TEST WAS STOPPED: ' + ' | '.join(name) + '\n')
        finally:
            open(path, 'w', encoding='utf-8').write(text)
            with lock: free.append(folder)
        with lock:
            count[result] += 1
            if result == 'missed': print('NOT NOTICED: ' + ' | '.join(name), flush=True)
            if sum(count.values()) % 50 == 0: print(time.strftime('%H:%M'), count, flush=True)

    used = set()
    with ThreadPoolExecutor(jobs) as pool: list(pool.map(one, todo))
    if only == FILES and not any(a.startswith(('--values', '--like')) for a in args):
        for name in skip.keys() - used: print('NO LONGER IN THE APP, take it out of makes_no_difference.txt: ' + ' | '.join(name)); count['missed'] += 1
    print(count)
    shutil.rmtree(base, ignore_errors=True)
    sys.exit(1 if count['missed'] or count['unsure'] else 0)


if __name__ == '__main__': main()
