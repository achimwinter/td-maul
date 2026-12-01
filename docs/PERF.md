# Perf-/Audio-Notiz (Issue #77: Musik stottert bei vielen Tuermen)

## Messwerkzeug
- `tools/web/perf.mjs` (headless Chrome via CDP, Web-DEBUG-Export `tools/web/build.sh debug`): startet `?nettest=perf` (`scripts/core/perf_probe.gd`),
  baut N Tuerme + M Gegner (inkl. Flieger) ins echte Spiel, misst je Phase Frame-/Sim-/Zeichenzeit, Draw-Calls und zaehlt per
  AudioWorklet (Audio-Thread, vom Hauptthread unabhaengig) **Nullbloecke am Ausgang = Puffer-Unterlaeufe** (Musik hat keine digitale Stille).
- `AUDIO=1`: Ansicht/HUD aus, kuenstliche Hauptthread-Last 0/10/20/40 ms je Frame (isoliert die Audio-Pipeline).
- Env: `TOWERS ENEMIES SECS REDUCE AUDIO W H`. Fenster nicht kleiner als 640x360 (bei 320x180 haengt das Spiel in SwiftShader).
- Grenzen: SwiftShader (Software-GL) macht Frames 3-5x laenger als auf echter GPU. Absolute ms sind nicht uebertragbar; belastbar sind
  Verhaeltnisse und die Unterlaufzahl. Gehoert wird nur am echten Geraet (siehe unten).

## Befund
1. **Ursache Audio**: Im Single-Thread-Web-Export (ADR-0002) fuellt der Hauptthread den Audio-Ringpuffer. Standard-Latenz (Web) war so klein,
   dass schon Frames/Tick-Spitzen ab ca. 20 ms den Puffer leeren -> Musik setzt aus. Mit vielen Tuermen/Gegnern/Effekten wachsen die Frames.
2. SFX waren schon kleine PCM-WAV (kein Dekodieren), Pool 20 Voices, Rate-Limit je Sound. Die Musik (OGG, 124 KB) wird im Stream dekodiert.
3. Render/Sim (150 Tuerme, 143 Gegner, SwiftShader): Sim 2,1-2,5 ms je Frame (20 Hz Ticks), Welt-Zeichnen ~60-70 ms (Software-GL) mit ca. 685
   Draw-Calls gegenueber 48 ohne Welt; der Sim-Anteil ist klein. Aenderungen an `sim_maul` waren nicht noetig (Tick-Bench-Wachter bleibt).

## Messung Latenz (Stall-Test, Unterlaeufe je ca. 5-s-Phase, Worklet-Zaehler; Frame-Last zusaetzlich zum Grundframe)
| output_latency | stall 0 | 10 ms | 20 ms | 40 ms |
|---|---|---|---|---|
| Standard (vorher) | 0 | 0 | 1-2 Unterlaeufe | 113-127 Unterlaeufe (ca. 44 % Stille) |
| 50 ms | 0 | 0 | 0 | 115 |
| 70 ms | 0 | 0 | 0 | 0 |
| 100 ms (PR #81) | 0 | 0 | 0 | 0 |
| 200 ms | 0 | 0 | 0 | 0 |

Real-Last (150 Tuerme, 143 Gegner, Frames ca. 80 ms in SwiftShader): bei 100 ms bleiben Unterlaeufe, weil die Frames dort viel laenger sind als
auf echter Hardware (Phase ohne Welt-Zeichnen: 0 Unterlaeufe bei 100 ms vs. 285 bei 15 ms).
Kosten: SFX/Musikstart kommen bis ca. 100 ms spaeter (fuer ein TD unkritisch; Musik/Ambiente nicht betroffen).

## Massnahmen
- `project.godot`: `audio/driver/output_latency.web=200` (Test `test_output_latency_is_buffered`, >= 150). PR #81 hatte 100.
- `Audio`: globales Start-Budget fuer Welt-SFX (`VoiceBudget`: 6 Starts/100 ms, 3 bei "Visuelle Effekte reduzieren"), Pool 20 -> 12.
- Option "Visuelle Effekte reduzieren" (vorhanden) wirkt nun auch auf SFX-Dichte.
- `LevelRunner.step_usec` (Sim-Zeit je Frame) fuer Messung.

## Was nur der PO hoeren/sehen kann
Ob Musik jetzt auf seinem Rechner glatt laeuft, und ob die ca. 100 ms SFX-Verzoegerung stoert. Die Probe weist nach: Unterlaeufe verschwinden
bis 40 ms zusaetzlicher Frame-Last; sie weist nicht nach, wie lang Frames auf seinem Geraet wirklich sind (dazu `?nettest=perf` im Debug-Export nutzen).

## Nachtrag H1 (Issue #83): Puffer 200 ms, Musik, Frame-Spitzen-Toleranz
Der PO hoerte mit 100 ms noch Aussetzer. Test mit Dauer-Last je Frame (zusaetzlich zum Grundframe, jede Zelle: Unterlaeufe / Anteil Stille;
`STALLS=0,40,60,100,150 tools/web/perf.mjs`, `AUDIO=1`):

| output_latency | 0 | 40 ms | 60 ms | 100 ms | 150 ms |
|---|---|---|---|---|---|
| 15 ms | 227 / 41 % | 139 / 86 % | 90 / 89 % | 61 / 94 % | 39 / 96 % |
| 100 ms | 0 | 1 / 0 % | 73 / 28 % | 61 / 55 % | 38 / 69 % |
| **200 ms (jetzt)** | 0 | 0 | 0 | 40 / 13 % | 37 / 39 % |
| 300 ms | 0 | - | 0 | 0 | 0 |

=> Mit 200 ms bleibt der Ton sauber, solange JEDER Frame bis ca. 60-70 ms dauert (einzelne Spitzen vertragen deutlich mehr);
300 ms haelt auch Dauer-Frames von 150 ms, kostet aber 0,3 s SFX-Verzoegerung. Bei 15 ms (Engine-Standard) sind schon 0-ms-Last-Phasen gestoert (Start/Ladeluecken).
- SFX mit kleinerer Latenz sind nicht moeglich: Web hat einen AudioContext/Ringpuffer fuer alle Busse; ein getrennter Player kann keinen eigenen Offset haben.
  Akzeptiert und dokumentiert (SFX bis ca. 200 ms spaeter; UI-Klicks sind davon am ehesten spuerbar).
- Musik-Dekodierung: nativ gemessen (Mix von `AudioStreamPlayback`): calm_loop.ogg 1,35 us je ms Audio (0,14 % CPU), wind_loop.ogg 0,5 us/ms.
  Auch bei 5x Wasm-Faktor <1 % => Vorbis-Dekodierung ist KEINE Ursache; Vorab-Dekodieren als WAV wuerde +4,4 MB Download bringen und wurde verworfen.

## Nachtrag: Pegelschwankung und WSLg-Fallstrick (PO: "Musik wird lauter/leiser")
- **WSLg-Ton:** Alle bisherigen Messlaeufe liefen mit headless Chrome OHNE `--mute-audio`; WSLg leitete deren Ton an den Windows-Ausgang des PO
  (Erklaerung fuer "Ton laeuft trotz Musik aus" und teils wechselnde Lautstaerke). Seit `tools/web/chrome.mjs` (siehe docs/RELEASE.md) laufen alle
  Browser stumm. Die Stall-Tabelle oben wurde stumm neu erhoben: 15 ms: 0/136/101/59 Unterlaeufe bei 0/40/60/100 ms Last, 200 ms: 0/0/0/42 - gleiche
  Aussage; nur die 227 Unterlaeufe bei Last 0 (15 ms) traten mit parallelen Laeufen auf und sind in der stummen Wiederholung weg.
- **Gefundener Asset-Fehler:** `wind_loop.ogg` war durch einen instabilen Tiefpass (Grenzfrequenz bis -100 Hz => Ueberlauf) praktisch stumm
  (nur 4532 von 882000 Samples ungleich 0) mit einem Knall bei 35,7 s - alle 40 s ein lautes Rauschen. Neu erzeugt (Cutoff >= 120 Hz, sanftere
  Modulation), `AMBIENCE_DB` -2 -> -10 (ca. -35 dBFS RMS).
- **Musik-Pegel:** `calm_loop.ogg` schwankte im 1-s-RMS um 2,3 dB (Akkordwechsel/Bass). `tools/audio/gen_audio.py` glaettet die Huellkurve offline
  (`level()`, zirkulaer, kein Laufzeit-Effekt): 0,8 dB; Spitzenpegel unveraendert. Test `test_music_levels.gd` (RMS-Spreizung < 1,5 dB, Wind ohne Ausfall).
- **Kein Pumpen durch SFX:** SFX liegen auf dem eigenen Bus; Pegel des Musik-Busses mit/ohne Dauer-SFX (`SPAM=1 AUDIO=1 STALLS=0 SECS=45 tools/web/perf.mjs`,
  1-s-Spitzenpegel, ohne Seed-Effekt): 4,8 dB vs 5,1 dB (beides Eigenstruktur der Musik), nach der Glaettung 3,2 dB. Keine Bus-Effekte (Kompressor/Limiter) im Projekt,
  keine Tweens ausser dem 3-s-Fade-in beim Entsperren; das Sicherheitsnetz in `Audio._process` startet nur gestoppte Loops neu (kein Lautstaerkesprung).
- Nur der PO kann hoeren, ob das An-/Abschwellen weg ist; ein weiterer moeglicher Faktor ist Windows/Brave (44,1/48 kHz-Resampling im Browser, nicht messbar in WSL).

## H2 (Issue #84): Draw-Calls im Welt-Zeichnen
Messung `ONLY=voll W=640 H=360 SECS=4 tools/web/perf.mjs` (Debug-Export, stumm), Draw-Calls je Frame; Frame-/Zeichenzeit in SwiftShader (Software-GL, nur relativ):

| Szene | vorher | nachher |
|---|---|---|
| leere Karte | 279 | 121 |
| 150 Tuerme | 1991 | 135 |
| 132 Gegner | 328 | 170 |
| 150 Tuerme + 143 Gegner | **2359** (Frame 166 ms, Zeichnen 117 ms) | **231** (Frame 128 ms, Zeichnen 98 ms) |

Hotspots (je Turm ca. 11 Calls): Luft-Symbol (4 Polygone + 4 Polylinien) und Stufensterne (Polygon + Polylinie je Stern) wechselten jedes Mal
zwischen texturiert/untexturiert und brachen das Batching; Lebensleisten ebenso; Felsen 3 Befehle je Fels (ca. 160 Calls).
Massnahmen: Overlays (Luft-Symbol, Sterne, Lebensleisten) werden gesammelt und nach allen Sprites in einem zweiten Durchgang gezeichnet
(Symbole/Sterne als Texturen: `AirIcon.texture()`, neu `StarIcon`), Felsen einmalig als ein Vertexfarben-Mesh (`RockLayer`), Terrain-Quadranten 64.
Sichtbare Aenderung: Leisten/Symbole liegen jetzt ueber allen Sprites statt in Tiefenreihenfolge; Luft-Symbol ohne dunklen Umriss.
Rest (ca. 120 ohne Tuerme/Gegner): HUD ca. 48, Marker-/Zonen-Text (draw_string je Glyphe). Ziel < 150 Calls bei 150 Tuermen allein erreicht (135),
mit Gegnern 231 (Sprites wechseln Schatten/Koerper/Flash). Auf echter GPU zaehlen CPU-Kosten pro Call; der Hauptthread wird entsprechend kuerzer belastet.
Diagnose: `?hide=terrain|rocks|fx|particles` in perf.mjs (`HIDE=...`) blendet Teile der Ansicht aus.
