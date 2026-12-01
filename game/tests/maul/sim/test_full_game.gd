extends "res://tests/test_case.gd"
## Ganzer Spielverlauf mit scripted Bot: gleicher Seed + gleiche Commands => gleicher Hash,
## auch nach JSON-Roundtrip (so reisen Commands im Koop).

const TICKS := 6000   # 5 Minuten

func _bot_commands(_w: SimWorld) -> Array:
	var cmds := []
	var seq := 0
	for k in 14:
		var cell := Vector2i(8 + (k * 5) % 24, 8 + (k * 7) % 24)
		cmds.append(BuildCommand.make(k % 2, 40 + k * 300, seq, ["single", "area"][k % 2], cell))
		seq += 1
	cmds.append(SellCommand.make(1, 3000, seq, Vector2i(8 + (3 * 5) % 24, 8 + (3 * 7) % 24)))
	return cmds

func _play(seed_value: int, via_json: bool) -> Array:
	var w := MazeUtil.default_world(seed_value)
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
	cps.append(w.kills)
	return cps

func test_full_game_deterministic() -> void:
	assert_eq(_play(2024, false), _play(2024, false))

func test_full_game_replay_through_json() -> void:
	assert_eq(_play(31, false), _play(31, true))

func test_game_actually_plays() -> void:
	var r := _play(31, false)
	assert_true(r[r.size() - 2] >= 3, "Welle %d" % r[r.size() - 2])
	assert_true(r[r.size() - 1] >= 1, "Kills %d" % r[r.size() - 1])
