#!/usr/bin/env python3
"""Generate one Spectre input.vec for MULT8. Does not run Spectre."""
import argparse
import math
from pathlib import Path

VALUES = [-128, -127, -86, -64, -32, -3, -2, -1,
          0, 1, 2, 3, 31, 63, 85, 127]
# Quick B set covers every feasible Booth triplet at each encoder row.
QUICK_B = [-128, -127, -86, -74, -56, -32, -3, -1,
           0, 1, 2, 3, 31, 63, 85, 127]
BASES = [(127, 127), (-128, -128), (127, -128), (-128, 127),
         (-1, -1), (85, -86), (-86, 85), (63, -85)]
DIRECTED = [((0, 0), (127, 127)), ((0, 0), (-128, -128)),
            ((0, 0), (-1, -1)), ((127, 127), (-128, -128)),
            ((127, -128), (-128, 127)), ((85, -86), (-86, 85)),
            ((-1, -1), (127, 127)), ((127, 0), (127, -1)),
            ((0, 127), (-1, 127)), ((63, 63), (64, 64))]


def signed8(n):
    n &= 255
    return n if n < 128 else n - 256


def bits(n, width):
    return format(n & ((1 << width) - 1), f"0{width}b")


def append(rows, a, b):
    assert -128 <= a <= 127 and -128 <= b <= 127
    if not rows or rows[-1] != (a, b):
        rows.append((a, b))


def timing_rows(rows):
    for a, b in BASES:
        append(rows, a, b)
        for bit in range(8):
            append(rows, signed8(a ^ (1 << bit)), b)
            append(rows, a, b)
            append(rows, a, signed8(b ^ (1 << bit)))
            append(rows, a, b)
    for start, end in DIRECTED:
        append(rows, *start)
        append(rows, *end)
        append(rows, *start)


def generate(mode, transitions):
    rows = []
    if mode == 'full':
        for a in VALUES:
            for b in range(-128, 128):
                append(rows, a, b)
        timing_rows(rows)
    elif mode == 'quick':
        for a in VALUES:
            for b in QUICK_B:
                append(rows, a, b)
    elif mode == 'timing':
        # Preserve the exact predecessor of the full-mode timing section.
        append(rows, VALUES[-1], 127)
        timing_rows(rows)
    elif mode == 'worst':
        # Explicit measured candidate(s); no guessed worst-case default.
        pass
    for a0, b0, a1, b1 in transitions:
        append(rows, a0, b0)
        append(rows, a1, b1)
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--mode', choices=['full', 'quick', 'timing', 'worst'],
                        default='full')
    parser.add_argument('--vdd', type=float, default=1.1)
    parser.add_argument('--interval-ns', type=int, default=10)
    parser.add_argument('--transition', type=int, nargs=4, action='append',
                        metavar=('A0', 'B0', 'A1', 'B1'), default=[],
                        help='Append a directed transition; repeat as needed.')
    args = parser.parse_args()
    if not math.isfinite(args.vdd) or args.vdd <= 0:
        parser.error('VDD must be positive and finite.')
    if args.interval_ns < 10:
        parser.error('Use an interval of at least 10 ns.')
    if args.mode == 'worst' and not args.transition:
        parser.error('worst mode requires --transition A0 B0 A1 B1.')
    if args.transition and args.mode not in ('timing', 'worst'):
        parser.error('--transition is supported in timing and worst modes.')
    for a0, b0, a1, b1 in args.transition:
        if not all(-128 <= x <= 127 for x in (a0, b0, a1, b1)):
            parser.error('All operands must be signed 8-bit integers.')
        if (a0, b0) == (a1, b1):
            parser.error('Initial and final operands must differ.')
        if args.mode == 'worst' and a0 * b0 == a1 * b1:
            parser.error('For propagation delay, select a transition with a changed product.')

    rows = generate(args.mode, args.transition)
    interval = args.interval_ns
    start = interval / 2
    end = interval - 1
    names = ([f'a{i}' for i in range(7, -1, -1)]
             + [f'b{i}' for i in range(7, -1, -1)]
             + [f'p{i}' for i in range(15, -1, -1)])
    output = Path(__file__).resolve().with_name('input.vec')
    # Only replace input.vec after every row has been constructed.
    lines = ['radix ' + ' '.join(['1'] * 32),
             'vname ' + ' '.join(names),
             'io ' + ' '.join(['i'] * 16 + ['o'] * 16), '',
             'tunit ns', f'vih {args.vdd:g}', 'vil 0.0',
             f'voh {0.8 * args.vdd:g}', f'vol {0.2 * args.vdd:g}',
             'slope 0.05', '', f'chk_window -{start:g} {end:g} 1', '']
    for i, (a, b) in enumerate(rows):
        data = bits(a, 8) + bits(b, 8) + bits(a * b, 16)
        assert len(data) == 32
        lines.append(f'{i * interval} ' + ' '.join(data))
    output.write_text('\n'.join(lines) + '\n')
    print(f'Generated: {output}')
    print(f'Mode: {args.mode}; VDD: {args.vdd:g} V')
    print(f'Total vectors: {len(rows)}')
    print(f'Unique operand combinations: {len(set(rows))}')
    print(f'Expected output bit checks: {16 * len(rows)}')
    print(f'Check window: {start:g}–{end:g} ns after each vector')
    print(f'ADE stop time: {len(rows) * interval}n')
    if args.mode == 'worst':
        print('Transitions (time in ns; initial -> final):')
        for a0, b0, a1, b1 in args.transition:
            for i in range(1, len(rows)):
                if rows[i-1:i+1] == [(a0, b0), (a1, b1)]:
                    print(f'  {i * interval}: ({a0}, {b0}) -> ({a1}, {b1})')
                    break
    print('Set ADE supply to the same VDD. Run Spectre separately.')


if __name__ == '__main__':
    main()

