#!/usr/bin/env python3
"""Combine run_ppa.sh delays with supply-current energy for one VDD sweep point.

Energy per transition integrates -VDD * IT("/V0/PLUS") over one vector period,
from t - 0.1 ns to t + T - 0.1 ns for an input change at t (T = 10 ns gives the
Maestro expression integ(..., t - 0.1 ns, t + 9.9 ns)).

  sweep_analyze.py OUTDIR VDD        one sweep point -> summary.csv
  sweep_analyze.py --collect ROOT    table over all sweep points
"""
import csv, sys
from bisect import bisect_left, bisect_right
from pathlib import Path

NAMED = [(127, 127, -1, 127), (5, -4, -3, -8), (-92, 93, -92, 89),
         (69, -115, 69, -119), (125, -65, 125, -66)]


def load_wave(path):
    t, y = [], []
    with open(path) as f:
        for row in csv.DictReader(f):
            t.append(float(row['time_s'])); y.append(float(row['value']))
    return t, y


def integral(t, y, a, b):
    def at(x):
        k = bisect_left(t, x)
        if k <= 0: return y[0]
        if k >= len(t): return y[-1]
        return y[k-1] + (y[k]-y[k-1]) * (x-t[k-1]) / (t[k]-t[k-1])
    l, r = bisect_right(t, a), bisect_left(t, b)
    pts = [(a, at(a))] + list(zip(t[l:r], y[l:r])) + [(b, at(b))]
    return sum((t1-t0)*(y0+y1)/2 for (t0, y0), (t1, y1) in zip(pts, pts[1:]))


def one(out, vdd):
    out = Path(out); vdd = float(vdd)
    rows = list(csv.DictReader(open(out/'ppa_transitions.csv'))) if (out/'ppa_transitions.csv').exists() else []
    if not rows:
        print(f'VDD {vdd}: no delay results (see run_ppa.log)'); return
    wave = out/'wave_supply.csv'
    t = y = None
    if wave.exists() and wave.stat().st_size > 20:
        t, y = load_wave(wave)
    times = [float(l.split()[0]) for l in open(out/'input.vec') if l[:1].isdigit()]
    period = (times[1]-times[0])*1e-9 if len(times) > 1 else 10e-9
    res = []
    for r in rows:
        ts = float(r['time_ns'])*1e-9
        e = '' if t is None else -vdd*integral(t, y, ts-0.1e-9, ts+period-0.1e-9)*1e15
        key = (int(r['a0']), int(r['b0']), int(r['a1']), int(r['b1']))
        res.append(dict(vdd=vdd, a0=key[0], b0=key[1], a1=key[2], b1=key[3], input=r['input'], output=r['output'],
                        delay_ns=float(r['delay_ns']), energy_fJ=e, named=int(key in NAMED)))
    res.sort(key=lambda d: d['delay_ns'], reverse=True)
    with open(out/'summary.csv', 'w', newline='') as f:
        w = csv.DictWriter(f, fieldnames=list(res[0])); w.writeheader(); w.writerows(res)
    print(f'VDD = {vdd:g} V')
    for d in res:
        e = f"{d['energy_fJ']:.2f} fJ" if d['energy_fJ'] != '' else 'energy n/a'
        tag = '*' if d['named'] else ' '
        print(f"{tag} ({d['a0']},{d['b0']})->({d['a1']},{d['b1']}) {d['input']}->{d['output']}: {d['delay_ns']:.4f} ns, {e}")


def collect(root):
    root = Path(root); allrows = []
    for f in sorted(root.glob('*/summary.csv')):
        allrows += list(csv.DictReader(open(f)))
    if not allrows:
        print('no results'); return
    vdds = sorted({float(r['vdd']) for r in allrows}, reverse=True)
    print('Named transitions (delay ns / energy fJ):')
    for key in NAMED:
        line = f'({key[0]},{key[1]})->({key[2]},{key[3]}):'
        for v in vdds:
            m = [r for r in allrows if float(r['vdd']) == v and (int(r['a0']), int(r['b0']), int(r['a1']), int(r['b1'])) == key]
            if m:
                e = m[0]['energy_fJ']; e = f'{float(e):.1f}' if e else 'n/a'
                line += f'  {v:g}V {float(m[0]["delay_ns"]):.4f}/{e}'
        print(line)
    print('Slowest measured transition per VDD:')
    for v in vdds:
        m = max((r for r in allrows if float(r['vdd']) == v), key=lambda r: float(r['delay_ns']))
        e = m['energy_fJ']; e = f'{float(e):.1f} fJ' if e else 'n/a'
        print(f"  {v:g} V: ({m['a0']},{m['b0']})->({m['a1']},{m['b1']}) {m['input']}->{m['output']} {float(m['delay_ns']):.4f} ns, {e}")


if __name__ == '__main__':
    if sys.argv[1] == '--collect': collect(sys.argv[2])
    else: one(sys.argv[1], sys.argv[2])
