extends Node
## Globaler Spielzustand (aktueller Run, Meta-Fortschritt).
## Der Run-Seed kommt im Solo lokal, im Koop vom Host (Start-Handshake, ADR-0014).
## Kein globales seed(): die Sim nutzt ausschliesslich RngStreams.

var run_seed: int = 0
var mode_id: String = "maul"   ## gewaehlter Spielmodus (ADR-0019, ModeRegistry); Menue setzt ihn ab PR 6

## Aktiver Modus; bei unbekannter `mode_id` der Standardmodus (nie null).
func current_mode() -> GameMode:
	var m := ModeRegistry.get_mode(mode_id)
	return m if m != null else ModeRegistry.default_mode()

func new_run(seed_value: int = randi()) -> void:
	run_seed = seed_value
