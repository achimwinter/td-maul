"""Terrain-Tileset (festes Raster 32x32) und Deko-Streifen (Wind-Shader)."""
import random
from PIL import Image, ImageDraw
from canvas import Canvas, S
import palette as P

T = 32


def _wrap(c, fn):
    """Zeichnet fn(dx, dy) 9x, damit Details über Kachelränder nahtlos wiederholen."""
    for dx in (-T, 0, T):
        for dy in (-T, 0, T):
            fn(dx, dy)


def grass_tile(variant):
    rng = random.Random(1000 + variant)
    c = Canvas(T, T, P.GRASS[variant % len(P.GRASS)])
    # weiche Flecken
    for _ in range(5):
        x, y, r = rng.uniform(0, T), rng.uniform(0, T), rng.uniform(3, 7)
        col = rng.choice([P.GRASS_DARK, P.GRASS_LIGHT])
        col = col[:3] + (46,)
        _wrap(c, lambda dx, dy: c.ell(x + dx, y + dy, r, r * 0.7, fill=col))
    # Grashalme (kleine Winkel)
    for _ in range(11):
        x, y = rng.uniform(0, T), rng.uniform(2, T)
        col = rng.choice([P.GRASS_DARK, P.GRASS_LIGHT, P.GRASS_LIGHT])

        def blade(dx, dy):
            c.line([(x + dx - 1.2, y + dy), (x + dx, y + dy - 2.4), (x + dx + 1.2, y + dy)], col, 0.9)
        _wrap(c, blade)
    return c.done()


def road_tile(mask, base_variant=0):
    """mask-Bits: N=1, O=2, S=4, W=8 (Nachbar ist Straße/Basis/Kartenrand)."""
    rng = random.Random(2000 + mask)
    base = grass_tile(base_variant)
    hw = 9.5          # halbe Wegbreite
    rim = 2.0

    def shape(h):
        m = Canvas(T, T, (0, 0, 0, 255))
        w = (255, 255, 255, 255)
        m.rect(16 - h, 16 - h, 16 + h, 16 + h, fill=w, r=h * 0.9)
        if mask & 1: m.rect(16 - h, 0, 16 + h, 17, fill=w)
        if mask & 2: m.rect(15, 16 - h, T, 16 + h, fill=w)
        if mask & 4: m.rect(16 - h, 15, 16 + h, T, fill=w)
        if mask & 8: m.rect(0, 16 - h, 17, 16 + h, fill=w)
        return m.done().convert("L")

    outer = shape(hw + rim)
    inner = shape(hw)
    img = base.copy()
    img.paste(Image.new("RGBA", (T, T), P.DIRT_RIM), (0, 0), outer)
    dirt = Canvas(T, T, P.DIRT)
    for _ in range(26):  # Sprenkel
        x, y = rng.uniform(0, T), rng.uniform(0, T)
        col = rng.choice([P.DIRT_LIGHT, P.DIRT_DARK, P.DIRT_LIGHT])
        r = rng.uniform(0.5, 1.3)
        dirt.ell(x, y, r, r * 0.8, fill=col)
    for _ in range(3):  # Kiesel
        x, y = rng.uniform(8, 24), rng.uniform(8, 24)
        dirt.ell(x, y, 1.5, 1.1, fill=P.STONE, outline=P.DIRT_DARK, ow=0.5)
    img.paste(dirt.done(), (0, 0), inner)
    # heller Rand innen für Tiefe
    hi = ImageDraw.Draw(img)
    return img


def courtyard_tile():
    rng = random.Random(3)
    c = Canvas(T, T, P.STONE)
    for ry in range(4):
        off = 4 if ry % 2 else 0
        for rx in range(-1, 4):
            x0, y0 = rx * 8 + off, ry * 8
            tone = rng.choice([P.STONE, P.STONE_LIGHT, P.STONE_DARK])
            tone = tone[:3] + (110,)
            c.rect(x0 + 0.5, y0 + 0.5, x0 + 7.5, y0 + 7.5, fill=tone, outline=P.STONE_DARK, r=1.2, ow=0.6)
    return c.done()


def decor_tiles():
    """Deko mit Wurzel unten (Wind-Shader bewegt die obere Hälfte, UV.y = 0 oben)."""
    out = []

    def tuft(seed, n, hmin, hmax, col_a, col_b):
        rng = random.Random(seed)
        c = Canvas(T, T)
        cx = 16
        for i in range(n):
            x = cx + rng.uniform(-6, 6)
            h = rng.uniform(hmin, hmax)
            lean = rng.uniform(-3, 3)
            col = col_a if i % 2 else col_b
            c.poly([(x - 1.2, 30), (x + lean, 30 - h), (x + 1.2, 30)], fill=col)
        return c.done()

    out.append(("tuft_a", tuft(11, 6, 9, 15, P.GRASS_LIGHT, P.GRASS_DARK)))
    out.append(("tuft_b", tuft(12, 4, 6, 11, P.GRASS_DARK, P.GRASS_LIGHT)))
    out.append(("tuft_c", tuft(13, 8, 10, 17, P.GRASS_DEEP, P.GRASS_LIGHT)))

    def flower(seed, petal, centre):
        rng = random.Random(seed)
        c = Canvas(T, T)
        for k in range(3):
            x = 16 + (k - 1) * 6 + rng.uniform(-1, 1)
            top = rng.uniform(13, 18)
            c.line([(x, 30), (x + rng.uniform(-1, 1), top)], P.GRASS_DEEP, 1.0)
            c.poly([(x, 27), (x + 3.5, 24), (x + 1, 28)], fill=P.GRASS_DARK)
            for a in range(5):
                import math
                ang = a * 2 * math.pi / 5
                c.ell(x + math.cos(ang) * 1.9, top + math.sin(ang) * 1.9, 1.3, 1.3, fill=petal)
            c.ell(x, top, 1.0, 1.0, fill=centre)
        return c.done()

    out.append(("flower_red", flower(21, P.hx("e8564e"), P.GOLD)))
    out.append(("flower_yellow", flower(22, P.hx("fbe35a"), P.ORANGE)))
    out.append(("flower_white", flower(23, P.hx("fff4e0"), P.GOLD)))

    c = Canvas(T, T)
    c.ell(14, 28, 5.5, 3.5, fill=P.STONE_DARK, outline=P.OUTLINE, ow=0.7)
    c.ell(13, 26.5, 4, 2.2, fill=P.STONE)
    c.ell(21, 29, 3, 2, fill=P.STONE, outline=P.OUTLINE, ow=0.6)
    out.append(("rocks", c.done()))

    c = Canvas(T, T)
    for x, h, col in ((12, 6, P.RED), (19, 8, P.hx("f5e6c8"))):
        c.rect(x - 1, 31 - h, x + 1, 31, fill=P.hx("f5e6c8"))
        c.ell(x, 30 - h, 3.2, 2.4, fill=col, outline=P.OUTLINE, ow=0.5)
        c.pt(x - 1, 29.5 - h, P.WHITE, 0.6)
    out.append(("mushrooms", c.done()))

    c = Canvas(T, T)
    c.ell(16, 27, 10, 6, fill=P.GRASS_DEEP, outline=P.OUTLINE, ow=0.8)
    c.ell(13, 24, 7, 6, fill=P.GRASS_DARK)
    c.ell(19, 23, 7, 6, fill=P.hx("4e8f40"))
    c.ell(15, 21, 4, 3, fill=P.GRASS_LIGHT)
    c.pt(22, 20, P.hx("e8564e"), 1.0)
    c.pt(11, 25, P.hx("e8564e"), 1.0)
    out.append(("bush", c.done()))
    return out


def build(out_dir):
    cols = 16
    # Boden: Zeile 0 = Gras 0-7, Zeile 1 = Straße Maske 0-15, Zeile 2 = Basis-Hof
    img = Image.new("RGBA", (cols * T, 3 * T), (0, 0, 0, 0))
    for v in range(8):
        img.paste(grass_tile(v), (v * T, 0))
    for m in range(16):
        img.paste(road_tile(m, m % 8), (m * T, T))
    img.paste(courtyard_tile(), (0, 2 * T))
    img.save(f"{out_dir}/tiles/terrain.png", optimize=True)

    decor = decor_tiles()
    d = Image.new("RGBA", (len(decor) * T, T), (0, 0, 0, 0))
    for i, (_, im) in enumerate(decor):
        d.paste(im, (i * T, 0))
    d.save(f"{out_dir}/tiles/decor.png", optimize=True)
    return [n for n, _ in decor]
