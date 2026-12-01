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
- **Verbindliche Spielidee:** `CORE_IDEA.md` (PO). Umsetzung/Annahmen: `docs/DESIGN.md`, ADR-0013. Konstante Gegnerzahl je Welle (nur HP wächst); Kill-Gold konstant (aktuell 4, siehe PO-Fragen).
- **Freigabe:** PO hat bis **M8** freigegeben und wünscht die Nutzung der Rollen-Agents (`.claude/agents/`). Arbeitsweise: der Auftraggeber (Hauptsession) koordiniert; Rollen arbeiten als Subagenten in Worktrees (`isolation: worktree`), eigener PR je Issue, CI-Gate, **unabhängiges Review durch `lead-architect`** (nur lesend, Findings als `[Review]`-Issues), Fixes zurück an die Rolle. Rollen ohne Shell (game-designer) editieren im Hauptcheckout, der Auftraggeber testet/committet. **Schutzregeln der Umgebung nie umgehen** (z.B. blockiertes Write-Tool für Subagenten: Report als Text zurückgeben lassen und selbst committen). Fertige Agents: Worktree erst entfernen, wenn man sie nicht mehr fortsetzen will.
- **Meilensteine:** M0-M7 fertig (Gerüst, Sim, Kernidee, Browser-Spiel, Koop, Optik+Audio, Balancing v1/v2, CI/Release), M8 (Onboarding/Polish) weitgehend; **Release v0.4.0** existiert, seitdem viel Neues (kein neues Release angelegt: erst nach Koop-Test durch den PO). Live: https://achimwinter.github.io/td-rogue/ (HTTP 200, Browser-Smoke ok, Solo-Start + Tutorial sichtbar, Koop-Einladungscode wird im echten Chrome erzeugt).
- **Sim (headless, ~205 Tests):** `core/` (Fx, RngStreams, Registry, Settings), `sim/` (SimWorld: 20 Ticks/s, zweiphasiger Tick, Raster, Snapshot/Restore mit Validierung, Events; Commands Buy/Upgrade/ChooseLevelUp; MapGen A*; WaveDirector; Tower mit Rest-Akkumulator `dmg_rem`), ADR-0015. Daten: `game/data/rules.json`, `game/data/shop/*.json`.
- **Koop:** `game/scripts/net/` (Transport, Loopback, WebRTC, Copy/Paste-Signaling `TDR1:`, LockstepSession mit Wire-Validierung, Command-Limit 32/Tick, Content-Hash-Check), `ui/main_menu.gd`, `net_overlay.gd`, ADR-0014, Langzeit-Koop-Test (6500 Ticks, Resync). **Nicht getestet: zwei echte Browser auf zwei Rechnern/NATs, Firefox/Safari**; Reconnect fehlt; Beitritt nur in Lobby.
- **Optik/Audio/UI:** `docs/ART.md`, `tools/art/gen_art.py`, `tools/audio/gen_audio.py`, `view/*`, `audio/*`, `ui/*` (Theme, Tutorial, Hinweise, Optionen, Pause, Hilfe, Touch-Pan, i18n de/en in `game/locale/translations.csv`). Audio nur stumm/headless geprüft — **ein Mensch muss es anhören**.
- **Balancing:** v2 gemergt (`docs/design/BALANCE_V2.md`, `docs/balance/REPORT.md` Baseline 3): balanced Welle ~62 (~31 Min), Turmstrategien >= 85 %, Level-up-Optionen innerhalb 3 Wellen. Bots: `game/tools/bot_runner.gd` (nightly `balance.yml`).
- **Release/CI:** `docs/RELEASE.md`, `tools/web/build.sh [release|debug]`, `tools/web/smoke.mjs` (`SOLO=12 SHOT=...`, Klickposition `SOLO_Y`), `tools/ci/check-digests.sh`; Test-Gate vor Deploy, Actions/Container gepinnt, Dependabot, minimale Rechte, Release-Workflow bei Tag `v*` (noch nie mit echtem Tag ausgeführt). Export ~43 MB wasm (gzip ~9,4 MB), Spiel-Pck ~0,6 MB. Spike #96 (Custom-Engine/PWA) offen.
- **Workflow-Hinweise:** `gh` hier ohne `label`, `pr checks --watch`, `issue close -c`; `gh issue view` scheitert evtl. (Classic Projects) -> `gh api repos/achimwinter/td-rogue/issues/<nr>`. Nach Merges neu importieren (`--headless --import`). Pages-Deploy kann hängen (`Found 0 artifact(s)`): `gh run rerun <id>`.

## 4. In Arbeit / als Nächstes
- Nichts läuft. Offene Issues: #147 (Tag-Schutz = PO-Entscheidung), #96 (Spike PWA/Custom-Engine).
- Sinnvolle nächste Schritte: Koop-Playtest zu zweit (PO), Audio anhören, Release v0.5.0 danach, Touch-Langtipp-Info, Utility-Skalierung S5 (Stufendeckel?), EXP/s-Option strukturell schwach (Kernidee-Erweiterung?), echter Playtest -> Balancing v3, PWA-Entscheidung, Firefox/Safari-Check, M8-Rest (Barrierefreiheit-Feinschliff, mehr Sprachen).

## 5. Offene Entscheidungen / Fragen an PO (Achim)
- **Koop zu zweit testen** (Anleitung `docs/RELEASE.md`) und **Audio anhören** — das kann kein Agent.
- **Kill-Gold:** Balancing v2 setzte es von 2 auf 4 (weiter konstant). Mit der Kernidee vereinbar oder lieber zurück auf 2 (dann sind reine Turmstrategien ~83-84 % von balanced)?
- Basis-HP 50 (Annahme, Kernidee schweigt) ok? ~25 Level in einem ~31-Minuten-Run ok?
- Soll EXP/s mit der Welle skalieren (Kernidee-Erweiterung)? EXP/s ist strukturell die schwächste Option.
- **Tag-Schutz** (#147): Rulesets für `v*` aktivieren? Anleitung in `docs/RELEASE.md`.
- Spielthema/Name/Art-Stil-Richtung (aktuell freundlicher Cartoon-Stil: Burg + Monster).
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
