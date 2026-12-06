# Entwurf: Wettbewerbsmodus "TD Maul Versus"

Stand 2026-12-06. **Entwurf zur Diskussion mit dem PO, nichts davon ist beschlossen oder implementiert.** Alle Werte sind Annahmen (A).
Auslöser: PO-Frage "Was war bei Wintermaul der Wettbewerb? Haben wir das auch?" (Antwort: nein, siehe `wintermaul_annahmen.md`).
Die Angaben zum Wintermaul-Original stammen aus dem Gedächtnis und sind nicht belegt; Details (Weiterreichen von Gegnern, Leben) vor der Umsetzung mit dem PO abgleichen.

## Ziel
Neben dem Koop-Maul (gemeinsames Maze, gemeinsame Leben) ein Modus, in dem Spieler **gegeneinander** antreten: jeder hat ein eigenes Feld, eigene Leben und eigenes Gold. Wer besser mazt und wirtschaftet, gewinnt.

## Spielidee (Vorschlag)
1. **Eigenes Feld je Spieler** (gleiche Karte, gleicher Seed, also faire Ausgangslage; jeder baut sein eigenes Maze).
2. **Gleiche Wellen für alle** (gleicher Wellenplan und gleiche Gegner-HP), parallel und im selben Takt.
3. **Eigene Leben** (A: 20). Wer 0 erreicht, scheidet aus (sein Feld friert ein oder verschwindet).
4. **Wettbewerbs-Hebel** (zwei Stufen, Stufe B optional):
   - **A: Wettlauf.** Nur Vergleich: wer überlebt länger bzw. hat am Ende mehr Leben. Kaum neue Mechanik, gut für einen ersten Prototyp.
   - **B: Senden (Line-Tower-Wars-artig).** Gegen Gold kann man Extra-Gegner auf das Feld eines Gegners schicken. Dafür gibt es Einkommen (Rundengold). Das erzeugt Angriff/Verteidigung und eine Wirtschaftsentscheidung "Türme oder Angriff".
5. **Sieg:** letzter Überlebender, sonst nach Welle 50 die meisten Leben (A, Gleichstand: mehr Kills, dann Gold).

## Abgrenzung
- **Koop-Maul bleibt unverändert** (gemeinsame Karte, gemeinsame Leben).
- Wettbewerb ist ein **eigener Spielmodus** nach ADR-0019 (`GameMode` "versus"), nicht ein Schalter im Maul-Modus. Reuse von Türmen, Fraktionen, Upgrade-Pfaden, Relikten (Relikte je Spieler statt gemeinsam, A).
- Hero Line Wars (Issue #98) ist ein anderes Spielprinzip, würde aber dieselbe Grundlage brauchen (getrennte Felder/Leben je Spieler, Einheiten über Felder schicken). Ein Versus-Modus mit "Senden" ist ein sinnvoller Zwischenschritt dorthin.

## Technische Auswirkungen
Heute hat `SimWorld` (Maul) **eine** Karte, **eine** Gegnerliste, **gemeinsame** Leben und je Slot nur Gold/Fraktion/Bereit. Bauzonen teilen sich ein Feld.

**Empfehlung: Boards statt Umbau von `SimWorld`.** Ein neuer Modus `sim_versus/` hält N Maul-`SimWorld`-Instanzen ("Boards", je eines pro Spieler mit Roster `[p]`, 1 Spieler, eigenes Maze). Ein `VersusWorld : SimBase` steuert sie im selben Tick und verwaltet das, was übergreifend ist: Wellentakt, Eliminierung, Sieg, "Senden". Vorteile:
- Die erprobte Maul-Sim (Wegsuche, Türme, Upgrades, Determinismus-Tests) bleibt unverändert und wird wiederverwendet.
- Lockstep/Netz (`LockstepSession`) und Commands bleiben: jeder Command trägt `player_id` und geht an das Board des Spielers.
- Hash = Kombination der Board-Hashes plus Versus-Zustand (Snapshot analog).

Neue Teile:
- `VersusWorld`/`VersusMode` (`sim_versus/`, `GameMode` registrieren, eigener Content-Hash und Handshake-Modus).
- Gleicher Wellenplan: Boards starten die Welle gemeinsam (Bereit-Abstimmung aller oder Timer; A: Timer, damit keiner blockiert).
- Eliminierung/Sieg/Wertung, Spielende-Overlay mit Rangliste.
- Stufe B: `SendCommand(type, count)`; die Sim schreibt Extra-Gegner in die Spawn-Warteschlange des Ziel-Boards (Gegner-Zustand liegt im Board, bleibt deterministisch); Kosten und Einkommensbonus als Daten in `rules.json` des Modus.
- UI: Hauptansicht = eigenes Feld, daneben Mini-Ansichten oder Leisten der Gegner (Leben, Welle, Turmanzahl); Ziel-Wahl beim Senden.
- Bot: spielt je Board; Balancing-Läufe wie bisher (`tools/bot_runner.gd`).

**Bekannte Risiken:** Leistung im Web bei bis zu 4 Boards (Sim-Kosten ~ 4x; Spielerzahl auf 2–4 begrenzen, Perf messen), Anzeige mehrerer Felder, Test-Matrix (Koop zu zweit ist bis heute ungetestet).

## Phasenplan (Vorschlag)
| Phase | Inhalt | Ergebnis |
|---|---|---|
| V0 | ADR + Kernidee `CORE_IDEA_VERSUS.md` mit PO festlegen | Freigabe |
| V1 | `VersusWorld` mit N Boards, Wettlauf-Wertung, Solo gegen Bot, Tests (Determinismus, Snapshot) | Prototyp headless |
| V2 | UI/View: eigenes Feld + Gegner-Leisten, Menü/Lobby, Netz-Handshake | spielbar 2–4 Spieler |
| V3 | Senden (Stufe B), Einkommen, Bot-Balancing | Wettbewerbs-Kern |
| V4 | Relikte je Spieler, Polish, Balancing mit PO | Release-Kandidat |

## Offene Fragen an den PO
1. Wettlauf (A) reicht für den Start, oder soll "Senden" (B) von Anfang an dabei sein?
2. Wie war es im Wintermaul genau (Weiterreichen von Gegnern, Leben je Spieler)? Wollt ihr es nachbauen oder eine eigene Variante?
3. Spielerzahl: 2 (Duell) oder bis 4? Teams (2 gegen 2) denkbar?
4. Eliminierte Spieler: zuschauen, oder weiter helfen (Gold schicken)?
5. Fraktionen: gleiche Fraktion für alle (fair) oder freie Wahl?
6. Soll Versus ein eigener Menüpunkt "Versus" neben Maul/Rogue werden (Moduswahl im Hauptmenü)?
