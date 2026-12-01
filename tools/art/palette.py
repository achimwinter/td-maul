"""Zentrale Farbpalette (siehe docs/ART.md). Alle Grafiken ziehen ihre Farben nur von hier."""


def hx(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


OUTLINE = hx("2a2230")
INK = hx("1b1722")
WHITE = hx("fff8e8")

# Gras
GRASS = [hx(c) for c in ("5c9e4b", "5d9f4c", "5b9d4a", "5e9f4c", "5c9e4c", "5d9e4b", "5b9e4b", "5d9f4d")]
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

# Fraktionen (Turmoptik, siehe docs/ART.md)
LEAF = hx("4f9a43")
LEAF_LIGHT = hx("8ed265")
LEAF_DARK = hx("2f6b34")
BARK = hx("6b4426")
BARK_LIGHT = hx("8a5c35")
BIRCH = hx("e6dcc0")
BIRCH_DARK = hx("b9ac8a")
MOON = hx("d9c8ff")
MOON_DARK = hx("8d70d0")
WATER = hx("9fd6ff")
SILVER = hx("c8d0dc")
SILVER_DARK = hx("8d97a8")
CREAM = hx("efe6cf")
CREAM_DARK = hx("c9bd9c")
ORC_RED = hx("b83a2e")
ORC_RED_DARK = hx("7c2420")
ORC_RED_LIGHT = hx("e0644a")
BONE = hx("ebe3cc")
BONE_DARK = hx("b9ae92")
HIDE = hx("c9a070")
HIDE_DARK = hx("8c6a44")
FUR = hx("8a6a48")
IRON = hx("5a5f6b")
IRON_DARK = hx("33363f")
GRAVE = hx("6c6488")
GRAVE_LIGHT = hx("9a92b8")
GRAVE_DARK = hx("3f3a58")
SOUL = hx("8cf05a")
SOUL_DARK = hx("3f8f3a")
ECTO = hx("a77be8")
ICE = hx("8fe3f0")
ICE_LIGHT = hx("e2faff")
ICE_DARK = hx("3f98b8")
