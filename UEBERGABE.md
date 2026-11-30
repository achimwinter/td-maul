# Übergabe (laufend aktualisieren!)

> Einstiegspunkt für frische Agents/Sessions nach `/clear`. Lies diese Datei **zuerst**, danach `CLAUDE.md`. Halte sie kurz (< 120 Zeilen) und aktuell: sie beschreibt den **Ist-Zustand**, nicht die Historie (die steht in Git/ADRs/Sprint-Notizen).

**Zuletzt aktualisiert:** 2026-11-30 · **von:** Claude (Setup-Session)

## 1. Projekt in 3 Sätzen
Roguelike-Tower-Defense mit Koop, Godot 4.4 (GDScript), Web-Export auf GitHub Pages, Koop per WebRTC + deterministischem Lockstep. Live: https://achimwinter.github.io/td-rogue/ · Repo: https://github.com/achimwinter/td-rogue (public).

## 2. Wo steht was
- Prozess (DoR/DoD, Review, Velocity): `docs/PROZESS.md`
- Architektur/Module: `docs/MODULE.md` · Entscheidungen: `docs/adr/` · Plan/Meilensteine: `docs/PLAN.md`
- Rollen (Subagenten): `.claude/agents/`
- Godot lokal: `~/tools/godot/godot` (4.4.1, Web-Templates installiert). Beispiel: `cd game && ~/tools/godot/godot --headless --import`
- Export lokal: `cd game && ~/tools/godot/godot --headless --export-release Web ../build/index.html`, testen mit `python3 -m http.server -d build 8000`

## 3. Aktueller Stand
- **Meilenstein:** M0 fertig (Gerüst, CI, Pages-Deploy laufen). Nächster: **M1 Sim-Kern**.
- **Sprint:** noch keiner gestartet (Sprint 0 = Setup). Velocity-Forecast: 10 SP (Kalibrierung).
- **Code:** nur Platzhalter (`game/scripts/main.gd`, Autoloads `game.gd`, `net.gd` als Stubs). Noch keine Tests (`game/tests/` fehlt, CI überspringt sie bis `tests/run_tests.gd` existiert).

## 4. In Arbeit / als Nächstes
1. [ ] Backlog für M1 als GitHub Issues anlegen (DoR beachten), Labels und Project-Board einrichten.
2. [ ] Test-Framework wählen (GUT vs gdUnit4) -> ADR-0012, `game/tests/run_tests.gd`.
3. [ ] M1: `core/` (EventBus, RngStreams), `sim/SimWorld` mit Tick-Loop, `Command`, Fixed-Point-Helfer, Determinismus-Test.

## 5. Offene Entscheidungen / Fragen an PO (Achim)
- Keine Branch-Protection auf `main` gesetzt (PO wünscht Prozess-Disziplin statt technischer Sperre).
- Spielthema/Setting und Art-Stil noch offen (Voraussetzung für M6, Entwurf in `docs/design/`).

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
