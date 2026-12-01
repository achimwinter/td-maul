"""Turmsprites je Fraktion: 4 Typen x 4 Fraktionen x 3 Stufen (Koerper 48x48) plus Koepfe (24x24) und Projektile.

Regionsnamen im Atlas (siehe docs/ART.md): building/<fraktion>_<typ>/<0..2>, head/<fraktion>_<typ>/<0..2>,
fx/proj/<stil>. Gezeichnet wird mit Canvas (4x Supersampling), Licht von links oben, 1-px-Outline.
Alle Funktionen sind deterministisch (kein Zufall ohne festen Seed).
"""
import math
from canvas import Canvas
import palette as P

B = 48
O = P.OUTLINE
TIERS = 3          # eigene Zeichnungen je Typ (Stufe 1-3); Stufe 4/5 nutzen Index 2
MASTER_TIERS = 3   # Meisterstufen 6-8 (ADR-0024): Index 3..5 = Stufe-3-Zeichnung plus Meister-Aufbau (master_overlay)
ACCENT = {"elves": "9bff7a", "humans": "86d0ff", "orcs": "ff7050", "undead": "c890ff"}   # Leuchtfarbe der Meisterstufen je Fraktion


def ground(c, rx, col=None, cy=42, ry=4.2):
    c.ell(24, cy + 1, rx, ry, fill=col or (0, 0, 0, 70), outline=None)


def curve(p0, p1, p2, n=14):
    """Quadratische Bezier als Punktliste."""
    pts = []
    for i in range(n + 1):
        k = i / n
        pts.append(((1 - k) ** 2 * p0[0] + 2 * (1 - k) * k * p1[0] + k * k * p2[0],
                    (1 - k) ** 2 * p0[1] + 2 * (1 - k) * k * p1[1] + k * k * p2[1]))
    return pts


def thick(c, pts, w, col, outline=O):
    if outline:
        c.line(pts, outline, w + 1.6)
    c.line(pts, col, w)


def leaf(c, x, y, ang, ln, col, hi=None):
    """Blatt: Raute mit Mittelrippe, Spitze in Richtung ang (Grad, 0 = rechts)."""
    a = math.radians(ang)
    dx, dy = math.cos(a), math.sin(a)
    px, py = -dy, dx
    wd = ln * 0.38
    pts = [(x, y), (x + dx * ln * 0.5 + px * wd, y + dy * ln * 0.5 + py * wd), (x + dx * ln, y + dy * ln),
           (x + dx * ln * 0.5 - px * wd, y + dy * ln * 0.5 - py * wd)]
    c.poly(pts, fill=col, outline=O, ow=0.6)
    c.line([(x, y), (x + dx * ln * 0.85, y + dy * ln * 0.85)], hi or P.LEAF_LIGHT, 0.5)


def blob(c, x, y, r, col=None, hi=None):
    c.ell(x, y, r, r * 0.9, fill=col or P.LEAF, outline=O, ow=0.8)
    c.ell(x - r * 0.3, y - r * 0.3, r * 0.5, r * 0.4, fill=hi or P.LEAF_LIGHT)


def skull(c, x, y, r, eye=None, col=None):
    col = col or P.BONE
    c.ell(x, y, r, r * 0.9, fill=col, outline=O, ow=0.7)
    c.rect(x - r * 0.55, y + r * 0.45, x + r * 0.55, y + r * 1.15, fill=col, outline=O, r=0.4, ow=0.6)
    for sx in (-1, 1):
        c.ell(x + sx * r * 0.42, y - r * 0.05, r * 0.28, r * 0.3, fill=eye or P.INK)
    c.pt(x, y + r * 0.35, P.INK, r * 0.12)


def star4(c, x, y, r, col, core=None):
    pts = []
    for i in range(8):
        a = -math.pi / 2 + i * math.pi / 4
        rr = r if i % 2 == 0 else r * 0.38
        pts.append((x + math.cos(a) * rr, y + math.sin(a) * rr))
    c.poly(pts, fill=col)
    if core:
        c.pt(x, y, core, r * 0.28)


def banner(c, x, y, w, h, col, dark, emblem=None, post=True):
    if post:
        c.line([(x, y - 2), (x, y + h + 3)], P.WOOD_DARK, 1.1)
    c.poly([(x + 0.5, y), (x + w, y), (x + w, y + h - 2), (x + w / 2 + 0.3, y + h), (x + 0.5, y + h - 2)],
           fill=col, outline=O, ow=0.7)
    c.rect(x + 1.2, y + 0.8, x + 2.4, y + h - 3, fill=dark)
    if emblem:
        c.pt(x + w / 2 + 0.2, y + h / 2 - 1, emblem, 1.3)


def glow(c, x, y, r, col):
    for k, a in ((1.0, 40), (0.7, 70), (0.4, 110)):
        c.ell(x, y, r * k, r * k, fill=col[:3] + (a,))


# ======================================================================== ELFEN (Holz, Blaetter, gruen-gold)

def elves_ranger(t):
    """Hoher schlanker Baum mit Aussichtsplattform und Blaetterkrone (Bogen)."""
    c = Canvas(B, B)
    ground(c, 11)
    c.poly([(16, 43), (20, 38), (28, 38), (32, 43), (27, 41), (24, 43), (21, 41)], fill=P.BARK, outline=O, ow=0.8)
    c.poly([(21, 40), (21.5, 19), (26.5, 19), (27, 40)], fill=P.BARK, outline=O, ow=0.9)
    c.line([(22.6, 38), (22.8, 21)], P.BARK_LIGHT, 1.2)
    # Krone hinter der Plattform
    blobs = [(13, 15, 6.5), (35, 15, 6.5), (24, 6, 7)]
    if t >= 1:
        blobs += [(10, 8, 5.5), (38, 8, 5.5)]
    if t >= 2:
        blobs += [(24, 4, 5), (16, 4.5, 4.5), (32, 4.5, 4.5)]
    for x, y, r in blobs:
        blob(c, x, y, r)
    for x, y, a in ((7, 20, 110), (41, 20, 70), (12, 22, 95), (36, 22, 85)):
        leaf(c, x, y, a, 6 + t, P.LEAF_DARK)
    # Plattform mit Gelaender
    c.rect(12, 18, 36, 21.5, fill=P.WOOD_LIGHT, outline=O, r=1, ow=0.9)
    c.rect(12, 20, 36, 21.5, fill=P.WOOD_DARK)
    for x in (13, 24, 35):
        c.line([(x, 18), (x, 13.5)], P.WOOD_DARK, 1)
    c.line([(13, 14), (35, 14)], P.WOOD_DARK, 0.8)
    if t >= 1:   # Seilleiter
        c.line([(30, 21), (33, 36)], P.CREAM_DARK, 0.7)
        for k in range(4):
            c.line([(30.6 + k * 0.8, 24 + k * 3.4), (32 + k * 0.8, 24.3 + k * 3.4)], P.WOOD, 0.8)
    if t >= 2:   # goldene Laterne + Wimpel
        c.line([(15, 21), (15, 25)], P.GOLD_DARK, 0.7)
        c.ell(15, 27, 2.2, 2.8, fill=P.GOLD, outline=O, ow=0.7)
        c.pt(15, 27, P.GOLD_LIGHT, 1.1)
        c.rect(12, 18, 36, 19.4, fill=P.GOLD, outline=O, ow=0.5)
        banner(c, 36, 4, 6, 8, P.LEAF, P.LEAF_DARK, P.GOLD)
    return c.done()


def elves_starfall(t):
    """Breite flache Birkenholz-Schale auf Wurzelbeinen, Wasser mit Sternen (Flaeche)."""
    c = Canvas(B, B)
    ground(c, 19)
    for sx in (-1, 1):   # Wurzelbeine
        c.poly([(24 + sx * 5, 34), (24 + sx * 15, 36), (24 + sx * 19, 43), (24 + sx * 12, 41), (24 + sx * 8, 38)],
               fill=P.BARK, outline=O, ow=0.8)
    c.poly([(21, 36), (27, 36), (28, 43), (20, 43)], fill=P.BARK, outline=O, ow=0.8)
    # Schale
    c.ell(24, 29, 19, 10.5, fill=P.BIRCH_DARK, outline=O, ow=1)
    c.ell(24, 27, 19, 9.5, fill=P.BIRCH, outline=O, ow=1)
    c.ell(24, 26.5, 15.5, 6.6, fill=P.hx("5f8fd0"), outline=O, ow=0.8)
    c.ell(24, 26, 13.5, 5.2, fill=P.WATER)
    c.ell(21, 25, 7, 2.4, fill=P.hx("d8f0ff"))
    for x, y in ((14, 27), (33, 26), (26, 29)):
        star4(c, x, y, 1.9, P.WHITE)
    if t >= 1:   # Farnwedel am Rand
        for x, a in ((8, 235), (40, 305), (13, 250), (35, 290)):
            leaf(c, x, 24, a, 8, P.LEAF)
    if t >= 2:   # goldener Rand + schwebende Sterne
        c.ell(24, 27, 19, 9.5, outline=P.GOLD, ow=1.2)
        for x, y, r in ((9, 15, 2.6), (39, 14, 2.6), (24, 8, 3.2)):
            star4(c, x, y, r, P.GOLD_LIGHT, P.WHITE)
    return c.done()


def elves_vine(t):
    """Gnarled Wurzelbogen mit Dornenranken-Netz (Verlangsamung)."""
    c = Canvas(B, B)
    ground(c, 18)
    top = 9 - t
    # Netz hinter dem Bogen
    net = (255, 255, 255, 0)
    for k in range(-3, 4):
        c.line([(24 + k * 4.2, top + 5), (24 + k * 1.6, 41)], P.LEAF_LIGHT, 0.7)
    for yy in (16, 22, 28, 34):
        half = 14 - abs(yy - 26) * 0.12
        c.line([(24 - half, yy), (24, yy + 2.5), (24 + half, yy)], P.LEAF_LIGHT, 0.7)
    for side in (-1, 1):
        base = (24 + side * 15, 43)
        pts = curve(base, (24 + side * 19, top + 8), (24, top), 18)
        thick(c, pts, 4.2 + t * 0.6, P.BARK)
        thick(c, curve((24 + side * 13, 42), (24 + side * 17, top + 10), (24 + side * 2, top + 1), 14), 1.8, P.LEAF)
        for i in range(2, 14, 3):   # Dornen
            x, y = pts[i]
            c.poly([(x, y), (x + side * 3.2, y - 2.6), (x + side * 0.4, y + 2.2)], fill=P.BONE, outline=O, ow=0.5)
    blob(c, 24, top + 1, 4.2, P.LEAF, P.LEAF_LIGHT)
    if t >= 1:   # Blueten
        for x, y in ((12, 24), (36, 20), (9, 36), (39, 34)):
            for a in range(5):
                an = a * 72
                c.pt(x + math.cos(math.radians(an)) * 2, y + math.sin(math.radians(an)) * 2, P.hx("ff9ec0"), 1.3)
            c.pt(x, y, P.GOLD, 1.1)
    if t >= 2:   # zweiter innerer Bogen + Gold
        for side in (-1, 1):
            thick(c, curve((24 + side * 8, 43), (24 + side * 10, top + 16), (24, top + 8), 12), 2.4, P.BARK_LIGHT)
        for x, y in ((24, top + 2),):
            c.pt(x, y, P.GOLD, 2.4)
            c.pt(x, y, P.GOLD_LIGHT, 1.2)
    return c.done()


def elves_prism(t):
    """Hoher Mondlicht-Kristall auf weissem Sockel mit goldener Mondsichel (Spezial)."""
    c = Canvas(B, B)
    ground(c, 14)
    c.ell(24, 41, 13, 4.5, fill=P.BIRCH_DARK, outline=O, ow=0.8)
    c.rect(14, 34, 34, 42, fill=P.BIRCH, outline=O, r=1.5, ow=0.9)
    c.rect(15, 35, 19, 41, fill=P.WHITE)
    if t >= 1:   # Seitenkristalle
        c.poly([(13, 34), (10, 22), (15, 17), (18, 34)], fill=P.MOON, outline=O, ow=0.8)
        c.poly([(35, 34), (38, 24), (33, 19), (30, 34)], fill=P.MOON_DARK, outline=O, ow=0.8)
    if t >= 2:
        c.poly([(8, 36), (4, 28), (8, 24), (12, 35)], fill=P.MOON, outline=O, ow=0.7)
        c.poly([(40, 36), (44, 29), (40, 25), (36, 35)], fill=P.MOON_DARK, outline=O, ow=0.7)
    # Hauptkristall (Sechskant, hoch)
    c.poly([(24, 1), (31, 8), (31, 27), (24, 35), (17, 27), (17, 8)], fill=P.MOON, outline=O, ow=1)
    c.poly([(24, 1), (17, 8), (17, 27), (24, 35)], fill=P.hx("f2eaff"))
    c.poly([(24, 1), (31, 8), (31, 27), (24, 35)], fill=P.hx("b494f0"))
    c.line([(24, 2), (24, 34)], P.WHITE, 0.6)
    c.line([(17, 8), (24, 14), (31, 8)], P.hx("fffaff"), 0.5)
    # Mondsichel
    cx, cy = 24, 34
    pts = [(cx + math.cos(math.radians(a)) * 15, cy + math.sin(math.radians(a)) * 6.5) for a in range(20, 161, 10)]
    thick(c, pts, 1.8, P.GOLD, P.GOLD_DARK)
    if t >= 2:
        for x, y in ((9, 8), (40, 11), (24, 0)):
            star4(c, x, y, 2.6, P.GOLD_LIGHT, P.WHITE)
    return c.done()


# ======================================================================== MENSCHEN (Stein, Zinnen, Banner, blau-silber)

def merlons(c, x0, x1, y, n, col=None, hi=None, h=4.5):
    w = (x1 - x0) / (n * 2 - 1)
    for i in range(n):
        xa = x0 + i * 2 * w
        c.rect(xa, y, xa + w, y + h, fill=col or P.STONE_LIGHT, outline=O, r=0.4, ow=0.7)


def stone_wall(c, x0, y0, x1, y1, step=5):
    c.rect(x0, y0, x1, y1, fill=P.STONE, outline=O, r=1.5, ow=1)
    c.rect(x0 + 1.5, y0 + 1.5, x0 + 5, y1 - 1.5, fill=P.STONE_LIGHT)
    c.rect(x1 - 4.5, y0 + 1.5, x1 - 1.5, y1 - 1.5, fill=P.STONE_DARK)
    y = y0 + step
    row = 0
    while y < y1 - 1:
        c.line([(x0 + 1, y), (x1 - 1, y)], P.STONE_DARK, 0.5)
        x = x0 + (4 if row % 2 else 8)
        while x < x1 - 1:
            c.line([(x, y - step), (x, y)], P.STONE_DARK, 0.5)
            x += 8
        y += step
        row += 1


def humans_crossbow(t):
    """Schlanker eckiger Wachturm mit Zinnen und blauem Banner (Armbrust)."""
    c = Canvas(B, B)
    ground(c, 12)
    w = 8 + t
    top = 21 - t * 2
    stone_wall(c, 24 - w, top, 24 + w, 43)
    c.rect(24 - w - 2, top - 3, 24 + w + 2, top + 2, fill=P.STONE_LIGHT, outline=O, r=1, ow=0.9)
    merlons(c, 24 - w - 2, 24 + w + 2, top - 7, 4, h=5)
    c.rect(22.8, top + 7, 25.2, top + 13, fill=P.INK)     # Schiessscharte
    c.rect(20, 36, 28, 43, fill=P.WOOD_DARK, outline=O, r=3.5, ow=0.8)
    banner(c, 24 - w + 1, top + 4, 5.5, 10 + t * 2, P.BLUE, P.BLUE_DARK, P.SILVER, post=False)
    if t >= 1:   # Erker + Schild
        c.poly([(24 + w, top + 4), (24 + w + 5, top + 6), (24 + w, top + 11)], fill=P.STONE_DARK, outline=O, ow=0.7)
        c.poly([(24 + 1, top + 14), (24 + 6, top + 14), (24 + 6, top + 19), (24 + 3.5, top + 22), (24 + 1, top + 19)],
               fill=P.SILVER, outline=O, ow=0.7)
        c.line([(24 + 3.5, top + 14.5), (24 + 3.5, top + 21)], P.BLUE, 0.9)
    if t >= 2:   # Silberband, zweites Banner, goldener Knauf
        c.rect(24 - w, top + 24, 24 + w, top + 26, fill=P.SILVER, outline=O, ow=0.5)
        banner(c, 24 + w - 6, top + 4, 5.5, 12, P.BLUE, P.BLUE_DARK, P.GOLD, post=False)
        c.line([(24, top - 7), (24, top - 14)], P.WOOD_DARK, 1)
        c.pt(24, top - 15, P.GOLD, 1.8)
        c.poly([(24.4, top - 13), (30, top - 11.5), (24.4, top - 9.5)], fill=P.BLUE, outline=O, ow=0.5)
    return c.done()


def humans_cannon(t):
    """Runde, breite Bastion mit Kanonenport und Kugelstapel (Flaeche)."""
    c = Canvas(B, B)
    ground(c, 21)
    top = 21 - t * 2
    c.ell(24, 40, 20, 5.5, fill=P.STONE_DARK, outline=O, ow=0.9)
    c.rect(5, top + 2, 43, 41, fill=P.STONE, outline=O, r=3, ow=1)
    c.rect(7, top + 4, 14, 40, fill=P.STONE_LIGHT)
    c.rect(35, top + 4, 41, 40, fill=P.STONE_DARK)
    for y in range(top + 8, 40, 5):
        c.line([(6, y), (42, y)], P.STONE_DARK, 0.5)
    c.ell(24, top + 2, 19.5, 4.5, fill=P.STONE_LIGHT, outline=O, ow=0.9)
    merlons(c, 5, 43, top - 3, 5, h=4.5)
    c.rect(18, 33, 30, 43, fill=P.WOOD_DARK, outline=O, r=4, ow=0.8)
    for x in (13, 35):
        c.rect(x - 1, top + 12, x + 1, top + 18, fill=P.INK)
    # Eisenringe
    for y in (top + 20, ):
        c.rect(5, y, 43, y + 2.2, fill=P.IRON, outline=O, ow=0.5)
    # Kugelstapel
    for x, y in ((9, 42), (14, 42), (11.5, 38.5)):
        c.ell(x, y, 2.6, 2.6, fill=P.IRON_DARK, outline=O, ow=0.6)
        c.pt(x - 0.8, y - 0.8, P.IRON, 0.8)
    if t >= 1:
        for x, y in ((39, 42), (34.5, 42), (37, 38.5)):
            c.ell(x, y, 2.6, 2.6, fill=P.IRON_DARK, outline=O, ow=0.6)
        banner(c, 24 - 2.5, top - 12, 5.5, 8, P.BLUE, P.BLUE_DARK, P.SILVER)
    if t >= 2:
        c.rect(5, top + 2, 43, top + 4, fill=P.SILVER, outline=O, ow=0.5)
        c.rect(5, 38, 43, 40.5, fill=P.SILVER, outline=O, ow=0.5)
        for x in (10, 38):
            banner(c, x, top - 11, 4.5, 9, P.BLUE, P.BLUE_DARK, P.GOLD)
    return c.done()


def humans_net(t):
    """Torpfosten-Gestell mit grossem Fangnetz zwischen zwei Steinpfeilern (Verlangsamung)."""
    c = Canvas(B, B)
    ground(c, 19)
    top = 17 - t
    # Netz
    c.rect(11, top + 3, 37, 38, fill=(40, 34, 48, 120))
    net = P.CREAM
    for k in range(0, 8):
        c.line([(11 + k * 3.7, top + 3), (11 + k * 3.7 + 6, 38)], net, 0.6)
        c.line([(37 - k * 3.7, top + 3), (37 - k * 3.7 - 6, 38)], net, 0.6)
    c.line([(11, top + 3), (37, top + 3)], P.CREAM_DARK, 1)
    # Gewichte
    for x in (13, 24, 35):
        c.ell(x, 40, 2.6, 2.2, fill=P.STONE_DARK, outline=O, ow=0.7)
    # Pfeiler
    for x0 in (4, 36):
        c.rect(x0, top - 2, x0 + 8, 43, fill=P.STONE, outline=O, r=1.2, ow=1)
        c.rect(x0 + 1, top - 1, x0 + 3.5, 42, fill=P.STONE_LIGHT)
        c.rect(x0 - 1, top - 5, x0 + 9, top, fill=P.STONE_LIGHT, outline=O, r=1, ow=0.8)
    c.rect(3, top - 6, 45, top - 2.5, fill=P.WOOD, outline=O, r=1, ow=0.9)
    c.rect(3, top - 4.5, 45, top - 2.5, fill=P.WOOD_DARK)
    if t >= 1:
        for x0 in (4, 36):
            c.rect(x0, top + 14, x0 + 8, top + 16.2, fill=P.IRON, outline=O, ow=0.5)
        banner(c, 24, top - 9, 5.5, 8, P.BLUE, P.BLUE_DARK, P.SILVER)
        for k in range(0, 8):
            c.line([(11 + k * 3.7, top + 12), (11 + k * 3.7 + 3, 38)], P.SILVER, 0.5)
    if t >= 2:
        for x0 in (4, 36):
            c.pt(x0 + 4, top - 8, P.GOLD, 2.2)
            c.rect(x0, top - 6, x0 + 8, top - 4.5, fill=P.SILVER, outline=O, ow=0.5)
        c.rect(11, top + 3, 37, top + 5, fill=P.SILVER, outline=O, ow=0.5)
    return c.done()


def humans_mercenary(t):
    """Soeldnerlager: Zelt mit Kreuzschwertern, Fahne und Goldtruhe (Spezial)."""
    c = Canvas(B, B)
    ground(c, 19)
    if t >= 1:   # zweites, kleineres Zelt
        c.poly([(33, 43), (40, 26), (47, 43)], fill=P.CREAM_DARK, outline=O, ow=0.9)
        c.poly([(40, 26), (47, 43), (42, 43)], fill=P.hx("a8a287"))
    s = 1.0 + t * 0.06
    c.poly([(4, 43), (22, 14 - t), (40, 43)], fill=P.CREAM, outline=O, ow=1)
    c.poly([(22, 14 - t), (40, 43), (30, 43)], fill=P.CREAM_DARK)
    for x in (10, 16, 28, 34):   # blaue Streifen
        c.poly([(22, 15 - t), (x - 1.5, 43), (x + 1.5, 43)], fill=P.BLUE)
    c.poly([(16, 43), (22, 28), (28, 43)], fill=P.INK, outline=O, ow=0.8)
    c.line([(22, 14 - t), (22, 4 - t)], P.WOOD_DARK, 1.1)
    c.poly([(22.4, 4 - t), (31 + t, 6.5 - t), (22.4, 9 - t)], fill=P.BLUE, outline=O, ow=0.6)
    c.pt(26, 6.5 - t, P.SILVER, 1.3)
    # Kreuzschwerter am Zelt
    c.line([(6, 34), (13, 24)], P.SILVER, 1.2)
    c.line([(13, 34), (6, 24)], P.SILVER, 1.2)
    c.line([(5, 33), (7, 35)], P.GOLD_DARK, 1)
    c.line([(12, 33), (14, 35)], P.GOLD_DARK, 1)
    # Truhe mit Gold
    c.rect(29, 36, 39, 43, fill=P.WOOD, outline=O, r=1, ow=0.8)
    c.rect(29, 36, 39, 39, fill=P.WOOD_LIGHT, outline=O, r=1, ow=0.6)
    c.rect(33, 38, 35, 41, fill=P.GOLD, outline=O, ow=0.4)
    for x in (31, 34, 37):
        c.ell(x, 36, 1.8, 1.4, fill=P.GOLD, outline=P.GOLD_DARK, ow=0.5)
    if t >= 1:   # Pfahlzaun
        for x in (2, 6, 10):
            c.poly([(x, 43), (x + 1.2, 36), (x + 2.4, 43)], fill=P.WOOD, outline=O, ow=0.5)
    if t >= 2:
        for x, y in ((8, 30), (20, 6), (38, 20)):
            star4(c, x, y, 2.4, P.GOLD_LIGHT, P.WHITE)
        c.rect(29, 36, 39, 37.4, fill=P.GOLD, outline=O, ow=0.4)
    return c.done()


# ======================================================================== ORKS (Pfaehle, Knochen, Fell, Trommel, rot-braun)

def orcs_axe(t):
    """Palisadenturm aus gespitzten Staemmen, Kriegsbanner mit Schaedel, Beile (Einzel)."""
    c = Canvas(B, B)
    ground(c, 14)
    logs = [(14, 24, 26), (19, 20, 22), (24, 16, 18), (29, 20, 22), (34, 24, 26)]
    if t >= 1:
        logs = [(11, 28, 30), (16, 21, 23)] + logs[1:4] + [(32, 21, 23), (37, 28, 30)]
        logs = [(11, 28, 30), (16, 22, 24), (21, 17, 19), (27, 17, 19), (32, 22, 24), (37, 28, 30)]
    if t >= 2:
        logs = [(9, 30, 32), (14, 24, 26), (19, 17, 19), (24, 11, 13), (29, 17, 19), (34, 24, 26), (39, 30, 32)]
    for x, top, _ in sorted(logs, key=lambda k: -abs(k[0] - 24)):
        c.poly([(x - 3, 43), (x - 3, top + 4), (x, top - 3), (x + 3, top + 4), (x + 3, 43)], fill=P.WOOD, outline=O, ow=0.9)
        c.line([(x - 1.3, 42), (x - 1.3, top + 5)], P.WOOD_LIGHT, 1)
        c.line([(x + 1.6, 42), (x + 1.6, top + 6)], P.WOOD_DARK, 0.8)
    for y in (30, 38):   # Seilbund + Eisen
        c.rect(7 + t * 0, y, 41, y + 2, fill=P.HIDE_DARK, outline=O, ow=0.5)
    c.rect(7, 29, 41, 30.4, fill=P.IRON, outline=O, ow=0.4)
    banner(c, 38, 10, 6.5, 10, P.ORC_RED, P.ORC_RED_DARK, P.BONE)
    skull(c, 41.4, 15, 1.6)
    # Beile
    c.line([(10, 36), (16, 33)], P.WOOD_DARK, 1.2)
    c.poly([(8, 34), (13, 31), (14, 36), (9, 38)], fill=P.IRON, outline=O, ow=0.6)
    if t >= 1:
        skull(c, 24, 14 if t == 1 else 8, 2.8)
        c.line([(31, 34), (36, 37)], P.WOOD_DARK, 1.2)
        c.poly([(30, 31), (35, 32), (33, 37), (29, 36)], fill=P.IRON, outline=O, ow=0.6)
    if t >= 2:   # Fell + glimmende Augen
        c.ell(24, 33, 7, 3, fill=P.FUR, outline=O, ow=0.7)
        glow(c, 24, 9, 3.5, P.ORC_RED_LIGHT)
    return c.done()


def orcs_catapult(t):
    """Niedriges Holzgestell auf Raedern mit Felsenhaufen (Flaeche)."""
    c = Canvas(B, B)
    ground(c, 21)
    top = 24 - t * 2
    # Rahmen
    c.poly([(5, 38), (9, top), (39, top), (43, 38)], fill=P.WOOD, outline=O, ow=1)
    c.poly([(9, top), (14, top), (10, 38), (5, 38)], fill=P.WOOD_LIGHT)
    c.rect(8, top - 2, 40, top + 2, fill=P.WOOD_DARK, outline=O, r=1, ow=0.8)
    c.line([(10, 38), (24, top + 2), (38, 38)], P.WOOD_DARK, 1.6)
    c.line([(14, top + 1), (34, 37)], P.WOOD_DARK, 1)
    # Raeder
    for x in (12, 36):
        c.ell(x, 40, 5.5, 5.5, fill=P.WOOD_DARK, outline=O, ow=0.9)
        c.ell(x, 40, 3.2, 3.2, fill=P.HIDE_DARK, outline=O, ow=0.6)
        for a in range(0, 180, 45):
            c.line([(x + math.cos(math.radians(a)) * 5, 40 + math.sin(math.radians(a)) * 5),
                    (x - math.cos(math.radians(a)) * 5, 40 - math.sin(math.radians(a)) * 5)], P.WOOD, 0.7)
    # Felsen
    for x, y, r in ((20, 41.5, 3.4), (26, 41.5, 3), (23, 38.2, 3)):
        c.ell(x, y, r, r * 0.85, fill=P.STONE_DARK, outline=O, ow=0.7)
        c.pt(x - 1, y - 1, P.STONE, 0.9)
    # Dornen & Fell-Fahne
    for x in (6, 42):
        c.poly([(x - 1.5, top - 1), (x, top - 9 - t * 2), (x + 1.5, top - 1)], fill=P.BONE, outline=O, ow=0.6)
    if t >= 1:
        banner(c, 24, top - 12, 6, 9, P.ORC_RED, P.ORC_RED_DARK, P.BONE)
        for x in (15, 21, 27, 33):
            c.poly([(x - 1.2, top - 2), (x, top - 6), (x + 1.2, top - 2)], fill=P.BONE_DARK, outline=O, ow=0.5)
    if t >= 2:
        c.ell(24, top - 2, 17, 2.5, fill=P.FUR, outline=O, ow=0.6)
        skull(c, 24, top + 8, 3)
        for x in (8, 40):
            c.pt(x, top - 14, P.ORC_RED_LIGHT, 1.8)
    return c.done()


def orcs_drum(t):
    """Grosse Fell-Trommel auf Holzgestell mit Knochenschnueren (Verlangsamung durch Schall)."""
    c = Canvas(B, B)
    ground(c, 17)
    cy = 26 - t
    rx = 13 + t * 1.4
    # Beine
    c.line([(12, 43), (22, cy + 6)], P.WOOD_DARK, 3.4)
    c.line([(36, 43), (26, cy + 6)], P.WOOD_DARK, 3.4)
    c.line([(12, 43), (22, cy + 6)], P.WOOD, 1.8)
    c.line([(36, 43), (26, cy + 6)], P.WOOD, 1.8)
    # Korpus
    c.rect(24 - rx, cy - 2, 24 + rx, cy + 11, fill=P.WOOD, outline=O, r=3, ow=1)
    c.rect(24 - rx + 1.5, cy - 1, 24 - rx + 5, cy + 10, fill=P.WOOD_LIGHT)
    for x in range(-int(rx) + 5, int(rx), 5):   # rote Kriegsbemalung
        c.poly([(24 + x, cy + 1), (24 + x + 2.5, cy + 5.5), (24 + x, cy + 10), (24 + x - 2.5, cy + 5.5)], fill=P.ORC_RED, outline=O, ow=0.5)
    c.ell(24, cy + 10.5, rx, 3, fill=P.HIDE_DARK, outline=O, ow=0.8)
    # Fellfell oben
    c.ell(24, cy - 2, rx, 5.5, fill=P.HIDE, outline=O, ow=1)
    c.ell(22, cy - 3, rx * 0.6, 3, fill=P.hx("e0bf92"))
    c.ell(24, cy - 2, 3.6, 2, fill=P.ORC_RED, outline=O, ow=0.5)
    for a in range(0, 360, 40):   # Schnuerung
        x = 24 + math.cos(math.radians(a)) * (rx - 0.6)
        y = cy - 2 + math.sin(math.radians(a)) * 4.9
        c.pt(x, y, P.BONE, 0.9)
    if t >= 1:   # Spikes
        for a in range(200, 345, 28):
            x = 24 + math.cos(math.radians(a)) * rx
            y = cy - 2 + math.sin(math.radians(a)) * 5.5
            c.poly([(x - 1.3, y), (x + math.cos(math.radians(a)) * 2.5, y - 5.5), (x + 1.3, y)], fill=P.BONE, outline=O, ow=0.5)
    if t >= 2:   # Fellkragen + Schaedel + Glut
        c.ell(24, cy + 9, rx + 1, 2.6, fill=P.FUR, outline=O, ow=0.6)
        skull(c, 24, cy + 4, 3.1)
        glow(c, 24, cy - 2, 5, P.ORC_RED_LIGHT)
    return c.done()


def orcs_totem(t):
    """Hoher Kriegstotem aus gestapelten Fratzengesichtern mit Hoernern und Federn (Spezial)."""
    c = Canvas(B, B)
    ground(c, 14)
    for x, y, r in ((15, 42, 4.5), (33, 42, 4.5), (24, 43, 5)):   # Steinhaufen
        c.ell(x, y, r, r * 0.8, fill=P.STONE_DARK, outline=O, ow=0.8)
    n = 3 + (1 if t >= 1 else 0)
    segs = 11
    ybot = 41
    for i in range(n):
        y1 = ybot - i * 8.2
        y0 = y1 - 10
        col = P.ORC_RED if i % 2 == 0 else P.WOOD
        dk = P.ORC_RED_DARK if i % 2 == 0 else P.WOOD_DARK
        c.rect(15.5, y0, 32.5, y1, fill=col, outline=O, r=1.5, ow=0.9)
        c.rect(16.5, y0 + 1, 19.5, y1 - 1, fill=P.ORC_RED_LIGHT if i % 2 == 0 else P.WOOD_LIGHT)
        c.rect(30, y0 + 1, 32, y1 - 1, fill=dk)
        mid = (y0 + y1) / 2
        for sx in (-1, 1):   # Augen, Hauer
            c.poly([(24 + sx * 2, mid - 2.6), (24 + sx * 6.4, mid - 1), (24 + sx * 5, mid + 0.6), (24 + sx * 2, mid - 0.2)],
                   fill=P.BONE, outline=O, ow=0.5)
            c.pt(24 + sx * 4, mid - 0.8, P.hx("ff4030"), 0.7)
        c.rect(19.5, mid + 1.5, 28.5, mid + 4.2, fill=P.INK, outline=O, r=0.6, ow=0.5)
        for sx in (-1, 1):
            c.poly([(24 + sx * 3.4, mid + 2.5), (24 + sx * 5, mid - 1.5), (24 + sx * 4.6, mid + 3)], fill=P.BONE, outline=O, ow=0.5)
    ytop = ybot - n * 8.2 - 1
    # Querarme (Flaggen/Federn)
    c.rect(7, ytop + 8, 41, ytop + 11, fill=P.WOOD, outline=O, r=1, ow=0.8)
    for x in (9, 39):
        for k, a in enumerate((100, 80)):
            leaf(c, x, ytop + 9, 90 + (k * 2 - 1) * 14, 7, P.ORC_RED if k else P.HIDE, P.BONE)
    # Hoerner
    for sx in (-1, 1):
        pts = curve((24 + sx * 5, ytop + 3), (24 + sx * 14, ytop + 1), (24 + sx * 12, ytop - (3 + t)), 10)
        thick(c, pts, 3, P.BONE, O)
    if t >= 1:
        for x in (11, 37):
            c.line([(x, ytop + 11), (x, ytop + 18)], P.HIDE_DARK, 0.7)
            c.ell(x, ytop + 19.5, 1.6, 2, fill=P.BONE, outline=O, ow=0.5)
    if t >= 2:
        for x, y in ((12, ytop + 1), (36, ytop + 1), (24, ytop - 3)):
            c.poly([(x - 2, y + 3), (x, y - 4), (x + 2, y + 3)], fill=P.ORC_RED_LIGHT, outline=O, ow=0.5)
        c.pt(24, ytop - 1, P.GOLD, 1.5)
    return c.done()


# ======================================================================== UNTOTE (Gebeine, Gruft, Geisterlicht, violett-gruen)

def mist(c, y, rx):
    c.ell(24, y, rx, 3.6, fill=(160, 140, 210, 90))
    c.ell(18, y - 1, rx * 0.5, 2.6, fill=(190, 170, 230, 80))


def undead_ghost(t):
    """Schiefer Grabstein mit Kreuz und Nebel, Geisterlicht (Einzel, hoch und schlank)."""
    c = Canvas(B, B)
    ground(c, 14)
    # Nebenstein
    if t >= 1:
        c.rect(5, 28, 14, 43, fill=P.GRAVE_DARK, outline=O, r=3, ow=0.8)
        c.line([(9.5, 31), (9.5, 36)], P.GRAVE_LIGHT, 0.8)
        c.rect(34, 30, 43, 43, fill=P.GRAVE_DARK, outline=O, r=3, ow=0.8)
    h = 15 - t * 2
    c.rect(15, h, 33, 43, fill=P.GRAVE, outline=O, r=7, ow=1)
    c.rect(17, h + 3, 21, 42, fill=P.GRAVE_LIGHT)
    c.rect(29, h + 4, 31.5, 42, fill=P.GRAVE_DARK)
    # Kreuz
    c.rect(22.7, h + 6, 25.3, h + 18, fill=P.GRAVE_DARK, outline=O, ow=0.5)
    c.rect(19, h + 9, 29, h + 11.6, fill=P.GRAVE_DARK, outline=O, ow=0.5)
    c.line([(21, 33), (24, 36), (27, 34)], P.GRAVE_DARK, 0.7)   # Riss
    c.ell(24, 43, 11, 2.6, fill=P.GRAVE_DARK, outline=O, ow=0.7)
    if t >= 1:   # Eisenzaun
        for x in (3, 7, 41, 45):
            c.line([(x, 43), (x, 34)], P.IRON_DARK, 0.9)
            c.poly([(x - 1, 35), (x, 32), (x + 1, 35)], fill=P.IRON_DARK)
    if t >= 2:   # Schaedel auf dem Stein + Geisterlicht
        skull(c, 24, h - 2, 3.4, eye=P.SOUL)
        glow(c, 24, h + 14, 7, P.SOUL)
        c.line([(15, h + 6), (33, h + 6)], P.ECTO, 0.6)
    mist(c, 42, 17 + t * 2)
    return c.done()


def undead_cauldron(t):
    """Eiserner Kessel mit blubberndem Seelen-Gebraeu auf Knochen und gruenem Feuer (Flaeche)."""
    c = Canvas(B, B)
    ground(c, 20)
    # Feuer
    for x, h in ((14, 6), (20, 10), (28, 10), (34, 6), (24, 8)):
        c.poly([(x - 3, 43), (x, 43 - h), (x + 3, 43)], fill=P.SOUL, outline=None)
    c.ell(24, 42, 14, 3, fill=P.SOUL_DARK)
    # Knochenbeine
    for x in (11, 37):
        c.line([(x, 43), (x + (3 if x < 24 else -3), 32)], P.BONE, 3)
        c.ell(x, 43, 2, 1.5, fill=P.BONE, outline=O, ow=0.5)
    r = 15 + t
    cy = 28
    c.ell(24, cy, r, 12.5, fill=P.IRON_DARK, outline=O, ow=1.1)
    c.ell(24 - 1.5, cy - 1.5, r - 2.5, 10, fill=P.IRON)
    c.ell(21, cy - 5, 6, 3, fill=P.hx("7b8190"))
    c.ell(24, cy - 8, r + 1.5, 4.5, fill=P.IRON_DARK, outline=O, ow=1)    # Rand
    c.ell(24, cy - 8, r - 2, 3, fill=P.SOUL, outline=O, ow=0.6)
    for x, y, rr in ((19, cy - 9, 1.5), (27, cy - 8.5, 1.2), (24, cy - 9.5, 1.0)):
        c.ell(x, y, rr, rr, fill=P.hx("d6ffb0"), outline=P.SOUL_DARK, ow=0.4)
    c.ell(38, cy - 9, 2, 1.6, fill=P.SOUL)     # ueberlaufende Tropfen
    c.line([(37.5, cy - 8), (37.5, cy)], P.SOUL, 1)
    if t >= 1:   # Schaedel am Rand
        skull(c, 24 - r + 3, cy - 3, 2.8)
        skull(c, 24 + r - 3, cy - 3, 2.8)
    if t >= 2:   # Rippenbogen + Glut
        for sx in (-1, 1):
            pts = curve((24 + sx * 17, 41), (24 + sx * 20, 8), (24, 6), 14)
            thick(c, pts, 2.2, P.BONE)
        glow(c, 24, cy - 8, 9, P.SOUL)
    return c.done()


def undead_frost(t):
    """Eisspitzen auf Schaedelsockel mit Schneeflocken-Zeichen (Verlangsamung)."""
    c = Canvas(B, B)
    ground(c, 16)
    cfg = [(24, 36, 4.5, 3 - t)]
    if t >= 1:
        cfg = [(14, 36, 3.6, 13), (34, 36, 3.6, 12)] + cfg
    if t >= 2:
        cfg = [(6, 38, 2.8, 22), (42, 38, 2.8, 21)] + cfg
    for x, yb, w, top in cfg:
        c.poly([(x - w, yb), (x - w * 0.6, top + 8), (x, top), (x + w * 0.8, top + 9), (x + w, yb)], fill=P.ICE, outline=O, ow=0.9)
        c.poly([(x - w, yb), (x - w * 0.6, top + 8), (x, top), (x, yb)], fill=P.ICE_LIGHT)
        c.poly([(x, top), (x + w * 0.8, top + 9), (x + w, yb), (x, yb)], fill=P.ICE_DARK)
        c.line([(x - w * 0.2, top + 4), (x - w * 0.2, yb - 3)], P.WHITE, 0.5)
    # Sockel: Knochen + Schaedel
    c.ell(24, 41, 14, 4, fill=P.BONE_DARK, outline=O, ow=0.8)
    c.line([(10, 41), (38, 38)], P.BONE, 2.4)
    c.line([(10, 38), (38, 41)], P.BONE, 2.4)
    skull(c, 24, 38, 5.2, eye=P.ICE)
    # Schneeflocke
    for a in range(0, 180, 60):
        dx, dy = math.cos(math.radians(a)) * 4.2, math.sin(math.radians(a)) * 4.2
        c.line([(24 - dx, 20 - dy), (24 + dx, 20 + dy)], P.WHITE, 0.9)
    c.pt(24, 20, P.ICE_LIGHT, 1.2)
    if t >= 1:
        for x, y in ((9, 30), (39, 28)):
            c.pt(x, y, P.ICE_LIGHT, 1.6)
    if t >= 2:
        for x, y in ((18, 41), (30, 41), (24, 31)):
            c.poly([(x - 1.2, y), (x, y + 4), (x + 1.2, y)], fill=P.ICE_LIGHT, outline=O, ow=0.4)
        glow(c, 24, 20, 6, P.ICE)
    return c.done()


def undead_reaper(t):
    """Gruft mit Totenkopf-Tor, Knochenzacken und gruenen Fackeln (Spezial)."""
    c = Canvas(B, B)
    ground(c, 20)
    top = 18 - t * 2
    c.rect(6, top, 42, 43, fill=P.GRAVE, outline=O, r=2, ow=1)
    c.rect(8, top + 2, 14, 42, fill=P.GRAVE_LIGHT)
    c.rect(36, top + 2, 40, 42, fill=P.GRAVE_DARK)
    for y in range(top + 6, 43, 5):
        c.line([(7, y), (41, y)], P.GRAVE_DARK, 0.5)
    # Giebel
    c.poly([(3, top + 1), (24, top - 11), (45, top + 1)], fill=P.GRAVE_DARK, outline=O, ow=1)
    c.poly([(3, top + 1), (24, top - 11), (24, top + 1)], fill=P.GRAVE)
    # Tor
    c.poly([(16, 43), (16, 31), (24, 25), (32, 31), (32, 43)], fill=P.INK, outline=O, ow=0.9)
    for x in (19.5, 24, 28.5):
        c.line([(x, 43), (x, 29)], P.IRON, 0.8)
    skull(c, 24, top + 5, 4.2, eye=P.SOUL, col=P.BONE)
    # Zacken
    for x in (8, 14, 34, 40):
        c.poly([(x - 1.4, top + 1), (x, top - 5 - t), (x + 1.4, top + 1)], fill=P.BONE, outline=O, ow=0.5)
    # Fackeln
    for x in (10, 38):
        c.rect(x - 0.7, 28, x + 0.7, 36, fill=P.WOOD_DARK)
        c.poly([(x - 2.2, 28), (x, 22), (x + 2.2, 28)], fill=P.SOUL, outline=O, ow=0.5)
        c.pt(x, 26, P.hx("e8ffc8"), 1)
    if t >= 1:
        for x in (4, 44):   # Strebepfeiler
            c.poly([(x - 2.4, 43), (x - 2.4, top + 8), (x + 2.4, top + 14), (x + 2.4, 43)], fill=P.GRAVE_DARK, outline=O, ow=0.7)
        c.ell(24, top + 14, 10, 2, outline=P.ECTO, ow=0.8)
    if t >= 2:
        for x in (14, 34):
            c.poly([(x - 2, top - 3), (x, top - 12), (x + 2, top - 3)], fill=P.GRAVE_LIGHT, outline=O, ow=0.6)
            c.pt(x, top - 11, P.SOUL, 1.2)
        glow(c, 24, top + 5, 6, P.SOUL)
        c.poly([(24, top - 11), (22, top - 17), (26, top - 17)], fill=P.ECTO, outline=O, ow=0.5)
    return c.done()


BODIES = {
    "elves_ranger": elves_ranger, "elves_starfall": elves_starfall, "elves_vine": elves_vine, "elves_prism": elves_prism,
    "humans_crossbow": humans_crossbow, "humans_cannon": humans_cannon, "humans_net": humans_net, "humans_mercenary": humans_mercenary,
    "orcs_axe": orcs_axe, "orcs_catapult": orcs_catapult, "orcs_drum": orcs_drum, "orcs_totem": orcs_totem,
    "undead_ghost": undead_ghost, "undead_cauldron": undead_cauldron, "undead_frost": undead_frost, "undead_reaper": undead_reaper,
}


# ======================================================================== Koepfe (24x24, Mitte = Drehpunkt, Blick nach rechts)

def head_elves_ranger(t):
    c = Canvas(24, 24)
    pts = curve((9, 3), (20 + t, 12), (9, 21), 16)
    thick(c, pts, 2.0 + 0.3 * t, P.BARK_LIGHT)
    if t >= 1:
        c.line(pts[2:-2], P.LEAF, 0.8)
    c.line([(9, 3), (7.5, 12), (9, 21)], P.CREAM, 0.6)     # Sehne
    c.line([(4, 12), (21, 12)], P.WOOD_LIGHT, 1.0)         # Pfeil
    c.poly([(21, 9.8), (24, 12), (21, 14.2)], fill=P.SILVER, outline=O, ow=0.5)
    c.poly([(4, 12), (2, 10), (6, 11), (6, 13), (2, 14)], fill=P.LEAF_LIGHT)
    if t >= 2:
        c.pt(14, 12, P.GOLD, 1.2)
    return c.done()


def head_orb(c, core, ring, hi, r):
    glow(c, 12, 12, r + 3.5, ring)
    c.ell(12, 12, r, r, fill=core, outline=O, ow=0.9)
    c.ell(10.5, 10.5, r * 0.5, r * 0.5, fill=hi)


def head_elves_starfall(t):
    c = Canvas(24, 24)
    glow(c, 12, 12, 9 + t, P.WATER)
    star4(c, 12, 12, 8 + t, P.WATER, P.WHITE)
    star4(c, 12, 12, 5.5 + t, P.WHITE)
    if t >= 2:
        for x, y in ((4, 5), (20, 6), (19, 19)):
            star4(c, x, y, 2, P.GOLD_LIGHT)
    return c.done()


def head_elves_vine(t):
    c = Canvas(24, 24)
    for a in range(0, 360, 60 if t < 2 else 45):
        leaf(c, 12, 14, a - 90, 7 + t, P.LEAF, P.LEAF_LIGHT)
    c.ell(12, 13, 4.5, 4.5, fill=P.hx("ff9ec0"), outline=O, ow=0.8)
    c.pt(12, 13, P.GOLD, 2)
    if t >= 1:
        for sx in (-1, 1):
            c.poly([(12 + sx * 4, 17), (12 + sx * 7, 15), (12 + sx * 5, 19)], fill=P.BONE, outline=O, ow=0.4)
    return c.done()


def head_elves_prism(t):
    c = Canvas(24, 24)
    glow(c, 12, 12, 8 + t, P.MOON)
    c.poly([(12, 3 - t * 0.5), (18, 12), (12, 21 + t * 0.5), (6, 12)], fill=P.MOON, outline=O, ow=0.9)
    c.poly([(12, 3), (6, 12), (12, 21)], fill=P.hx("f2eaff"))
    c.pt(12, 12, P.WHITE, 2 + t * 0.4)
    return c.done()


def head_humans_crossbow(t):
    c = Canvas(24, 24)
    c.rect(2, 10.4, 20, 13.6, fill=P.WOOD, outline=O, r=1, ow=0.8)                   # Schaft
    c.rect(2, 10.4, 20, 11.8, fill=P.WOOD_LIGHT)
    pts = curve((8, 2), (18 + t, 12), (8, 22), 14)                                    # Bogenarme
    thick(c, pts, 2.0, P.STONE_DARK if t < 2 else P.SILVER_DARK)
    c.line([(8, 2), (11, 12), (8, 22)], P.CREAM, 0.6)
    c.poly([(16, 10.4), (23.5, 12), (16, 13.6)], fill=P.SILVER, outline=O, ow=0.5)    # Bolzen
    c.pt(5, 12, P.BLUE, 1.6)
    if t >= 2:
        c.rect(11, 9.6, 13, 14.4, fill=P.GOLD, outline=O, ow=0.4)
    return c.done()


def head_humans_cannon(t):
    c = Canvas(24, 24)
    L = 8 + t * 1.5
    c.rect(8, 8.2, 12 + L, 15.8, fill=P.IRON_DARK, outline=O, r=2, ow=0.9)
    c.rect(8, 8.8, 12 + L, 10.6, fill=P.IRON)
    c.rect(12 + L - 2.5, 7.2, 12 + L + 1, 16.8, fill=P.IRON, outline=O, r=1, ow=0.8)
    c.ell(7, 12, 3.6, 4.2, fill=P.IRON_DARK, outline=O, ow=0.8)
    c.rect(11, 7.6, 13, 16.4, fill=P.SILVER, outline=O, ow=0.4)
    c.ell(12 + L + 1, 12, 1.2, 2.6, fill=P.INK)
    if t >= 2:
        c.rect(16, 7.6, 18, 16.4, fill=P.GOLD, outline=O, ow=0.4)
    return c.done()


def head_humans_net(t):
    c = Canvas(24, 24)
    c.rect(4, 8.5, 18 + t, 15.5, fill=P.WOOD, outline=O, r=2, ow=0.9)
    c.ell(18 + t, 12, 2, 4.2, fill=P.INK, outline=O, ow=0.6)
    c.ell(7, 12, 5.5, 6.5, fill=P.CREAM, outline=O, ow=0.8)                          # Netzknaeuel
    for k in (-1, 0, 1):
        c.line([(2.5, 12 + k * 3), (11.5, 12 + k * 3)], P.CREAM_DARK, 0.5)
        c.line([(7 + k * 3, 6.5), (7 + k * 3, 17.5)], P.CREAM_DARK, 0.5)
    c.rect(12, 7.5, 14, 16.5, fill=P.SILVER, outline=O, ow=0.4)
    if t >= 1:
        c.pt(21, 12, P.BLUE_LIGHT, 1.4)
    return c.done()


def head_orcs_axe(t):
    c = Canvas(24, 24)
    c.line([(3, 12), (17, 12)], P.WOOD_DARK, 2.0)
    c.line([(3, 12), (17, 12)], P.WOOD_LIGHT, 0.9)
    h = 5 + t
    c.poly([(14, 12 - h), (22, 12 - h - 1.5), (22.5, 12 + h + 1.5), (14, 12 + h), (16, 12)], fill=P.IRON, outline=O, ow=0.8)
    c.poly([(16, 12 - h + 1), (22, 12 - h - 0.5), (21, 12), (16, 12)], fill=P.SILVER)
    c.line([(3, 12), (6, 12)], P.ORC_RED, 2.4)
    if t >= 1:
        c.pt(19, 12 + h - 2, P.BONE, 1.1)
    if t >= 2:
        c.poly([(7, 12 - 2), (9, 12 - 5), (11, 12 - 2)], fill=P.BONE, outline=O, ow=0.4)
    return c.done()


def head_orcs_catapult(t):
    c = Canvas(24, 24)
    c.line([(2, 15), (17, 8)], P.WOOD_DARK, 3.0)
    c.line([(2, 15), (17, 8)], P.WOOD_LIGHT, 1.2)
    c.poly([(15, 9), (22, 4 - t * 0.5), (23, 10), (17, 12)], fill=P.WOOD_DARK, outline=O, ow=0.8)    # Loeffel
    r = 3.2 + t * 0.5
    c.ell(19.5, 5.5 - t * 0.4, r, r, fill=P.STONE_DARK, outline=O, ow=0.8)
    c.pt(18.4, 4.4, P.STONE, 1.0)
    c.ell(4, 16, 2.8, 2.8, fill=P.IRON_DARK, outline=O, ow=0.7)
    if t >= 2:
        c.ell(19.5, 5.5 - t * 0.4, r + 1.6, r + 1.6, outline=P.ORC_RED_LIGHT, ow=0.8)
    return c.done()


def head_orcs_drum(t):
    c = Canvas(24, 24)
    glow(c, 12, 12, 8 + t, P.ORC_RED_LIGHT)
    for sx in (-1, 1):
        c.line([(12 - sx * 8, 21), (12 + sx * 6, 5)], P.WOOD_DARK, 2.4)
        c.line([(12 - sx * 8, 21), (12 + sx * 6, 5)], P.WOOD_LIGHT, 1.0)
        c.ell(12 + sx * 6.5, 4.5, 3, 3, fill=P.HIDE, outline=O, ow=0.7)
    if t >= 2:
        c.pt(12, 12, P.ORC_RED_LIGHT, 3)
    return c.done()


def head_orcs_totem(t):
    c = Canvas(24, 24)
    glow(c, 12, 12, 8, P.ORC_RED_LIGHT)
    skull(c, 12, 11, 7 + t * 0.6, eye=P.hx("ff4a30"))
    for sx in (-1, 1):
        c.poly([(12 + sx * 6, 7), (12 + sx * 11, 1), (12 + sx * 9, 8)], fill=P.BONE, outline=O, ow=0.6)
    if t >= 1:
        c.poly([(10, 2), (12, -1), (14, 2)], fill=P.ORC_RED_LIGHT)
    return c.done()


def head_undead_ghost(t):
    c = Canvas(24, 24)
    glow(c, 12, 12, 9 + t, P.ECTO)
    pts = [(12, 3), (18, 7), (19, 16), (17, 21), (14.5, 18), (12, 22), (9.5, 18), (7, 21), (5, 16), (6, 7)]
    c.poly(pts, fill=(226, 214, 255, 235), outline=P.ECTO, ow=0.9)
    for sx in (-1, 1):
        c.ell(12 + sx * 2.8, 9.5, 1.5, 2, fill=P.INK)
    c.ell(12, 14.5, 1.8, 2.6, fill=P.INK)
    if t >= 2:
        c.ell(12, 6, 5, 1.6, outline=P.SOUL, ow=0.8)
    return c.done()


def head_undead_cauldron(t):
    c = Canvas(24, 24)
    glow(c, 12, 13, 8 + t, P.SOUL)
    for x, y, r in ((9, 15, 4), (16, 13, 3.4), (12, 8, 3.8)) + (((16, 7, 2.6),) if t >= 1 else ()) + (((6, 8, 2.4),) if t >= 2 else ()):
        c.ell(x, y, r, r, fill=P.hx("b6f58a"), outline=P.SOUL_DARK, ow=0.8)
        c.pt(x - r * 0.35, y - r * 0.35, P.hx("efffd8"), r * 0.3)
    return c.done()


def head_undead_frost(t):
    c = Canvas(24, 24)
    glow(c, 12, 12, 8 + t, P.ICE)
    n = 3 + t
    for a in range(n):
        an = math.radians(a * 180 / n - 90)
        dx, dy = math.cos(an) * (8 + t), math.sin(an) * (8 + t)
        c.line([(12 - dx, 12 - dy), (12 + dx, 12 + dy)], P.ICE_LIGHT, 1.8)
        c.line([(12 - dx, 12 - dy), (12 + dx, 12 + dy)], P.ICE, 0.8)
    c.pt(12, 12, P.WHITE, 2.2)
    return c.done()


def head_undead_reaper(t):
    c = Canvas(24, 24)
    c.line([(2, 12), (16, 12)], P.WOOD_DARK, 1.8)
    pts = curve((15, 12), (23, 11), (22 + t * 0.5, 2), 12)
    c.line(pts, O, 4.2)
    c.line(pts, P.SILVER, 2.4)
    c.line(curve((16, 11.4), (22, 10.6), (21.4 + t * 0.5, 4), 10), P.WHITE, 0.7)
    c.pt(3, 12, P.SOUL, 1.8)
    if t >= 1:
        c.pt(5.5, 12, P.ECTO, 1.2)
    if t >= 2:
        glow(c, 20, 6, 4, P.SOUL)
    return c.done()


HEADS = {
    "elves_ranger": head_elves_ranger, "elves_starfall": head_elves_starfall, "elves_vine": head_elves_vine, "elves_prism": head_elves_prism,
    "humans_crossbow": head_humans_crossbow, "humans_cannon": head_humans_cannon, "humans_net": head_humans_net,
    "orcs_axe": head_orcs_axe, "orcs_catapult": head_orcs_catapult, "orcs_drum": head_orcs_drum, "orcs_totem": head_orcs_totem,
    "undead_ghost": head_undead_ghost, "undead_cauldron": head_undead_cauldron, "undead_frost": head_undead_frost, "undead_reaper": head_undead_reaper,
}


# ======================================================================== Projektile (16x8, Spitze rechts)

def proj_arrow():
    c = Canvas(16, 8)
    c.line([(1, 4), (14, 4)], P.WOOD_LIGHT, 1.0)
    c.poly([(12.5, 1.8), (16, 4), (12.5, 6.2)], fill=P.SILVER, outline=O, ow=0.5)
    c.poly([(1, 4), (0, 1.5), (3.5, 3), (3.5, 5), (0, 6.5)], fill=P.LEAF_LIGHT, outline=O, ow=0.4)
    return c.done()


def proj_bolt():
    c = Canvas(16, 8)
    c.rect(1, 3, 12, 5, fill=P.IRON, outline=O, ow=0.5)
    c.poly([(11, 1.4), (16, 4), (11, 6.6)], fill=P.SILVER, outline=O, ow=0.5)
    c.rect(1, 2, 3, 6, fill=P.BLUE, outline=O, ow=0.4)
    return c.done()


def proj_axe():
    c = Canvas(16, 16)
    c.line([(2, 8), (12, 8)], P.WOOD_DARK, 1.8)
    c.poly([(8, 8), (11, 1.5), (15.5, 2.5), (15, 14), (11, 14.5)], fill=P.IRON, outline=O, ow=0.7)
    c.poly([(11, 2.5), (15, 3), (14.5, 8), (10, 8)], fill=P.SILVER)
    c.line([(2, 8), (4.5, 8)], P.ORC_RED, 2.0)
    return c.done()


def proj_soul():
    c = Canvas(16, 8)
    glow(c, 11, 4, 4.4, P.SOUL)
    c.ell(11, 4, 2.8, 2.8, fill=P.hx("d6ffb0"))
    c.pt(11, 4, P.WHITE, 1.2)
    c.poly([(0, 4), (7, 1.6), (9, 4), (7, 6.4)], fill=(140, 240, 90, 150))
    return c.done()


def proj_stone():
    c = Canvas(16, 16)
    c.ell(8, 8, 4.4, 4.2, fill=P.IRON_DARK, outline=O, ow=0.8)
    c.pt(6.5, 6.5, P.IRON, 1.3)
    return c.done()


PROJECTILES = {"arrow": proj_arrow, "bolt": proj_bolt, "axe": proj_axe, "soul": proj_soul, "stone": proj_stone}


def master_overlay(base, m, faction):
    """Meisterstufe m (0..2 = Stufe 6..8): Stufe-3-Koerper mit Heiligenschein, goldener Sockelplatte, schwebenden Edelsteinen
    (m+1 Stueck, Fraktionsfarbe) und auf Stufe 8 einer Strahlenkrone. Deterministisch."""
    acc = P.hx(ACCENT[faction])
    under = Canvas(B, B)
    for k, a in ((1.0, 34), (0.8, 50), (0.6, 70)):   # Heiligenschein hinter dem Turm
        under.ell(24, 25, (21 + 1.5 * m) * k, (22 + 1.5 * m) * k, fill=acc[:3] + (a + 14 * m,))
    under.ell(24, 43.4, 19.5, 5.6, fill=P.GOLD_DARK, outline=O, ow=0.9)   # Sockelplatte
    under.ell(24, 43.0, 17.5, 4.4, fill=P.GOLD, outline=None)
    under.ell(24, 42.6, 13.5, 3.2, fill=acc[:3] + (120,))
    over = Canvas(B, B)
    gems = [(7.5, 22, 2.6), (40.5, 22, 2.6), (24, 3.5, 2.8)][: m + 1]
    for gx, gy, gr in gems:
        over.ell(gx, gy, gr + 2.2, gr + 2.2, fill=acc[:3] + (70,))
        over.poly([(gx, gy - gr - 1), (gx + gr, gy), (gx, gy + gr + 1), (gx - gr, gy)], fill=acc, outline=O, ow=0.7)
        over.pt(gx - 0.6, gy - 0.8, P.WHITE, 0.8)
    if m == 2:   # Strahlenkrone ueber dem Turm
        for i in range(5):
            ang = math.radians(-90 + (i - 2) * 24)
            over.line([(24 + 5 * math.cos(ang), 7 + 5 * math.sin(ang)), (24 + 10 * math.cos(ang), 7 + 10 * math.sin(ang))], P.GOLD_LIGHT, 1.4)
        over.pt(24, 7, P.GOLD_LIGHT, 1.8)
    out = under.done()
    out.alpha_composite(base)
    out.alpha_composite(over.done())
    return out


def add_all(atlas):
    for name, fn in BODIES.items():
        for t in range(TIERS):
            atlas.add(f"building/{name}/{t}", fn(t))
        for m in range(MASTER_TIERS):   # Meisterstufen 6-8: Index 3..5
            atlas.add(f"building/{name}/{TIERS + m}", master_overlay(fn(TIERS - 1), m, name.split("_")[0]))
    for name, fn in HEADS.items():
        for t in range(TIERS):
            atlas.add(f"head/{name}/{t}", fn(t))
        for m in range(MASTER_TIERS):
            atlas.add(f"head/{name}/{TIERS + m}", fn(TIERS - 1))
    for name, fn in PROJECTILES.items():
        atlas.add(f"fx/proj/{name}", fn())


# ======================================================================== Partikel-Texturen (je Fraktion ein Treffer-Stil)

def part_leaf():
    c = Canvas(10, 10)
    leaf(c, 1.5, 7.5, -45, 8, P.LEAF)
    return c.done()


def part_bone():
    c = Canvas(10, 10)
    c.poly([(2, 7), (5, 1.5), (8, 6), (6, 8.5)], fill=P.BONE, outline=O, ow=0.6)
    c.pt(4.4, 4.4, P.BONE_DARK, 0.9)
    return c.done()


def part_soul():
    c = Canvas(12, 12)
    c.ell(6, 6, 5, 5, fill=(140, 240, 90, 120))
    c.ell(6, 6, 3, 3, fill=P.hx("d6ffb0"))
    c.pt(6, 6, P.WHITE, 1.2)
    return c.done()


PARTICLES = {"leaf": part_leaf, "bone": part_bone, "soul": part_soul}
