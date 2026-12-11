#!/usr/bin/env python3
"""List the text labels (layer/texttype/string) of one structure in a GDSII file.

Usage: gds_texts.py FILE.gds [TOPCELL]
"""
import struct, sys
from collections import Counter

path = sys.argv[1]; top = sys.argv[2] if len(sys.argv) > 2 else None
data = open(path, 'rb').read()
i = 0; cur = None; texts = {}; shapes = {}
el = None; layer = dtype = None; string = None; xy = None
while i + 4 <= len(data):
    n, rt, dt = struct.unpack('>HBB', data[i:i + 4])
    if n < 4: break
    body = data[i + 4:i + n]; i += n
    if rt == 0x06:                      # STRNAME
        cur = body.rstrip(b'\0').decode(errors='replace'); texts.setdefault(cur, []); shapes.setdefault(cur, Counter())
    elif rt in (0x08, 0x09, 0x0C, 0x0A, 0x0B):  # BOUNDARY PATH TEXT SREF AREF
        el = rt; layer = dtype = string = xy = None
    elif rt == 0x0D: layer = struct.unpack('>h', body[:2])[0]
    elif rt in (0x0E, 0x16): dtype = struct.unpack('>h', body[:2])[0]
    elif rt == 0x19: string = body.rstrip(b'\0').decode(errors='replace')
    elif rt == 0x10 and len(body) >= 8: xy = struct.unpack('>ii', body[:8])
    elif rt == 0x11:                    # ENDEL
        if el == 0x0C and cur is not None:
            texts[cur].append((layer, dtype, string, xy))
        elif el in (0x08, 0x09) and cur is not None:
            shapes[cur][(layer, dtype)] += 1
        el = None
names = [top] if top else list(texts)
for s in names:
    t = texts.get(s, [])
    print(f'== {s}: {len(t)} texts')
    for L, D, S, XY in sorted(t, key=lambda x: (x[2] or '')):
        print(f'  {S:12s} layer {L} texttype {D} at {XY}')
    if s == top:
        print('  shape layers (layer, datatype): count')
        for k, v in sorted(shapes.get(s, Counter()).items()): print(f'    {k}: {v}')
if top:
    print('== text count per structure:', {k: len(v) for k, v in texts.items() if v})
