#!/usr/bin/env python3
"""WCAG 2.1 contrast check for tokens.json pairs. Exit 1 if any pair fails."""
import json, os, sys
t = json.load(open(os.path.join(os.path.dirname(__file__), "tokens.json")))
def lum(h):
    h = h.lstrip("#"); c = [int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]
    c = [x / 12.92 if x <= .03928 else ((x + .055) / 1.055) ** 2.4 for x in c]
    return .2126 * c[0] + .7152 * c[1] + .0722 * c[2]
fails = 0
for fg, bg, need in t["pairs"]:
    a, b = lum(t["color"][fg]), lum(t["color"][bg]); a, b = max(a, b), min(a, b)
    r = (a + .05) / (b + .05); ok = r >= need; fails += not ok
    print(f"{'ok  ' if ok else 'FAIL'} {fg:11s} on {bg:13s} {r:5.2f} (need {need})")
print(f"{len(t['pairs'])} pairs, {fails} failing"); sys.exit(1 if fails else 0)
