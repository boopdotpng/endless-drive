#!/usr/bin/env python
"""Draws the standard road-sign faces into one atlas: data/controls/faces.dat (PNG bytes) and faces.json.
Usage: tools/.venv/bin/python tools/mapdata/controls/faces.py [--sheet=/abs/preview.png]
Generic public designs only. faces.json: name -> [u, v, du, dv, width m, height m, mount height m of the centre]."""
import json, math, os, sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "..", "..", "..", "data", "controls")
SF = "/System/Library/Fonts/"
FONTS = {"b": (SF + "HelveticaNeue.ttc", 1), "c": (SF + "HelveticaNeue.ttc", 4), "n": (SF + "Avenir Next Condensed.ttc", 2), "j": (SF + "ヒラギノ角ゴシック W6.ttc", 0), "a": (SF + "GeezaPro.ttc", 1)}
RED, YEL, GRN, BLU, ORG, BRN, WHT, BLK = (176, 18, 28), (250, 190, 10), (0, 98, 62), (0, 62, 140), (240, 112, 10), (92, 54, 26), (238, 238, 232), (16, 16, 16)
SS, PPM = 3, 230                              # supersampling, pixels per metre
_F = {}
def font(k, px):
    px = max(int(px), 4)
    if (k, px) not in _F: _F[(k, px)] = ImageFont.truetype(FONTS[k][0], px, index=FONTS[k][1])
    return _F[(k, px)]

class Face:
    """Canvas with x in 0..w/h and y in 0..1, so one unit is the height of the sign."""
    def __init__(s, w, h):
        s.w, s.h = w, h; k = min(PPM, 190 / max(w, h) if max(w, h) < 1.3 else 330 / max(w, h)) * SS
        s.S = h * k; s.im = Image.new("RGBA", (round(w * k), round(h * k)), (0, 0, 0, 0)); s.d = ImageDraw.Draw(s.im); s.a = w / h
    def p(s, P): return [(x * s.S, y * s.S) for x, y in P]
    def poly(s, P, c): s.d.polygon(s.p(P), fill=c)
    def box(s, x0, y0, x1, y1, c, r=0.0): s.d.rounded_rectangle([x0 * s.S, y0 * s.S, x1 * s.S, y1 * s.S], r * s.S, fill=c)
    def disc(s, x, y, r, c): s.d.ellipse([(x - r) * s.S, (y - r) * s.S, (x + r) * s.S, (y + r) * s.S], fill=c)
    def line(s, P, c, w):
        s.d.line(s.p(P), fill=c, width=int(w * s.S), joint="curve")
        for x, y in (P[0], P[-1]): s.disc(x, y, w / 2, c)
    def text(s, t, x, y, size, c, f="b", fit=0.0):
        """Capital height is `size`; centred on x, y; squeezed to `fit` wide."""
        F = font(f, size * s.S * 1.39); b = s.d.textbbox((0, 0), t, font=F, anchor="ls")
        if fit and (b[2] - b[0]) > fit * s.S: F = font(f, size * s.S * 1.39 * fit * s.S / (b[2] - b[0])); b = s.d.textbbox((0, 0), t, font=F, anchor="ls")
        s.d.text((x * s.S - (b[0] + b[2]) / 2, y * s.S - (b[1] + b[3]) / 2), t, font=F, fill=c, anchor="ls")
    def arrow(s, P, c, w, head=.13):
        a, b = P[-2], P[-1]; L = math.dist(a, b); d = ((b[0] - a[0]) / L, (b[1] - a[1]) / L); e = (b[0] - d[0] * head * .8, b[1] - d[1] * head * .8)
        s.d.line(s.p(P[:-1] + [e]), fill=c, width=int(w * s.S), joint="curve"); n = (-d[1], d[0]); q = head * .72
        s.poly([b, (b[0] - d[0] * head * 1.15 + n[0] * q, b[1] - d[1] * head * 1.15 + n[1] * q), (b[0] - d[0] * head * 1.15 - n[0] * q, b[1] - d[1] * head * 1.15 - n[1] * q)], c)

def ngon(n, r, rot=0.0, cx=.5, cy=.5): return [(cx + r * math.cos(2 * math.pi * i / n + rot), cy + r * math.sin(2 * math.pi * i / n + rot)) for i in range(n)]
F = {}                                        # name -> (Face, mount height)
def face(name, w, h, mount=2.45):
    f = Face(w, h); F[name] = (f, mount); return f

def rect(name, w, h, bg=WHT, fg=BLK, mount=2.45, r=.05):
    f = face(name, w, h, mount); f.box(0, 0, f.a, 1, bg, r); m = .028; f.box(m, m, f.a - m, 1 - m, fg, r * .8); f.box(m * 2, m * 2, f.a - m * 2, 1 - m * 2, bg, r * .6); return f
def diamond(name, bg=YEL, mount=2.5):
    f = face(name, 1.06, 1.06, mount); q = lambda r: [(.5, .5 - r), (.5 + r, .5), (.5, .5 + r), (.5 - r, .5)]
    f.poly(q(.5), bg); f.poly(q(.475), BLK); f.poly(q(.452), bg); return f
def lines(f, T, size=.13, c=BLK, k="c", gap=1.45, fit=.8, cy=.5):
    y = cy - (len(T) - 1) * size * gap / 2
    for t in T: f.text(t, f.a / 2, y, size, c, k, fit * f.a if fit < 5 else 0); y += size * gap
def person(f, x, y, k, c, step=1.0):
    f.disc(x, y - .30 * k, .065 * k, c); f.line([(x, y - .2 * k), (x - .01 * k, y + .02 * k)], c, .11 * k)
    f.line([(x, y + .02 * k), (x + .12 * k * step, y + .16 * k), (x + .13 * k * step, y + .33 * k)], c, .055 * k); f.line([(x - .01 * k, y + .02 * k), (x - .07 * k * step, y + .18 * k), (x - .17 * k * step, y + .31 * k)], c, .055 * k)
    f.line([(x, y - .18 * k), (x + .13 * k * step, y - .06 * k), (x + .19 * k * step, y - .08 * k)], c, .04 * k); f.line([(x, y - .18 * k), (x - .1 * k * step, y - .04 * k), (x - .09 * k * step, y + .05 * k)], c, .04 * k)

def us():
    f = face("stop", .76, .76, 2.3); f.poly(ngon(8, .54, math.pi / 8), WHT); f.poly(ngon(8, .505, math.pi / 8), RED); f.text("STOP", .5, .5, .29, WHT, "c", .84)
    f = rect("all_way", .46, .16, RED, WHT, 1.8); f.text("ALL WAY", f.a / 2, .5, .5, WHT, "c", f.a * .82)
    f = face("yield", .92, .8, 2.3); a = f.a; f.poly([(0, .02), (a, .02), (a / 2, 1)], RED); f.poly([(a * .2, .15), (a * .8, .15), (a / 2, .74)], WHT); f.text("YIELD", a / 2, .25, .105, RED, "c")
    for v in range(15, 70, 5):
        f = rect("speed_%d" % v, .61, .76); f.text("SPEED", f.a / 2, .17, .12, BLK, "c"); f.text("LIMIT", f.a / 2, .35, .12, BLK, "c"); f.text(str(v), f.a / 2, .7, .36, BLK, "c")
    for v in range(15, 55, 5):
        f = rect("adv_%d" % v, .46, .46, YEL, BLK, 1.72); f.text(str(v), .5, .39, .38, BLK, "c"); f.text("M.P.H.", .5, .78, .13, BLK, "c")
    for sfx, m in (("l", -1), ("r", 1)):
        X = lambda P: [(.5 + m * (x - .5), y) for x, y in P]
        diamond("curve_" + sfx).arrow(X([(.42, .76), (.42, .62), (.44, .52), (.5, .42), (.62, .3)]), BLK, .075); diamond("turn_" + sfx).arrow(X([(.38, .74), (.38, .47), (.42, .42), (.47, .42), (.72, .42)]), BLK, .075)
        diamond("winding_" + sfx).arrow(X([(.45, .84), (.45, .74), (.57, .62), (.57, .55), (.43, .44), (.43, .37), (.56, .19)]), BLK, .07)
        f = face("chevron_" + sfx, .61, .76, 1.75); a = f.a; f.box(0, 0, a, 1, YEL, .04); f.poly([(a / 2 + m * (x - a / 2), y) for x, y in [(.08, .06), (.4, .06), (.72, .5), (.4, .94), (.08, .94), (.4, .5)]], BLK)
        f = rect("one_way_" + sfx, .92, .31, BLK, WHT, 2.75); a = f.a; f.poly([(a / 2 + m * (x - a / 2), y) for x, y in [(.2, .26), (a - .75, .26), (a - .75, .1), (a - .16, .5), (a - .75, .9), (a - .75, .74), (.2, .74)]], WHT); f.text("ONE WAY", a / 2 - m * .13, .5, .25, BLK, "c", 1.55)
        f = rect("no_turn_" + sfx, .61, .61, WHT, BLK, 2.6); f.arrow([(.5 + m * (x - .5), y) for x, y in [(.38, .8), (.38, .42), (.74, .42)]], BLK, .09); f.d.ellipse([.1 * f.S, .1 * f.S, .9 * f.S, .9 * f.S], outline=RED, width=int(.075 * f.S)); f.line([(.23, .23), (.77, .77)], RED, .075)
    f = diamond("merge"); f.arrow([(.45, .8), (.45, .2)], BLK, .08); f.line([(.66, .72), (.64, .6), (.5, .47)], BLK, .07)
    f = diamond("ped"); person(f, .5, .5, .82, BLK)
    f = diamond("signal_ahead"); f.box(.4, .24, .6, .76, BLK, .05)
    for i, c in enumerate((RED, YEL, (0, 130, 70))): f.disc(.5, .335 + .165 * i, .062, c)
    f = diamond("deer"); f.poly([(.26, .5), (.33, .44), (.56, .43), (.64, .33), (.62, .27), (.67, .3), (.74, .31), (.76, .35), (.70, .38), (.66, .5), (.72, .62), (.70, .64), (.61, .55), (.42, .56), (.36, .68), (.28, .74), (.27, .72), (.32, .64), (.3, .56)], BLK)
    for P in ([(.64, .29), (.6, .2), (.55, .17)], [(.61, .22), (.63, .16)], [(.68, .29), (.71, .2), (.76, .17)], [(.71, .21), (.69, .16)]): f.line(P, BLK, .017)
    f = diamond("rocks"); f.poly([(.24, .72), (.24, .4), (.33, .34), (.38, .5), (.47, .58), (.5, .7), (.62, .72)], BLK)
    for x, y, r in ((.46, .34, .04), (.55, .45, .05), (.63, .6, .055), (.72, .69, .035)): f.poly(ngon(6, r, x * 9, x, y), BLK)
    for n, T, bg in (("bridge_ices", ["BRIDGE", "ICES BEFORE", "ROAD"], YEL), ("dead_end", ["DEAD", "END"], YEL), ("road_work", ["ROAD", "WORK", "AHEAD"], ORG), ("bump", ["BUMP"], YEL), ("stop_ahead", ["STOP", "AHEAD"], YEL), ("dip", ["DIP"], YEL), ("detour", ["DETOUR", "AHEAD"], ORG)):
        lines(diamond(n, bg), T, {1: .2, 2: .17, 3: .115}[len(T)], fit={1: .7, 2: .54, 3: .7}[len(T)])
    f = diamond("workers", ORG); person(f, .43, .46, .55, BLK); f.line([(.5, .4), (.7, .62)], BLK, .03); f.poly([(.6, .68), (.7, .56), (.8, .68)], BLK)
    f = face("school", .92, .92, 2.5); f.poly([(.5, 0), (1, .42), (1, 1), (0, 1), (0, .42)], BLK); f.poly([(.5, .04), (.965, .435), (.965, .965), (.035, .965), (.035, .435)], YEL); person(f, .36, .6, .62, BLK); person(f, .66, .64, .5, BLK)
    f = rect("school_plate", .61, .25, YEL, BLK, 1.86); f.text("SCHOOL", f.a / 2, .5, .46, BLK, "c", f.a * .82)
    f = rect("no_parking", .31, .46, WHT, RED, 2.2); lines(f, ["NO", "PARKING", "ANY", "TIME"], .15, RED, fit=.8)
    f = rect("no_standing", .31, .46, WHT, RED, 2.2); lines(f, ["NO", "STANDING", "7AM - 7PM", "EXCEPT SUNDAY"], .12, RED, fit=.8, gap=1.6)
    f = face("no_entry", .76, .76, 2.3); f.box(0, 0, 1, 1, WHT, .04); f.disc(.5, .5, .47, RED); f.box(.14, .42, .86, .58, WHT); f.text("DO NOT", .5, .28, .13, WHT, "c"); f.text("ENTER", .5, .73, .13, WHT, "c")
    f = rect("wrong_way", .92, .61, RED, WHT); lines(f, ["WRONG", "WAY"], .28, WHT)
    f = rect("keep_right", .61, .76); f.poly([(.12, .9), (.12, .36), (.2, .24), (.28, .36), (.28, .9)], BLK); f.arrow([(.4, .12), (.42, .3), (.58, .5), (.58, .78)], BLK, .08)
    f = rect("overlook", 1.5, .62, BRN, WHT, 2.0); f.text("SCENIC", f.a * .38, .32, .19, WHT, "c"); f.text("OVERLOOK", f.a * .38, .68, .19, WHT, "c", f.a * .6); f.arrow([(f.a * .8, .7), (f.a * .8, .45), (f.a * .94, .28)], WHT, .09, .2)
    f = rect("overlook_mile", 1.5, .62, BRN, WHT, 2.0); lines(f, ["OVERLOOK", "1/2 MILE"], .2, WHT)
    f = rect("mile", .3, .76, GRN, WHT, 1.35); f.text("MILE", f.a / 2, .15, .1, WHT, "c", f.a * .76)
    f = face("mile_post", .3, .86, .75); f.box(0, 0, f.a, 1, (150, 146, 134), .12)        # concrete parkway post
    for n in range(10):
        for k, c in (("dw", WHT), ("dk", BLK)): f = face("%s_%d" % (k, n), .13, .2, 0); f.text(str(n), f.a / 2, .5, .92, c, "c")
    f = rect("exit", 1.0, .76, GRN, WHT, 2.0); f.text("EXIT", f.a / 2, .28, .26, WHT, "c"); f.arrow([(.45, .86), (.72, .56)], WHT, .1, .22)
    f = rect("ped_us", .46, .46, BLK, (60, 60, 60)); f.text("PUSH", .5, .3, .2, WHT, "c"); f.text("BUTTON", .5, .65, .18, WHT, "c", .8)
    # Blank route markers; numbers are added below for every route that occurs.
def shield(name, kind, num):
    f = face(name, .61 if len(num) < 3 else .76, .61, 2.35); a = f.a; c = a / 2
    def crest(k, col): f.poly([(c + (x - .5) * a * k, .5 + (y - .5) * k) for x, y in [(.03, .1), (.16, .03), (.3, .09), (.5, .02), (.7, .09), (.84, .03), (.97, .1), (.9, .3), (.97, .55), (.86, .8), (.5, .98), (.14, .8), (.03, .55), (.1, .3)]], col)
    if kind == "I": crest(1, WHT); crest(.93, BLU); f.poly([(c + (x - .5) * a * .93, y) for x, y in [(.03, .13), (.16, .07), (.3, .12), (.5, .06), (.7, .12), (.84, .07), (.97, .13), (.915, .28), (.085, .28)]], RED); f.text("INTERSTATE", c, .2, .075, WHT, "c", a * .7); f.text(num, c, .57, .4, WHT, "c", a * .68)
    elif kind == "US": f.box(0, 0, a, 1, BLK, .04); crest(.94, WHT); f.text(num, c, .5, .46, BLK, "c", a * .66)
    elif kind == "CA": f.poly([(c + (x - .5) * a, y) for x, y in [(.5, 0), (.62, .1), (.88, .42), (.99, .78), (.9, .92), (.5, 1), (.1, .92), (.01, .78), (.12, .42), (.38, .1)]], (0, 110, 70)); f.text(num, c, .62, .42, WHT, "c", a * .6)
    elif kind == "NC": f.box(0, 0, a, 1, BLK, .04); f.poly([(c, .02), (a - .02, .5), (c, .98), (.02, .5)], WHT); f.text(num, c, .5, .36, BLK, "c", a * .56)
    elif kind == "NY": f.box(0, 0, a, 1, BLK, .04); crest(.94, WHT); f.text(num, c, .53, .42, BLK, "c", a * .66)
    elif kind == "E": f.box(0, 0, a, 1, WHT, .1); f.box(.03, .03, a - .03, .97, (0, 78, 140), .09); f.text(num, c, .5, .36, WHT, "c", a * .8)
    elif kind == "JN": f.poly([(c - a * .49, .16), (c - a * .3, .03), (c + a * .3, .03), (c + a * .49, .16), (c + a * .36, .66), (c, .98), (c - a * .36, .66)], WHT); f.poly([(c - a * .45, .18), (c - a * .29, .07), (c + a * .29, .07), (c + a * .45, .18), (c + a * .33, .64), (c, .93), (c - a * .33, .64)], BLU); f.text("国道", c, .2, .11, WHT, "j"); f.text(num, c, .5, .32, WHT, "c", a * .56)
    elif kind == "JP": f.poly(ngon(6, .5, 0, c, .5), WHT); f.poly(ngon(6, .465, 0, c, .5), BLU); f.text("都道", c, .25, .1, WHT, "j"); f.text(num, c, .56, .28, WHT, "c", a * .66)
    else: f.box(0, 0, a, 1, BLK, .04); f.disc(c, .5, .47, WHT); f.text(num, c, .5, .42, BLK, "c", a * .7)

def jp():
    f = face("jp_stop", .8, .7, 2.2); a = f.a; f.poly([(0, .02), (a, .02), (a / 2, 1)], WHT); f.poly([(.06, .055), (a - .06, .055), (a / 2, .93)], RED); f.text("止まれ", a / 2, .24, .17, WHT, "j", a * .6)
    f = face("jp_yield", .8, .7, 2.2); a = f.a; f.poly([(0, .02), (a, .02), (a / 2, 1)], RED); f.poly([(.16, .11), (a - .16, .11), (a / 2, .8)], WHT); f.text("徐行", a / 2, .27, .16, BLU, "j", a * .5)
    for v in (20, 30, 40, 50, 60, 80):
        f = face("kmh_%d" % v, .6, .6, 2.3); f.disc(.5, .5, .5, WHT); f.disc(.5, .5, .48, RED); f.disc(.5, .5, .37, WHT); f.text(str(v), .5, .5, .36, BLU, "c")
    f = face("jp_noparking", .6, .6, 2.3); f.disc(.5, .5, .5, WHT); f.disc(.5, .5, .48, RED); f.disc(.5, .5, .39, BLU); f.line([(.22, .22), (.78, .78)], RED, .09)
    f = face("jp_noentry", .6, .6, 2.3); f.disc(.5, .5, .5, WHT); f.disc(.5, .5, .48, RED); f.box(.16, .42, .84, .58, WHT)
    f = face("jp_ped", .7, .7, 2.3); f.poly([(.5, 0), (1, .4), (.84, 1), (.16, 1), (0, .4)], WHT); f.poly([(.5, .035), (.965, .415), (.815, .97), (.185, .97), (.035, .415)], BLU); f.poly([(.5, .14), (.8, .78), (.2, .78)], WHT); person(f, .5, .55, .5, BLK)
    for i in range(3): f.box(.3 + i * .15, .81, .4 + i * .15, .87, WHT)
    f = face("jp_oneway_r", .9, .3, 2.5); a = f.a; f.box(0, 0, a, 1, BLU, .06); P = [(.25, .32), (a - .85, .32), (a - .85, .12), (a - .2, .5), (a - .85, .88), (a - .85, .68), (.25, .68)]; f.poly(P, WHT); f.text("一方通行", a / 2 - .2, .5, .2, BLU, "j", 1.5)
    f = face("jp_oneway_l", .9, .3, 2.5); f.box(0, 0, a, 1, BLU, .06); f.poly([(a - x, y) for x, y in P], WHT); f.text("一方通行", a / 2 + .2, .5, .2, BLU, "j", 1.5)
    for s, m in (("l", -1), ("r", 1)):
        f = diamond("jp_curve_" + s); f.arrow([(.5 + m * (x - .5), y) for x, y in [(.42, .76), (.42, .62), (.44, .52), (.5, .42), (.62, .3)]], BLK, .075)
    f = face("jp_work", .8, .7, 1.9); a = f.a; f.poly([(a / 2, 0), (a, 1), (0, 1)], BLK); f.poly([(a / 2, .07), (a - .055, .965), (.055, .965)], YEL); person(f, a / 2, .66, .48, BLK)
def ae():
    f = face("ae_stop", .8, .8, 2.3); f.poly(ngon(8, .54, math.pi / 8), WHT); f.poly(ngon(8, .505, math.pi / 8), RED); f.text("\uFED2\uFED7", .5, .32, .17, WHT, "a"); f.text("STOP", .5, .66, .22, WHT, "c", .8)
    f = face("ae_yield", .92, .8, 2.3); a = f.a; f.poly([(0, .02), (a, .02), (a / 2, 1)], RED); f.poly([(a * .15, .115), (a * .85, .115), (a / 2, .81)], WHT)
    for v in (25, 30, 40, 60, 70, 80, 90, 100, 120):
        f = face("ae_kmh_%d" % v, .75, .75, 2.4); f.disc(.5, .5, .5, WHT); f.disc(.5, .5, .49, RED); f.disc(.5, .5, .39, WHT); f.text(str(v), .5, .5, .36 if v < 100 else .3, BLK, "c")
    f = face("ae_ped", .75, .75, 2.4); f.box(0, 0, 1, 1, WHT, .05); f.box(.03, .03, .97, .97, BLU, .05); f.poly([(.5, .13), (.88, .84), (.12, .84)], WHT); person(f, .5, .6, .52, BLK)
    f = face("ae_noentry", .75, .75, 2.4); f.disc(.5, .5, .5, WHT); f.disc(.5, .5, .48, RED); f.box(.16, .42, .84, .58, WHT)
    for s, m in (("l", -1), ("r", 1)):
        f = face("ae_curve_" + s, .9, .8, 2.4); a = f.a; f.poly([(a / 2, 0), (a, 1), (0, 1)], RED); f.poly([(a / 2, .17), (a - .17, .9), (.17, .9)], WHT); f.arrow([(a / 2 + m * (x - .5), y) for x, y in [(.44, .85), (.44, .7), (.48, .58), (.58, .46)]], BLK, .07, .1)

def lamps():
    """Lit legends of the pedestrian signals: colour on nothing."""
    f = face("pw_us", .3, .3, 0); f.text("WALK", .5, .5, .3, (235, 240, 255), "c", .84)
    f = face("pd_us", .3, .3, 0); f.text("DONT", .5, .3, .27, (255, 92, 16), "c", .84); f.text("WALK", .5, .7, .27, (255, 92, 16), "c", .84)
    for k, g, r in (("led", (225, 240, 255), (255, 80, 12)), ("jp", (30, 235, 170), (255, 30, 22))):
        f = face("pw_" + k, .3, .3, 0); person(f, .5, .53, 1.15, g); f = face("pd_" + k, .3, .3, 0)
        if k == "jp":
            f.disc(.5, .17, .09, r); f.box(.4, .28, .6, .6, r, .05); f.box(.42, .55, .49, .92, r, .02); f.box(.51, .55, .58, .92, r, .02); f.box(.32, .29, .38, .6, r, .02); f.box(.62, .29, .68, .6, r, .02)
        else:
            f.box(.33, .45, .68, .88, r, .1)
            for i, y in enumerate((.2, .12, .13, .2)): f.box(.33 + i * .09, y, .4 + i * .09, .6, r, .035)
            f.line([(.68, .7), (.79, .5)], r, .075)

def routes():
    """Route numbers present in the raw road data of every map, plus those of the scenic routes."""
    import refs
    for kind, num in refs.all_refs(): shield("%s_%s" % (kind, num), kind, num)

def main():
    sys.path.insert(0, HERE); us(); jp(); ae(); lamps(); routes()
    with ThreadPoolExecutor() as ex: small = dict(zip(F, ex.map(lambda k: F[k][0].im.resize((max(F[k][0].im.width // SS, 1), max(F[k][0].im.height // SS, 1)), Image.LANCZOS), F)))
    W, PAD = 2048, 6; x = y = PAD; row = 0; at = {}
    for k in sorted(small, key=lambda k: (-small[k].height, k)):
        im = small[k]
        if x + im.width + PAD > W: x = PAD; y += row + PAD; row = 0
        at[k] = (x, y); x += im.width + PAD; row = max(row, im.height)
    H = (y + row + PAD + 63) // 64 * 64; atlas = Image.new("RGBA", (W, H), (128, 128, 128, 0))
    for k, (x, y) in at.items():
        # Bleed the edge colour outwards so mipmaps never pick up a dark fringe.
        im = small[k]; solid = Image.new("RGBA", im.size); solid.paste(im, (0, 0)); bleed = im.resize((max(im.width // 12, 1), max(im.height // 12, 1)), Image.BOX).resize((im.width + PAD, im.height + PAD))
        a = bleed.getchannel("A").point(lambda v: 0); r, g, b, al = bleed.split(); flat = Image.merge("RGBA", (r, g, b, a)); flat.paste(im, (PAD // 2, PAD // 2), im.getchannel("A")); al = Image.new("L", flat.size, 0); al.paste(im.getchannel("A"), (PAD // 2, PAD // 2)); flat.putalpha(al)
        atlas.paste(flat, (x - PAD // 2, y - PAD // 2))
    os.makedirs(OUT, exist_ok=True); atlas.save(OUT + "/faces.tmp", "PNG"); os.replace(OUT + "/faces.tmp", OUT + "/faces.dat")
    idx = {k: [round(v, 6) for v in (at[k][0] / W, at[k][1] / H, small[k].width / W, small[k].height / H, F[k][0].w, F[k][0].h, F[k][1])] for k in F}
    json.dump(idx, open(OUT + "/faces.json", "w"), separators=(",", ":")); print("faces", len(idx), "atlas", W, H)
    for a in sys.argv:
        if a.startswith("--sheet="): bg = Image.new("RGBA", (W, H), (70, 80, 90, 255)); bg.alpha_composite(atlas); bg.convert("RGB").save(a[8:])
if __name__ == "__main__": main()
