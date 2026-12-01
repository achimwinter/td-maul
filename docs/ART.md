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
- Atlas-Regionsnamen `gruppe/typ/frame`: `building/<shop_id>/<tier>`, `head/<single|area>/<tier>` (neutral), Fraktionstürme siehe unten, `enemy/<variante>/<frame>`, `enemy/flash/<frame>`, `fx/<name>/<frame>`, `base/...`, `icon/...`. Shop-IDs wie in `data/shop/*.json`.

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

## Audio
- Generator `tools/audio/gen_audio.py` (numpy + ffmpeg/libvorbis, Seeds fest; `tools/audio/requirements.txt`): 16 SFX als WAV 22,05 kHz mono (`assets/audio/sfx/<name>.wav`), Musik `calm_loop.ogg` (64 s, Am-F-C-G, nahtlos) und Wind `wind_loop.ogg` (40 s, nahtlos) als OGG Vorbis mono. Gesamt ca. 0,5 MB.
- Autoloads: `Settings` (`scripts/core/settings.gd`, `user://settings.cfg`; Schlüssel `volume_master|music|sfx`, `mute`, `reduce_effects`, `screen_shake`) und `Audio` (`scripts/audio/audio.gd`; Busse Master/Music/SFX, `Audio.set_volume(bus, 0..1)`, `set_mute`, `play(sound, pos)`). Zuordnung, Rate-Limits und Polyphonie je Sound in `SoundMap`. Musik/Ambiente starten erst nach der ersten Nutzereingabe (Web-Autoplay), davor wird nichts abgespielt. Pegel: die generierte Musik ist leise (Mittel ca. -19 dBFS, Wind ca. -38 dBFS), deshalb `Audio.MUSIC_DB=+4`, `AMBIENCE_DB=-2`, Standard `volume_music=0.8`; ein Sicherheitsnetz in `Audio._process` startet gestoppte Loops nach dem Unlock neu. Web: `project.godot` setzt `audio/general/default_playback_type.web=0` (Stream); der Godot-Standard Sample liess den Web-Export komplett stumm (Messung: tools/web/audio_probe.mjs, ohne Fix kein Signal, mit Fix Spitze -12 dBFS; Test `tests/core/test_web_audio.gd`). Test: `tests/maul/test_music.gd`.
- Anbindung nur über View-Daten (`runner.shots`, `runner.events`, Zustandsdiffs in `WorldView`), Pitch-Zufall nur im View. Neue Sounds: in `gen_audio.py` erzeugen, in `SoundMap.SOUNDS` eintragen.
- Juice: Kamera-Shake bei Basistreffer (`screen_shake`), gedrosselte Zahlen-Popups, Bau-Animation, Level-up-Ring. `reduce_effects` schaltet Shake, Popups, Ringe und die meisten Partikel ab. Keine Vollbild-Blitze.

## Lizenzen
| Asset | Quelle | Lizenz |
|---|---|---|
| alle Texturen in `game/assets/` | selbst erzeugt mit `tools/art/` | CC0 1.0 |
| alle Audio-Dateien in `game/assets/audio/` | selbst erzeugt mit `tools/audio/` | CC0 1.0 |
| Schrift | Godot-Standardschrift (Open Sans, in der Engine) | OFL/Apache laut Godot |

## Fraktionstürme (Modus Maul, Issue #73)
Jeder der 16 Turmtypen (4 Fraktionen x 4 Typen) hat ein **eigenes prozedurales Sprite** je Stufe 1-3 (`tools/art/gen_towers.py`, Körper 48x48, Kopf 24x24, Atlas-Regionen `building/<fraktion>_<typ>/<0..2>` und `head/<fraktion>_<typ>/<0..2>`, Stufe n = Index n-1; Stufensterne zeichnet die View). Kontaktbogen aller 48 Türme: `docs/art/towers_contact_sheet.png` (`tools/art/contact_sheet.py`).
- **Farbwelten:** Elfen Holz/Blätter/Birke, grün-gold-mondweiß; Menschen Stein/Zinnen/Banner, blau-silber; Orks Pfähle/Knochen/Fell/Hide, rot-braun; Untote Gebeine/Gruft/Kessel/Geisterlicht, violett-grün-eisblau. Paletten in `palette.py` (Abschnitt "Fraktionen").
- **Silhouetten:** single schlank/hoch (Baum, Wachturm, Palisade, Grabstein), splash breit/Schale (Sternenschale, Bastion, Katapult, Kessel), slow mit Netz-/Eis-/Schall-Symbol (Wurzelnetz, Fangnetz zwischen Pfeilern, Trommel, Eisspitzen), special auffällig (Mondkristall, Söldnerzelt, Kriegstotem, Gruft). Je Stufe neue Aufbauten (Krone, Banner, Zinnenring, Spikes, Schädel, Gold/Silber, Leuchten), nie nur Umfärbung.
- **Mapping in den Turmdaten** (`data/maul/shop/*.json`, erzeugt von `tools/data/gen_faction_towers.py`, Tabelle `LOOK`): `look_art` (Körper-Sprite), `look_head_art` + `look_head_mode` (`aim` dreht zum Ziel, `orb` schwebt, `none`) + `look_head_up` (Kopfhöhe in px über der Kachelmitte, positiv), `look_mod` (Sprite-Modulation, `#ffffff` = nicht tönen), `look_tint` (nur noch Effektfarbe: Treffer, Glühen), `look_proj` (Projektilsprite), `look_hit` (Partikelart). `look_sprite`/`look_head` bleiben gültige Fallbacks (die Sim prüft sie gegen die alten Sprites). Die View (`TowerLook`) hat keine hartcodierten Namen für Fraktionstürme.
- **Projektil-/Trefferstil:** Elfen Pfeil + Blattpartikel, Menschen Bolzen/Kanonenkugel + Funken, Orks Axt (dreht sich)/Felsen + Knochensplitter, Untote Seelenfeuer + Geisterwisp-Partikel. Sprites `fx/proj/<arrow|bolt|axe|stone|soul>` (16x8/16x16), Partikel `particles/leaf|bone|soul.png` (`ParticleFx.KINDS`); Flächentürme zeigen weiter die Explosion, mit Fraktions-Treffer. Projektile fliegen in 0,08-0,28 s zum Ziel (nur Darstellung), Treffer-Effekt beim Ankommen.
- **Tests:** `tests/maul/view/test_tower_art.gd` (jede Turmdatei hat Sprite/Kopf/Projektil, die 16 Basisdesigns sind pixelweise paarweise verschieden, ebenso ihre Stufen und Köpfe).
- Größe: Atlas 45 KB -> 143 KB (163 Regionen), 3 Partikel je < 1 KB. Neue Fraktionstürme: Zeichenfunktion in `gen_towers.py` (`BODIES`, `HEADS`), `LOOK`-Eintrag im Daten-Generator, danach `gen_art.py`, `gen_faction_towers.py`, Kontaktbogen, `godot --headless --import`.

## Ist-Größen
Siehe PR-Beschreibung bzw. `ls -la game/assets/*`; Stand beim Erstellen: Atlas ca. 45 KB, Terrain ca. 20 KB, Deko ca. 4 KB, Partikel < 2 KB.

## Meisterstufen 6-8 (ADR-0024)
Jeder Turm hat zusaetzlich die Atlas-Regionen `building/<fraktion>_<typ>/3..5` und `head/<...>/3..5` (Stufe 6/7/8): die Stufe-3-Zeichnung plus `master_overlay` in `tools/art/gen_towers.py` (Heiligenschein in der Fraktionsfarbe `ACCENT`, goldene Sockelplatte, 1/2/3 schwebende Edelsteine, auf Stufe 8 eine Strahlenkrone). Die View (`WorldView._draw_building`) zeichnet zusaetzlich eine pulsierende Aura und Edelsteine statt Sternen; `TowerLook.tier_index` bildet Stufe 6-8 auf Index 3-5 ab, Stufe 4/5 bleiben beim Stufe-3-Sprite. Vorschau (Stufe 3 und 6-8, sechs Typen): `docs/art/towers_master_preview.png`. Regenerieren: `python3 tools/art/gen_art.py` (Pillow 13.0.0), danach `godot --headless --import`.
