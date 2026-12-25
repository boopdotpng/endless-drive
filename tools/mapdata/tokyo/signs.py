"""One 4096 px sheet with every sign in Tokyo, set in the Mac's own Japanese fonts. RGB = colour, A = how strongly it glows.
CELL[name] = (u0, v0, u1, v1); GROUP[kind] = names. All words are generic: trades, directions, route names."""
import random
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from common import *

SIZE = dict(bill=(768, 384), pach=(256, 256), guide=(384, 192), blue=(384, 192)); S = 4096; CELL, GROUP = {}, {}
FD = "/System/Library/Fonts/"
FONT = {"gothic": FD + "ヒラギノ角ゴシック W6.ttc", "heavy": FD + "ヒラギノ角ゴシック W8.ttc", "black": FD + "ヒラギノ角ゴシック W9.ttc", "light": FD + "ヒラギノ角ゴシック W4.ttc", "round": FD + "ヒラギノ丸ゴ ProN W4.ttc", "mincho": FD + "ヒラギノ明朝 ProN.ttc"}
_f = {}; atlas_labels = {}
def font(k, s):
    s = max(6, int(s))
    if (k, s) not in _f: _f[(k, s)] = ImageFont.truetype(FONT[k], s, index=2 if k == "mincho" else 0)
    return _f[(k, s)]
WORDS = "居酒屋 喫茶店 純喫茶 ラーメン 中華料理 焼肉 やきとり 寿司 天ぷら そば処 うどん とんかつ おでん 定食 大衆酒場 スナック パブ 洋食 カレー お好み焼 もつ鍋 餃子 珈琲 薬局 くすり 酒 たばこ 書店 古本 時計 メガネ カメラ 質屋 花屋 洋服 電器 レコード 楽器 美容室 理容室 文具 不動産 印刷 旅館 ビジネスホテル サウナ 銭湯 歯科 麻雀 囲碁 ビリヤード カラオケ ゲームセンター パチンコ 映画館 ディスコ 駐車場 貸ビル 英会話 学習塾 小料理 炉端焼 割烹 沖縄料理 立呑み".split()
WIDE = "居酒屋 喫茶・軽食 ラーメン 営業中 薬局 酒・たばこ 焼肉ホルモン 中華そば 手打うどん 寿司・割烹 大衆酒場 カラオケ カメラ・時計 電器・ビデオ レコード・楽器 書籍・雑誌 クリーニング 空室あり 貸店舗 二十四時間営業 定食・丼物 本日大売出し 珈琲専門店 ビリヤード 麻雀荘 サウナ・仮眠 ゲームコーナー 焼鳥・おでん 生ビール 洋菓子 不動産案内 合鍵・靴修理".split()
ROUTE = {"C1": ("都心環状線", "Inner Circular Route"), "C2": ("中央環状線", "Central Circular Route"), "1": ("羽田線", "Haneda Route"), "2": ("目黒線", "Meguro Route"), "3": ("渋谷線", "Shibuya Route"), "4": ("新宿線", "Shinjuku Route"), "5": ("池袋線", "Ikebukuro Route"), "6": ("向島線", "Mukojima Route"), "7": ("小松川線", "Komatsugawa Route"), "9": ("深川線", "Fukagawa Route"), "10": ("晴海線", "Harumi Route"), "11": ("台場線", "Daiba Route"), "B": ("湾岸線", "Bayshore Route")}
PAINT = [((250, 246, 232), (196, 20, 28)), ((250, 248, 240), (24, 34, 120)), ((206, 22, 30), (255, 250, 235)), ((255, 212, 20), (30, 20, 20)), ((22, 60, 150), (255, 255, 255)), ((12, 12, 14), (255, 190, 60)), ((10, 110, 70), (255, 255, 240)), ((248, 240, 220), (30, 26, 24)), ((230, 90, 20), (255, 250, 240)), ((96, 20, 90), (255, 220, 240)), ((14, 14, 18), (255, 60, 120)), ((12, 16, 24), (70, 225, 255))]

class Sheet:
    def __init__(s): s.im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); s.x = s.y = s.h = 0
    def add(s, name, kind, img, glow):
        z = SIZE.get(kind)
        if z: img = img.resize(z, Image.LANCZOS); glow = glow.resize(z, Image.LANCZOS) if isinstance(glow, Image.Image) else glow
        w, h = img.size
        if s.x + w > S: s.x = 0; s.y += s.h; s.h = 0
        assert s.y + h <= S, "sign sheet is full at %s y %d" % (name, s.y)
        a = img.convert("RGB"); a.putalpha(glow if isinstance(glow, Image.Image) else Image.new("L", (w, h), int(glow * 255))); s.im.paste(a, (s.x, s.y)); e = 1.5
        CELL[name] = ((s.x + e) / S, (s.y + e) / S, (s.x + w - e) / S, (s.y + h - e) / S); GROUP.setdefault(kind, []).append(name); s.x += w; s.h = max(s.h, h)
    def row(s): s.x = 0; s.y += s.h; s.h = 0

def fit(d, text, k, w, h, top=400):
    z = min(top, h * 1.1)
    while z > 8:
        b = d.textbbox((0, 0), text, font=font(k, z))
        if b[2] - b[0] <= w and b[3] - b[1] <= h: break
        z *= .94
    return font(k, z), b
def centre(d, box, text, k, fill, top=400):
    x0, y0, x1, y1 = box; f, b = fit(d, text, k, x1 - x0, y1 - y0, top); b = d.textbbox((0, 0), text, font=f); d.text(((x0 + x1 - b[2] - b[0]) / 2, (y0 + y1 - b[3] - b[1]) / 2), text, font=f, fill=fill)
def column(d, box, text, k, fill):
    """Vertical setting: one glyph per cell, long vowels turned upright, small kana pushed up and right."""
    x0, y0, x1, y1 = box; n = len(text); step = (y1 - y0) / n; z = min(x1 - x0, step * .96); f = font(k, z)
    for i, c in enumerate(text):
        cx, cy = (x0 + x1) / 2, y0 + step * (i + .5)
        if c in "ー－~":
            t = Image.new("L", (int(z), int(z))); q = ImageDraw.Draw(t); b = q.textbbox((0, 0), c, font=f); q.text(((z - b[2] - b[0]) / 2, (z - b[3] - b[1]) / 2), c, font=f, fill=255); t = t.rotate(-90).transpose(Image.FLIP_LEFT_RIGHT); d._image.paste(fill, (int(cx - z / 2), int(cy - z / 2)), t); continue
        b = d.textbbox((0, 0), c, font=f)
        if c in "ァィゥェォッャュョぁぃぅぇぉっゃゅょ、。": cx += z * .1; cy -= z * .1
        d.text((cx - (b[2] + b[0]) / 2, cy - (b[3] + b[1]) / 2), c, font=f, fill=fill)
def neon(size, draw, col):
    m = Image.new("L", size); draw(ImageDraw.Draw(m)); e = m.filter(ImageFilter.MaxFilter(3)); inner = Image.composite(Image.new("L", size, 0), e, m.filter(ImageFilter.MinFilter(7))); halo = e.filter(ImageFilter.GaussianBlur(9)).point(lambda v: int(v * .55)); a = Image.merge("L", (Image.fromarray(np.maximum(np.asarray(inner), np.asarray(halo))),)); return Image.new("RGB", size, col), a

def label_of(i, ch, start):
    """(japanese, latin, shield) for a branch: its own name, or the first route or exit further on."""
    seen = set(); j = i
    for _ in range(9):
        c = ch[j]
        for w in dict.fromkeys(id(w) for w in c["w"]): pass
        for w in c["w"][:: max(1, len(c["w"]) // 6)]:
            nm = w["name"].split(";")[-1]
            if nm.endswith("出口"): return nm[:-2] + " 出口", "EXIT", ""
            r = (w["ref"] or "").split(";")[0].replace("首都高速", "").strip()
            if r in ROUTE and not w["link"]: return (*(("上野線", "Ueno Route") if "上野" in nm else ROUTE[r]), r)
        seen.add(j); nxt = [k for k in start.get(c["b"], []) if k not in seen]
        if not nxt: return ("出口", "EXIT", "") if c["street"][1] >= 0 else ("", "", "")
        j = min(nxt, key=lambda k: ch[k]["w"][0]["link"])
    return "", "", ""

def atlas(path, ch, nodes):
    rnd = random.Random(5); A = Sheet(); start = {}; CELL.clear(); GROUP.clear()
    for i, c in enumerate(ch): start.setdefault(c["a"], []).append(i)
    # Tall signs, 128 x 512.
    for i, w in enumerate(WORDS):
        im = Image.new("RGB", (128, 512)); d = ImageDraw.Draw(im); bg, fg = PAINT[i * 5 % 12]; k = ("heavy", "round", "black", "mincho", "gothic")[i % 5]
        if i % 4 == 3:
            def draw(d, w=w): d.rounded_rectangle((8, 8, 119, 503), 14, outline=255, width=5); column(d, (22, 26, 106, 486), w, "round", 255)
            im, a = neon((128, 512), draw, [(255, 50, 90), (50, 210, 255), (255, 150, 40), (90, 255, 150), (210, 90, 255)][i // 4 % 5]); A.add("v%d" % i, "tall", im, a); continue
        d.rectangle((0, 0, 128, 512), fill=bg); d.rectangle((5, 5, 122, 506), outline=fg, width=3 if i % 3 else 0); column(d, (16, 18, 112, 494), w, k, fg); A.add("v%d" % i, "tall", im, .62)
    A.row()
    # Columns of storey signs.
    for i in range(16):
        im = Image.new("RGB", (128, 512), (20, 20, 22)); d = ImageDraw.Draw(im); n = 6 + i % 3; h = 512 / n; pick = rnd.sample([w for w in WORDS if len(w) < 6], n)
        for j, w in enumerate(pick): bg, fg = PAINT[rnd.randrange(12)]; y = j * h; d.rectangle((3, y + 2, 124, y + h - 3), fill=bg); centre(d, (30, y + 7, 121, y + h - 8), w, rnd.choice(["heavy", "round", "gothic"]), fg); d.text((6, y + h / 2 - 8), "%dF" % (n - j) if n - j > 1 else "1F", font=font("gothic", 14), fill=fg)
        A.add("s%d" % i, "stack", im, .6)
    # Vending machines and lanterns share the row.
    for i, (bg, nm) in enumerate((((214, 20, 26), "つめたい"), ((240, 240, 244), "あったか～い"), ((18, 70, 180), "ドリンク"))):
        im = Image.new("RGB", (256, 512), bg); d = ImageDraw.Draw(im); d.rectangle((14, 14, 241, 300), fill=(236, 246, 255))
        for r in range(4):
            for c in range(8): x = 22 + c * 27; y = 24 + r * 68; col = rnd.choice([(200, 30, 30), (30, 90, 200), (30, 140, 60), (240, 180, 20), (120, 70, 40), (250, 250, 250), (20, 20, 30), (230, 110, 30)]); d.rounded_rectangle((x, y, x + 18, y + 40), 4, fill=col); d.rectangle((x + 2, y + 14, x + 16, y + 24), fill=(250, 250, 250)); d.rectangle((x, y + 45, x + 18, y + 51), fill=(30, 40, 160) if (r + i) % 2 else (200, 30, 30))
        centre(d, (20, 308, 200, 344), nm, "heavy", (255, 255, 255) if i != 1 else (180, 20, 20)); d.rectangle((206, 312, 240, 420), fill=(40, 40, 44)); d.rectangle((30, 440, 226, 492), fill=(24, 24, 26)); g = Image.new("L", (256, 512), 40); ImageDraw.Draw(g).rectangle((14, 14, 241, 350), fill=230); A.add("vend%d" % i, "vend", im, g)
    A.row()
    # Wide shop signs, 512 x 128.
    for i, w in enumerate(WIDE):
        if i % 4 == 2:
            def draw(d, w=w): d.rounded_rectangle((10, 10, 501, 117), 20, outline=255, width=5); centre(d, (36, 26, 476, 102), w, "round", 255)
            im, a = neon((512, 128), draw, [(255, 60, 70), (60, 220, 255), (255, 200, 60), (120, 255, 120)][i // 4 % 4]); A.add("w%d" % i, "wide", im, a); continue
        bg, fg = PAINT[i * 7 % 12]; im = Image.new("RGB", (512, 128), bg); d = ImageDraw.Draw(im); d.rectangle((0, 112, 512, 118), fill=fg); centre(d, (24, 12, 488, 104), w, ("black", "heavy", "mincho", "round")[i % 4], fg); A.add("w%d" % i, "wide", im, .6)
    # Convenience stores: stripes and words, no brand.
    for i, (a, b, c, t) in enumerate((((236, 110, 20), (20, 130, 70), (210, 30, 40), "コンビニエンスストア　24時間営業"), ((24, 90, 190), (250, 250, 250), (24, 90, 190), "年中無休　お弁当・おにぎり・雑誌"), ((20, 140, 90), (245, 245, 245), (240, 170, 20), "２４時間　酒・たばこ・お弁当"))):
        im = Image.new("RGB", (1024, 128), (250, 250, 248)); d = ImageDraw.Draw(im); d.rectangle((0, 0, 1024, 22), fill=a); d.rectangle((0, 24, 1024, 32), fill=c); d.rectangle((0, 102, 1024, 128), fill=b if b[0] < 240 else a); centre(d, (40, 40, 984, 96), t, "heavy", (30, 30, 40)); A.add("conv%d" % i, "conv", im, .85)
    A.row()
    # Billboards and pachinko fronts, 1024 x 512 and 512 x 512.
    def sky(im, c0, c1): a = np.linspace(0, 1, im.size[1])[:, None, None]; return Image.fromarray(np.broadcast_to((np.array(c0) * (1 - a) + np.array(c1) * a), (im.size[1], im.size[0], 3)).astype("uint8").copy())
    for i, (t, sub, c0, c1, k) in enumerate((("生ビール", "今夜も、乾杯。", (250, 190, 40), (220, 90, 10), "black"), ("カメラ", "一瞬を、永遠に。", (12, 16, 40), (40, 60, 140), "heavy"), ("時計", "正確という美しさ", (8, 8, 10), (40, 40, 46), "mincho"), ("夏の旅", "海まで、二時間。", (30, 120, 220), (250, 180, 150), "round"))):
        im = sky(Image.new("RGB", (1024, 512)), c0, c1); d = ImageDraw.Draw(im)
        if i == 0: d.ellipse((60, 60, 420, 470), fill=(255, 236, 190)); d.rounded_rectangle((150, 130, 330, 430), 20, fill=(240, 160, 20)); d.ellipse((140, 90, 340, 180), fill=(255, 252, 244))
        elif i == 1: d.rounded_rectangle((70, 150, 440, 400), 24, fill=(30, 30, 34)); [d.ellipse((255 - r, 275 - r, 255 + r, 275 + r), fill=(20 + 160 - r, 30 + 170 - r, 90 + 120 - r)) for r in (105, 80, 50, 22)]
        elif i == 2:
            d.ellipse((80, 70, 440, 430), outline=(220, 200, 140), width=12)
            for h in range(12): a = h * math.pi / 6; d.line((260 + 150 * math.sin(a), 250 - 150 * math.cos(a), 260 + 168 * math.sin(a), 250 - 168 * math.cos(a)), fill=(230, 215, 160), width=8)
            d.line((260, 250, 260, 120), fill=(240, 230, 200), width=8); d.line((260, 250, 350, 300), fill=(240, 230, 200), width=10)
        else: d.ellipse((120, 80, 330, 290), fill=(255, 240, 200)); d.polygon([(0, 512), (0, 380), (500, 340), (1024, 400), (1024, 512)], fill=(20, 60, 120))
        centre(d, (480, 90, 990, 330), t, k, (255, 255, 250)); centre(d, (490, 360, 980, 430), sub, "gothic", (255, 250, 235)); A.add("bill%d" % i, "bill", im, .62)
    for i in range(4):
        im = Image.new("RGB", (512, 512), [(150, 10, 40), (20, 20, 90), (200, 120, 10), (90, 10, 110)][i]); d = ImageDraw.Draw(im); g = Image.new("L", (512, 512), 110); q = ImageDraw.Draw(g)
        for a in range(24): t = a * math.pi / 12; d.polygon([(256, 210), (256 + 520 * math.cos(t), 210 + 520 * math.sin(t)), (256 + 520 * math.cos(t + .13), 210 + 520 * math.sin(t + .13))], fill=[(250, 60, 90), (60, 90, 240), (255, 230, 90), (240, 80, 220)][i])
        for x in range(12, 512, 26):
            for y in (10, 332, 500): d.ellipse((x - 7, y - 7, x + 7, y + 7), fill=(255, 250, 200)); q.ellipse((x - 9, y - 9, x + 9, y + 9), fill=255)
        d.rounded_rectangle((40, 90, 472, 300), 30, fill=(255, 250, 235)); q.rounded_rectangle((40, 90, 472, 300), 30, fill=200); centre(d, (62, 110, 450, 280), ["パチンコ", "ゲーム", "カラオケ", "娯楽の殿堂"][i], "black", [(210, 10, 40), (30, 40, 170), (200, 60, 10), (130, 20, 150)][i]); centre(d, (40, 360, 472, 470), ["大当り", "地下一階", "夜通し営業", "本日開店"][i], "black", (255, 240, 90)); A.add("pach%d" % i, "pach", im, g)
    A.row()
    # Expressway guide signs, 512 x 256.
    G = {}
    for k, N in nodes.items():
        if len(N["O"]) < 2: continue
        for i in N["O"]:
            if not ch[i]["ghost"]: G[i] = label_of(i, ch, start)
    for t in sorted(set(G.values()) - {("", "", "")}):
        im = Image.new("RGB", (512, 256), (0, 92, 62)); d = ImageDraw.Draw(im); d.rounded_rectangle((7, 7, 504, 248), 18, outline=(240, 245, 240), width=5); x = 26
        if t[2]: d.rounded_rectangle((24, 40, 122, 138), 16, fill=(240, 245, 240)); centre(d, (30, 48, 116, 130), t[2], "heavy", (0, 80, 54)); x = 136
        elif "出口" in t[0]: d.rectangle((0, 0, 0, 0))
        centre(d, (x, 28, 490, 150), t[0], "heavy", (245, 250, 245)); centre(d, (x, 168, 490, 226), t[1], "gothic", (235, 242, 235), 52); A.add("g:" + t[0], "guide", im, .3)
    # Blue street guides, 512 x 256.
    for i, (l, r) in enumerate((("渋谷", "新宿"), ("銀座", "日本橋"), ("六本木", "虎ノ門"), ("品川", "上野"), ("秋葉原", "神田"), ("青山", "赤坂"), ("新橋", "築地"), ("お台場", "晴海"))):
        im = Image.new("RGB", (512, 256), (10, 58, 150)); d = ImageDraw.Draw(im); d.rounded_rectangle((6, 6, 505, 249), 14, outline=(240, 240, 250), width=5); d.line((256, 232, 256, 60), fill=(240, 240, 250), width=16); d.polygon([(256, 22), (232, 66), (280, 66)], fill=(240, 240, 250)); d.line((170, 150, 342, 150), fill=(240, 240, 250), width=14); d.polygon([(140, 150), (176, 130), (176, 170)], fill=(240, 240, 250)); d.polygon([(372, 150), (336, 130), (336, 170)], fill=(240, 240, 250)); centre(d, (18, 60, 210, 118), l, "heavy", (245, 245, 255)); centre(d, (302, 60, 494, 118), r, "heavy", (245, 245, 255)); A.add("blue%d" % i, "blue", im, .26)
    A.row()
    # Small ones, 256 x 256.
    def small(name, bg, fn, glow): im = Image.new("RGB", (256, 256), bg); fn(ImageDraw.Draw(im)); A.add(name, name.rstrip("0123456789"), im, glow)
    def lim(n): return lambda d: (d.ellipse((8, 8, 248, 248), fill=(245, 245, 245), outline=(200, 20, 30), width=26), centre(d, (52, 72, 204, 184), n, "black", (20, 40, 150)))
    small("speed60", (30, 32, 34), lim("60"), .3); small("speed50", (30, 32, 34), lim("50"), .3); small("chev", (250, 200, 10), lambda d: d.polygon([(40, 10), (130, 10), (216, 128), (130, 246), (40, 246), (126, 128)], fill=(15, 15, 15)), .34)
    u0, v0, u1, v1 = CELL["chev"]; CELL["chevl"] = (u1, v0, u0, v1)
    small("tel", (0, 130, 80), lambda d: (centre(d, (14, 20, 242, 120), "非常", "black", (250, 255, 250)), centre(d, (14, 130, 242, 236), "電話", "black", (250, 255, 250))), .9); small("exit", (0, 150, 90), lambda d: (centre(d, (14, 60, 242, 196), "非常口", "black", (250, 255, 250))), 1.0)
    small("bay", (10, 60, 170), lambda d: (centre(d, (14, 24, 242, 120), "非常", "black", (250, 250, 255)), centre(d, (14, 132, 242, 232), "駐車帯", "black", (250, 250, 255))), .4); small("merge", (250, 205, 20), lambda d: (centre(d, (14, 24, 242, 120), "合流", "black", (20, 20, 20)), centre(d, (14, 132, 242, 232), "注意", "black", (20, 20, 20))), .4)
    small("park", (14, 60, 190), lambda d: (centre(d, (30, 10, 226, 180), "P", "black", (250, 250, 255)), centre(d, (20, 186, 236, 240), "駐車場", "heavy", (250, 250, 255))), .8); small("bath", (20, 30, 90), lambda d: centre(d, (30, 30, 226, 226), "ゆ", "mincho", (250, 250, 250)), .7); small("slow", (250, 205, 20), lambda d: (centre(d, (14, 24, 242, 120), "急カーブ", "black", (20, 20, 20)), centre(d, (14, 132, 242, 232), "速度落せ", "black", (190, 20, 20))), .4)
    for i, (w, c) in enumerate((("居酒屋", (190, 16, 20)), ("ラーメン", (200, 24, 16)), ("やきとり", (236, 232, 220)), ("酒", (236, 230, 214)))):      # lantern skins wrap around once
        im = Image.new("RGB", (256, 256), c); d = ImageDraw.Draw(im); [d.line((0, y, 256, y), fill=tuple(int(v * .8) for v in c), width=3) for y in range(18, 250, 17)]; d.rectangle((0, 0, 256, 13), fill=(12, 12, 12)); d.rectangle((0, 243, 256, 256), fill=(12, 12, 12)); [column(d, (x, 26, x + 76, 232), w, "mincho", (16, 12, 12) if c[1] > 100 else (255, 246, 226)) for x in (26, 154)]; A.add("lan%d" % i, "lantern", im, .9)
    A.im.save(path, "PNG", compress_level=6); log("sign sheet used to row", A.y + A.h, "cells", len(CELL), "guides", len(GROUP.get("guide", []))); json.dump(CELL, open(OUT + "/signs.json", "w"), ensure_ascii=False); atlas_labels.update(G); return G
