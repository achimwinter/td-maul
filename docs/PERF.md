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
| **100 ms (jetzt)** | 0 | 0 | 0 | 0 |
| 200 ms | 0 | 0 | 0 | 0 |

Real-Last (150 Tuerme, 143 Gegner, Frames ca. 80 ms in SwiftShader): bei 100 ms bleiben Unterlaeufe, weil die Frames dort viel laenger sind als
auf echter Hardware (Phase ohne Welt-Zeichnen: 0 Unterlaeufe bei 100 ms vs. 285 bei 15 ms).
Kosten: SFX/Musikstart kommen bis ca. 100 ms spaeter (fuer ein TD unkritisch; Musik/Ambiente nicht betroffen).

## Massnahmen
- `project.godot`: `audio/driver/output_latency.web=100` (Test `test_output_latency_is_buffered`).
- `Audio`: globales Start-Budget fuer Welt-SFX (`VoiceBudget`: 6 Starts/100 ms, 3 bei "Visuelle Effekte reduzieren"), Pool 20 -> 12.
- Option "Visuelle Effekte reduzieren" (vorhanden) wirkt nun auch auf SFX-Dichte.
- `LevelRunner.step_usec` (Sim-Zeit je Frame) fuer Messung.

## Was nur der PO hoeren/sehen kann
Ob Musik jetzt auf seinem Rechner glatt laeuft, und ob die ca. 100 ms SFX-Verzoegerung stoert. Die Probe weist nach: Unterlaeufe verschwinden
bis 40 ms zusaetzlicher Frame-Last; sie weist nicht nach, wie lang Frames auf seinem Geraet wirklich sind (dazu `?nettest=perf` im Debug-Export nutzen).
