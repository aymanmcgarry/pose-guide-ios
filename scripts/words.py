"""Every text in the app is translated, and every translation keeps the same blanks for names and numbers."""
import glob, json, re, sys

HIDDEN = {'poses.json is missing or damaged', 'Photo.jpg', 'Photo.heic', 'Waiting', 'zh-Hant'}
FORMAT = re.compile(r'%(?:lld|@)')

def table(path):
    return {k.replace('\\"', '"'): v.replace('\\"', '"')
            for k, v in re.findall(r'^"((?:[^"\\]|\\.)*)" = "((?:[^"\\]|\\.)*)";$', open(path, encoding='utf-8').read(), re.M)}

def shown():
    """Words in the code, with every blank written as %."""
    out = set()
    for path in glob.glob('App/**/*.swift', recursive=True):
        if path.endswith(('SimulatorOnly.swift', 'SVGPath.swift')): continue
        for line in open(path, encoding='utf-8'):
            if line.strip().startswith('//'): continue
            for text in re.findall(r'"((?:[^"\\]|\\\((?:[^()"]|\([^()]*\))*\)|\\.)*)"', line):
                blank = re.sub(r'\\\((?:[^()]|\([^()]*\))*\)', '%', text)
                if re.search(r'[A-Z][a-z]+|% [a-z]|^[a-z]+ [a-z]+$', blank) and not re.search(r'https?:|PSArchivo|Alexandria|Hiragino|SDGothic|PingFang|^[a-z]+[A-Z]|^--|MACH', blank):
                    out.add(blank)
    return out - HIDDEN

SETS = [json.load(open(f)) for f in glob.glob('next-poses/*.json')] + (json.load(open('App/Resources/added.json')) if glob.glob('App/Resources/added.json') else [])
poses = json.load(open('App/Resources/poses.json')) + [p for m in SETS for p in m['poses']]
need = shown() | {p['title'] for p in poses} | {m['theme'] for m in SETS}
wrong = 0
for path in sorted(glob.glob('Translations/*.lproj/Localizable.strings')):
    words = table(path)
    have = {FORMAT.sub('%', k) for k in words}
    problems = [f'not translated: {t}' for t in sorted(need - have)]
    problems += [f'blanks differ: {k}' for k, v in words.items() if FORMAT.findall(k) != FORMAT.findall(v)]
    problems += [f'empty: {k}' for k, v in words.items() if not v.strip()]
    print(path.split('/')[1], len(words), 'texts', *problems, sep='\n  ' if problems else ' ')
    wrong += len(problems)
sys.exit(1 if wrong else 0)
