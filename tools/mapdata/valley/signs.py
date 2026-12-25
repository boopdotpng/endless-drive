"""Sign atlas for the Valley: src/worlds/valley/signs.png, 2048 x 2048, 4 columns x 16 rows of 512 x 128 panels.
RGB = panel, A = how strongly it glows at night. Every name is invented.
Usage: tools/.venv/bin/python tools/mapdata/valley/signs.py"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
F = "/System/Library/Fonts/Supplemental/"
FONTS = {"script": ("Brush Script.ttf", 0), "fut": ("Futura.ttc", 2), "slab": ("Rockwell.ttc", 2), "imp": ("Impact.ttf", 0), "paint": ("SignPainter.ttc", 0), "phos": ("Phosphate.ttc", 0), "din": ("DIN Condensed Bold.ttf", 0)}
W, R, Y, O, B, N, G, K, C, P = (255, 250, 235), (200, 28, 30), (255, 196, 20), (240, 105, 20), (20, 70, 170), (16, 24, 70), (20, 110, 60), (18, 16, 18), (120, 50, 25), (225, 60, 130)
# text, font, letters, panel, decoration
S = [("Reel Time Video", "slab", Y, B, "stripe"), ("VIDEO ORBIT", "phos", W, R, "stars"), ("ONE HOUR PHOTO", "fut", K, Y, "stripe"), ("Pronto Donuts", "script", P, W, "ring"),
     ("LIQUOR JR MARKET", "imp", W, R, ""), ("Casa Naranja", "paint", W, O, "arch"), ("SUDS N SUN CAR WASH", "fut", W, (20, 140, 190), "stripe"), ("NOVA RECORDS", "phos", Y, K, "stripe"),
     ("Valley Vacuum & Sewing", "slab", N, W, ""), ("AEROBICS BARN", "imp", W, P, "stripe"), ("Golden Wok", "paint", Y, R, "arch"), ("WATERBED CITY", "fut", W, B, "stars"),
     ("Dottie's Coffee Shop", "script", W, C, "stars"), ("TV & STEREO REPAIR", "din", K, Y, ""), ("Lamplighter Lounge", "script", Y, N, ""), ("SURF SHACK", "phos", Y, (10, 130, 140), "stripe"),
     ("PIZZA PADRINO", "slab", W, G, "stripe"), ("Hair Force Studio", "script", P, K, "stripe"), ("DISCOUNT TIRE BARN", "imp", K, Y, "stripe"), ("Sunset Yogurt", "paint", O, W, "ring"),
     ("ARCADE GALAXY", "phos", (90, 240, 255), N, "stars"), ("COIN LAUNDRY", "fut", W, (30, 120, 200), ""), ("Moe's Deli", "script", R, W, "stripe"), ("KARATE STUDIO", "din", R, W, ""),
     ("STARLITE DRIVE-IN", "phos", Y, (150, 20, 40), "stars"), ("CASTLE PUTT MINI GOLF", "slab", W, G, "stars"), ("LUNA LANES BOWL", "phos", W, (90, 40, 130), "stars"), ("Rancho Motor Lodge", "script", W, (170, 50, 30), "arch"),
     ("ZOOM GAS", "fut", W, O, ""), ("COMET GAS", "fut", W, R, "stripe"), ("SELF SERVE 89.9", "din", K, W, ""), ("FULL SERVE 109.9", "din", R, W, ""),
     ("Tan-Fastic", "script", O, Y, "ring"), ("PET PALACE", "slab", W, G, ""), ("Bagel Nook", "paint", C, (250, 215, 150), ""), ("COMPUTER CABIN", "din", (90, 255, 120), K, "stripe"),
     ("BRIDAL DREAMS", "script", P, W, ""), ("Shoe Repair", "slab", W, C, ""), ("OPTOMETRY", "fut", B, W, ""), ("Bernie's Burgers", "script", Y, R, "stripe"),
     ("CHECKS CASHED", "imp", K, Y, ""), ("Encanto Florist", "script", W, G, ""), ("SHOE RODEO", "imp", W, O, ""), ("ROLLER PALACE", "phos", P, N, "stars"),
     ("VALLEY SAVINGS", "slab", W, (110, 75, 40), ""), ("Hobby Hangar", "paint", R, Y, ""), ("GUITAR DEN", "phos", O, K, "stripe"), ("DRY CLEANING", "fut", W, B, ""),
     ("OPEN", "fut", R, W, ""), ("NOW SHOWING", "fut", Y, K, ""), ("NO VACANCY", "din", (255, 80, 60), K, ""), ("2 TAPES 99c", "imp", R, Y, ""),
     ("NEXT EXIT 1/2 MILE", "fut", W, (0, 95, 60), "road"), ("Ventura Fwy", "fut", W, (0, 95, 60), "road"), ("San Diego Fwy", "fut", W, (0, 95, 60), "road"), ("Mulholland Dr", "fut", W, (0, 95, 60), "road"),
     ("SCENIC OVERLOOK", "fut", W, C, "road"), ("Hot Pastrami", "script", W, R, ""), ("SUMMER SPLASH SALE", "imp", W, (20, 140, 190), "stripe"), ("Pool Supply", "script", W, B, "stripe"),
     ("TROPHIES", "slab", Y, C, ""), ("STEREO WAREHOUSE", "imp", Y, K, "stripe"), ("La Paloma Cantina", "paint", Y, (130, 30, 90), "arch"), ("FABRIC BIN", "slab", P, W, "")]
INDEX = {s[0]: i for i, s in enumerate(S)}

def font(k, s): f, i = FONTS[k]; return ImageFont.truetype(F + f, s, index=i)
def main():
    assert len(S) == 64; im = Image.new("RGBA", (2048, 2048)); q = 2; w, h = 512 * q, 128 * q
    for i, (t, f, fg, bg, deco) in enumerate(S):
        p = Image.new("RGB", (w, h), bg); d = ImageDraw.Draw(p); m = 14 * q; a = [int(b * .6 + f0 * .4) for b, f0 in zip(bg, fg)]; a = tuple(a)
        if deco == "stripe":
            for k, c in enumerate((O, Y, R)): d.rectangle((0, h - (10 + 9 * k) * q, w, h - (4 + 9 * k) * q), fill=c if c != bg else W)
        if deco == "road": d.rounded_rectangle((5 * q, 5 * q, w - 5 * q, h - 5 * q), 12 * q, outline=W, width=3 * q)
        if deco == "ring": d.ellipse((12 * q, 24 * q, 92 * q, 104 * q), fill=fg); d.ellipse((38 * q, 50 * q, 66 * q, 78 * q), fill=bg); m = 100 * q
        if deco == "arch": d.arc((-20 * q, 12 * q, w + 20 * q, h * 2), 180, 360, fill=a, width=9 * q)
        if deco == "stars":
            r = np.random.default_rng(i)
            for _ in range(16): x, y, s = r.uniform(0, w), r.uniform(0, h), r.uniform(4, 13) * q; d.polygon([(x, y - s), (x + s * .25, y - s * .25), (x + s, y), (x + s * .25, y + s * .25), (x, y + s), (x - s * .25, y + s * .25), (x - s, y), (x - s * .25, y - s * .25)], fill=a)
        s = 110 * q; room = h - (44 * q if deco == "stripe" else 24 * q)
        while s > 12: 
            ft = font(f, s); b = d.textbbox((0, 0), t, font=ft)
            if b[2] - b[0] < w - m - 16 * q and b[3] - b[1] < room: break
            s -= 4
        x = m + (w - m - 14 * q - (b[2] - b[0])) / 2 - b[0]; y = (h - (28 * q if deco == "stripe" else 0) - (b[3] - b[1])) / 2 - b[1]
        d.text((x + 3 * q, y + 3 * q), t, font=ft, fill=tuple(int(c * .45) for c in bg)); d.text((x, y), t, font=ft, fill=fg)
        p = p.resize((512, 128), Image.LANCZOS); g = np.asarray(p).astype(float); lum = (g @ [.3, .59, .11]) / 255
        glow = np.clip(.25 + lum * .75, 0, 1) if deco != "road" else np.full(lum.shape, .12); im.paste(Image.fromarray(np.dstack([g, glow * 255]).astype(np.uint8), "RGBA"), ((i % 4) * 512, i // 4 * 128))
    o = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "src", "worlds", "valley"); os.makedirs(o, exist_ok=True); im.save(o + "/.signs.png.tmp", "PNG"); os.replace(o + "/.signs.png.tmp", o + "/signs.png")
    im.convert("RGB").resize((1024, 1024)).save("/tmp/valley_signs.png")
if __name__ == "__main__": main()
