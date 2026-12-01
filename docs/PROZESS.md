# Entwicklungsprozess

Scrum-light für ein kleines Team (Mensch + KI-Rollen aus `.claude/agents/`). Ziel: kleine, lauffähige Inkremente, `main` ist immer deploybar.

## Rollen
- **Product Owner:** Achim (priorisiert Backlog, nimmt Sprint-Ergebnis ab).
- **Lead Architect:** wacht über ADRs und Modulgrenzen, reviewt PRs mit Architekturbezug.
- **Umsetzende Rollen:** gameplay-engineer, netcode-engineer, ui-engineer, technical-artist, game-designer; **qa-engineer** prüft; **devops-release** pflegt CI/CD.

## Rhythmus
- **Sprint:** 1 Woche. Planning am Anfang, Review + Retro am Ende (kurz, schriftlich in `docs/sprints/YYYY-WW.md`).
- **Backlog:** GitHub Issues + Project-Board (Spalten: Backlog · Ready · In Progress · Review · Done). Labels: `feature`, `bug`, `tech`, `art`, `design`, `spike`, Modul-Labels (`sim`, `net`, `ui`, `view`, `roguelike`, `ci`).
- **Schätzung:** Story Points (1, 2, 3, 5, 8). Alles >5 wird vor dem Sprint geteilt. 8 ist nur für Spikes erlaubt.

## Definition of Ready (Ticket darf in einen Sprint)
- [ ] Ziel und Nutzen in 1-2 Sätzen, Akzeptanzkriterien als Checkliste (testbar).
- [ ] Zuständiges Modul/Label und ggf. betroffene ADRs benannt.
- [ ] Abhängigkeiten geklärt oder als eigenes Ticket vorhanden.
- [ ] Geschätzt (<= 5 SP), passt in einen Sprint.
- [ ] Bei Spielinhalt: Design-Notiz oder Werte-Rahmen vorhanden (`docs/design/`).
- [ ] Bei neuer Architekturentscheidung: ADR-Entwurf eingeplant (Status `Proposed`).
- [ ] Bei Grafik/Audio: Stil-Referenz (`docs/ART.md`) und Lizenz geklärt.

## Definition of Done (Ticket ist fertig)
- [ ] Alle Akzeptanzkriterien erfüllt.
- [ ] Code folgt den Abhängigkeitsregeln aus `docs/MODULE.md`; Sim bleibt deterministisch (ADR-0004/0008).
- [ ] Tests: neue Sim-Logik hat Unit-Tests; Bugfix hat Regressionstest; Determinismus-Test grün.
- [ ] CI grün (Tests + Web-Export gelingt).
- [ ] Im **Web-Build** manuell geprüft (Preview/Pages), keine neuen Konsolenfehler; Bundle-Größe nicht >10 % ohne Begründung gewachsen.
- [ ] Daten statt Hardcodes; Strings über `tr()`.
- [ ] `UEBERGABE.md` aktualisiert (Stand, nächste Schritte, offene Fragen).
- [ ] Doku aktualisiert (`docs/`, ggf. ADR auf `Accepted`); Changelog-Eintrag bei spielerrelevanter Änderung.
- [ ] PR-Review bestanden, PR gemergt, Ticket geschlossen.
- [ ] Bei Koop-relevanten Änderungen: Zwei-Client-Test (oder dokumentiert, warum nicht nötig).

## Git, Branches, Merge
- **Trunk-based:** kurzlebige Branches von `main`: `feat/…`, `fix/…`, `tech/…`, `art/…`, `docs/…`. Max. ~2 Tage Lebensdauer, sonst Ticket zu groß.
- **Kein direkter Push auf `main`** (Ausnahme: reine Doku-/Typo-Fixes und Hotfix bei kaputtem Deploy, danach nachträglich PR/Notiz).
- **Commits:** Conventional Commits (`feat(sim): …`, `fix(net): …`), Deutsch oder Englisch einheitlich pro Satz.
- **Merge:** Squash-Merge, PR-Titel wird Commit-Titel, Branch wird gelöscht.
- **Deploy:** jeder Merge auf `main` deployt automatisch auf Pages. Daher muss `main` immer grün sein; ein roter `main` hat Vorrang vor allem anderen.

## Pull Requests & Review
- Agents pushen Branches, öffnen PRs und mergen selbstständig nach bestandenem Review und grüner CI. Rückfrage beim PO nur bei den Ausnahmen in `UEBERGABE.md` (Abschnitt 6).
- PR klein (Richtwert < 400 Zeilen ohne generierte Assets), Template wird ausgefüllt (`.github/pull_request_template.md`).
- **Mindestens 1 Review** vor Merge: Mensch oder `lead-architect`/`qa-engineer` als Reviewer-Agent. Architektur-/ADR-/Netcode-/Sim-Änderungen **immer** durch `lead-architect`.
- Autor mergt nicht ohne Review und nicht bei roter CI. Review-Kommentare: *blocker* müssen gelöst werden, *nit* optional.
- Review-Checkliste: Modulgrenzen, Determinismus (kein `randf`, keine Zeit, keine Float-Abhängigkeit in Sim), Tests, Web-Tauglichkeit (kein Thread, keine Compute-Shader), Lesbarkeit, Doku.
- Reaktionszeit: Review innerhalb eines Arbeitstags, sonst Eskalation an PO.
- **Ablauf PR -> Merge (Auto-Merge):** Ruleset `main-ci-gate` verlangt auf `main` den Status-Check `test-and-export` (Sammel-Job in `ci.yml`, wartet auf `tests (maul)`, `tests (rogue)`, `web-export`; Name nie aendern). Nach bestandenem Review: `gh pr merge <nr> --auto --squash`. GitHub merged dann selbst, sobald der Check gruen ist; bei rotem Check passiert nichts. Auto-Merge ersetzt das Review nicht: erst reviewen lassen, dann aktivieren. Rote CI wird behoben, nicht umgangen.

## Tests & CI
| Ebene | Was | Wann |
|---|---|---|
| Unit (GUT/gdUnit4, headless) | Sim-Regeln, Commands, Daten-Validierung | jeder PR |
| Determinismus | Seed + Commands => gleicher State-Hash, auch zwischen zwei Läufen | jeder PR |
| Daten-Validierung | alle `data/`-Dateien laden, Pflichtfelder, Referenzen | jeder PR |
| Export-Smoke | Web-Export läuft durch | jeder PR |
| Bot-Balancing | automatische Runs, Siegrate/Kurven | nightly/pro Sprint |
| Manuell | Spielgefühl, Koop zu zweit, Browser (Chrome, Firefox) | pro Sprint-Review |
- CI-Workflows: `.github/workflows/ci.yml` (PR), `deploy.yml` (main), `balance.yml` (nightly + manuell: Bot-Läufe, Tabelle in der Job-Summary, kein PR-Gate) und `release.yml` (Tag `v*`: Tests, Web-Export, GitHub Release; Ablauf `docs/RELEASE.md`).
- CI und Deploy-Gate führen je Modus `run_tests.gd -- --mode=maul|rogue` plus einen headless Spielstart-Smoke (`tools/ci/mode_smoke.sh`) aus; Browser-Smoke je Modus lokal: `SOLO=8 MODE=maul|rogue node tools/web/smoke.mjs`. `balance.yml` hat den Input `mode` (nachts nur Maul).
- Jeder `SCRIPT ERROR` im Testlauf lässt die CI fehlschlagen (auch wenn alle Tests grün sind).
- Flaky Tests werden sofort isoliert und als Bug mit Priorität behandelt, nicht ignoriert.

## Architekturentscheidungen
- Jede Entscheidung mit Langzeitwirkung wird als ADR in `docs/adr/` festgehalten (Format MADR-light, nummeriert). ADRs werden nie gelöscht, nur `Superseded`.
- Neue/änderte ADR läuft wie Code über einen PR und braucht Review des `lead-architect`.

## Velocity & Planung
- **Forecast** = Durchschnitt der Velocity der letzten 3 Sprints (Start: 10 SP, 2 Sprints Kalibrierung ohne Commitment). Sprint-Commitment max. 100 % des Forecasts, davon **20 % Puffer** (Bugs, Review, Unvorhergesehenes) – effektiv ~80 % für Features.
- Velocity zählt nur Tickets, die die **DoD vollständig** erfüllen. Keine Teilpunkte.

## Wenn die Velocity nicht gehalten wird
Prinzip: **Zeit und Qualität sind fix, der Umfang ist variabel.** Kein Überstunden-Sprint, keine aufgeweichte DoD.

1. **Sofort (innerhalb des Sprints):** Sobald klar ist, dass das Commitment nicht passt (spätestens Sprint-Mitte-Check), schneidet der PO Scope nach Priorität: unterste Tickets fliegen raus oder werden geteilt. Sprintziel hat Vorrang vor Einzeltickets.
2. **Unfertiges wandert zurück ins Backlog**, wird neu geschätzt (Restaufwand) und konkurriert im nächsten Planning normal. Nicht automatisch übernommen.
3. **Forecast anpassen:** der neue (niedrigere) Wert fließt in den 3-Sprint-Schnitt ein. Nicht „aufholen“ durch Überplanung.
4. **Ursachenanalyse in der Retro** (Pflicht bei <80 % Erfüllung): zu groß geschätzt? Blocker? Technische Schulden? Unklare Anforderungen (DoR verletzt)? Daraus genau 1-2 konkrete Maßnahmen mit Verantwortlichem.
5. **Eskalationsstufen:**
   - 1 Sprint <80 %: Maßnahmen aus Retro.
   - 2 Sprints in Folge <80 %: Schätz-Workshop, Tickets kleiner schneiden, Puffer auf 30 % erhöhen.
   - 3 Sprints in Folge oder Meilenstein-Verzug >2 Sprints: Meilenstein-Scope in `docs/PLAN.md` neu verhandeln (Features streichen/verschieben, z.B. Relay, Touch, Meta-Progression), ADR/Plan-Update per PR.
6. **Nicht verhandelbar:** DoD, deploybarer `main`, Determinismus-Tests. Qualität wird nicht gegen Tempo getauscht; Schulden werden als `tech`-Tickets sichtbar gemacht und mit mind. 10 % pro Sprint abgebaut.
7. **Scope-Schutzreihenfolge bei Kürzung** (zuerst streichen): Polish/Juice -> Zusatzinhalte -> Komfortfeatures -> Meta-Progression -> Koop-Extras. Spielbarer Solo-Loop und stabiler Koop-Kern werden zuletzt gekürzt.
8. **Übererfüllung:** keine Mid-Sprint-Aufstockung außer PO-Entscheid; vorgezogene Arbeit nur aus der Top des Backlogs.

## Release
- Versionierung SemVer-ähnlich (`0.MINOR.PATCH`), Git-Tag + GitHub Release am Sprint-Ende, wenn spielbar.
- Changelog in `CHANGELOG.md` (Keep-a-Changelog-Stil).
