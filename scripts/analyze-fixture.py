#!/usr/bin/env python3
"""Summarise a recorded Wiimote fixture: which controls, whammy range and accelerometer means appear under each label."""
import statistics as st, sys
label = None; data = {}; order = []
for line in open(sys.argv[1]):
    line = line.strip()
    if line.startswith('#'):
        label = line[2:]; data[label] = []; order.append(label); continue
    if line: data[label].append([int(x, 16) for x in line.split()])
CORE = [(1, 0x01, 'left'), (1, 0x02, 'right'), (1, 0x04, 'down'), (1, 0x08, 'up'), (1, 0x10, 'plus'),
        (2, 0x01, '2'), (2, 0x02, '1'), (2, 0x04, 'B'), (2, 0x08, 'A'), (2, 0x10, 'minus'), (2, 0x80, 'home')]
def controls(b):
    names = [n for i, bit, n in CORE if b[i] & bit]
    if b[0] == 0x35:
        e = b[6:12]; b4 = ~e[4] & 0xff; b5 = ~e[5] & 0xff
        names += [n for bit, n in [(0x10, 'green'), (0x40, 'red'), (0x08, 'yellow'), (0x20, 'blue'), (0x80, 'orange'), (0x01, 'strum up')] if b5 & bit]
        names += [n for bit, n in [(0x40, 'strum down'), (0x04, 'plus'), (0x10, 'minus')] if b4 & bit]
    return '+'.join(names) or '-'
for l in order:
    r = [b for b in data[l] if b[0] in (0x35, 0x31)]
    if not r: print(f"{l:12} no data reports"); continue
    seen = {}
    for b in r: seen[controls(b)] = seen.get(controls(b), 0) + 1
    ax = [st.mean(b[i] for b in r) for i in (3, 4, 5)]
    wh = [b[9] & 0x1f for b in r if b[0] == 0x35] or [0]
    print(f"{l:12} n={len(r):4} whammy {min(wh):2}-{max(wh):2} accel x{ax[0]:4.0f} y{ax[1]:4.0f} z{ax[2]:4.0f}  {seen}")
