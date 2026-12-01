# ADR-0017: Bereit-Command und Spieler-Liste (Roster)

- **Status:** Accepted
- **Datum:** 2026-12-01
- **Entscheider:** UI/UX + Gameplay (Fork TD Maul, Meilenstein B)

## Kontext
`CORE_IDEA.md`: die Bauphase ist per Timer begrenzt, aber ueberspringbar, wenn alle bereit sind. `rules.players` ist die Zahl der Gold-Slots (4), nicht die Zahl der tatsaechlich Mitspielenden; der Content-Hash des Handshakes verbietet, dass der Host die Regeln je Partie aendert.

## Entscheidung
- Neuer Command `ready` (`ReadyCommand`, Payload `v` 0/1): setzt/entfernt das Bereit-Flag des Spielers (`SimWorld.ready_flags`, Index = Spieler). Wirkt nur in der Bauphase und nur fuer Spieler der Liste, sonst wirkungslos (Event `ready` bei Erfolg).
- `SimWorld.roster` = aktive Spieler-ids. Standard: alle Slots; Solo setzt `[0]` (`LevelRunner.start`), Koop die Teilnehmer aus dem Start-Handshake (`LockstepSession.build_world`, identisch auf allen Peers). Snapshot (`roster`, `ready`, optionale Schluessel, validiert) und State-Hash enthalten beides.
- Der `WaveDirector` startet die Welle, wenn der Timer ablaeuft **oder** `all_ready()` (Commands laufen vor den Akteuren, die Welle startet im selben Tick). Mit dem Wellenstart werden alle Flags geleert; in der Wellenphase ist Bereit wirkungslos.
- Rein lesende Vorschau fuer die UI: `SimWorld.preview_build` (gleiche Pruefung wie `try_build`, ohne Aenderung/Event), `MapDef.can_block`, `MapDef.path_cells_if_blocked` (Weg nach einem hypothetischen Bau). Die Ablehnung beim Ausfuehren des Commands bleibt massgeblich (Lockstep-Verzoegerung).

## Konsequenzen
- UI zeigt Bereit-Zaehler (`Bereit (1/3)`) aus der Sim, keine eigene Abstimmung. Ein Mitspieler, der ausfaellt, stallt wie bisher den Lockstep.
- Die Vorschau berechnet je Hover-Wechsel zwei Flowfield-Saetze (~3 ms); die View cached nach Kachel/Hindernisversion/Gold und frischt alle 0,5 s auf.
- `tower_sold` traegt `refund` (nur Darstellung).
