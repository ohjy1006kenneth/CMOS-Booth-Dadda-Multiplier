#!/usr/bin/env python3
"""Output settling time per transition, including glitches on outputs that end unchanged.

run_ppa.sh measures delay to the last 50% crossing of the outputs whose value
changes. An output whose final value equals its initial value can still glitch
(cross 50% VDD and come back). This script reads the 32 exported waveforms of
every run_ppa result made by vdd_sweep.sh and reports, per transition:

  delay_changed_ns  last 50% crossing of a changed output (same as run_ppa)
  settle_ns         last 50% crossing of ANY output (glitches included)

Both are measured from the first 50% crossing of a switching input.
Results go to report/sweep/<tag>/settle.csv and a table to report/sweep/settle_table.txt.

Usage:  python3 MULT8_TB/settle_check.py
"""
import csv, re
from pathlib import Path

TB = Path(__file__).resolve().parent
ROOT = TB.parent
OUTROOT = ROOT / 'report' / 'sweep'
NAMES_IN = [f'{p}{i}' for p in 'ab' for i in range(8)]
NAMES_OUT = [f'p{i}' for i in range(16)]


def load(path):
    t, y = [], []
    with open(path) as f:
        r = csv.reader(f); next(r)
        for row in r:
            t.append(float(row[0])); y.append(float(row[1]))
    return t, y


def crossings(w, a, b, th):
    t, y = w; out = []
    for i in range(1, len(t)):
        if t[i] <= a or t[i - 1] >= b: continue
        if (y[i - 1] - th) * (y[i] - th) < 0:
            out.append(t[i - 1] + (th - y[i - 1]) * (t[i] - t[i - 1]) / (y[i] - y[i - 1]))
    return out


def parse_vec(path):
    rows, names, vdd = [], None, None
    for line in open(path):
        f = line.split()
        if not f: continue
        if f[0] == 'vname': names = f[1:]
        elif f[0] == 'vih': vdd = float(f[1])
        elif re.match(r'^\d', f[0]):
            rows.append((float(f[0]) * 1e-9, dict(zip(names, map(int, f[1:])))))
    return rows, vdd


def operand(bits, p):
    n = sum(bits[f'{p}{i}'] << i for i in range(8)); return n - 256 if n > 127 else n


def tag_of(src):
    m = re.search(r'vdd_sweep/([A-Za-z]+_[0-9.]+)/', src)
    return m.group(1) if m else None


latest = {}
for d in sorted((TB / 'results').glob('ppa_*')):
    s = d / 'source.txt'
    if not s.exists() or not (d / 'waves' / 'p15.csv').exists(): continue
    tag = tag_of(s.read_text())
    if tag: latest[tag] = d          # sorted by timestamp, so the newest run wins

lines = []
for tag, d in sorted(latest.items()):
    rows, vdd = parse_vec(d / 'input.vec')
    th = vdd / 2; dt = rows[1][0] - rows[0][0]; g = 0.1e-9
    W = {n: load(d / 'waves' / f'{n}.csv') for n in NAMES_IN + NAMES_OUT}
    res = []
    for k in range(1, len(rows)):
        t, new = rows[k]; old = rows[k - 1][1]
        a, b = t - g, t + dt - g
        ch_in = [n for n in NAMES_IN if old[n] != new[n]]
        if not ch_in: continue
        cs = [crossings(W[n], a, b, th) for n in ch_in]
        starts = [c[0] for c in cs if c]
        if not starts: continue
        t0 = min(starts)
        last_changed = (0, ''); last_any = (0, '')
        for n in NAMES_OUT:
            c = crossings(W[n], a, b, th)
            if not c: continue
            x = (c[-1] - t0, n)
            last_any = max(last_any, x)
            if old[n] != new[n]: last_changed = max(last_changed, x)
        res.append(dict(tag=tag, vdd=vdd, a0=operand(old, 'a'), b0=operand(old, 'b'), a1=operand(new, 'a'), b1=operand(new, 'b'),
                        delay_changed_ns=round(last_changed[0] * 1e9, 4), out_changed=last_changed[1],
                        settle_ns=round(last_any[0] * 1e9, 4), out_settle=last_any[1]))
    res.sort(key=lambda r: -r['settle_ns'])
    od = OUTROOT / tag; od.mkdir(parents=True, exist_ok=True)
    with open(od / 'settle.csv', 'w', newline='') as f:
        w = csv.DictWriter(f, fieldnames=list(res[0])); w.writeheader(); w.writerows(res)
    md = max(res, key=lambda r: r['delay_changed_ns']); ms = res[0]
    lines.append(f"{tag}: delay(changed) {md['delay_changed_ns']:.4f} ns ({md['a0']},{md['b0']})->({md['a1']},{md['b1']}) {md['out_changed']}"
                 f" | settle(any) {ms['settle_ns']:.4f} ns ({ms['a0']},{ms['b0']})->({ms['a1']},{ms['b1']}) {ms['out_settle']}   [{d.name}]")
(OUTROOT / 'settle_table.txt').write_text('\n'.join(lines) + '\n')
print('\n'.join(lines))
