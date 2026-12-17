#!/usr/bin/env python3
"""App icon: the script K from the wordmark, gold on indigo ink. Opaque 1024 PNG (no alpha), no text."""
import re, cairosvg, io
from PIL import Image
s = open("/workspace/kdv-brand/build/wordmark.svg").read()
d = re.search(r' d="([^"]+)"', s).group(1)
k = [x + "Z" for x in d.split("Z") if x.strip()][1]
x0, x1, y0, y1 = 12, 159, 27, 180
w, h = x1 - x0, y1 - y0
pad = 6
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="{x0-pad} {y0-pad} {w+2*pad} {h+2*pad}" width="1400" height="{1400*(h+2*pad)/(w+2*pad):.0f}">
<defs><linearGradient id="g" gradientUnits="userSpaceOnUse" x1="0" y1="{y0}" x2="0" y2="{y1}"><stop offset="0" stop-color="#FFE066"/><stop offset=".55" stop-color="#F5B301"/><stop offset="1" stop-color="#D98E00"/></linearGradient></defs>
<path d="{k}" fill="url(#g)" stroke="#A8740A" stroke-width="1.2" stroke-linejoin="round"/></svg>'''
png = Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.encode(), output_width=640)))
icon = Image.new("RGB", (1024, 1024), (14, 17, 23))
icon.paste(png, ((1024 - png.width) // 2 + 6, (1024 - png.height) // 2 + 4), png)
icon.save("/workspace/dramaverse/KDramaVerse/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")
icon.resize((256, 256), Image.LANCZOS).save("/workspace/kdv-brand/build/icon_preview.png")
