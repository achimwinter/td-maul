# Übergabe (laufend aktualisieren!)

> Einstiegspunkt für frische Agents/Sessions nach `/clear`. Lies diese Datei **zuerst**, danach `CLAUDE.md`. Halte sie kurz (< 120 Zeilen) und aktuell: sie beschreibt den **Ist-Zustand**, nicht die Historie (die steht in Git/ADRs/Sprint-Notizen).

**Zuletzt aktualisiert:** 2026-12-01 · **von:** Claude (Gameplay-Engineering, Fork TD Maul, Meilenstein A)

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
- **Tests (headless):** 198, alle grün, kein `SCRIPT ERROR`. Neu: `test_pathing`, `test_maze_map`, `test_maze_build`, `test_waves`, `test_bot_tool` (Maze-Bot `tools/bot.gd`), `tests/bench/test_bench_path.gd`; portiert: Determinismus, Snapshot, Fuzz, Exploits, Net-Tests. Hilfen: `tests/maze_util.gd`. Messung: Bau-Versuch ~1,7 ms, Tick mit 187 Türmen/159 Gegnern ~0,4 ms (Linux, headless).
- **View/UI/Tutorial nur kompilierfähig gehalten, NICHT auf das Maze umgebaut** (Meilenstein B): HUD zeigt Gold/Leben/Welle/Bauphase, Bauen per Klick geht über `runner.build`, aber es gibt keine Verkaufs-/Maze-Anzeige, Terrain zeichnet Zonen statt Weg, Tutorial-Texte beschreiben noch die Straße, einzelne Altstrings/-sounds (upgrade, levelup, coin, exp) liegen ungenutzt in `translations.csv`/`sound_map.gd`. Der deployte Web-Build ist daher nur eingeschränkt spielbar.
- **Koop:** `net/` unverändert, nur Start-Handshake-Schlüssel (`rules`-Pflichtfelder) angepasst; Lockstep-Tests (inkl. Langzeit-Resync) laufen mit Build/Sell. Zwei echte Browser weiterhin ungetestet.
- **Balancing:** nicht gemacht. Erste Bot-Zahlen (`tools/bot_runner.gd`, 25 Min): Maze-Bot Welle ~15-18 (Leben 21-23), Random-Bot Welle 21 (!): der Serpentinen-Bot ist nicht stark, Werte in `rules.json`/`data/shop` sind Platzhalter.
- **Workflow-Hinweise:** `gh` hier ohne `label`, `pr checks --watch`, `issue close -c`; `gh issue view` scheitert evtl. -> `gh api repos/achimwinter/td-maul/issues/<nr>`. Nach Merges neu importieren (`cd game && ~/tools/godot/godot --headless --import`), Tests: `~/tools/godot/godot --headless --path . -s tests/run_tests.gd` (auf `SCRIPT ERROR` prüfen). Pages-Deploy kann hängen (`Found 0 artifact(s)`): `gh run rerun <id>`.

## 4. In Arbeit / als Nächstes
- Nichts läuft. Nächste Schritte laut `docs/PLAN.md`: **B** Maze-UI/View (Feld, Zonen, Maze, Verkaufen, Phasenanzeige, Ablehnungsgrund, Tutorial), **C** Roguelike-Türme (Zug-Mechanik 5 Türme/1 behalten, Steine, Kombinieren, Relikte), **D** Baubereiche je Spieler, Luft-Gegner, Bereit-Knopf (Bauphase überspringen), Balancing.
- Offene Sim-Lücken: kein Bereit-Command (Bauphase läuft nur per Timer), keine Baubereiche je Spieler, kein Luft-Typ, `tower_built`-Events nur für die Darstellung.

## 5. Offene Entscheidungen / Fragen an PO (Achim)
- Turmgröße **1x1** für den Start (ADR-0016): ok oder 2x2 wie Maul TD?
- Boss-Schaden 5 Leben, Welle 50 = Sieg, Startgold 100 je Spieler, Verkauf 50 %: Platzhalter, bitte bestätigen/ändern.
- Soll die Zug-Mechanik (Meilenstein C) vor oder nach dem UI-Umbau (B) kommen?
- Koop zu zweit testen und Audio anhören (kann kein Agent); Tag-Schutz (#147) aus dem Ursprungsprojekt.

## 6. Bekannte Fallstricke
- Web-Export muss single-threaded bleiben (ADR-0002). Keine Threads/Compute-Shader.
- Sim deterministisch halten: kein `randf()`, keine Echtzeit, keine Floats in `sim/` (ADR-0004/0008), keine Dictionary-Reihenfolge-Abhängigkeit. Wegsuche nur über `Pathing` (fester Tie-Break).
- Im offenen Feld verlängert ein einzelner Turm den Weg meist nicht (viele gleich kurze Wege); Maze-Bots/Tests brauchen Wände.
- Bau-Tests: Kacheln in Zonen (Radius 2 um Spawn/CP/Ziel, CP-Positionen seed-abhängig) sind nicht bebaubar; sichere Testkachel (20, 20) bzw. `MazeUtil.cell_near_path`.
- Im CI-Container (`barichello/godot-ci:4.4`) liegen Export-Templates unter `/root/...`, `HOME` ist `/github/home` -> Workflow kopiert sie.
- Neue Subagenten in `.claude/agents/` werden erst in einer neuen Session geladen.
- **Autonomie (vom PO freigegeben):** Agents dürfen Branches pushen, PRs anlegen, reviewen lassen und mergen sowie Issues im Repo `achimwinter/td-maul` pflegen, solange sie `docs/PROZESS.md` einhalten. Nicht ohne Rückfrage: Repo löschen/Sichtbarkeit ändern, Force-Push auf `main`, Secrets, externe Dienste/Kosten.

## 7. Arbeitsregeln für die Übergabe
- **Vor jedem `/clear`, am Ende jeder Arbeitseinheit und nach jedem gemergten PR:** Abschnitte 3-6 aktualisieren, `Zuletzt aktualisiert` setzen, mit committen (`docs: update Uebergabe`).
- Abgeschlossene Punkte aus 4 löschen (nicht abhaken und liegenlassen). Dauerhaft Relevantes gehört in ADR/Doku, nicht hierher.
- Frischer Agent: nach dem Lesen Punkt 4 aufnehmen, bei Unklarheit PO fragen statt raten.
