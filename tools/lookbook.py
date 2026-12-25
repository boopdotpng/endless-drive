"""Contact sheet: one row per world, one column per hour and view. lookbook.py NAME world..."""
import glob, os, sys
from PIL import Image, ImageDraw
name, worlds = sys.argv[1], sys.argv[2:]
d = f'shots/lookbook/{name}'
cols = [f'{h}_{v}' for h in ('noon', 'golden', 'dusk', 'night') for v in ('chase', 'side')]
cols = [c for c in cols if glob.glob(f'{d}/*_{c}.png')]
W, H = 480, 300
s = Image.new('RGB', (W * len(cols), H * len(worlds)))
dr = ImageDraw.Draw(s)
for y, w in enumerate(worlds):
    for x, c in enumerate(cols):
        f = f'{d}/{w}_{c}.png'
        if os.path.exists(f):
            s.paste(Image.open(f).convert('RGB').resize((W, H), Image.LANCZOS), (x * W, y * H))
        dr.text((x * W + 6, y * H + 4), f'{w} {c}', fill=(255, 255, 255), stroke_width=1, stroke_fill=(0, 0, 0))
s.save(f'{d}.png')
print(f'{d}.png', s.size)
