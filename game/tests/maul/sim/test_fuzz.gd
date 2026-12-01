extends "res://tests/test_case.gd"
## Property-/Fuzz-Test: zufaellige, auch ungueltige Commands duerfen die Sim nicht crashen,
## muessen deterministisch bleiben und Invarianten einhalten (Weg existiert immer).

const TICKS := 2500
const SEEDS := [1, 2, 3, 4]

func _world(seed_value: int) -> SimWorld:
	var r: Dictionary = Registry.load_json("res://data/maul/rules.json")
	r["wave"]["first_build_ticks"] = 1200   # lange Bauphase: Bauen/Verkaufen nur dort (#6)
	r["wave"]["build_ticks"] = 300
	r["lives"] = 1000000
	var w := SimWorld.new(seed_value)
	w.setup(r, Registry.load_dir("res://data/maul/shop"))
	for p in w.golds.size():
		w.golds[p] = 3000
	return w

## Zufaellige Commandliste (eigener Generator, nicht Teil der Sim).
func _gen_commands(fuzz_seed: int) -> Array:
	var g := RandomNumberGenerator.new()
	g.seed = fuzz_seed * 7919
	var items := ["single", "area", "bogus", ""]
	var out := []
	var seq := 0
	for t in TICKS:
		while g.randi() % 100 < 12:
			var player := g.randi_range(-1, 4)
			seq += 1
			var tick := t if g.randi() % 20 != 0 else t - 5   # manche in der Vergangenheit
			var cell := Vector2i(g.randi_range(-3, 43), g.randi_range(-3, 43))
			if g.randi() % 4 != 0:
				out.append(BuildCommand.make(player, tick, seq, items[g.randi() % items.size()], cell))
			else:
				out.append(SellCommand.make(player, tick, seq, cell))
	return out

func _run(seed_value: int, via_json: bool) -> Array:
	var w := _world(seed_value)
	var cmds := _gen_commands(seed_value)
	if via_json:
		var wire := JSON.stringify(cmds.map(func(c: Command) -> Dictionary: return c.to_dict()))
		cmds = []
		for d in JSON.parse_string(wire):
			cmds.append(Command.from_dict(Registry._normalize(d)))
	var violations: Array[String] = []
	var by_tick := {}
	for c in cmds:
		if not by_tick.has(c.tick):
			by_tick[c.tick] = []
		by_tick[c.tick].append(c)
	for t in TICKS:
		for c in by_tick.get(t, []):
			w.submit(c)
		w.step()
		if t % 25 == 0:
			_check_invariants(w, violations)
	_check_invariants(w, violations)
	var nb := 0
	for e in w.entities:
		if e is Building:
			nb += 1
	return [w.state_hash(), w.golds.duplicate(), w.kills, violations, nb]

func _check_invariants(w: SimWorld, v: Array[String]) -> void:
	for g in w.golds:
		if g < 0:
			v.append("gold < 0 bei Tick %d" % w.tick)
	if not w.map.path_exists():
		v.append("kein Weg bei Tick %d" % w.tick)
	var cells := {}
	for e in w.entities:
		if e is Building:
			if cells.has(e.cell):
				v.append("zwei Gebaeude auf %s" % str(e.cell))
			cells[e.cell] = true
			if not w.map.is_solid(e.cell) or w.map.is_zone(e.cell):
				v.append("Turm ohne Hindernis/in Zone %s" % str(e.cell))
	var solid := 0
	for y in w.map.height:
		for x in w.map.width:
			if w.map.is_solid(Vector2i(x, y)):
				solid += 1
	if solid != cells.size():
		v.append("Hindernisse %d != Tuerme %d" % [solid, cells.size()])
	for e in w.enemies:
		if e.alive and w.map.field_at(e.leg, e.nxt) < 0:
			v.append("Gegner %d eingeschlossen" % e.id)

func test_fuzz_no_crash_and_invariants() -> void:
	for s in SEEDS:
		var r := _run(s, false)
		assert_eq(r[3], [] as Array[String], "Seed %d" % s)
		assert_true(r[4] > 3, "Fuzz soll tatsaechlich Tuerme setzen (Seed %d: %d)" % [s, r[4]])

func test_fuzz_deterministic() -> void:
	for s in SEEDS.slice(0, 2):
		assert_eq(_run(s, false)[0], _run(s, false)[0], "Seed %d" % s)

func test_fuzz_replay_through_json() -> void:
	assert_eq(_run(2, false)[0], _run(2, true)[0])

func test_fuzz_different_seeds_differ() -> void:
	assert_ne(_run(1, false)[0], _run(2, false)[0])
