#!/usr/bin/env python3
"""Erzeugt alle Spielgrafiken reproduzierbar nach game/assets/.

Benutzung:  python3 -m venv .venv && .venv/bin/pip install pillow && .venv/bin/python tools/art/gen_art.py
Alle Texturen sind selbst erzeugt (CC0, siehe docs/ART.md). Ausgabe ist deterministisch.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import gen_terrain  # noqa: E402
import gen_sprites  # noqa: E402

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets")


def main():
    for sub in ("tiles", "sprites", "particles", "ui"):
        os.makedirs(os.path.join(OUT, sub), exist_ok=True)
    decor = gen_terrain.build(OUT)
    regions = gen_sprites.build(OUT)
    with open(os.path.join(OUT, "sprites", "world.json"), "w") as f:
        json.dump({"regions": regions, "decor": decor}, f, indent=0, sort_keys=True)
    print("fertig:", len(regions), "Sprites,", len(decor), "Deko-Kacheln")


if __name__ == "__main__":
    main()
