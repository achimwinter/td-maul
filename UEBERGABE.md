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
- **Meilenstein:** M0, M1, **M2 (Kernidee-Sim) fertig**. M3 (Spielbar im Browser) umgesetzt. Nächster: **M4 Koop**.
- **Sim ist komplett headless spielbar (51 Tests):**
  - `core/`: `Fx`, `RngStreams`, `Registry`
  - `sim/`: `SimWorld` (20 Ticks/s; setup(rules, shop); Preise, Level-up-Queue, passive Einnahmen), `Command`+`CommandCatalog` (`BuyCommand`, `UpgradeCommand`, `ChooseLevelUpCommand`), `map/{MapGen,MapDef}`, `enemies/{Enemy,WaveDirector}`, `buildings/{Building,Tower,Utility}`
  - Daten: `game/data/rules.json` (alle globalen Zahlen), `game/data/shop/*.json` (single, area, gold_gen, exp_gen)
  - Darstellungshilfen der Sim: `world.fired` (Turm-ids, die diesen Tick feuerten), `world.pending_choices`, `world.map.roads/base`
- **Tests:** `cd game && ~/tools/godot/godot --headless --path . -s tests/run_tests.gd` (CI bricht auch bei `SCRIPT ERROR` ab). Karte 100x100 generieren dauert ~0.5-1 s (einmal pro Run).
- **Workflow:** Issues -> Branch -> PR -> CI grün -> Squash-Merge (siehe `docs/PROZESS.md`). `gh` hier ohne `label`, `pr checks --watch`, `issue close -c`; Labels via `gh api`, CI via `gh run watch <id>`.
- **Darstellung (M3):** `scripts/level_runner.gd` (20-Hz-Takt, Input-Delay, Commands), `scripts/view/{world_view,camera_rig}.gd` (prozedurale Platzhalter-Grafik), `scripts/ui/hud.gd` (HUD, Shop, Upgrade-Panel, Level-up-Dialog, Game Over), `scripts/main.gd` (Verdrahtung, Maus-/Tastatureingabe).
- **Screenshot-Hook:** `cd game && xvfb-run -a ~/tools/godot/godot --path . --rendering-driver opengl3 --resolution 1280x720 -- --shot=/pfad/bild.png` (Autoplay, speichert PNG).

## 4. In Arbeit / als Nächstes
M4 Koop (netcode-engineer): Transport, Signaling, Lockstep, Hash-Check, Resync, Lobby. Danach M5-M8 laut `docs/PLAN.md`. PO hat Freigabe bis M8 erteilt und wünscht die Nutzung der Rollen-Agents (`.claude/agents/`).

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
