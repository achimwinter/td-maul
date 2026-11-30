extends "res://tests/test_case.gd"
## Kerntest für Koop (ADR-0004): gleicher Seed + gleiche Commands => identischer Zustand,
## auch nach Serialisierung (so reisen Commands zwischen Peers).

const TICKS := 1500

func _commands() -> Array:
	var cells := [Vector2i(2,4), Vector2i(3,4), Vector2i(2,2), Vector2i(5,2), Vector2i(7,3), Vector2i(9,3)]
	var out := []
	for i in cells.size():
		out.append(PlaceTowerCommand.make(i % 2, 10 + i * 40, 0, "arrow", cells[i]))
	return out

func _world(seed_value: int) -> SimWorld:
	var w := SimWorld.new(seed_value)
	w.setup(Registry.load_json("res://data/maps/map_01.json"),
		Registry.load_dir("res://data/enemies"),
		Registry.load_json("res://data/waves/waves_01.json"),
		Registry.load_dir("res://data/towers"))
	w.gold = 1000
	return w

func _run(w: SimWorld, cmds: Array, checkpoints: Array) -> void:
	for c in cmds:
		w.submit(c)
	for i in TICKS:
		w.step()
		if i % 100 == 0:
			checkpoints.append(w.state_hash())
	checkpoints.append(w.state_hash())

func test_two_runs_identical() -> void:
	var a := []
	var b := []
	_run(_world(1234), _commands(), a)
	_run(_world(1234), _commands(), b)
	assert_eq(a, b)

func test_replay_via_json_roundtrip() -> void:
	var direct := []
	_run(_world(77), _commands(), direct)
	# Wie im Netzwerk: Commands -> JSON-Text -> Commands
	var wire := JSON.stringify(_commands().map(func(c: Command) -> Dictionary: return c.to_dict()))
	var decoded := []
	for d in JSON.parse_string(wire):
		decoded.append(Command.from_dict(Registry._normalize(d)))
	var replay := []
	_run(_world(77), decoded, replay)
	assert_eq(direct, replay)

func test_commands_change_outcome() -> void:
	var a := []
	var b := []
	_run(_world(5), _commands(), a)
	_run(_world(5), [], b)
	assert_ne(a[a.size() - 1], b[b.size() - 1])
