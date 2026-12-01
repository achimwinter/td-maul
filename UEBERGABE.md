# Übergabe (laufend aktualisieren!)

> Einstiegspunkt für frische Agents/Sessions nach `/clear`. Lies diese Datei **zuerst**, danach `CLAUDE.md`. Halte sie kurz (< 120 Zeilen) und aktuell: sie beschreibt den **Ist-Zustand**, nicht die Historie (die steht in Git/ADRs/Sprint-Notizen).

**Zuletzt aktualisiert:** 2026-11-30 · **von:** Claude (Koordinations-Session, Stand v0.4.0 + Balancing)

## 1. Projekt in 3 Sätzen
Roguelike-Tower-Defense mit Koop, Godot 4.4 (GDScript), Web-Export auf GitHub Pages, Koop per WebRTC + deterministischem Lockstep. Live: https://achimwinter.github.io/td-rogue/ · Repo: https://github.com/achimwinter/td-rogue (public).

## 2. Wo steht was
- Prozess (DoR/DoD, Review, Velocity): `docs/PROZESS.md`
- Architektur/Module: `docs/MODULE.md` · Entscheidungen: `docs/adr/` · Plan/Meilensteine: `docs/PLAN.md`
- Rollen (Subagenten): `.claude/agents/`
- Godot lokal: `~/tools/godot/godot` (4.4.1, Web-Templates installiert). Beispiel: `cd game && ~/tools/godot/godot --headless --import`
- Export lokal: `cd game && ~/tools/godot/godot --headless --export-release Web ../build/index.html`, testen mit `python3 -m http.server -d build 8000`

## 3. Aktueller Stand
- **Verbindliche Spielidee:** `CORE_IDEA.md` (PO). Umsetzung/Annahmen: `docs/DESIGN.md`, ADR-0013. Konstante Gegnerzahl je Welle (nur HP wächst), siehe `docs/design/BALANCE_V1.md`.
- **Freigabe:** PO hat bis **M8** freigegeben und wünscht die Nutzung der Rollen-Agents (`.claude/agents/`). Arbeitsweise: der Auftraggeber (Hauptsession) koordiniert; Rollen arbeiten als Subagenten in Worktrees (`isolation: worktree`), eigener PR je Issue, CI-Gate, **unabhängiges Review durch `lead-architect`** (nur lesend, Findings als `[Review]`-Issues), Fixes wieder an die Rolle. Rollen ohne Shell (game-designer) editieren im Hauptcheckout, der Auftraggeber testet/committet.
- **Meilensteine:** M0-M4 fertig, M5 fertig (Optik + Audio/Juice), M7 (CI/Release) fertig, **Release v0.4.0** (https://github.com/achimwinter/td-rogue/releases). Live: https://achimwinter.github.io/td-rogue/ (Solo + Koop). M6 (Balancing v1) umgesetzt, Bot-Verbesserung läuft. M8 (Onboarding/Polish) in Arbeit.
- **Sim (headless, ~158 Tests):** `core/` (Fx mit Saturation, RngStreams, Registry, Settings), `sim/` (SimWorld: 20 Ticks/s, zweiphasiger Tick, Raster, Snapshot/Restore, Events; Commands Buy/Upgrade/ChooseLevelUp; MapGen A*; WaveDirector). Daten: `game/data/rules.json`, `game/data/shop/*.json`.
- **Koop:** `game/scripts/net/` (Transport, Loopback, WebRTC, Copy/Paste-Signaling, LockstepSession, Wire-Validierung), `ui/main_menu.gd`, `net_overlay.gd`, ADR-0014. **Nicht getestet: zwei echte Browser/Netze (NAT, Firefox/Safari)** — PO soll Koop zu zweit ausprobieren; Reconnect fehlt.
- **Optik/Audio:** `docs/ART.md`, `tools/art/gen_art.py`, `tools/audio/gen_audio.py`, `view/*`, `audio/*`, `ui/ui_theme.gd`. Audio nur headless geprüft (**ein Mensch muss Mischung/Lautstärken im Browser anhören**).
- **UI/Onboarding (M8):** Optionen, Pausenmenü, Hilfe, Kürzel, UI-Skalierung, Touch-Pan, i18n (de/en CSV) sind gemergt; Tutorial/Kontext-Hinweise (#100, #101) in Arbeit (ui-engineer).
- **Release/CI:** `docs/RELEASE.md`, `tools/web/build.sh [release|debug]`, `tools/web/smoke.mjs`; Test-Gate vor Deploy (Composite-Action), Release-Workflow bei Tag `v*`. Export ~43 MB wasm (gzip ~9,4 MB auf Pages), Spiel-Pck ~0,5 MB. Spike #96 (Custom-Engine/PWA) offen.
- **Tests/Tools:** `cd game && ~/tools/godot/godot --headless --import; ~/tools/godot/godot --headless --path . -s tests/run_tests.gd` (CI bricht auch bei `SCRIPT ERROR`). Bot-Balancing: `game/tools/bot_runner.gd` (`docs/balance/REPORT.md`, nightly `balance.yml`). Benchmarks: `tools/bench.gd`, `tools/bench_map.gd`. Screenshot-Hook: `xvfb-run -a ~/tools/godot/godot --path . --rendering-driver opengl3 --resolution 1280x720 -- --shot=/pfad.png`.
- **Workflow-Hinweise:** `gh` hier ohne `label`, `pr checks --watch`, `issue close -c`. Nach Merges neu importieren (`--headless --import`), sonst melden Tests fehlende `class_name`s.

## 4. In Arbeit / als Nächstes
- Laufend: gameplay-engineer (Review-Issues #107-#109, #112, #113), qa-engineer (Bot-Qualität, #110, neue Baseline), ui-engineer (Tutorial #101, Hinweise #100).
- Danach: unabhängiges Review der letzten UI-/Audio-/Release-PRs (lead-architect), Balancing v2 aus neuer Baseline (game-designer), Touch-Feinschliff, PWA-Entscheidung (#96), echter Koop-Test mit dem PO, M8 Stabilisierung laut `docs/PLAN.md`.

## 5. Offene Entscheidungen / Fragen an PO (Achim)
- **Koop zu zweit testen** (Anleitung `docs/RELEASE.md`, Checkliste im ADR/Release-Doku) und Audio anhören — das kann kein Agent.
- Kill-Gold konstant lassen (Kernidee) — Bot-Auswertung zeigt, dass es nur ~6-10 % des Golds ausmacht. Basis-HP 50 (Annahme, Kernidee schweigt) ok?
- Eco-Level-ups mit der Welle skalieren (Sim-Änderung, S2 aus `docs/design/BALANCE_V1.md`)? Wäre eine Erweiterung der Kernidee.
- Spielthema/Name/Art-Stil-Richtung (aktuell: freundlicher Cartoon-Stil, Burg + Monster).
- Keine Branch-Protection auf `main` gesetzt (Prozess-Disziplin statt technischer Sperre).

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
