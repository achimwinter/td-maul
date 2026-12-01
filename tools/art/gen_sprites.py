"""Gebäude (4 Typen x 4 Stufen), Türme-Köpfe, Burg, Gegner (animiert), Effekte -> ein Atlas."""
import math
import random
from PIL import Image, ImageFilter
from canvas import Canvas, Atlas, silhouette
import palette as P
import gen_towers

B = 48   # Gebäude-Zelle (Kachelmitte bei (24, 32))
TIERS = 4
O = P.OUTLINE


def brick_lines(c, x0, y0, x1, y1, col, step=5):
    y = y0 + step
    row = 0
    while y < y1:
        c.line([(x0 + 1, y), (x1 - 1, y)], col, 0.6)
        x = x0 + (3 if row % 2 else 6)
        while x < x1 - 1:
            c.line([(x, y - step), (x, y)], col, 0.6)
            x += 6
        y += step
        row += 1


# ---------------------------------------------------------------- Einzelturm

def tower_single(t):
    c = Canvas(B, B)
    w = 11 + (1 if t >= 3 else 0)   # halbe Breite
    c.ell(24, 42, w + 4, 4.5, fill=P.STONE_DARK, outline=O, ow=0.8)             # Sockel
    c.rect(24 - w, 17, 24 + w, 43, fill=P.STONE, outline=O, r=2, ow=1)           # Schaft
    c.rect(24 - w + 2, 19, 24 - w + 6, 41, fill=P.STONE_LIGHT)                   # Licht links
    brick_lines(c, 24 - w, 17, 24 + w, 43, P.STONE_DARK)
    c.rect(24 - w - 2, 14, 24 + w + 2, 20, fill=P.STONE_LIGHT, outline=O, r=1.2)  # Plattform
    for i in range(4):                                                            # Zinnen
        x = 24 - w - 1 + i * ((2 * w + 2) / 3.2)
        c.rect(x, 10, x + 3.6, 15, fill=P.STONE_LIGHT, outline=O, r=0.5, ow=0.8)
    # Tür + Schießscharte
    c.rect(21, 34, 27, 43, fill=P.WOOD_DARK, outline=O, r=2.5, ow=0.8)
    c.rect(23, 24, 25, 30, fill=P.INK)
    if t >= 1:   # blauer Wimpel
        c.line([(24 + w - 1, 10), (24 + w - 1, 0)], P.WOOD_DARK, 1)
        c.poly([(24 + w - 0.5, 1), (24 + w + 6, 3.5), (24 + w - 0.5, 6)], fill=P.BLUE, outline=O, ow=0.6)
    if t >= 2:   # Stahlbänder
        for y in (24, 36):
            c.rect(24 - w, y, 24 + w, y + 2.2, fill=P.STONE_DEEP, outline=O, ow=0.5)
    if t >= 3:   # Gold + Leuchtfenster
        c.rect(24 - w - 2, 14, 24 + w + 2, 16, fill=P.GOLD, outline=O, ow=0.6)
        c.ell(24, 27, 3, 3, fill=P.BLUE_LIGHT, outline=P.GOLD_DARK, ow=0.8)
        c.pt(24, 27, P.WHITE, 1.4)
    return c.done()


def head_single(t):
    """Kanone, zeigt nach rechts (+x), Drehpunkt = Bildmitte."""
    c = Canvas(24, 24)
    L = 9 + t * 1.5
    c.rect(12 - 1, 12 - 3.2, 12 + L + 1, 12 + 3.2, fill=P.STONE_DEEP, outline=O, r=1.5, ow=0.9)
    c.rect(12 + L - 2.5, 12 - 4.2, 12 + L + 1.2, 12 + 4.2, fill=P.STONE_DARK, outline=O, r=1, ow=0.8)
    c.ell(12, 12, 6.2, 6.2, fill=P.BLUE_DARK, outline=O, ow=1)
    c.ell(11, 11, 3.4, 3.4, fill=P.BLUE)
    c.pt(10, 10, P.BLUE_LIGHT, 1.2)
    if t >= 2:
        c.rect(12 + 3, 12 - 3.2, 12 + 5, 12 + 3.2, fill=P.GOLD, outline=O, ow=0.5)
    return c.done()


# ---------------------------------------------------------------- Flächenturm

def tower_area(t):
    c = Canvas(B, B)
    c.ell(24, 42, 17, 5, fill=P.ORANGE_DARK, outline=O, ow=0.8)
    # breiter, gedrungener Turm mit Flachdach
    c.poly([(11, 42), (14, 20), (34, 20), (37, 42)], fill=P.BROWN, outline=O, ow=1)
    c.poly([(14, 20), (17, 20), (14, 42), (11, 42)], fill=P.hx("c98a4e"))
    brick_lines(c, 13, 20, 35, 42, P.BROWN_DARK, 5)
    c.rect(11, 17, 37, 23, fill=P.ORANGE_DARK, outline=O, r=1.5)
    c.rect(13, 18, 35, 20, fill=P.ORANGE)
    c.rect(20, 33, 28, 43, fill=P.WOOD_DARK, outline=O, r=3, ow=0.8)
    # Runen
    glow = P.ORANGE_LIGHT if t >= 1 else P.BROWN_DARK
    c.line([(19, 26), (22, 29), (19, 31)], glow, 0.9)
    c.line([(29, 26), (26, 29), (29, 31)], glow, 0.9)
    if t >= 1:   # Ring
        c.ell(24, 20, 14, 3, outline=P.GOLD_DARK, ow=1)
    if t >= 2:
        for sx in (11, 37):
            c.poly([(sx - 3, 22), (sx, 11), (sx + 3, 22)], fill=P.ORANGE_DARK, outline=O, ow=0.8)
            c.pt(sx, 11, P.ORANGE_LIGHT, 1.2)
    if t >= 3:
        c.rect(11, 17, 37, 19.5, fill=P.GOLD, outline=O, ow=0.6)
        c.ell(24, 30, 3, 3, fill=P.ORANGE_LIGHT, outline=P.GOLD_DARK, ow=0.8)
    return c.done()


def head_area(t):
    """Magische Kugel in Fassung."""
    c = Canvas(24, 24)
    r = 6.5 + t * 0.6
    for a in (-0.9, 0.0, 0.9):
        c.line([(12 + a * 7, 18), (12 + a * 4, 12)], P.STONE_DEEP, 1.6)
    c.ell(12, 11, r + 1.4, r + 1.4, fill=P.ORANGE_DARK, outline=O, ow=1)
    c.ell(12, 11, r, r, fill=P.ORANGE)
    c.ell(11, 9.5, r * 0.6, r * 0.6, fill=P.ORANGE_LIGHT)
    c.pt(9.5, 8, P.WHITE, 1.3)
    return c.done()


# ---------------------------------------------------------------- Goldmine

def gold_pile(c, cx, cy, n, rng):
    for i in range(n):
        x = cx + rng.uniform(-4.5, 4.5)
        y = cy + rng.uniform(-2.5, 2)
        c.ell(x, y, 2.4, 2, fill=P.GOLD, outline=P.GOLD_DARK, ow=0.6)
        c.pt(x - 0.7, y - 0.7, P.GOLD_LIGHT, 0.7)


def utility_gold(t):
    rng = random.Random(40 + t)
    c = Canvas(B, B)
    c.ell(24, 42, 18, 5, fill=P.hx("7e6a3a"), outline=O, ow=0.8)
    roof = P.GOLD if t >= 3 else P.RED_DARK
    c.rect(10, 22, 38, 43, fill=P.WOOD, outline=O, r=1.5)
    for x in range(14, 38, 5):
        c.line([(x, 23), (x, 42)], P.WOOD_DARK, 0.6)
    c.poly([(7, 24), (24, 8), (41, 24)], fill=roof, outline=O, ow=1)
    c.poly([(11, 24), (24, 12), (24, 24)], fill=(roof[0] + 25 if roof[0] < 230 else 255, roof[1] + 20, roof[2] + 12, 255))
    c.rect(19, 31, 29, 43, fill=P.INK, outline=O, r=4, ow=0.8)        # Stolleneingang
    c.rect(18, 29, 30, 32, fill=P.WOOD_DARK, outline=O, ow=0.5)
    gold_pile(c, 14 if t < 2 else 13, 42, 2 + t * 2, rng)
    if t >= 1:   # Loren
        c.rect(30, 36, 41, 42, fill=P.STONE_DARK, outline=O, r=1.5, ow=0.8)
        c.ell(33, 43, 1.8, 1.8, fill=P.INK)
        c.ell(38, 43, 1.8, 1.8, fill=P.INK)
        gold_pile(c, 35.5, 36, 2 + t, rng)
    if t >= 2:   # Schild
        c.rect(30, 13, 38, 19, fill=P.GOLD, outline=O, r=1, ow=0.7)
        c.pt(34, 16, P.GOLD_DARK, 1.3)
    if t >= 3:
        for x, y in ((8, 14), (40, 10), (24, 3)):
            c.poly([(x, y - 3), (x + 1, y - 1), (x + 3, y), (x + 1, y + 1), (x, y + 3), (x - 1, y + 1),
                    (x - 3, y), (x - 1, y - 1)], fill=P.GOLD_LIGHT)
    return c.done()


# ---------------------------------------------------------------- Erfahrungsquelle

def crystal(c, cx, base_y, h, wd, col, hi, dk):
    pts = [(cx - wd, base_y), (cx - wd * 0.6, base_y - h * 0.7), (cx, base_y - h),
           (cx + wd * 0.6, base_y - h * 0.7), (cx + wd, base_y)]
    c.poly(pts, fill=col, outline=O, ow=0.8)
    c.poly([(cx, base_y - h), (cx + wd * 0.6, base_y - h * 0.7), (cx + wd, base_y), (cx, base_y)], fill=dk)
    c.line([(cx - wd * 0.4, base_y - h * 0.3), (cx - wd * 0.25, base_y - h * 0.7)], hi, 1.0)


def utility_exp(t):
    c = Canvas(B, B)
    c.ell(24, 42, 18, 5, fill=P.STONE_DARK, outline=O, ow=0.8)
    c.rect(11, 33, 37, 44, fill=P.STONE, outline=O, r=2.5)           # Sockel
    c.rect(14, 28, 34, 35, fill=P.STONE_LIGHT, outline=O, r=2)
    brick_lines(c, 11, 36, 37, 44, P.STONE_DARK, 4)
    if t == 0:
        crystal(c, 24, 29, 14, 5, P.PURPLE, P.PURPLE_LIGHT, P.PURPLE_DARK)
    elif t == 1:
        crystal(c, 24, 29, 21, 7, P.PURPLE, P.PURPLE_LIGHT, P.PURPLE_DARK)
    else:
        crystal(c, 16, 29, 14, 4.5, P.PURPLE_DARK, P.PURPLE_LIGHT, P.hx("4b2a94"))
        crystal(c, 32, 29, 15, 4.5, P.PURPLE_DARK, P.PURPLE_LIGHT, P.hx("4b2a94"))
        crystal(c, 24, 30, 24 + (t - 2) * 3, 7, P.PURPLE, P.PURPLE_LIGHT, P.PURPLE_DARK)
    if t >= 1:   # Runenring
        c.ell(24, 40, 14, 3.2, outline=P.PURPLE_LIGHT, ow=0.8)
    if t >= 3:
        for ang in range(0, 360, 45):
            a = math.radians(ang)
            c.pt(24 + math.cos(a) * 14, 40 + math.sin(a) * 3.2, P.WHITE, 0.9)
    return c.done()


# ---------------------------------------------------------------- Burg

def castle():
    c = Canvas(72, 72)
    c.ell(36, 62, 31, 8, fill=(0, 0, 0, 70))
    # Mauer
    c.rect(8, 40, 64, 62, fill=P.STONE, outline=O, r=2)
    brick_lines(c, 8, 40, 64, 62, P.STONE_DARK, 5)
    for i in range(7):
        c.rect(9 + i * 8, 36, 14 + i * 8, 42, fill=P.STONE_LIGHT, outline=O, r=0.6, ow=0.8)
    # Bergfried
    c.rect(24, 16, 48, 58, fill=P.STONE_LIGHT, outline=O, r=2)
    c.rect(24, 16, 30, 58, fill=P.hx("dfe3e9"))
    brick_lines(c, 24, 16, 48, 58, P.STONE, 6)
    c.poly([(20, 20), (36, 2), (52, 20)], fill=P.BLUE, outline=O, ow=1.1)
    c.poly([(26, 19), (36, 5), (36, 19)], fill=P.BLUE_LIGHT)
    # Ecktürme
    for x in (3, 55):
        c.rect(x, 26, x + 14, 62, fill=P.STONE, outline=O, r=2)
        brick_lines(c, x, 26, x + 14, 62, P.STONE_DARK, 5)
        c.poly([(x - 2, 29), (x + 7, 12), (x + 16, 29)], fill=P.BLUE_DARK, outline=O, ow=1)
        c.rect(x + 5, 36, x + 9, 43, fill=P.INK)
    # Tor
    c.rect(29, 44, 43, 62, fill=P.WOOD_DARK, outline=O, r=6.5, ow=1)
    for x in (33, 36, 39):
        c.line([(x, 46), (x, 62)], P.INK, 0.8)
    c.rect(33, 25, 39, 33, fill=P.INK, outline=O, r=3, ow=0.8)
    c.ell(36, 22, 2, 2, fill=P.GOLD, outline=P.GOLD_DARK, ow=0.5)
    return c.done()


def flag(frame):
    c = Canvas(14, 10)
    w = [0.0, 1.5, 0.0, -1.5][frame]
    c.poly([(0, 1), (6, 1 + w), (13, 3 - w), (6, 5 + w), (0, 8)], fill=P.RED, outline=O, ow=0.6)
    c.line([(0.5, 1), (0.5, 9)], P.WOOD_DARK, 1)
    return c.done()


# ---------------------------------------------------------------- Gegner (24x24, 4 Laufframes)

ENEMY_COLORS = [(P.RED, P.RED_DARK, P.hx("f08a7e")),
                (P.TEAL, P.TEAL_DARK, P.hx("8be0d6")),
                (P.BROWN, P.BROWN_DARK, P.hx("e0a56a"))]


def enemy(variant, frame):
    col, dk, lt = ENEMY_COLORS[variant]
    c = Canvas(24, 24)
    bob = [0, -1.0, 0, -1.0][frame]
    squash = [0.0, 0.6, 0.0, 0.6][frame]
    c.ell(12, 20.6, 7.5, 2.4, fill=(0, 0, 0, 0))
    # Füße (abwechselnd angehoben)
    lift = [(0, 1.8), (0, 0), (1.8, 0), (0, 0)][frame]
    c.ell(8, 20 - lift[0], 3, 2.2, fill=dk, outline=O, ow=0.8)
    c.ell(16, 20 - lift[1], 3, 2.2, fill=dk, outline=O, ow=0.8)
    # Hörner
    c.poly([(6, 8 + bob), (4, 3 + bob), (9, 6 + bob)], fill=P.WHITE, outline=O, ow=0.7)
    c.poly([(18, 8 + bob), (20, 3 + bob), (15, 6 + bob)], fill=P.WHITE, outline=O, ow=0.7)
    # Körper
    c.ell(12, 13.5 + bob, 8.6 - squash, 7.4 + squash * 0.6, fill=col, outline=O, ow=1)
    c.ell(10, 10.5 + bob, 4.5, 3, fill=lt)
    # Augen (blicken nach rechts)
    for ex in (10, 16):
        c.ell(ex, 12.5 + bob, 2.4, 2.8, fill=P.WHITE, outline=O, ow=0.6)
        c.pt(ex + 0.9, 12.9 + bob, P.INK, 1.1)
    c.line([(9, 17 + bob), (12, 18 + bob), (15, 17 + bob)], P.INK, 0.8)
    return c.done()


# ---------------------------------------------------------------- Effekte

def spark(frame):
    c = Canvas(24, 24)
    r = [4, 7.5, 10, 11][frame]
    a = [255, 235, 170, 80][frame]
    pts = []
    for i in range(16):
        ang = i * math.pi / 8
        rr = r if i % 2 == 0 else r * 0.4
        pts.append((12 + math.cos(ang) * rr, 12 + math.sin(ang) * rr))
    c.poly(pts, fill=P.GOLD_LIGHT[:3] + (a,))
    c.ell(12, 12, r * 0.38, r * 0.38, fill=P.WHITE[:3] + (a,))
    return c.done()


def explosion(frame):
    c = Canvas(64, 64)
    t = frame / 5.0
    r = 8 + 22 * t
    a = int(255 * (1 - t * 0.85))
    c.ell(32, 32, r * 1.05, r * 1.05, fill=(90, 70, 60, int(a * 0.55)))
    c.ell(32, 32, r, r, fill=P.ORANGE_DARK[:3] + (a,))
    c.ell(32, 32, r * 0.82, r * 0.82, fill=P.ORANGE[:3] + (a,))
    c.ell(32, 32, r * 0.55 * (1 - t * 0.5), r * 0.55 * (1 - t * 0.5), fill=P.GOLD[:3] + (a,))
    c.ell(32, 32, r * 0.28 * (1 - t), r * 0.28 * (1 - t), fill=P.WHITE[:3] + (a,))
    rng = random.Random(7)
    for _ in range(8):
        ang = rng.uniform(0, math.tau)
        d = r * rng.uniform(0.9, 1.15)
        c.ell(32 + math.cos(ang) * d, 32 + math.sin(ang) * d, 2.2 * (1 - t * 0.6), 2.2 * (1 - t * 0.6),
              fill=P.ORANGE_LIGHT[:3] + (a,))
    return c.done()


def glow():
    g = Image.radial_gradient("L").resize((48, 48), Image.BILINEAR)  # 0 Mitte -> 255 Rand
    out = Image.new("RGBA", (48, 48), (255, 255, 255, 0))
    px = out.load()
    gp = g.load()
    for y in range(48):
        for x in range(48):
            v = 1.0 - gp[x, y] / 255.0
            px[x, y] = (255, 255, 255, int(255 * v * v))
    return out


def shadow():
    c = Canvas(40, 20)
    c.ell(20, 10, 16, 6, fill=(0, 0, 0, 255))
    im = c.done().filter(ImageFilter.GaussianBlur(1.4))
    px = im.load()
    for y in range(im.size[1]):
        for x in range(im.size[0]):
            r, g, b, a = px[x, y]
            px[x, y] = (0, 0, 0, int(a * 0.42))
    return im


# ---------------------------------------------------------------- Partikel-Texturen (einzeln, 1 Frame)

def p_coin():
    c = Canvas(12, 12)
    c.ell(6, 6, 4.8, 4.8, fill=P.GOLD, outline=P.GOLD_DARK, ow=0.9)
    c.ell(5, 5, 2, 2, fill=P.GOLD_LIGHT)
    return c.done()


def p_exp():
    c = Canvas(12, 12)
    pts = []
    for i in range(10):
        ang = -math.pi / 2 + i * math.pi / 5
        r = 5.5 if i % 2 == 0 else 2.4
        pts.append((6 + math.cos(ang) * r, 6 + math.sin(ang) * r))
    c.poly(pts, fill=P.PURPLE, outline=P.PURPLE_DARK, ow=0.8)
    c.pt(5, 5, P.PURPLE_LIGHT, 1)
    return c.done()


def p_spark():
    c = Canvas(8, 8)
    c.ell(4, 4, 3.2, 3.2, fill=P.ORANGE_LIGHT)
    c.ell(4, 4, 1.8, 1.8, fill=P.WHITE)
    return c.done()


def p_smoke():
    c = Canvas(24, 24)
    for x, y, r in ((12, 12, 7), (8, 14, 5), (16, 13, 5.5), (12, 8, 5)):
        c.ell(x, y, r, r, fill=(200, 196, 190, 255))
    return c.done().filter(ImageFilter.GaussianBlur(0.8))


# ---------------------------------------------------------------- UI-Icons (24x24)

def icon_gold():
    c = Canvas(24, 24)
    c.ell(12, 12, 10, 10, fill=P.GOLD, outline=P.GOLD_DARK, ow=1.4)
    c.ell(12, 12, 6.5, 6.5, outline=P.GOLD_DARK, ow=1)
    c.line([(12, 8), (12, 16)], P.GOLD_DARK, 1.6)
    c.pt(8.5, 8, P.GOLD_LIGHT, 1.3)
    return c.done()


def icon_exp():
    c = Canvas(24, 24)
    pts = []
    for i in range(10):
        ang = -math.pi / 2 + i * math.pi / 5
        r = 11 if i % 2 == 0 else 5
        pts.append((12 + math.cos(ang) * r, 13 + math.sin(ang) * r))
    c.poly(pts, fill=P.PURPLE, outline=P.PURPLE_DARK, ow=1.3)
    c.pt(10, 10, P.PURPLE_LIGHT, 1.5)
    return c.done()


def icon_heart():
    c = Canvas(24, 24)
    c.ell(7.8, 9, 6, 6, fill=P.RED)
    c.ell(16.2, 9, 6, 6, fill=P.RED)
    c.poly([(2.3, 11), (21.7, 11), (12, 22.5)], fill=P.RED)
    c.line([(2.5, 10.5), (12, 22), (21.5, 10.5)], P.RED_DARK, 1.2)
    c.pt(7, 7, P.hx("ff9d93"), 1.6)
    return c.done()


def icon_wave():
    c = Canvas(24, 24)
    c.line([(6, 3), (6, 22)], P.WOOD_DARK, 2.2)
    c.poly([(7, 4), (21, 7.5), (7, 13)], fill=P.RED, outline=P.RED_DARK, ow=1.0)
    c.ell(6, 22, 3, 1.4, fill=P.WOOD_DARK)
    return c.done()


def icon_pause():
    c = Canvas(24, 24)
    c.rect(6, 5, 10.5, 19, fill=P.WHITE, r=1)
    c.rect(13.5, 5, 18, 19, fill=P.WHITE, r=1)
    return c.done()


def icon_play(n):
    c = Canvas(24, 24)
    xs = {1: [8], 2: [4, 12], 3: [1, 8, 15]}[n]
    for x in xs:
        c.poly([(x + 1, 5), (x + 8, 12), (x + 1, 19)], fill=P.WHITE)
    return c.done()


# ---------------------------------------------------------------- Build

def build(out_dir):
    a = Atlas(width=512, pad=2)
    names = ["single", "area", "gold_gen", "exp_gen"]
    gens = [tower_single, tower_area, utility_gold, utility_exp]
    for n, g in zip(names, gens):
        for t in range(TIERS):
            a.add(f"building/{n}/{t}", g(t))
    for t in range(TIERS):
        a.add(f"head/single/{t}", head_single(t))
        a.add(f"head/area/{t}", head_area(t))
    gen_towers.add_all(a)
    a.add("base/castle", castle())
    for f in range(4):
        a.add(f"base/flag/{f}", flag(f))
    for v in range(3):
        for f in range(4):
            e = enemy(v, f)
            a.add(f"enemy/{v}/{f}", e)
            if v == 0:
                a.add(f"enemy/flash/{f}", silhouette(e))
    for f in range(4):
        a.add(f"fx/spark/{f}", spark(f))
    for f in range(6):
        a.add(f"fx/explosion/{f}", explosion(f))
    a.add("fx/glow", glow())
    a.add("fx/shadow", shadow())
    for name, fn in (("gold", icon_gold), ("exp", icon_exp), ("heart", icon_heart), ("wave", icon_wave),
                     ("pause", icon_pause)):
        a.add(f"icon/{name}", fn())
    for n in (1, 2, 3):
        a.add(f"icon/speed{n}", icon_play(n))
    img = a.build()
    img.save(f"{out_dir}/sprites/world.png", optimize=True)
    for name, im in (("coin", p_coin()), ("exp", p_exp()), ("spark", p_spark()), ("smoke", p_smoke()),
                     *[(n, f()) for n, f in gen_towers.PARTICLES.items()]):
        im.save(f"{out_dir}/particles/{name}.png", optimize=True)
    return a.regions
