# Art-Stilguide (M5)

Stil: **weicher, flacher 2D-Look in warmer Fantasy-Palette** ("Cozy Kingdom"): klare dunkle Outline (1 px), zwei Schattierungsstufen pro Fläche, Licht von links oben, Gras-Wiese, sandige Wege, Steinburg. Alle Grafiken werden selbst erzeugt (Python/Pillow, 4x Supersampling, dann verkleinert) und sind **CC0**. Fremde Assets nur CC0/kompatibel, mit Quelle und Lizenz in der Tabelle unten.

## Reproduzierbarkeit
`tools/art/` erzeugt alles nach `game/assets/` (deterministisch, feste Seeds):
```
python3 -m venv .venv && .venv/bin/pip install -r tools/art/requirements.txt   # gepinnt (pillow==13.0.0)
.venv/bin/python tools/art/gen_art.py
cd game && godot --headless --import     # .import/.uid mitcommitten
```
Farben **nur** aus `tools/art/palette.py` (Spiegel der Tabelle unten). Neue Sprites: Zeichenfunktion in `gen_sprites.py`, in `build()` per `a.add("gruppe/name/frame", img)` registrieren; das Manifest `game/assets/sprites/world.json` wird mitgeneriert und von `view/art.gd` gelesen (keine Koordinaten im Code).

## Palette
| Rolle | Hauptfarbe | Licht | Schatten |
|---|---|---|---|
| Outline / Tinte | `#2a2230` | | `#1b1722` |
| Gras | `#5c9e4b` | `#7bbd62` | `#457f3c` / `#356a33` |
| Weg (Erde) | `#cfa96b` | `#e0c28a` | `#b08a52`, Rand `#8a6a3c` |
| Stein | `#a3a9b5` | `#cdd2da` | `#737a88` / `#4a5060` |
| Holz | `#93602f` | `#b27d44` | `#5e3b1c` |
| Blau (Einzelturm, Burg) | `#4a8ff0` | `#9cc6ff` | `#2a57a8` |
| Orange (Flächenturm, Treffer) | `#f08a2c` | `#ffc46b` | `#a8501a` |
| Gold (Münzen, Goldmine) | `#f5c83b` | `#fff09a` | `#b8861b` |
| Violett (EXP) | `#a66bf0` | `#d8b4ff` | `#6a3cc0` |
| Gegner | Rot `#d6453d`, Türkis `#3aa6a0`, Braun `#b0733a` | | |

Semantik: Blau = Einzelziel, Orange = Fläche/Explosion, Gold = Gold, Violett = EXP, Rot = Gefahr/Leben. Diese Zuordnung auch in HUD und Effekten beibehalten.

## Größen und Raster
- Kachel **32x32 px** (`WorldView.TILE`). Gebäude-Zelle **48x48** (Kachelmitte bei Pixel (24, 32); Sockel liegt in der Kachel, Aufbau ragt nach oben). Köpfe (drehbare Turmaufsätze) 24x24, Drehpunkt = Mitte. Burg 72x72 (Mitte = Basis-Kachel). Gegner 24x24, **4 Laufframes**, Blickrichtung rechts (View spiegelt). Effekte: Funke 24 (4 Frames), Explosion 64 (6 Frames). Icons 24x24. Schatten 40x20.
- **Upgrade-Stufen-Optik:** 4 Tiers pro Gebäude; Tier = 0 (Stufe 0), 1 (Stufe 1-2), 2 (3-5), 3 (6+). Pro Tier kommen sichtbare Details hinzu (Wimpel, Stahlbänder, Gold, größere Kristalle), nie nur Umfärbung.
- Terrain-Tileset `tiles/terrain.png`: Zeile 0 Gras-Varianten 0-7, Zeile 1 Wege nach 4-Bit-Maske (N=1, O=2, S=4, W=8; Nachbar = Weg, Basis oder Kartenrand), Zeile 2 Burghof. `tiles/decor.png`: Deko-Streifen (1 Zeile), Wurzel unten (Wind-Shader nutzt UV.y).

## Namenskonvention
- Dateien `snake_case`, Verzeichnisse: `assets/tiles/` (Raster-Tilesets), `assets/sprites/` (Atlas `world.png` + `world.json`), `assets/particles/` (Einzeltexturen für CPUParticles2D), `assets/ui/` (Theme/Icons), `assets/shaders/` (`*.gdshader`).
- Atlas-Regionsnamen `gruppe/typ/frame`: `building/<shop_id>/<tier>`, `head/<single|area>/<tier>`, `enemy/<variante>/<frame>`, `enemy/flash/<frame>`, `fx/<name>/<frame>`, `base/...`, `icon/...`. Shop-IDs wie in `data/shop/*.json`.

## Import und Web
- PNG, **lineare Filterung** (Grafik ist glatt gerendert, kein Pixel-Look), `process/fix_alpha_border=true`, lossless (`compress/mode=0`), Atlas mit 2 px Rand. Keine Mipmaps.
- Budget: **alle Assets < 3 MB**, Ist-Stand siehe unten. Texturen eher als Atlas (ein Draw-Call), Partikel-Texturen einzeln (CPUParticles2D braucht ganze Textur).
- Shader nur GL-Compatibility-tauglich (`shader_type canvas_item`, keine Compute-/Threads). Partikel: **CPUParticles2D**.

## UI-Theme
Ein zentrales Theme in Code: `game/scripts/ui/ui_theme.gd` (`UiTheme.get_theme()`), am HUD-Root gesetzt; Panels (dunkles Schiefer mit Holz-/Gold-Rand, 8 px Radius), Buttons (normal/hover/gedrückt/deaktiviert), Labels (Outline für Lesbarkeit), ProgressBar (EXP violett). Varianten per `theme_type_variation`: `PanelAccent`, `GoldLabel`, `Big`, `Title`, `Huge`, `Hint`, `ShopButton`, `Choice`, `Primary`. Neue UI-Elemente: Variante nutzen statt `add_theme_*_override`. Icons (`icon/gold|exp|heart|wave|pause|speed1-3`) liegen im Sprite-Atlas und kommen per `UiTheme.icon(name)`. Die HUD-Ebene liegt auf CanvasLayer 2, über der Vignette der WorldView (Layer 1).

## Effekte und Shader
- `assets/shaders/wind.gdshader`: Vertex-Wind auf dem Deko-Layer (Gras/Blumen; Wurzel fest).
- `assets/shaders/vignette.gdshader`: Vollbild-Vignette plus Tag/Nacht-Tönung (`night` 0..1; Zyklus 4 min Sim-Zeit, rein aus `world.tick`).
- Glühen/Blitze: additive Ebene (`CanvasItemMaterial` ADD) statt eigener Shader. Partikel: `ParticleFx` (CPUParticles2D, gepoolt).

## Lizenzen
| Asset | Quelle | Lizenz |
|---|---|---|
| alle Texturen in `game/assets/` | selbst erzeugt mit `tools/art/` | CC0 1.0 |
| Schrift | Godot-Standardschrift (Open Sans, in der Engine) | OFL/Apache laut Godot |

## Ist-Größen
Siehe PR-Beschreibung bzw. `ls -la game/assets/*`; Stand beim Erstellen: Atlas ca. 45 KB, Terrain ca. 20 KB, Deko ca. 4 KB, Partikel < 2 KB.
