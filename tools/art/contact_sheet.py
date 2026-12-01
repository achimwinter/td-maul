#!/usr/bin/env python3
"""Kontaktbogen aller 48 Fraktionstuerme (16 Designs x 3 Stufen) plus Koepfe, Projektile -> docs/art/towers_contact_sheet.png.

Aufruf: .venv/bin/python tools/art/contact_sheet.py   (zeichnet direkt aus gen_towers, unabhaengig vom Atlas)
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from PIL import Image, ImageDraw, ImageFont  # noqa: E402
import gen_towers as G  # noqa: E402
import palette as P  # noqa: E402

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "docs", "art", "towers_contact_sheet.png")
FACTIONS = [("elves", "Elfen"), ("humans", "Menschen"), ("orcs", "Orks"), ("undead", "Untote")]
KEYS = {"elves": ["ranger", "starfall", "vine", "prism"], "humans": ["crossbow", "cannon", "net", "mercenary"],
        "orcs": ["axe", "catapult", "drum", "totem"], "undead": ["ghost", "cauldron", "frost", "reaper"]}
CAT = ["single", "splash", "slow", "special"]
S = 3
CW = 48 * S + 4
ROW_H = 48 * S + 24 * 2 + 70


def main():
    font = ImageFont.load_default(size=14)
    big = ImageFont.load_default(size=20)
    w = 12 * CW + 3 * 12 + 40
    h = 60 + 4 * ROW_H + 260
    sheet = Image.new("RGBA", (w, h), P.GRASS[0])
    d = ImageDraw.Draw(sheet)
    d.text((20, 12), "TD Maul: 16 Turmdesigns x 3 Stufen (Koerper, darunter der Kopf; Stufensterne kommen vom Spiel)", fill=P.WHITE, font=big)
    for fi, (fid, fname) in enumerate(FACTIONS):
        y0 = 50 + fi * ROW_H
        d.text((20, y0), fname, fill=P.WHITE, font=big)
        for ti, key in enumerate(KEYS[fid]):
            name = f"{fid}_{key}"
            for t in range(3):
                x = 20 + (ti * 3 + t) * CW + ti * 12
                body = G.BODIES[name](t).resize((48 * S, 48 * S), Image.LANCZOS)
                sheet.alpha_composite(body, (x, y0 + 28))
                if name in G.HEADS:
                    head = G.HEADS[name](t).resize((48, 48), Image.LANCZOS)
                    sheet.alpha_composite(head, (x + 48 * S // 2 - 24, y0 + 28 + 48 * S + 2))
                if t == 0:
                    d.text((x, y0 + 28 + 48 * S + 54), f"{key} ({CAT[ti]})", fill=P.WHITE, font=font)
    y = 50 + 4 * ROW_H + 10
    d.text((20, y), "Projektile (Pfeil, Bolzen, Axt, Stein, Seelenfeuer)", fill=P.WHITE, font=font)
    x = 20
    for name, fn in G.PROJECTILES.items():
        im = fn()
        im = im.resize((im.width * 4, im.height * 4), Image.LANCZOS)
        sheet.alpha_composite(im, (x, y + 24))
        d.text((x, y + 24 + im.height + 2), name, fill=P.WHITE, font=font)
        x += 110
    y += 120
    d.text((20, y), "Treffer-Partikel (Blatt, Knochen, Seele; Menschen nutzen Funken)", fill=P.WHITE, font=font)
    x = 20
    for name, fn in G.PARTICLES.items():
        im = fn()
        im = im.resize((im.width * 4, im.height * 4), Image.LANCZOS)
        sheet.alpha_composite(im, (x, y + 24))
        x += 70
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    sheet.convert("RGB").save(OUT, optimize=True)
    print("geschrieben:", OUT, sheet.size)


if __name__ == "__main__":
    main()
