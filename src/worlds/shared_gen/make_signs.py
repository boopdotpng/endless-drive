"""Bakes signs.png (2048x4096), the sign atlas used by the procedural worlds.
Run: tools/.venv/bin/python src/worlds/shared_gen/make_signs.py
Layout (px): 0 shop 512x128 x32 | 1024 blade 128x512 x16 | 1536 billboard 512x512 x8
             2560 gantry 512x256 x16 | 3584 icon 256x256 x16. All names are invented."""
import math, os, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
random.seed(7)
F = "/System/Library/Fonts/"
def font(names, size):
    for n in names:
        try: return ImageFont.truetype(F + n, size)
        except OSError: pass
    return ImageFont.load_default(size)
BOLD = ["Supplemental/Arial Black.ttf", "Helvetica.ttc"]
FACES = [BOLD, ["Supplemental/Impact.ttf"], ["Supplemental/DIN Condensed Bold.ttf"], ["Avenir Next.ttc"], ["Supplemental/Futura.ttc"], ["Supplemental/Brush Script.ttf"]]
JP = ["ヒラギノ角ゴシック W7.ttc", "ヒラギノ角ゴシック W6.ttc", "Hiragino Sans GB.ttc"]
img = Image.new("RGB", (2048, 4096))
def fit(text, faces, w, h):
    s = h
    while s > 8:
        f = font(faces, s); b = f.getbbox(text)
        if b[2] - b[0] <= w and b[3] - b[1] <= h: return f, b
        s -= 3
    return f, b
def tile(w, h): t = Image.new("RGB", (w, h)); return t, ImageDraw.Draw(t)
def glow(t, r=7, k=1.0): return ImageChops.add(t, t.filter(ImageFilter.GaussianBlur(r)).point(lambda v: int(min(255, v * k))))
def centered(d, text, faces, box, fill, **kw):
    x0, y0, x1, y1 = box; f, b = fit(text, faces, x1 - x0, y1 - y0)
    d.text(((x0 + x1 - b[0] - b[2]) / 2, (y0 + y1 - b[1] - b[3]) / 2), text, font=f, fill=fill, **kw)
W = (235, 235, 235)
SHOP = ["NOVA NOODLE", "KAIJU BAR", "HOTEL ZERO", "LUMEN", "ORCHID CLUB", "VANTA", "RAMEN 24H", "PULSE", "HOLO ARCADE", "MIRAGE",
        "SYNTH PARTS", "OZONE", "ゴースト喫茶", "電脳市場", "夜光", "ネオン湯", "LAST TRAIN", "MOTH & FLAME", "CHROME DENTAL", "薬 PHARMA",
        "NIGHT MARKET", "TOFU KING", "BLUE HOUR", "星屑ホテル", "PAWN", "OPEN", "DUMPLING LAB", "RED LANTERN", "PARKING", "STARLITE DRIVE-IN", "TOLL PLAZA", "EXACT CHANGE"]
for i, s in enumerate(SHOP):
    t, d = tile(512, 128); jp = any(ord(c) > 0x2fff for c in s); fc = JP if jp else FACES[i % len(FACES)]
    if i % 4 == 0: # solid lightbox
        d.rectangle((4, 4, 507, 123), fill=(150, 150, 150)); centered(d, s, fc, (28, 22, 484, 106), (6, 6, 6))
    else:
        if i % 4 == 1: d.rounded_rectangle((8, 8, 503, 119), 22, outline=W, width=5)
        if i % 4 == 2: d.line((16, 114, 496, 114), fill=W, width=5)
        centered(d, s, fc, (30, 22, 482, 104), W); t = glow(t)
    img.paste(t, (i % 4 * 512, i // 4 * 128))
BLADE = ["ホテル", "酒場", "麺", "HOTEL", "BAR", "電脳", "カラオケ", "CLUB", "薬局", "GAMES", "寿司", "NEON", "占い", "RAMEN", "質屋", "OPEN24"]
for i, s in enumerate(BLADE):
    t, d = tile(128, 512); jp = ord(s[0]) > 255
    if i % 3 == 0: d.rectangle((6, 6, 121, 505), fill=(140, 140, 140)); c = (5, 5, 5)
    else: d.rounded_rectangle((7, 7, 120, 504), 18, outline=W, width=5); c = W
    ch = 470 // max(len(s), 3); y = 256 - ch * len(s) / 2
    for k in s:
        centered(d, k, JP if jp else BOLD, (22, int(y + 6), 106, int(y + ch - 6)), c); y += ch
    img.paste(glow(t, 6) if i % 3 else t, (i * 128, 1024))
def lerp(a, b, k): return tuple(int(a[n] + (b[n] - a[n]) * k) for n in range(3))
PAL = [((255, 30, 120), (30, 10, 90)), ((0, 220, 255), (10, 20, 80)), ((255, 140, 20), (120, 0, 60)), ((140, 60, 255), (0, 30, 60)),
       ((0, 255, 170), (0, 40, 70)), ((255, 60, 60), (40, 0, 40)), ((255, 220, 60), (150, 30, 80)), ((120, 200, 255), (60, 0, 110))]
AD = [("AETHERIA", "breathe better air"), ("夢", "DREAM RENTALS"), ("KOI SODA", "now in ultraviolet"), ("HALCYON", "live above it all"),
      ("9TH MOON", "one night only"), ("眠らない街", "the city never sleeps"), ("SOLACE", "forget it for you"), ("ORBITAIR", "leave tonight")]
for i, (a, b) in enumerate(AD):
    t, d = tile(512, 512); hi, lo = PAL[i]
    for y in range(512): d.line((0, y, 512, y), fill=lerp(lo, tuple(v // 2 for v in hi), y / 512))
    if i % 4 == 0:
        for r in range(210, 10, -26): d.ellipse((256 - r, 200 - r, 256 + r, 200 + r), outline=lerp(hi, W, r / 260), width=6)
    elif i % 4 == 1: # setting sun over a grid
        d.ellipse((106, 50, 406, 350), fill=hi)
        for k in range(8): d.rectangle((90, 190 + k * 20, 420, 194 + k * 20 + k), fill=lo)
        for k in range(-12, 13): d.line((256 + k * 14, 350, 256 + k * 70, 512), fill=hi, width=2)
    elif i % 4 == 2:
        for k in range(26):
            x = 20 + k * 18; h = 40 + abs(math.sin(k * .7 + i)) * 230; d.rectangle((x, 330 - h, x + 11, 330), fill=lerp(hi, W, k / 26))
    else: # abstract portrait: a helmet and visor
        d.ellipse((136, 50, 376, 350), fill=lerp(lo, hi, .35)); d.rounded_rectangle((120, 150, 392, 230), 36, fill=W); d.rounded_rectangle((132, 162, 380, 218), 28, fill=hi)
        d.polygon([(180, 330), (332, 330), (430, 420), (82, 420)], fill=lerp(lo, hi, .5))
    centered(d, a, JP if ord(a[0]) > 255 else FACES[i % 5], (24, 370, 488, 452), (255, 255, 255)); centered(d, b, FACES[3], (40, 464, 472, 494), W)
    d.rectangle((0, 0, 511, 511), outline=hi, width=6); img.paste(glow(t, 9, .5), (i % 4 * 512, 1536 + i // 4 * 512))
TOWN = ["Neon Harbor", "Kestrel Heights", "Old Tideway", "Meridian Core", "Saltline Docks", "Ashgate", "Port Lumen", "East Vermilion",
        "Glasswater Br", "Ninefold", "Halcyon Point", "Cinder Row", "Violet Quay", "Lowlight Tunnel", "Drift Valley", "Farrow Marsh"]
for i in range(16):
    t, d = tile(512, 256); d.rectangle((0, 0, 511, 255), fill=(0, 74, 44)); d.rounded_rectangle((8, 8, 503, 247), 16, outline=(215, 235, 225), width=5)
    c = (225, 250, 245); a, b = TOWN[i], TOWN[(i * 5 + 3) % 16]
    f, _ = fit("Lowlight Tunnel", ["Avenir Next.ttc"], 330, 60)
    d.text((86, 26), a, font=f, fill=c); d.text((86, 96), b, font=f, fill=c)
    d.text((484, 26), str(1 + i * 7 % 9), font=f, fill=c, anchor="ra"); d.text((484, 96), str(11 + i * 13 % 60), font=f, fill=c, anchor="ra")
    d.rounded_rectangle((24, 34, 70, 80), 9, fill=(255, 60, 140)); centered(d, str(i * 3 % 9 + 1), BOLD, (32, 40, 62, 74), W)
    d.rounded_rectangle((24, 104, 70, 150), 9, fill=(255, 170, 30)); centered(d, "%d" % (i % 9 + 1), BOLD, (32, 110, 62, 144), (0, 0, 0))
    for k in range(3):
        x = 110 + k * 146
        if i % 4 == 3 and k == 2: d.line((x - 20, 232, x - 20, 205, x + 14, 184), fill=c, width=9); d.polygon([(x + 26, 176), (x + 4, 178), (x + 18, 198)], fill=c)
        else: d.line((x, 232, x, 196), fill=c, width=9); d.polygon([(x, 176), (x - 14, 200), (x + 14, 200)], fill=c)
    img.paste(t, (i % 4 * 512, 2560 + i // 4 * 256))
for i, s in enumerate(["P", "24", "%", "→", "麺", "酒", "∞", "Z", "7F", "24H", "茶", "×", "◎", "夜", "K", "↑"]):
    t, d = tile(256, 256)
    if i % 2: d.ellipse((14, 14, 241, 241), outline=W, width=9)
    else: d.rounded_rectangle((14, 14, 241, 241), 34, outline=W, width=9)
    centered(d, s, JP if ord(s[0]) > 255 else BOLD, (66, 66, 190, 190), W); img.paste(glow(t, 8), (i % 8 * 256, 3584 + i // 8 * 256))
img.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "signs.png"))
