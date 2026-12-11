#!/usr/bin/env python3
"""Add a text label for every top-level pin to a GDSII file.

The MULT8 layout has its pins as small Metal1 shapes without labels. The PVS GUI
turns OA pins into text when it streams the layout out; strmout on the command
line does not, so LVS sees no layout ports. This script reads the pin list made
by pins.il (term NAME DIR fig=... lpp=("Metal1" "drawing") bbox=((x0 y0) (x1 y1)))
and writes one TEXT element per pin, at the pin centre, on the GDS layer of the
pin's metal (texttype 0, the layer the gpdk045 LVS deck reads as pin text).

Usage: gds_add_pin_text.py IN.gds OUT.gds TOPCELL PINLIST [SECTION]
"""
import re, struct, sys

METAL_GDS = {'Metal1': 7, 'Metal2': 9, 'Metal3': 11, 'Metal4': 31, 'Metal5': 33,
             'Metal6': 35, 'Metal7': 38, 'Metal8': 40, 'Metal9': 42, 'Metal10': 152, 'Metal11': 162}


def real8(b):
    """GDSII 8-byte excess-64 base-16 real."""
    sign = -1 if b[0] & 0x80 else 1
    exp = (b[0] & 0x7F) - 64
    mant = int.from_bytes(b[1:8], 'big') / float(1 << 56)
    return sign * mant * (16.0 ** exp)


def rec(rt, dt, body=b''):
    return struct.pack('>HBB', 4 + len(body), rt, dt) + body


def pins_from(path, section):
    pins, on = [], False
    for line in open(path):
        if line.startswith('== '):
            on = line.startswith(f'== {section}:'); continue
        if not on or not line.startswith('term '): continue
        m = re.match(r'term (\S+) \S+ fig=\S+ lpp=\("(\w+)" "\w+"\) bbox=\(\(([-\d.e]+) ([-\d.e]+)\) \(([-\d.e]+) ([-\d.e]+)\)\)', line)
        if not m: raise SystemExit('cannot parse: ' + line)
        name, layer = m.group(1), m.group(2)
        x0, y0, x1, y1 = map(float, m.group(3, 4, 5, 6))
        pins.append((name, METAL_GDS[layer], (x0 + x1) / 2, (y0 + y1) / 2))
    return pins


def main():
    src, dst, top, plist = sys.argv[1:5]
    section = sys.argv[5] if len(sys.argv) > 5 else f'final/{top}/layout'
    pins = pins_from(plist, section)
    if not pins: raise SystemExit('no pins found for ' + section)
    data = open(src, 'rb').read()
    out = bytearray(); i = 0; cur = None; dbu_m = None; added = 0
    while i + 4 <= len(data):
        n, rt, dt = struct.unpack('>HBB', data[i:i + 4])
        if n < 4: out += data[i:]; break
        body = data[i + 4:i + n]
        if rt == 0x03: dbu_m = real8(body[8:16])                    # UNITS: meters per database unit
        elif rt == 0x06: cur = body.rstrip(b'\0').decode()          # STRNAME
        elif rt == 0x07 and cur == top:                              # ENDSTR of the top cell
            for name, layer, x, y in pins:
                s = name.encode(); s += b'\0' * (len(s) % 2)
                xy = struct.pack('>ii', round(x * 1e-6 / dbu_m), round(y * 1e-6 / dbu_m))
                out += rec(0x0C, 0x00) + rec(0x0D, 0x02, struct.pack('>h', layer)) + \
                       rec(0x16, 0x02, struct.pack('>h', 0)) + rec(0x10, 0x03, xy) + \
                       rec(0x19, 0x06, s) + rec(0x11, 0x00)
                added += 1
        out += data[i:i + n]; i += n
    if not added: raise SystemExit(f'top cell {top} not found')
    open(dst, 'wb').write(bytes(out))
    print(f'added {added} pin texts to {top} (dbu {dbu_m} m)')
    for p in pins: print('  %-5s layer %d at (%.4f, %.4f)' % p)


if __name__ == '__main__':
    main()
