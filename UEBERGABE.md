# Übergabe (laufend aktualisieren!)

> Einstiegspunkt für frische Agents/Sessions nach `/clear`. Lies diese Datei **zuerst**, danach `CLAUDE.md`. Halte sie kurz (< 120 Zeilen) und aktuell: sie beschreibt den **Ist-Zustand**, nicht die Historie (die steht in Git/ADRs/Sprint-Notizen).

**Zuletzt aktualisiert:** 2026-11-30 · **von:** Claude (M2-Session)

## 1. Projekt in 3 Sätzen
Roguelike-Tower-Defense mit Koop, Godot 4.4 (GDScript), Web-Export auf GitHub Pages, Koop per WebRTC + deterministischem Lockstep. Live: https://achimwinter.github.io/td-rogue/ · Repo: https://github.com/achimwinter/td-rogue (public).

## 2. Wo steht was
- Prozess (DoR/DoD, Review, Velocity): `docs/PROZESS.md`
- Architektur/Module: `docs/MODULE.md` · Entscheidungen: `docs/adr/` · Plan/Meilensteine: `docs/PLAN.md`
- Rollen (Subagenten): `.claude/agents/`
- Godot lokal: `~/tools/godot/godot` (4.4.1, Web-Templates installiert). Beispiel: `cd game && ~/tools/godot/godot --headless --import`
- Export lokal: `cd game && ~/tools/godot/godot --headless --export-release Web ../build/index.html`, testen mit `python3 -m http.server -d build 8000`

## 3. Aktueller Stand
- **Verbindliche Spielidee:** `CORE_IDEA.md` (PO). Umsetzung/Annahmen: `docs/DESIGN.md`, Entscheidung: ADR-0013.
- **Meilenstein:** M0, M1, **M2 (Kernidee-Sim) fertig**. Nächster: **M3 Spielbar im Browser** (Issues #13-#16, Label `M3`).
- **Sim ist komplett headless spielbar (51 Tests):**
  - `core/`: `Fx`, `RngStreams`, `Registry`
  - `sim/`: `SimWorld` (20 Ticks/s; setup(rules, shop); Preise, Level-up-Queue, passive Einnahmen), `Command`+`CommandCatalog` (`BuyCommand`, `UpgradeCommand`, `ChooseLevelUpCommand`), `map/{MapGen,MapDef}`, `enemies/{Enemy,WaveDirector}`, `buildings/{Building,Tower,Utility}`
  - Daten: `game/data/rules.json` (alle globalen Zahlen), `game/data/shop/*.json` (single, area, gold_gen, exp_gen)
  - Darstellungshilfen der Sim: `world.fired` (Turm-ids, die diesen Tick feuerten), `world.pending_choices`, `world.map.roads/base`
- **Tests:** `cd game && ~/tools/godot/godot --headless --path . -s tests/run_tests.gd` (CI bricht auch bei `SCRIPT ERROR` ab). Karte 100x100 generieren dauert ~0.5-1 s (einmal pro Run).
- **Workflow:** Issues -> Branch -> PR -> CI grün -> Squash-Merge (siehe `docs/PROZESS.md`). `gh` hier ohne `label`, `pr checks --watch`, `issue close -c`; Labels via `gh api`, CI via `gh run watch <id>`.
- **Noch ohne Darstellung:** `game/scripts/main.gd` ist weiter der Platzhalter.

## 4. In Arbeit / als Nächstes (M3)
Issues #13-#16: (1) `view/` Brücke Sim->Nodes (Straßen, Basis, Gegner, Gebäude; Fixed->Float nur hier), (2) Level-Runner (20-Hz-Tick-Akkumulator in `_physics_process`, Commands mit Tick = aktueller Tick + Delay), (3) Kamera mit Zoom/Pan für 100x100 + Bauen per Maus mit Shop-Leiste, Upgrade-Panel, (4) HUD (Gold, EXP/Level, Basis-HP, Welle), Level-up-Dialog mit 3 Optionen, Game Over.
Hinweis: UI sendet nur Commands. Danach M4 Koop laut `docs/PLAN.md`.

## 5. Offene Entscheidungen / Fragen an PO (Achim)
- Keine Branch-Protection auf `main` gesetzt (PO wünscht Prozess-Disziplin statt technischer Sperre).
- Spielthema/Setting und Art-Stil noch offen (Voraussetzung für M6; für M2 genügen Platzhalter).

## 6. Bekannte Fallstricke
- Web-Export muss single-threaded bleiben (ADR-0002). Keine Threads/Compute-Shader.
- Sim deterministisch halten: kein `randf()`, keine Echtzeit, keine Floats in `sim/` (ADR-0004/0008).
- Im CI-Container (`barichello/godot-ci:4.4`) liegen Export-Templates unter `/root/...`, `HOME` ist `/github/home` -> Workflow kopiert sie.
- Neue Subagenten in `.claude/agents/` werden erst in einer neuen Session geladen.
- **Autonomie (vom PO freigegeben):** Agents dürfen selbst Branches pushen, PRs anlegen, reviewen lassen und mergen sowie Issues/Releases im Repo `achimwinter/td-rogue` pflegen, solange sie `docs/PROZESS.md` einhalten (PR, Review, grüne CI, DoD). Nicht ohne Rückfrage: Repo löschen/Sichtbarkeit ändern, Force-Push auf `main`, Secrets, externe Dienste/Kosten.

## 7. Arbeitsregeln für die Übergabe
- **Vor jedem `/clear`, am Ende jeder Arbeitseinheit und nach jedem gemergten PR:** Abschnitte 3-6 aktualisieren, `Zuletzt aktualisiert` setzen, mit committen (`docs: update Uebergabe`).
- Abgeschlossene Punkte aus 4 löschen (nicht abhaken und liegenlassen). Dauerhaft Relevantes gehört in ADR/Doku, nicht hierher.
- Frischer Agent: nach dem Lesen Punkt 4 aufnehmen, bei Unklarheit PO fragen statt raten.
