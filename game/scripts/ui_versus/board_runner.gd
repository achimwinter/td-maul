class_name BoardRunner
extends LevelRunner
## Schmaler Stellvertreter fuer das Board, das gerade angezeigt wird (Versus, ADR-0025): `WorldView` und `Hud` des Maul-Modus
## lesen `runner.sim` als `SimWorld`; hier ist das ein Board der `VersusWorld`. Der Stellvertreter steht nicht im Szenenbaum
## (kein eigener Takt), Aktionen gehen an den echten Runner. `local_player` ist -1, solange ein fremdes Board gezeigt wird
## (Zuschauen): damit kann dort nichts gebaut werden.

var real: LevelRunner

func send(c: Command) -> void:
	if real != null:
		real.send(c)

func is_frozen_solo() -> bool:
	return real != null and real.is_frozen_solo()
