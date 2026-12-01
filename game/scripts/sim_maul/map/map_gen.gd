class_name MapGen
extends RefCounted
## Platziert die Checkpoints seed-deterministisch (RngStreams "mapgen"): je Checkpoint eine Kachel
## in seiner Zufallsregion (rules.map.checkpoint_regions, Reihenfolge = Besuchsreihenfolge).
## Spawn und Ziel sind fest (rules.map). Nur Integer-Mathe (ADR-0004/0008).

## Ergebnis: {"spawn", "goal", "checkpoints": Array[Vector2i]}.
static func generate(rng: RngStreams, m: Dictionary) -> Dictionary:
	var cps: Array[Vector2i] = []
	for r in m["checkpoint_regions"]:
		var x := rng.between("mapgen", r[0], r[2])
		var y := rng.between("mapgen", r[1], r[3])
		cps.append(Vector2i(x, y))
	return {"spawn": Vector2i(m["spawn"][0], m["spawn"][1]), "goal": Vector2i(m["goal"][0], m["goal"][1]),
		"checkpoints": cps}
