# Kernidee: TD Maul Versus (Wettbewerbsmodus)

> Verbindlich für den Modus "Versus" (ADR-0025). Umsetzungsdetails und Annahmen: `docs/design/WETTBEWERB_ENTWURF.md`. Abweichungen nur nach PO-Freigabe.

## Kern
Jeder gegen jeden, **2-4 Spieler**. Jeder hat sein **eigenes Feld** (Maze wie in Maul), **eigene Leben** (20) und **eigenes Gold**. Alle spielen dieselbe Karte und **identische Wellen**. Fraktionen frei wählbar.

## Wellen-Druck (der Wettbewerb)
Sobald der **erste** Spieler die aktuelle Welle besiegt hat, läuft ein kurzer Timer (10 s); danach startet die nächste Welle **bei allen**. Wer hinterherhinkt, bekommt sie obendrauf und gerät in Bedrängnis. Läuft nach 120 s niemand fertig, startet die Welle trotzdem. Es gibt keinen Gold-Bonus für Schnelligkeit: der Druck ist der Anreiz.

## Sicht
Jeder Spieler sieht die Boards **aller** Spieler der Session live (Mini-Ansichten; Klick wechselt die Hauptansicht).

## Ende
Wer 0 Leben hat, scheidet aus und schaut zu (kein Bauen mehr). Sieger: letzter Überlebender; erreicht mehr als einer Welle 50, gewinnt der mit den meisten Leben (dann Kills, dann Gold).

## Später
Gegner auf fremde Felder schicken ("Senden").

## Technik
Eigener Spielmodus (`GameMode` "versus", ADR-0019), eigener Menüpunkt. Mehrere Maul-`SimWorld`-Boards, eine gemeinsame Wellenuhr, deterministischer Lockstep wie bisher.
