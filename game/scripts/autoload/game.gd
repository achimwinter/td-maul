extends Node
## Globaler Spielzustand (aktueller Run, Meta-Fortschritt).
## Der Run-Seed kommt im Solo lokal, im Koop vom Host (Start-Handshake, ADR-0014).
## Kein globales seed(): die Sim nutzt ausschliesslich RngStreams.

var run_seed: int = 0

func new_run(seed_value: int = randi()) -> void:
	run_seed = seed_value
