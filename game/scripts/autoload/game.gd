extends Node
## Globaler Spielzustand (aktueller Run, Meta-Fortschritt, Seed).

var run_seed: int = 0

func new_run(seed_value: int = randi()) -> void:
	run_seed = seed_value
	seed(run_seed)  # Deterministisch, wichtig für Koop-Sync
