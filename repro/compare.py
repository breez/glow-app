"""List what differs between two Android packages, by content, ignoring signatures.

Usage: compare.py OFFICIAL REBUILT
The log is public, so long tokens (keys, certificates) are never printed.
"""
import hashlib, re, shutil, subprocess, sys, tempfile, zipfile
from collections import defaultdict
from pathlib import Path

SIGNATURE = re.compile(r'META-INF/([^/]+\.(SF|RSA|DSA|EC)|MANIFEST\.MF)$')
HASHED = re.compile(r'-([A-Za-z0-9_-]{8})\.(js|css|wasm|woff2|svg|png)$')
TEXT = re.compile(r'\.(js|css|html|json|txt|xml|properties|textproto|version|webmanifest)$')
LONG = re.compile(r'[A-Za-z0-9+/_=-]{24,}')
MAX_LINES = 40


def redact(s):
    return LONG.sub(lambda m: f'<{len(m[0])} chars>', s)


def load(path):
    with zipfile.ZipFile(path) as z:
        return {n: z.read(n) for n in z.namelist() if not n.endswith('/') and not SIGNATURE.search(n)}


def web_hashes(files):
    return sorted({m[1] for n in files if 'assets/public/' in n and (m := HASHED.search(n))}, key=len, reverse=True)


def run(*cmd):
    if not shutil.which(cmd[0]):
        return ''
    return subprocess.run(cmd, capture_output=True, text=True, errors='replace').stdout


def show_diff(a, b, tmp):
    (tmp / 'a').write_text(a, errors='replace'); (tmp / 'b').write_text(b, errors='replace')
    lines = [l for l in run('diff', str(tmp / 'a'), str(tmp / 'b')).splitlines() if l[:1] in '<>']
    print(f'      {len(lines)} differing lines')
    for l in lines[:MAX_LINES]:
        print('      ' + redact(l)[:220])


def sections(data, tmp):
    f = tmp / 'lib.so'; f.write_bytes(data)
    out = {}
    for m in re.finditer(r'^\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+[0-9a-f]+\s+([0-9a-f]+)\s+([0-9a-f]+)', run('readelf', '-SW', str(f)), re.M):
        off, size = int(m[3], 16), int(m[4], 16)
        out[m[1]] = (size, hashlib.sha256(b'' if m[2] == 'NOBITS' else data[off:off + size]).hexdigest()[:12])
    return out, set(run('strings', '-n', '8', str(f)).splitlines())


def show_so(a, b, tmp):
    (sa, ta), (sb, tb) = sections(a, tmp), sections(b, tmp)
    for n in sorted(sa.keys() | sb.keys()):
        if sa.get(n) != sb.get(n):
            print(f'      section {n}: {sa.get(n)} vs {sb.get(n)}')
    for label, only in (('official', ta - tb), ('rebuilt', tb - ta)):
        print(f'      {len(only)} strings only in {label}')
        for s in sorted(only, key=lambda s: (('/' not in s), s))[:12]:
            print('        ' + redact(s)[:200])


def show_dex(a, b, tmp):
    dumps = []
    for d in (a, b):
        f = tmp / 'c.dex'; f.write_bytes(d)
        dumps.append(re.sub(r'(^[0-9a-f]{6}: |\|\[?[0-9a-f]{6}\]?|0x[0-9a-f]+|Opened .*)', '', run('dexdump', '-d', str(f)), flags=re.M))
    if not dumps[0]:
        print('      dexdump not available'); return
    show_diff(*dumps, tmp)


def compare(official, rebuilt):
    a, b = load(official), load(rebuilt)
    ha, hb = web_hashes(a), web_hashes(b)
    key = lambda n: HASHED.sub(r'-HASH.\2', n) if 'assets/public/' in n else n
    ga, gb = defaultdict(list), defaultdict(list)
    for n in a: ga[key(n)].append(n)
    for n in b: gb[key(n)].append(n)

    def clean(data, hashes):
        for h in hashes:
            data = data.replace(b'-' + h.encode() + b'.', b'-HASH.')
        return data

    same, renamed, differ, only_a, only_b = 0, [], [], [], []
    for k in sorted(ga.keys() | gb.keys()):
        na, nb = ga.get(k, []), gb.get(k, [])
        pool = list(nb)
        for n in list(na):
            if n in pool and a[n] == b[n]:
                same += 1; na.remove(n); pool.remove(n)
        for n in list(na):
            hit = next((m for m in pool if clean(a[n], ha) == clean(b[m], hb)), None)
            if hit:
                renamed.append(n); na.remove(n); pool.remove(hit)
        while na and pool:
            differ.append((na.pop(0), pool.pop(0)))
        only_a += na; only_b += pool

    print(f'official {len(a)} files, rebuilt {len(b)} files, signatures left out')
    print(f'identical: {same}')
    print(f'same apart from file name hashes: {len(renamed)}')
    print(f'only in official: {len(only_a)}')
    for n in only_a[:60]: print(f'   {n} ({len(a[n])} bytes)')
    print(f'only in rebuilt: {len(only_b)}')
    for n in only_b[:60]: print(f'   {n} ({len(b[n])} bytes)')
    print(f'different: {len(differ)}')
    with tempfile.TemporaryDirectory() as t:
        tmp = Path(t)
        for n, m in differ:
            da, db = a[n], b[m]
            print(f'   {n}: {len(da)} vs {len(db)} bytes')
            if n.endswith('.so'):
                show_so(da, db, tmp)
            elif n.endswith('.dex'):
                show_dex(da, db, tmp)
            elif TEXT.search(n) and b'\0' not in da:
                split = lambda d, h: re.sub(r'([;{}(),])', r'\1\n', clean(d, h).decode('utf-8', 'replace'))
                show_diff(split(da, ha), split(db, hb), tmp)
            elif n.endswith(('.pb', '.arsc', '.xml', '.prof', '.profm', '.sym', '.map')) or len(da) < 4096:
                at = [i for i, (x, y) in enumerate(zip(da, db)) if x != y]
                print(f'      {len(at)} bytes differ, first at {at[:5]}')


if __name__ == '__main__':
    compare(sys.argv[1], sys.argv[2])
