"""Shop sign words, white on black, 4 columns x 16 rows (64 words). bake_words.py OUT_DIR, then bake_words.gd."""
import sys
from PIL import Image, ImageDraw, ImageFont

WORDS = (
    "ESPRESSO|VINYL|BOOKS|JAZZ CLUB|BAKERY|CINEMA|RAMEN|GELATO|"
    "FLORIST|TAILOR|PHOTO LAB|OPTICAL|BISTRO|DINER|ARCADE|BODEGA|"
    "RECORDS|PASTRY|BARBER|WATCHES|GALLERY|CAFE|PIZZA|DELI|"
    "MARKET|LAUNDRY|ANTIQUES|MUSIC|HARDWARE|PHARMACY|SWEETS|LOUNGE|"
    "COFFEE|NOODLES|FLOWERS|BOUTIQUE|MOTEL|STEREO|BOOKS & TEA|BICYCLES|"
    "NEWSSTAND|TOBACCO|TAPAS|TAVERNA|CREPERIE|JUICE BAR|DONUTS|BURGER|"
    "COMICS|VIDEO|HOBBY|FRAMES|SHOES|HATS|CANDLES|SPICES|"
    "CHEESE|WINES|PRINTS|STUDIO|SALON|GRILL|DRUGS|BANK"
).split("|")
assert len(WORDS) == 64, f"Expected 64 words, got {len(WORDS)}"

FONTS = [
    ("/System/Library/Fonts/Supplemental/Futura.ttc", 0),
    ("/System/Library/Fonts/Helvetica.ttc", 1),
    ("/System/Library/Fonts/Supplemental/Rockwell.ttc", 0),
    ("/System/Library/Fonts/Supplemental/GillSans.ttc", 1),
    ("/System/Library/Fonts/Optima.ttc", 1),
    ("/System/Library/Fonts/Palatino.ttc", 1),
]
COLS, ROWS = 4, 16
W, H = 512, 64
im = Image.new("L", (W * COLS, H * ROWS))
d = ImageDraw.Draw(im)
for i, w in enumerate(WORDS):
    path, idx = FONTS[(i * 7 + i // 4) % len(FONTS)]
    size = 56
    while size > 14:
        f = ImageFont.truetype(path, size, index=idx)
        b = d.textbbox((0, 0), w, font=f)
        if b[2] - b[0] < W - 44 and b[3] - b[1] < H - 18:
            break
        size -= 1
    col = i % COLS
    row = i // COLS
    d.text(
        (col * W + (W - (b[2] - b[0])) / 2 - b[0], row * H + (H - (b[3] - b[1])) / 2 - b[1]),
        w,
        font=f,
        fill=255,
    )
im.convert("RGB").save(sys.argv[1] + "/words.png")
