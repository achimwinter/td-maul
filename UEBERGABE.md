# Übergabe (laufend aktualisieren!)

> Einstiegspunkt für frische Agents/Sessions nach `/clear`. Lies diese Datei **zuerst**, danach `CLAUDE.md`. Halte sie kurz (< 120 Zeilen) und aktuell: sie beschreibt den **Ist-Zustand**, nicht die Historie (die steht in Git/ADRs/Sprint-Notizen).

**Zuletzt aktualisiert:** 2026-12-01 · **von:** Claude (UI/UX, Fork TD Maul, Meilenstein B)

## 1. Projekt in 3 Sätzen
Maze-Tower-Defense (Fork TD Maul von TD Rogue) mit kooperativem Mazing, Godot 4.4 (GDScript), Web-Export auf GitHub Pages, Koop per WebRTC + deterministischem Lockstep. Repo: https://github.com/achimwinter/td-maul (Ursprung `td-rogue` nie anfassen).

## 2. Wo steht was
- Prozess (DoR/DoD, Review, Velocity): `docs/PROZESS.md`
- Architektur/Module: `docs/MODULE.md` · Entscheidungen: `docs/adr/` · Plan/Meilensteine: `docs/PLAN.md`
- Rollen (Subagenten): `.claude/agents/`
- Godot lokal: `~/tools/godot/godot` (4.4.1, Web-Templates installiert). Beispiel: `cd game && ~/tools/godot/godot --headless --import`
- Export lokal: `cd game && ~/tools/godot/godot --headless --export-release Web ../build/index.html`, testen mit `python3 -m http.server -d build 8000`

## 3. Aktueller Stand
- **Fork TD Maul** (Repo `achimwinter/td-maul`, Kernidee `CORE_IDEA.md`: Maze-TD, kooperatives Mazing). Nie ins Ursprungsrepo `td-rogue` schreiben/pushen.
- **Meilenstein A (Maze-Sim) fertig** (ADR-0016, `docs/PLAN.md`): 40x40-Feld (`rules.json`), Spawn links oben, Ziel rechts unten, 3 Checkpoints (Position je Seed aus Regionen, Stream `mapgen`), Zonen nicht bebaubar. Integer-BFS-Flowfield je Teilstrecke (`sim/map/pathing.gd`, Tie-Break rechts/unten/links/oben), Neuberechnung nur bei Bau/Verkauf/Restore. Commands `build`/`sell` (`SimWorld.try_build/try_sell`), Ablehnung bei Wegsperre/Gegner auf Kachel/Gold/Zone (Event `build_rejected` mit Grund), Verkauf 50 %. Gold je Spieler (`golds[]`), gemeinsame Leben (30), Kill-Gold an den Turmbesitzer. `WaveDirector`: Bauphase (Timer) -> Welle, Typen normal/fast/armored/swarm/boss (alle in `rules.enemy_types`, Boss jede 10.), konstante Anzahl je Typ, HP exponentiell, Sieg bei `win_wave` (50). Türme 1x1 (single/area aus `data/shop`). Rogue-Teile (Shop-Preissteigerung, Level-up, EXP, Upgrades, Hilfsgebäude, Straßen-MapGen) sind entfernt.
- **Meilenstein B (Maze-UI/View) fertig** (ADR-0017, Issue #2): Feld 40x40 wird beim Start ganz gezeigt (`CameraRig.fit`), Start/nummerierte Checkpoints/Ziel und Sperrzonen (Rahmen, beim Bauen rot) in `WorldView`, kürzester Weg als Linie mit Pfeilen (Taste P / Knopf Weg), Gegner je Typ getönt/skaliert. Bauen: Turm im Shop wählen (1/2), Geisterbild grün (mit Vorschau des neuen Weges, türkis, und Weglängen-Differenz) oder rot mit Grund (`BuildPreview`: Zone/belegt/Gold/Gegner/Weg blockiert), abgelehnte Commands zeigen Meldung + roten Blitz. Touch: erster Tipp = Vorschau, zweiter = bauen. Verkaufen: eigenen Turm anklicken, Knopf `Verkaufen (+N Gold)` oder Taste X. HUD: Gold je Spieler, Phase/Timer, Leben, `Welle x / 50`, Weglänge, Bereit-Knopf (B, `Bereit (n/m)` im Koop), Sieg-/Game-Over-Overlay. Texte/Zustände in `ui/hud_model.gd`, Vorschau in `ui/build_preview.gd` (beide headless getestet). Tutorial (8 Schritte, u. a. Maze, Bereit) und Hilfe auf Mazing umgeschrieben, Menütitel "TD Maul".
- **Sim-Änderungen minimal:** `ReadyCommand` + `SimWorld.roster/ready_flags` (Bauphase endet, wenn alle bereit; Solo-Roster `[0]`, Koop Teilnehmer aus dem Handshake), rein lesendes `preview_build`/`MapDef.can_block`/`path_cells_if_blocked`, `tower_sold.refund`. Snapshot/Hash decken Roster/Bereit ab.
- **Review-Fixes #4-#7 (PR "Review-Fixes", ADR-0016 Nachtrag):** Bauen/Verkaufen nur in der Bauphase (Grund `phase`, UI-Text "Nur in der Bauphase", Verkaufen-Knopf deaktiviert); `setup()` gibt `false` bei ungültigen Daten (Solo zurück ins Menü, Koop abgebrochen, Snapshot abgelehnt); Wegsuche: `MapDef.fields_if_blocked` (ein Ergebnis für Vorschau/Prüfung/Bau, exakter Schnellpfad je Teilstrecke), Budget `MAX_FIELD_OPS_PER_TICK = 2` je Spieler/Tick nur für Commands (Grund `budget`); Snapshot prüft Weg, Gegner auf Türmen/-1-Feldern und Turmwerte gegen den Shop. Web-Messwert (`tools/web/bench.mjs`, Debug-Export, `?nettest=bench`): Probe 1,0 ms Schnellpfad / 4,4 ms volle BFS im 115-Türme-Maze.
- **Aufgeräumt:** tote Strings (Upgrade/Level-up/EXP/Shop-Preis, Straßen-Tutorial) aus `translations.csv`, Sounds upgrade/levelup/levelup_choice/coin/exp (+ `gen_audio.py`) und Partikel `exp`; Test `test_no_orphan_csv_keys` verhindert neue tote Schlüssel. Art-Generator `tools/art/gen_sprites.py` erzeugt noch `exp.png`/Hilfsgebäude-Sprites (ungenutzt, bei Gelegenheit löschen).
- **Tests (headless):** 230, alle grün, kein `SCRIPT ERROR`. Neu: `test_ready`, `test_hud_model` (HudModel/BuildPreview), angepasst `test_tutorial_model`, `test_i18n`. Web-Export lokal gebaut, `tools/web/smoke.mjs` mit `SOLO=8` grün (keine Konsolenfehler); Zusatzlauf per Chrome-DevTools-Skript (Geisterbild, Zone, Bauen, Auswahl, Bereit) ohne Fehler. Gamefeel/Optik im Browser nur per Screenshot geprüft.
- **Koop:** `net/` unverändert bis auf Start-Handshake-Schlüssel (`rules`-Pflichtfelder) und `build_world` (setzt das Roster); Lockstep-Tests (inkl. Langzeit-Resync) laufen mit Build/Sell. Zwei echte Browser weiterhin ungetestet.
- **Balancing:** nicht gemacht. Erste Bot-Zahlen (`tools/bot_runner.gd`, 25 Min): Maze-Bot Welle ~15-18 (Leben 21-23), Random-Bot Welle 21 (!): der Serpentinen-Bot ist nicht stark, Werte in `rules.json`/`data/shop` sind Platzhalter.
- **Workflow-Hinweise:** `gh` hier ohne `label`, `pr checks --watch`, `issue close -c`; `gh issue view` scheitert evtl. -> `gh api repos/achimwinter/td-maul/issues/<nr>`. Nach Merges neu importieren (`cd game && ~/tools/godot/godot --headless --import`), Tests: `~/tools/godot/godot --headless --path . -s tests/run_tests.gd` (auf `SCRIPT ERROR` prüfen). Pages-Deploy kann hängen (`Found 0 artifact(s)`): `gh run rerun <id>`.

## 4. In Arbeit / als Nächstes
- Nichts läuft. Nächste Schritte laut `docs/PLAN.md`: **C** Roguelike-Türme (Zug-Mechanik 5 Türme/1 behalten, Steine, Kombinieren, Relikte), **D** Baubereiche je Spieler, Luft-Gegner, Balancing.
- Offene Lücken: keine Baubereiche je Spieler, kein Luft-Typ; Tower-Sprites/Gegner sind im Ganz-Feld-Zoom klein (Anfangszoom ~0,4, Spieler zoomt per Mausrad/Pinch); Gegner-Auswahl/Typname im Hover fehlt; Koop zu zweit weiterhin ungetestet (neuer Bereit-Zähler).

## 5. Offene Entscheidungen / Fragen an PO (Achim)
- Turmgröße **1x1** für den Start (ADR-0016): ok oder 2x2 wie Maul TD?
- Boss-Schaden 5 Leben, Welle 50 = Sieg, Startgold 100 je Spieler, Verkauf 50 %: Platzhalter, bitte bestätigen/ändern.
- Bereit-Knopf: Standard ist "alle Teilnehmer bereit" (Koop) bzw. ein Klick (Solo); passt das, oder soll ein Timer-Rest auf z.B. 5 s gekürzt werden statt sofort zu starten?
- Koop zu zweit testen und Audio anhören (kann kein Agent); Tag-Schutz (#147) aus dem Ursprungsprojekt.

## 6. Bekannte Fallstricke
- Web-Export muss single-threaded bleiben (ADR-0002). Keine Threads/Compute-Shader.
- Sim deterministisch halten: kein `randf()`, keine Echtzeit, keine Floats in `sim/` (ADR-0004/0008), keine Dictionary-Reihenfolge-Abhängigkeit. Wegsuche nur über `Pathing` (fester Tie-Break).
- UI/View dürfen die Sim nur lesen: Bau-Vorschau nur über `SimWorld.preview_build`/`MapDef.path_cells_if_blocked` (nie `try_build`/`try_block`, die verändern den Zustand).
- Im offenen Feld verlängert ein einzelner Turm den Weg meist nicht (viele gleich kurze Wege); Maze-Bots/Tests brauchen Wände.
- Bauen/Verkaufen geht nur in der Bauphase: Tests, die in einer Welle bauen wollen, brauchen `MazeUtil.world` (endlose Bauphase) oder lange `first_build_ticks`. Commands sind budgetiert (2 wegrechnende Aktionen je Spieler und Tick), direkte `try_build`-Aufrufe nicht.
- Bau-Tests: Kacheln in Zonen (Radius 2 um Spawn/CP/Ziel, CP-Positionen seed-abhängig) sind nicht bebaubar; sichere Testkachel (20, 20) bzw. `MazeUtil.cell_near_path`.
- Im CI-Container (`barichello/godot-ci:4.4`) liegen Export-Templates unter `/root/...`, `HOME` ist `/github/home` -> Workflow kopiert sie.
- Neue Subagenten in `.claude/agents/` werden erst in einer neuen Session geladen.
- **Autonomie (vom PO freigegeben):** Agents dürfen Branches pushen, PRs anlegen, reviewen lassen und mergen sowie Issues im Repo `achimwinter/td-maul` pflegen, solange sie `docs/PROZESS.md` einhalten. Nicht ohne Rückfrage: Repo löschen/Sichtbarkeit ändern, Force-Push auf `main`, Secrets, externe Dienste/Kosten.

## 7. Arbeitsregeln für die Übergabe
- **Vor jedem `/clear`, am Ende jeder Arbeitseinheit und nach jedem gemergten PR:** Abschnitte 3-6 aktualisieren, `Zuletzt aktualisiert` setzen, mit committen (`docs: update Uebergabe`).
- Abgeschlossene Punkte aus 4 löschen (nicht abhaken und liegenlassen). Dauerhaft Relevantes gehört in ADR/Doku, nicht hierher.
- Frischer Agent: nach dem Lesen Punkt 4 aufnehmen, bei Unklarheit PO fragen statt raten.
