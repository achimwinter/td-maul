# Übergabe (laufend aktualisieren!)

> Einstiegspunkt für frische Agents/Sessions nach `/clear`. Lies diese Datei **zuerst**, danach `CLAUDE.md`. Halte sie kurz (< 120 Zeilen) und aktuell: sie beschreibt den **Ist-Zustand**, nicht die Historie (die steht in Git/ADRs/Sprint-Notizen).

**Zuletzt aktualisiert:** 2026-11-30 · **von:** Claude (Koordinations-Session)

## 1. Projekt in 3 Sätzen
Roguelike-Tower-Defense mit Koop, Godot 4.4 (GDScript), Web-Export auf GitHub Pages, Koop per WebRTC + deterministischem Lockstep. Live: https://achimwinter.github.io/td-rogue/ · Repo: https://github.com/achimwinter/td-rogue (public).

## 2. Wo steht was
- Prozess (DoR/DoD, Review, Velocity): `docs/PROZESS.md`
- Architektur/Module: `docs/MODULE.md` · Entscheidungen: `docs/adr/` · Plan/Meilensteine: `docs/PLAN.md`
- Rollen (Subagenten): `.claude/agents/`
- Godot lokal: `~/tools/godot/godot` (4.4.1, Web-Templates installiert). Beispiel: `cd game && ~/tools/godot/godot --headless --import`
- Export lokal: `cd game && ~/tools/godot/godot --headless --export-release Web ../build/index.html`, testen mit `python3 -m http.server -d build 8000`

## 3. Aktueller Stand
- **Verbindliche Spielidee:** `CORE_IDEA.md` (PO). Umsetzung/Annahmen: `docs/DESIGN.md`, ADR-0013. Der PO hat die Freigabe **bis M8** erteilt und wünscht die Nutzung der Rollen-Agents (`.claude/agents/`) — der Auftraggeber (Hauptsession) koordiniert, Rollen setzen in eigenen Worktrees (`isolation: worktree`) und PRs um, Reviews macht der `lead-architect` (nur lesend, Findings als `[Review]`-Issues).
- **Meilensteine:** M0-M4 fertig, **M5 Phase 1 (Optik) fertig**, M5 Phase 2 (Audio, Juice) offen. Live: https://achimwinter.github.io/td-rogue/ (spielbar, Solo + Koop-Lobby).
- **Sim (headless, ~107 Tests):** `core/` (Fx, RngStreams, Registry), `sim/` (SimWorld mit Snapshot/Restore + Content-Hash, Commands Buy/Upgrade/ChooseLevelUp, MapGen, Enemy, WaveDirector, Tower, Utility; Performance-Raster #39 gemergt). Daten: `game/data/rules.json`, `game/data/shop/*.json`.
- **Koop (M4):** `game/scripts/net/` (Transport, LoopbackTransport, WebRtcTransport, Copy/Paste-Signaling `TDR1:`, `LockstepSession`, `TickSource`), `ui/main_menu.gd`, `net_overlay.gd`, ADR-0014. Im Koop Speed fix 1x, keine Pause; kein Reconnect; Beitritt nur in Lobby. **Nicht getestet:** zwei echte Browser/Netze/NAT (nur lokaler Chrome-E2E `tools/net/browser_e2e.mjs`). PO soll Koop zu zweit ausprobieren.
- **Optik (M5-1):** Atlas-Assets per `tools/art/gen_art.py` (Pillow), `docs/ART.md`, `view/{terrain_view,world_view,art,particle_fx}.gd`, `ui/ui_theme.gd`. Assets ~75 KB, Web-Export-Engine 43 MB wasm (unverändert).
- **Tests:** `cd game && ~/tools/godot/godot --headless --import; ~/tools/godot/godot --headless --path . -s tests/run_tests.gd` (CI bricht auch bei `SCRIPT ERROR`). Screenshot-Hook: `xvfb-run -a ~/tools/godot/godot --path . --rendering-driver opengl3 --resolution 1280x720 -- --shot=/pfad.png`. Bot-Balancing: `game/tools/bot_runner.gd`, Auswertung `docs/balance/REPORT.md` (qa-engineer).
- **Workflow:** Issues -> Branch -> PR -> CI grün -> Squash-Merge. `gh` hier ohne `label`, `pr checks --watch`, `issue close -c`.

## 4. In Arbeit / als Nächstes
- Laufende Rollen: gameplay-engineer (Sim-Issues #37-#43), technical-artist (View-Review-Issues #63-#69), qa-engineer (Balancing-Harness), lead-architect (Netcode-Review). Siehe offene Issues.
- Balancing-Paket v1 (game-designer, Branch `design/balance-v1`): Datenwerte geändert, Doku `docs/design/BALANCE_V1.md` (Tests anpassen, Bot-Runner-Nachmessung, Sim-Vorschläge). Noch NICHT gemessen/gemergt.
- Danach: M5 Phase 2 Audio, M6 Inhalt/Balancing, M7 Release (devops-release: Bundle/Ladezeit, Kartengenerierung im Web #40, Relay-Signaling, Touch, PWA), M8 laut `docs/PLAN.md` (Polish/Stabilisierung).

## 5. Offene Entscheidungen / Fragen an PO (Achim)
- Keine Branch-Protection auf `main` gesetzt (PO wünscht Prozess-Disziplin statt technischer Sperre).
- Balancing v1: Kill-Gold konstant lassen oder leicht skalieren? Siehe `docs/design/BALANCE_V1.md` (offene Fragen).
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
