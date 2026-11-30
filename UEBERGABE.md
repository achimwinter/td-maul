# Übergabe (laufend aktualisieren!)

> Einstiegspunkt für frische Agents/Sessions nach `/clear`. Lies diese Datei **zuerst**, danach `CLAUDE.md`. Halte sie kurz (< 120 Zeilen) und aktuell: sie beschreibt den **Ist-Zustand**, nicht die Historie (die steht in Git/ADRs/Sprint-Notizen).

**Zuletzt aktualisiert:** 2026-11-30 · **von:** Claude (M1-Session)

## 1. Projekt in 3 Sätzen
Roguelike-Tower-Defense mit Koop, Godot 4.4 (GDScript), Web-Export auf GitHub Pages, Koop per WebRTC + deterministischem Lockstep. Live: https://achimwinter.github.io/td-rogue/ · Repo: https://github.com/achimwinter/td-rogue (public).

## 2. Wo steht was
- Prozess (DoR/DoD, Review, Velocity): `docs/PROZESS.md`
- Architektur/Module: `docs/MODULE.md` · Entscheidungen: `docs/adr/` · Plan/Meilensteine: `docs/PLAN.md`
- Rollen (Subagenten): `.claude/agents/`
- Godot lokal: `~/tools/godot/godot` (4.4.1, Web-Templates installiert). Beispiel: `cd game && ~/tools/godot/godot --headless --import`
- Export lokal: `cd game && ~/tools/godot/godot --headless --export-release Web ../build/index.html`, testen mit `python3 -m http.server -d build 8000`

## 3. Aktueller Stand
- **Meilenstein:** M0 + **M1 (Sim-Kern) fertig**. Nächster: **M2 Spielbares Level** (View, Bauen per Maus, HUD).
- **Sprint:** Sprint 1 lief als Setup+M1 (ca. 20 SP geliefert, Forecast war 10 -> Kalibrierung, noch kein Commitment).
- **Code (alles headless getestet, 29 Tests):**
  - `core/`: `Fx` (Fixed-Point), `RngStreams` (splitmix64), `Registry` (JSON -> Daten)
  - `sim/`: `SimWorld` (Tick, Commands, StateHash, Win/Loss), `SimEntity`, `Command` (+`CommandCatalog`, `PlaceTowerCommand`), `map/MapDef`, `enemies/{Enemy,WaveDirector}`, `towers/Tower`, `combat/Projectile`
  - Daten: `game/data/{maps,enemies,towers,waves}/*.json` (map_01, grunt, runner, arrow, waves_01)
  - Tests: `game/tests/` (eigener Runner, ADR-0012): `cd game && ~/tools/godot/godot --headless --path . -s tests/run_tests.gd`
- **Workflow:** Issues -> Branch -> PR -> CI grün -> Squash-Merge. Hilfsskript im Scratchpad existierte nur lokal; Ablauf siehe `docs/PROZESS.md`. `gh` hier ohne `label`/`pr checks --watch`; Labels über `gh api`, CI über `gh run watch <id>`.
- Noch ohne Darstellung: `game/scripts/main.gd` ist weiter der Platzhalter.

## 4. In Arbeit / als Nächstes (M2)
Issues siehe GitHub (Label `M2`). Reihenfolge: (1) `view/` Brücke Sim->Nodes (Gegner/Türme/Projektile als Platzhalter-Sprites, Fixed->Float nur hier), (2) Spielschleife `scripts/level_runner.gd` (Fixed-Tick-Accumulator in `_physics_process`, Commands mit Tick = aktueller Tick + Delay), (3) Bauen per Maus (Ghost, Gültigkeit, Command senden), (4) HUD (Gold, Basis-HP, Welle, Win/Loss), (5) Platzhalter-Grafik als Tilemap/prozedural.
Danach M3 (Inhalte) laut `docs/PLAN.md`.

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
