# ADR-0004: Deterministische Lockstep-Simulation

- **Status:** Accepted
- **Datum:** 2026-11-30
- **Entscheider:** Achim (PO), Lead Architect

## Kontext
Viele Gegner/Projektile machen State-Replikation teuer. Koop soll mit minimaler Bandbreite funktionieren.

## Entscheidung
Sim läuft in festen Ticks und ist deterministisch. Nur Commands werden mit Input-Delay zwischen Peers ausgetauscht. Peers vergleichen periodisch einen State-Hash; bei Abweichung sendet der Host einen Snapshot (Resync).

## Konsequenzen
+ Winzige Netzlast, Replays und Bot-Tests gratis, gleiche Logik Solo/Koop.
- Strikte Disziplin: kein `randf`, keine Echtzeit, keine unordnete Iteration, kein Float-Drift (ADR-0008); Determinismus-Test in CI ist Pflicht; Input-Delay fühlt sich leicht träge an (bei TD unkritisch).

## Alternativen
Host-autoritative Snapshots: einfacher, aber hohe Bandbreite und Interpolationsaufwand.
