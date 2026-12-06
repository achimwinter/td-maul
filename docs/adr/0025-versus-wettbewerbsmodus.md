# ADR-0025: Versus-Wettbewerbsmodus als eigener Spielmodus mit Boards

- **Status:** Accepted (Konzept; Umsetzung in Phasen V1-V5, alle Zahlen Platzhalter)
- **Datum:** 2026-12-06
- **Entscheider:** PO (Achim), Entwurf Claude

## Kontext
Das Koop-Maul hat ein gemeinsames Maze und gemeinsame Leben. Der PO will zusätzlich einen Wettbewerb nach Art von Wintermaul: jeder gegen jeden, eigenes Feld, Druck durch die Wellenuhr (Details `CORE_IDEA_VERSUS.md`, `docs/design/WETTBEWERB_ENTWURF.md`).

## Entscheidung
- **Eigener Modus** "versus" nach ADR-0019 (eigener `GameMode`, eigener Menüpunkt, eigener Content-Hash/Handshake), nicht ein Schalter im Maul-Modus.
- **Boards statt Umbau:** `VersusWorld : SimBase` hält je Spieler eine Maul-`SimWorld` (Roster `[p]`) und eine gemeinsame Wellenuhr. Commands gehen an das Board ihres Spielers. Hash/Snapshot = Boards plus Versus-Zustand. Die Maul-Sim, Wegsuche und Netzschicht bleiben unverändert.
- **Wellenuhr:** Der erste Spieler, der die Welle N erledigt, startet einen Timer (10 s); dann startet N+1 auf allen Boards, Obergrenze 120 s. Dafür braucht der `WaveDirector` einen von außen auslösbaren Wellenstart (Schalter in den Regeldaten, Wellen dürfen sich stapeln); Koop-Maul bleibt unverändert.
- **Sicht:** alle Boards live für alle Spieler (Mini-Ansichten), Ausgeschiedene schauen zu (Eingaben abgelehnt).
- **Senden** (Gegner auf fremde Felder) ist bewusst nicht Teil des Starts.

## Konsequenzen
- Sim-Kosten wachsen mit der Spielerzahl (bis 4 Boards in jedem Client); Web-Leistung messen, Spielerzahl begrenzen.
- Neue Tests: Determinismus mit Boards, Snapshot/Resync, Wellenuhr, Eliminierung, Sieg.
- Koop zu zweit ist weiter ungetestet; Versus erhöht den Bedarf an Zwei-Browser-Tests.
