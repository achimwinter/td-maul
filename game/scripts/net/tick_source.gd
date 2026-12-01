class_name TickSource
extends RefCounted
## Quelle der Sim-Ticks fuer den LevelRunner (ADR-0014): entweder Solo (sofort) oder Lockstep
## (erst wenn alle Peers geliefert haben). Der Runner ruft nie world.step()/submit() selbst.

var world: SimBase
var input_delay := 2          ## Ticks zwischen Eingabe und Ausfuehrung

func is_networked() -> bool:
	return false

func local_player() -> int:
	return 0

## Command des lokalen Spielers einreihen (setzt player_id, seq, tick).
func submit_local(_c: Command) -> void:
	pass

## Pause im Solo: Command sofort ausfuehren ohne Spielzeit. false = nicht moeglich (Netz, Modus ohne Unterstuetzung).
func submit_frozen(_c: Command) -> bool:
	return false

## Genau einen Tick ausfuehren, falls erlaubt. false = nicht moeglich (z.B. wartet auf Peers).
func try_step() -> bool:
	return false

func is_waiting() -> bool:
	return false
