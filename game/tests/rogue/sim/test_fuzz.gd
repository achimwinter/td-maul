extends "res://tests/test_case.gd"
## Property-/Fuzz-Test: zufaellige, auch ungueltige Commands duerfen die Sim nicht crashen,
## muessen deterministisch bleiben und Invarianten einhalten.

const TICKS := 1500
const SEEDS := [1, 2, 3, 4, 5, 6]

func _world(seed_value: int) -> RogueSimWorld:
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	r["map"]["width"] = 40
	r["map"]["height"] = 40
	r["map"]["margin"] = 6
	r["wave"]["first_tick"] = 100
	var w := RogueSimWorld.new(seed_value)
	w.setup(r, Registry.load_dir("res://data/rogue/shop"))
	w.gold = 3000
	return w

## Zufaellige Commandliste (eigener Generator, nicht Teil der Sim).
func _gen_commands(fuzz_seed: int) -> Array:
	var g := RandomNumberGenerator.new()
	g.seed = fuzz_seed * 7919
	var items := ["single", "area", "gold_gen", "exp_gen", "bogus", ""]
	var stats := ["power", "cooldown", "range", "bogus", ""]
	var out := []
	var seq := 0
	for t in TICKS:
		while g.randi() % 100 < 35:
			var player := g.randi_range(-1, 3)
			var kind := g.randi() % 3
			seq += 1
			var tick := t if g.randi() % 20 != 0 else t - 5   # manche in der Vergangenheit
			match kind:
				0:
					out.append(RogueBuyCommand.make(player, tick, seq, items[g.randi() % items.size()],
						Vector2i(g.randi_range(-3, 43), g.randi_range(-3, 43))))
				1:
					out.append(RogueUpgradeCommand.make(player, tick, seq, g.randi_range(-2, 80), stats[g.randi() % stats.size()]))
				_:
					out.append(RogueChooseLevelUpCommand.make(player, tick, seq, g.randi_range(-2, 5)))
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
		if t % 50 == 0:
			_check_invariants(w, violations)
	_check_invariants(w, violations)
	var nb := 0
	for e in w.entities:
		if e is RogueBuilding:
			nb += 1
	return [w.state_hash(), w.gold, w.level, w.kills, violations, nb]

func _check_invariants(w: RogueSimWorld, v: Array[String]) -> void:
	if w.gold < 0:
		v.append("gold < 0 bei Tick %d" % w.tick)
	if w.exp < 0 or w.exp > w.exp_needed:
		v.append("exp ausserhalb 0..exp_needed bei Tick %d" % w.tick)
	if w.level < 1:
		v.append("level < 1")
	if w.base_hp > w.rules["base_hp"]:
		v.append("base_hp ueber Maximum")
	var cells := {}
	for e in w.entities:
		if e is RogueBuilding:
			if cells.has(e.cell):
				v.append("zwei Gebaeude auf %s" % str(e.cell))
			cells[e.cell] = true
			if not w.map.is_buildable(e.cell):
				v.append("Gebaeude auf nicht bebaubarer Kachel %s" % str(e.cell))
			if e.cooldown < w.rules["upgrades"]["min_cooldown"]:
				v.append("Cooldown unter Minimum")
	for ch in w.pending_choices:
		if ch.size() != 3 or ch[0] == ch[1] or ch[1] == ch[2] or ch[0] == ch[2]:
			v.append("Level-up-Wahl ohne 3 verschiedene Optionen")

func test_fuzz_no_crash_and_invariants() -> void:
	for s in SEEDS:
		var r := _run(s, false)
		assert_eq(r[4], [] as Array[String], "Seed %d" % s)
		assert_true(r[5] > 3, "Fuzz soll tatsaechlich Gebaeude setzen (Seed %d: %d)" % [s, r[5]])

func test_fuzz_deterministic() -> void:
	for s in SEEDS.slice(0, 3):
		assert_eq(_run(s, false)[0], _run(s, false)[0], "Seed %d" % s)

func test_fuzz_replay_through_json() -> void:
	assert_eq(_run(2, false)[0], _run(2, true)[0])

func test_fuzz_different_seeds_differ() -> void:
	assert_ne(_run(1, false)[0], _run(2, false)[0])
