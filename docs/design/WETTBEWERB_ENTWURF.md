# Entwurf: Wettbewerbsmodus "TD Maul Versus"

Stand 2026-12-06. **Entwurf zur Diskussion mit dem PO, nichts davon ist beschlossen oder implementiert.** Alle Werte sind Annahmen (A).
Auslöser: PO-Frage "Was war bei Wintermaul der Wettbewerb? Haben wir das auch?" (Antwort: nein, siehe `wintermaul_annahmen.md`).
Die Angaben zum Wintermaul-Original stammen aus dem Gedächtnis und sind nicht belegt; Details (Weiterreichen von Gegnern, Leben) vor der Umsetzung mit dem PO abgleichen.

## Ziel
Neben dem Koop-Maul (gemeinsames Maze, gemeinsame Leben) ein Modus, in dem Spieler **gegeneinander** antreten: jeder hat ein eigenes Feld, eigene Leben und eigenes Gold. Wer besser mazt und wirtschaftet, gewinnt.

## PO-Entscheidungen (2026-12-06)
- **Wettbewerbs-Kern = Wellen-Druck:** Hat ein Team eine Welle abgearbeitet, startet es einen **kurzen Timer** für die nächste Welle, und zwar **für alle**. Ein schwächeres Team, das noch nicht fertig ist, bekommt die nächste Welle trotzdem, die Wellen stapeln sich auf seinem Feld und es gerät in Bedrängnis.
- **Bis zu 4 Teams** (ein Team = 1 oder mehr Spieler auf einem Board, A, siehe Frage 1).
- **Ausgeschiedene Teams schauen zu.**
- **Freie Fraktionswahl** je Spieler.
- **Versus ist ein eigener Menüpunkt** neben Maul/Rogue.

## Spielidee
1. **Eigenes Feld je Team** (gleiche Karte und gleicher Seed, jedes Team baut sein eigenes Maze), **eigene Leben** (A: 20), Gold je Spieler.
2. **Gleiche Wellen für alle** (gleicher Wellenplan, gleiche Gegner-HP), aber **nicht im Gleichschritt**:
   - Es gibt eine **gemeinsame Wellenuhr** (`VersusWorld`). Sobald das **erste** Team die aktuelle Welle N vollständig besiegt hat, läuft ein kurzer Timer (A: 10 s, Daten `rules.versus.next_wave_ticks`). Danach startet Welle N+1 **auf allen Feldern**.
   - Wer noch Gegner von Welle N auf dem Feld hat, bekommt N+1 obendrauf. Je weiter ein Team zurückliegt, desto mehr Gegner gleichzeitig.
   - Die Bauphase entfällt weitgehend: gebaut wird jederzeit (Bauen während der Welle ist in Maul schon möglich), nur der Timer gibt den Takt vor. Der Bereit-Knopf wird in Versus nicht gebraucht (A).
   - Sicherheitsnetz: Hat niemand die Welle nach einer Obergrenze (A: 120 s) geschafft, startet die nächste trotzdem, damit das Spiel nicht hängt.
3. **Eliminierung:** Ein Team mit 0 Leben scheidet aus, sein Feld bleibt zum Zuschauen sichtbar (eingefroren). Ausgeschiedene Spieler können alle Felder ansehen (Zuschauer-Ansicht), aber nichts mehr bauen.
4. **Sieg:** letztes verbliebenes Team. Erreicht Welle 50 (A) mehr als ein Team, gewinnt das mit den meisten Leben (Gleichstand: mehr Kills, dann Gold).
5. **Optional später, Stufe B "Senden":** Gegen Gold Extra-Gegner auf ein fremdes Feld schicken (Line-Tower-Wars-artig). Nicht Teil des Starts; der Wellen-Druck ist der Wettbewerb.

## Abgrenzung
- **Koop-Maul bleibt unverändert** (gemeinsame Karte, gemeinsame Leben).
- Wettbewerb ist ein **eigener Spielmodus** nach ADR-0019 (`GameMode` "versus"), nicht ein Schalter im Maul-Modus. Reuse von Türmen, Fraktionen, Upgrade-Pfaden, Relikten (Relikte je Spieler statt gemeinsam, A).
- Hero Line Wars (Issue #98) ist ein anderes Spielprinzip, würde aber dieselbe Grundlage brauchen (getrennte Felder/Leben je Team). Versus ist ein sinnvoller Zwischenschritt dorthin.

## Technische Auswirkungen
Heute hat `SimWorld` (Maul) **eine** Karte, **eine** Gegnerliste, **gemeinsame** Leben und je Slot nur Gold/Fraktion/Bereit. Bauzonen teilen sich ein Feld.

**Empfehlung: Boards statt Umbau von `SimWorld`.** Ein neuer Modus `sim_versus/` hält bis zu 4 Maul-`SimWorld`-Instanzen ("Boards", je eines pro Team, Roster = Spieler des Teams, eigenes Maze, Bauzonen innerhalb des Teams wie im Koop-Maul). Ein `VersusWorld : SimBase` steuert sie im selben Tick und verwaltet das, was übergreifend ist: Wellentakt, Eliminierung, Sieg, "Senden". Vorteile:
- Die erprobte Maul-Sim (Wegsuche, Türme, Upgrades, Determinismus-Tests) bleibt unverändert und wird wiederverwendet.
- Lockstep/Netz (`LockstepSession`) und Commands bleiben: jeder Command trägt `player_id` und geht an das Board des Spielers.
- Hash = Kombination der Board-Hashes plus Versus-Zustand (Snapshot analog).

Neue Teile:
- `VersusWorld`/`VersusMode` (`sim_versus/`, `GameMode` registrieren, eigener Content-Hash und Handshake-Modus).
- **Wellenuhr:** `VersusWorld` erkennt "Welle N auf einem Board erledigt" und startet N+1 auf allen Boards. **Größte Änderung an der Maul-Sim:** `WaveDirector` kennt heute nur *eine* Welle zur Zeit (Bauphase -> Welle -> erst nach leerem Feld die nächste). Für Versus muss er eine Welle von außen starten können, auch wenn noch Gegner der vorigen leben (Warteschlange stapelt sich, Snapshot/Hash anpassen). Das gehört in V1 und wird in Maul mit einem Schalter (`rules.wave.external_start`) zugeschaltet, Koop-Maul bleibt unverändert und durch seine Tests abgesichert.
- Zuschauer-Modus: Kamera/UI wechselt zwischen den Feldern, Eingaben gesperrt (Commands eines ausgeschiedenen Spielers werden abgelehnt).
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
| V3 | Balancing des Wellen-Drucks (Timer, Obergrenze, HP), Bot-Läufe; optional Senden (B) | Wettbewerbs-Kern |
| V4 | Relikte je Team, Zuschauer-Ansicht, Polish, Balancing mit PO | Release-Kandidat |

## Offene Fragen an den PO
1. **Team = ein Board mit 1+ Spielern?** (Annahme: ja, ein Team spielt wie Koop-Maul auf einem gemeinsamen Maze mit Bauzonen; 4 Teams x 1–2 Spieler.) Oder immer 1 Spieler je Team?
2. Timer-Länge nach der ersten erledigten Welle (A: 10 s) und Obergrenze ohne Erledigung (A: 120 s): passt das Gefühl? Soll ein langsames Team noch Zeit bekommen, wenn es fast fertig ist?
3. Sollen Wellen für alle **identisch** sein (A: ja, fair) oder darf der Schnellste Extra-Druck auf die anderen ausüben (Senden, Stufe B)?
4. Kann ein Team **Leben verlieren, ohne auszuscheiden**, wenn es überrannt wird (A: ja, 20 Leben), oder soll es härter sein (z. B. 10)?
5. Soll es **Gold-Boni für den Schnellsten** geben (Belohnung fürs frühe Fertigwerden), oder reicht der Druck als Anreiz?
