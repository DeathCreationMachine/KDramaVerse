#!/usr/bin/env python3
"""Original KDramaVerse app icon: plum night sky, rose crescent moon cradling a play-heart, sparkles. No text, no 3rd-party marks."""
import math, os
from PIL import Image, ImageDraw, ImageFilter
ROOT = os.path.join(os.path.dirname(__file__), "..")
S = 1024
def lerp(a, b, t): return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))
img = Image.new("RGB", (S, S))
px = img.load()
top, mid, bot = (74, 24, 92), (36, 10, 50), (16, 5, 24)
for y in range(S):
    for x in range(S):
        t = y / S
        c = lerp(top, mid, t / 0.55) if t < 0.55 else lerp(mid, bot, (t - 0.55) / 0.45)
        d = math.hypot(x - S * 0.5, y - S * 0.42) / (S * 0.7)
        glow = max(0.0, 1 - d) ** 2 * 0.55
        px[x, y] = lerp(c, (255, 92, 138), glow * 0.55)
# soft halo
halo = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(halo).ellipse((212, 170, 812, 770), fill=(255, 120, 170, 90))
img.paste(halo.filter(ImageFilter.GaussianBlur(70)), (0, 0), halo.filter(ImageFilter.GaussianBlur(70)))
# crescent moon (rose -> gold)
moon = Image.new("L", (S, S), 0)
md = ImageDraw.Draw(moon)
md.ellipse((210, 170, 790, 750), fill=255)
md.ellipse((330, 110, 880, 660), fill=0)
grad = Image.new("RGB", (S, S))
gd = ImageDraw.Draw(grad)
for y in range(S):
    gd.line([(0, y), (S, y)], fill=lerp((255, 143, 177), (242, 193, 125), min(1, max(0, (y - 200) / 560))))
img.paste(grad, (0, 0), moon)
# heart with a play triangle cut-out
heart = Image.new("L", (S, S), 0)
hd = ImageDraw.Draw(heart)
cx, cy, r = 600, 540, 118
pts = []
for i in range(361):
    t = math.radians(i)
    x = 16 * math.sin(t) ** 3
    y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
    pts.append((cx + x * r / 16, cy - y * r / 16))
hd.polygon(pts, fill=255)
hd.polygon([(cx - 34, cy - 58), (cx - 34, cy + 52), (cx + 56, cy - 3)], fill=0)
shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
shadow.paste((20, 0, 30, 140), (0, 0), heart.filter(ImageFilter.GaussianBlur(18)))
img.paste(shadow, (12, 22), shadow)
hgrad = Image.new("RGB", (S, S))
hg = ImageDraw.Draw(hgrad)
for y in range(S):
    hg.line([(0, y), (S, y)], fill=lerp((255, 92, 138), (194, 64, 143), min(1, max(0, (y - 420) / 260))))
img.paste(hgrad, (0, 0), heart)
# sparkles
def sparkle(x, y, s, a=255):
    sp = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(sp)
    d.polygon([(x, y - s), (x + s * 0.22, y - s * 0.22), (x + s, y), (x + s * 0.22, y + s * 0.22), (x, y + s), (x - s * 0.22, y + s * 0.22), (x - s, y), (x - s * 0.22, y - s * 0.22)], fill=a)
    img.paste((255, 244, 230), (0, 0), sp)
sparkle(760, 250, 58); sparkle(830, 400, 26); sparkle(250, 820, 34, 220); sparkle(700, 820, 20, 200); sparkle(180, 300, 18, 180)
out = os.path.join(ROOT, "Dramaverse/Resources/Assets.xcassets")
img.save(os.path.join(out, "AppIcon.appiconset/AppIcon-1024.png"))
img.resize((512, 512), Image.LANCZOS).save(os.path.join(out, "Logo.imageset/logo.png"))
print("icon ok")
