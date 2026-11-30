"""Zentrale Farbpalette (siehe docs/ART.md). Alle Grafiken ziehen ihre Farben nur von hier."""


def hx(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


OUTLINE = hx("2a2230")
INK = hx("1b1722")
WHITE = hx("fff8e8")

# Gras
GRASS = [hx(c) for c in ("5c9e4b", "5ea04d", "5b9c4a", "5fa14e", "5a9a4a", "5d9f4c", "5c9d4c", "5ea14f")]
GRASS_DARK = hx("457f3c")
GRASS_LIGHT = hx("7bbd62")
GRASS_DEEP = hx("356a33")

# Erde / Weg
DIRT = hx("cfa96b")
DIRT_LIGHT = hx("e0c28a")
DIRT_DARK = hx("b08a52")
DIRT_RIM = hx("8a6a3c")

# Stein
STONE = hx("a3a9b5")
STONE_LIGHT = hx("cdd2da")
STONE_DARK = hx("737a88")
STONE_DEEP = hx("4a5060")

# Holz
WOOD = hx("93602f")
WOOD_LIGHT = hx("b27d44")
WOOD_DARK = hx("5e3b1c")

# Akzente
BLUE = hx("4a8ff0")
BLUE_LIGHT = hx("9cc6ff")
BLUE_DARK = hx("2a57a8")
ORANGE = hx("f08a2c")
ORANGE_LIGHT = hx("ffc46b")
ORANGE_DARK = hx("a8501a")
RED = hx("d6453d")
RED_DARK = hx("8e2a2e")
GOLD = hx("f5c83b")
GOLD_LIGHT = hx("fff09a")
GOLD_DARK = hx("b8861b")
PURPLE = hx("a66bf0")
PURPLE_LIGHT = hx("d8b4ff")
PURPLE_DARK = hx("6a3cc0")
TEAL = hx("3aa6a0")
TEAL_DARK = hx("21706f")
BROWN = hx("b0733a")
BROWN_DARK = hx("74461f")
GREEN = hx("5bd06a")
