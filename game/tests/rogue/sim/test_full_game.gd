extends "res://tests/test_case.gd"
## Ganzer Spielverlauf mit scripted Bot: gleicher Seed + gleiche Commands => gleicher Hash,
## auch nach JSON-Roundtrip (so reisen Commands im Koop).

const TICKS := 6000   # 5 Minuten

func _world(seed_value: int) -> RogueSimWorld:
	var w := RogueSimWorld.new(seed_value)
	w.setup(Registry.load_json("res://data/rogue/rules.json"), Registry.load_dir("res://data/rogue/shop"))
	return w

## Einfacher Bot: kauft/upgradet/wählt reihum (nur über Commands).
func _bot_commands(w: RogueSimWorld) -> Array:
	var cmds := []
	var road: Array = w.map.roads[0]
	var seq := 0
	for k in 12:
		var cell: Vector2i = road[10 + k * 3] + Vector2i(1, 0)
		if not w.map.is_buildable(cell):
			cell = road[10 + k * 3] + Vector2i(-1, 0)
		var item: String = ["single", "area", "gold_gen", "exp_gen"][k % 4]
		cmds.append(RogueBuyCommand.make(k % 2, 40 + k * 300, seq, item, cell))
		seq += 1
	for t in range(100, TICKS, 400):
		cmds.append(RogueChooseLevelUpCommand.make(0, t, seq, t % 3))
		seq += 1
	return cmds

func _play(seed_value: int, via_json: bool) -> Array:
	var w := _world(seed_value)
	var cmds := _bot_commands(w)
	if via_json:
		var wire := JSON.stringify(cmds.map(func(c: Command) -> Dictionary: return c.to_dict()))
		cmds = []
		for d in JSON.parse_string(wire):
			cmds.append(Command.from_dict(Registry._normalize(d)))
	for c in cmds:
		w.submit(c)
	var cps := []
	for i in TICKS:
		w.step()
		if i % 500 == 0:
			cps.append(w.state_hash())
	cps.append(w.state_hash())
	cps.append(w.wave_number())
	cps.append(w.level)
	return cps

func test_full_game_deterministic() -> void:
	assert_eq(_play(2024, false), _play(2024, false))

func test_full_game_replay_through_json() -> void:
	assert_eq(_play(31, false), _play(31, true))

func test_bot_actually_plays() -> void:
	var r := _play(31, false)
	assert_true(r[r.size() - 1] >= 2, "Level %d" % r[r.size() - 1])
	assert_true(r[r.size() - 2] >= 3, "Welle %d" % r[r.size() - 2])
