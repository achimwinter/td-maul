# ADR-0021: Bauen in der Pause (Solo) und Verteilung wegrechnender Commands

- **Status:** Accepted
- **Datum:** 2026-12-01
- **Entscheider:** Gameplay-Engineering (Fork TD Maul, Issue #63, PO-Beobachtung)

## Kontext
Beim Spielen erschien "Zu viele Aktionen auf einmal, bitte kurz warten." (Grund `budget`, `MAX_FIELD_OPS_PER_TICK = 2`, ADR-0016 Nachtrag) und die Frage, ob man in der Pause bauen kann. Ursache (per Test bestaetigt): Im Solo-Pausemodus (Tempo 0, Leertaste/HUD) vergeht kein Tick, `SoloTickSource` plant jeden Command auf `world.tick + 2`. Alle Klicks der Pause landen im selben Tick, beim Weiterlaufen werden sie als Batch ausgefuehrt, das Budget lehnt alles ueber 2 ab. Ausserdem wirkt Bauen in der Pause erst nach dem Weiterlaufen (kein Feedback). Dasselbe droht im Normalbetrieb/Koop bei Klick-Boeen (mehrere Klicks innerhalb eines 50-ms-Ticks, Stall im Lockstep).

## Entscheidung
1. **Solo, Tempo 0 ("gefrorener Befehls-Tick"):** `LevelRunner.send` ruft `SoloTickSource.submit_frozen` auf: der Command wird fuer den *aktuellen* Tick vorgemerkt und sofort mit `SimBase.apply_commands_frozen()` (`SimWorld`) ausgefuehrt. Das ist der Befehlsteil von `step()` (gleiche Sortierung, gleiche Logik, Budget je Aufruf neu), ohne Akteure/Tuerme zu bewegen und ohne `tick` zu erhoehen; tote Entities werden wie nach einem Tick entfernt. Bauphasen-Timer, Gegner und RNG bleiben unveraendert; Hash und Snapshot sind danach identisch zu einer Welt, die dieselben Commands am Anfang desselben Ticks bekam (Test). Es gibt keine neue Tick-Nummer-Semantik und keinen Replay-Bruch: der Command wird mit `tick = world.tick` aufgezeichnet/ausgefuehrt, wie in einem normalen Tick. Das Budget bleibt unveraendert in der Sim (je Command ein eigener Frozen-Aufruf), kann aber hier nie durch Klicks ausgeloest werden.
2. **Verteilung statt Ablehnung bei ehrlichen Sendern:** `Command.field_cost()` (Build/Sell/Combine = 1) und `Command.MAX_HEAVY_PER_TICK` (= `MAX_FIELD_OPS_PER_TICK`, 2). `SoloTickSource` plant wegrechnende Commands hoechstens `MAX_HEAVY_PER_TICK` je Tick und schiebt den Rest in die naechsten Ticks (nie vor einen frueher eingeplanten Command, Reihenfolge bleibt). `LockstepSession._publish` nimmt aus der FIFO-Queue nur so viele Commands pro Tick, dass die Summe `field_cost` <= 2 bleibt; der Rest geht im naechsten Tick raus. 8 Klicks in einem Frame (weit schneller als ~8/s) erzeugen so keine Ablehnung, sie wirken ueber 4 Ticks (200 ms).
3. **Das Sim-Budget bleibt als Missbrauchsschutz**, unveraendert und Teil der Regeln: ein manipulierter Peer, der die Verteilung umgeht und >2 wegrechnende Commands je Tick schickt, bekommt `budget` (Test `test_coop_click_burst_is_spread_but_spam_is_budgeted`, `test_command_budget_per_player_and_tick`).
4. **Koop:** Pause bleibt, was sie war: das Menue ist nur ein Overlay, die Sim laeuft weiter (Tempo fix 1, ADR-0014); Tempo 0 gibt es nicht. Bauen funktioniert dort wie zuvor, mit Verteilung nach 2.
5. **HUD:** Bei Solo-Tempo 0 haengt die Phasenanzeige " · Pausiert – Bauen möglich" (Bauphase) bzw. " · Pausiert" (Welle) an. Das Pausemenue (Esc) ist ein Overlay mit Tempo 0: dort wird nicht gebaut; nach dem Schliessen gilt wieder die vorherige Geschwindigkeit.

## Alternativen
- **Ueberschuss in der Sim in spaetere Ticks schieben (Carry-over):** haette `_pending` zwischen Peers/Snapshot um Zustand erweitert (Hash, Resync, Queue-Obergrenze gegen Spam) und loest das Pause-Problem nicht (keine Ticks). Verworfen; die Verteilung am Sender ist rein lokal, ohne Protokoll-/Hash-Aenderung.
- **Budget erhoehen/abschaffen:** wuerde den Schutz gegen Rechenlast-Spam (ADR-0016, ~4,4 ms je Probe im Web) aufheben.
- **Ticks in der Pause echt laufen lassen:** verfaelscht Spielzeit.

## Folgen
- Neue API: `SimBase.apply_commands_frozen()` (Standard `false`; Rogue nutzt es nicht, dort bleibt das alte Verhalten), `TickSource.submit_frozen`, `LevelRunner.is_frozen_solo()`, `Command.field_cost()`.
- Kein Protokoll-/Hash-/Snapshot-Format geaendert; `PROTO` unveraendert.
