"""Kleine Zeichenhilfe: 4x Supersampling, Koordinaten in logischen Pixeln, Ausgabe per Box-Filter verkleinert."""
from PIL import Image, ImageDraw

S = 4  # Supersampling-Faktor


class Canvas:
    def __init__(self, w, h, bg=(0, 0, 0, 0)):
        self.w, self.h = w, h
        self.im = Image.new("RGBA", (w * S, h * S), bg)
        self.d = ImageDraw.Draw(self.im)

    @staticmethod
    def _b(box):
        x0, y0, x1, y1 = box
        return [x0 * S, y0 * S, max(x1 * S - 1, x0 * S), max(y1 * S - 1, y0 * S)]

    def rect(self, x0, y0, x1, y1, fill=None, outline=None, r=0, ow=1.0):
        self.d.rounded_rectangle(self._b((x0, y0, x1, y1)), radius=r * S, fill=fill,
                                 outline=outline, width=int(ow * S))

    def _soft(self, fill):
        return fill is not None and len(fill) == 4 and fill[3] < 255

    def ell(self, cx, cy, rx, ry, fill=None, outline=None, ow=1.0):
        rx, ry = max(rx, 0.05), max(ry, 0.05)
        box = self._b((cx - rx, cy - ry, cx + rx, cy + ry))
        if self._soft(fill) and outline is None:   # halbtransparent: echt überblenden
            ov = Image.new("RGBA", self.im.size, (0, 0, 0, 0))
            ImageDraw.Draw(ov).ellipse(box, fill=fill)
            self.im.alpha_composite(ov)
            return
        self.d.ellipse(box, fill=fill, outline=outline, width=int(ow * S))

    def poly(self, pts, fill=None, outline=None, ow=1.0):
        p = [(x * S, y * S) for x, y in pts]
        self.d.polygon(p, fill=fill)
        if outline:
            self.d.line(p + [p[0]], fill=outline, width=int(ow * S), joint="curve")

    def line(self, pts, fill, w=1.0):
        self.d.line([(x * S, y * S) for x, y in pts], fill=fill, width=max(1, int(w * S)), joint="curve")

    def pt(self, x, y, fill, r=0.5):
        self.ell(x, y, r, r, fill=fill)

    def done(self):
        return self.im.convert("RGBa").resize((self.w, self.h), Image.BOX).convert("RGBA")


def silhouette(img, color=(255, 255, 255)):
    """Gleiche Form, einfarbig (für Treffer-Blitz)."""
    out = Image.new("RGBA", img.size, color + (0,))
    px, po = img.load(), out.load()
    for y in range(img.size[1]):
        for x in range(img.size[0]):
            a = px[x, y][3]
            if a:
                po[x, y] = color + (a,)
    return out


class Atlas:
    """Einfacher Regal-Packer. Schreibt Bild + Manifest {name: [x, y, w, h]}."""

    def __init__(self, width=512, pad=1):
        self.width, self.pad = width, pad
        self.items = []
        self.regions = {}

    def add(self, name, img):
        self.items.append((name, img))

    def build(self):
        items = sorted(self.items, key=lambda it: (-it[1].size[1], it[0]))
        x = y = shelf_h = 0
        placed = []
        for name, img in items:
            w, h = img.size
            if x + w + self.pad > self.width:
                x, y, shelf_h = 0, y + shelf_h + self.pad, 0
            placed.append((name, img, x, y))
            self.regions[name] = [x, y, w, h]
            x += w + self.pad
            shelf_h = max(shelf_h, h)
        height = 1
        while height < y + shelf_h + self.pad:
            height *= 2
        atlas = Image.new("RGBA", (self.width, height), (0, 0, 0, 0))
        for _, img, px, py in placed:
            atlas.paste(img, (px, py))
        return atlas
