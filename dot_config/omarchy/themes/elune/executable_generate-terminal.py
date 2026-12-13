#!/usr/bin/env python3
# Resample a braille emblem by binning: every source dot lands in exactly one target dot, so lines keep 1-2 dots.
import sys
BITS = {(0,0):0,(0,1):1,(0,2):2,(1,0):3,(1,1):4,(1,2):5,(0,3):6,(1,3):7}
src, rows, cell_w, cell_h = sys.argv[1], int(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4])
dots = set()
for cy, line in enumerate(open(src, encoding="utf-8").read().splitlines()):
    for cx, ch in enumerate(line):
        v = ord(ch) - 0x2800
        if 0 < v < 256:
            dots |= {(cx*2+dx, cy*4+dy) for (dx,dy),b in BITS.items() if v >> b & 1}
xs, ys = [d[0] for d in dots], [d[1] for d in dots]
x0, y0, sw, sh = min(xs), min(ys), max(xs)-min(xs), max(ys)-min(ys)
th = rows*4 - 1                                    # ring's top and bottom dots on the first and last dot row
tw = round(sw * th/sh * (cell_h/4) / (cell_w/2))   # source dots are square; target dot is (cell_w/2) x (cell_h/4) px
grid = {}
for x, y in dots:
    tx, ty = round((x-x0)*tw/sw), round((y-y0)*th/sh)
    grid[(tx//2, ty//4)] = grid.get((tx//2, ty//4), 0) | 1 << BITS[(tx%2, ty%4)]
cols = tw//2 + 1
out = "\n".join("".join(chr(0x2800 + grid.get((c, r), 0)) for c in range(cols)) for r in range(rows))
assert out.count("\n") == rows-1 and all(0x2800 <= ord(c) <= 0x28ff for c in out.replace("\n", ""))
print(out)
print(f"source bbox {sw+1}x{sh+1} dots -> {tw+1}x{th+1} dots, {cols}x{rows} cells; on screen {(tw+1)*cell_w/2:.0f}x{(th+1)*cell_h/4:.0f} px", file=sys.stderr)
