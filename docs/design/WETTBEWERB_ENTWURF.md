# Entwurf: Wettbewerbsmodus "TD Maul Versus"

Stand 2026-12-06 (jeder gegen jeden, keine Teams). **Entwurf zur Diskussion mit dem PO, nichts davon ist beschlossen oder implementiert.** Alle Werte sind Annahmen (A).
Auslöser: PO-Frage "Was war bei Wintermaul der Wettbewerb? Haben wir das auch?" (Antwort: nein, siehe `wintermaul_annahmen.md`).
Die Angaben zum Wintermaul-Original stammen aus dem Gedächtnis und sind nicht belegt; Details (Weiterreichen von Gegnern, Leben) vor der Umsetzung mit dem PO abgleichen.

## Ziel
Neben dem Koop-Maul (gemeinsames Maze, gemeinsame Leben) ein Modus, in dem Spieler **gegeneinander** antreten: jeder hat ein eigenes Feld, eigene Leben und eigenes Gold. Wer besser mazt und wirtschaftet, gewinnt.

## PO-Entscheidungen (2026-12-06)
- **Wettbewerbs-Kern = Wellen-Druck:** Hat ein Spieler eine Welle abgearbeitet, startet er einen **kurzen Timer** für die nächste Welle, und zwar **für alle**. Ein schwächerer Spieler, der noch nicht fertig ist, bekommt die nächste Welle trotzdem, die Wellen stapeln sich auf seinem Feld und es gerät in Bedrängnis.
- **Jeder gegen jeden, bis zu 4 Spieler.** Keine Teams: jeder Spieler hat sein eigenes Feld.
- **Ausgeschiedene Spieler schauen zu.**
- **Freie Fraktionswahl** je Spieler.
- **Versus ist ein eigener Menüpunkt** neben Maul/Rogue.

## Spielidee
1. **Eigenes Feld je Spieler** (gleiche Karte und gleicher Seed, jeder baut sein eigenes Maze), **eigene Leben** (A: 20), eigenes Gold.
2. **Gleiche Wellen für alle** (gleicher Wellenplan, gleiche Gegner-HP), aber **nicht im Gleichschritt**:
   - Es gibt eine **gemeinsame Wellenuhr** (`VersusWorld`). Sobald der **erste** Spieler die aktuelle Welle N vollständig besiegt hat, läuft ein kurzer Timer (A: 10 s, Daten `rules.versus.next_wave_ticks`). Danach startet Welle N+1 **auf allen Feldern**.
   - Wer noch Gegner von Welle N auf dem Feld hat, bekommt N+1 obendrauf. Je weiter ein Spieler zurückliegt, desto mehr Gegner gleichzeitig.
   - Die Bauphase entfällt weitgehend: gebaut wird jederzeit (Bauen während der Welle ist in Maul schon möglich), nur der Timer gibt den Takt vor. Der Bereit-Knopf wird in Versus nicht gebraucht (A).
   - Sicherheitsnetz: Hat niemand die Welle nach einer Obergrenze (A: 120 s) geschafft, startet die nächste trotzdem, damit das Spiel nicht hängt.
3. **Eliminierung:** Ein Spieler mit 0 Leben scheidet aus, sein Feld bleibt zum Zuschauen sichtbar (eingefroren). Er kann alle Felder ansehen (Zuschauer-Ansicht), aber nichts mehr bauen.
4. **Sieg:** letzter verbliebener Spieler. Erreicht Welle 50 (A) mehr als ein Spieler, gewinnt der mit den meisten Leben (Gleichstand: mehr Kills, dann Gold).
5. **Optional später, Stufe B "Senden":** Gegen Gold Extra-Gegner auf ein fremdes Feld schicken (Line-Tower-Wars-artig). Nicht Teil des Starts; der Wellen-Druck ist der Wettbewerb.

## Abgrenzung
- **Koop-Maul bleibt unverändert** (gemeinsame Karte, gemeinsame Leben).
- Wettbewerb ist ein **eigener Spielmodus** nach ADR-0019 (`GameMode` "versus"), nicht ein Schalter im Maul-Modus. Reuse von Türmen, Fraktionen, Upgrade-Pfaden, Relikten (Relikte je Spieler statt gemeinsam, A).
- Hero Line Wars (Issue #98) ist ein anderes Spielprinzip, würde aber dieselbe Grundlage brauchen (getrennte Felder/Leben je Spieler). Versus ist ein sinnvoller Zwischenschritt dorthin.

## Technische Auswirkungen
Heute hat `SimWorld` (Maul) **eine** Karte, **eine** Gegnerliste, **gemeinsame** Leben und je Slot nur Gold/Fraktion/Bereit. Bauzonen teilen sich ein Feld.

**Empfehlung: Boards statt Umbau von `SimWorld`.** Ein neuer Modus `sim_versus/` hält bis zu 4 Maul-`SimWorld`-Instanzen ("Boards", je eines pro Spieler, Roster `[p]`, eigenes Maze, keine Bauzonen nötig). Ein `VersusWorld : SimBase` steuert sie im selben Tick und verwaltet das, was übergreifend ist: Wellentakt, Eliminierung, Sieg, "Senden". Vorteile:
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
| V1 | `VersusWorld` mit N Boards, Wellenuhr (Takt nach dem Ersten), Wertung, Solo gegen Bot, Tests (Determinismus, Snapshot) | Prototyp headless |
| V2 | UI/View: eigenes Feld groß, alle anderen Boards als Mini-Ansichten (Klick = Hauptansicht, auch fürs Zuschauen), Menü/Lobby, Netz-Handshake | spielbar 2–4 Spieler |
| V3 | Balancing des Wellen-Drucks (Timer, Obergrenze, HP), Bot-Läufe | Wettbewerbs-Kern |
| V4 | Relikte je Spieler, Polish, Balancing mit PO | Release-Kandidat |
| V5 | Senden (Stufe B): Gegner auf fremde Felder schicken | spätere Erweiterung |

## Geklärt (PO, 2026-12-06)
- Timer 10 s und Obergrenze 120 s passen. **Der Takt richtet sich immer nach dem ersten, der fertig ist**, kein Zusatz-Timer für fast Fertige.
- Wellen sind für alle **identisch**.
- 20 Leben je Spieler passen.
- **Kein Gold-Bonus** für den Schnellsten, der Druck ist der Anreiz.
- **Senden** (Gegner auf fremde Felder) kommt später dazu (Stufe B, eigene Phase).
- **Jeder Spieler sieht die Boards aller anderen Spieler der Session** (live), nicht nur Ausgeschiedene.

## Noch offen
- Darstellung mehrerer Boards (V2): Mini-Ansichten mit reduziertem Detail neben dem eigenen Feld; Klick wechselt die Hauptansicht. Leistung im Web ist zu messen (alle Boards laufen in jedem Client, weil Lockstep alles simuliert; gezeichnet wird nur, was sichtbar ist).
