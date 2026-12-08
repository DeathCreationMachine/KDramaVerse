#!/usr/bin/env python3
"""Vectorize the KDramaVerse wordmark reference: cut out of white, trace to bezier paths, re-fill with a clean gold gradient."""
import numpy as np, potrace, cairosvg
from PIL import Image, ImageFilter
SRC = "/workspace/kdv-brand/wordmark_ref.jpg"
im = Image.open(SRC).convert("RGB")
a = np.asarray(im).astype(float)
# gold has low blue; white background has high blue. Alpha from the blue channel (pale-gold tips included).
alpha = np.clip((250 - a[..., 2]) / (250 - 40), 0, 1)
alpha[alpha < 0.06] = 0
ys, xs = np.nonzero(alpha > 0.25)
x0, x1, y0, y1 = xs.min() - 12, xs.max() + 12, ys.min() - 12, ys.max() + 12
alpha = alpha[y0:y1, x0:x1]
S = 6
big = Image.fromarray((alpha * 255).astype("uint8")).resize((alpha.shape[1] * S, alpha.shape[0] * S), Image.LANCZOS).filter(ImageFilter.GaussianBlur(S * 0.6))
bm = potrace.Bitmap(np.asarray(big) <= 105)
plist = bm.trace(turdsize=40 * S, turnpolicy=potrace.POTRACE_TURNPOLICY_MINORITY, alphamax=1.15, opticurve=True, opttolerance=0.6)
W, H = big.size
def seg_path(plist):
    d = []
    for curve in plist:
        s = curve.start_point
        d.append(f"M{s.x/S:.2f},{s.y/S:.2f}")
        for seg in curve.segments:
            if seg.is_corner:
                d.append(f"L{seg.c.x/S:.2f},{seg.c.y/S:.2f}L{seg.end_point.x/S:.2f},{seg.end_point.y/S:.2f}")
            else:
                d.append(f"C{seg.c1.x/S:.2f},{seg.c1.y/S:.2f} {seg.c2.x/S:.2f},{seg.c2.y/S:.2f} {seg.end_point.x/S:.2f},{seg.end_point.y/S:.2f}")
        d.append("Z")
    return "".join(d)
d = seg_path(plist)
w, h = W / S, H / S
def svg(stroke, g0, g1, g2):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w:.1f} {h:.1f}" width="{w:.1f}" height="{h:.1f}">
<title>KDramaVerse</title>
<defs><linearGradient id="g" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="0" y2="{h:.1f}">
<stop offset="0" stop-color="{g0}"/><stop offset="0.55" stop-color="{g1}"/><stop offset="1" stop-color="{g2}"/></linearGradient></defs>
<path d="{d}" fill="url(#g)" fill-rule="evenodd" stroke="{stroke}" stroke-width="1.6" stroke-linejoin="round"/>
</svg>'''
open("build/wordmark.svg", "w").write(svg("#A8740A", "#FFE066", "#F5B301", "#D98E00"))
cairosvg.svg2pdf(url="build/wordmark.svg", write_to="build/wordmark.pdf")
cairosvg.svg2png(url="build/wordmark.svg", write_to="build/wordmark.png", output_width=3200)
print("size", w, h, "paths", len(plist), "bytes", len(d))
# previews
png = Image.open("build/wordmark.png")
for name, bg in (("dark", (14, 17, 25)), ("light", (250, 247, 240)), ("white", (255, 255, 255))):
    c = Image.new("RGB", (png.width + 400, png.height + 400), bg)
    c.paste(png, (200, 200), png)
    c.resize((c.width // 3, c.height // 3), Image.LANCZOS).save(f"build/preview_{name}.png")
