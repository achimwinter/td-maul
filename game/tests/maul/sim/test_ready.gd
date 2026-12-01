extends "res://tests/test_case.gd"
## Bereit-Command (Meilenstein B): Bauphase endet vorzeitig, wenn alle Spieler der Liste bereit sind.

func _ready_world(players: Array) -> SimWorld:
	var w := MazeUtil.world(5)
	w.set_roster(players)
	return w

func test_solo_ready_starts_wave_immediately() -> void:
	var w := _ready_world([0])
	assert_true(w.director.in_build_phase())
	w.submit(ReadyCommand.make(0, 0, 1, true))
	w.step()
	assert_true(not w.director.in_build_phase(), "Welle laeuft")
	assert_eq(w.wave_number(), 1)
	assert_eq(w.ready_count(), 0, "Flags nach Wellenstart geleert")

func test_waits_for_all_players_and_unready() -> void:
	var w := _ready_world([0, 1])
	w.submit(ReadyCommand.make(0, 0, 1, true))
	w.step()
	assert_true(w.director.in_build_phase(), "Spieler 1 fehlt noch")
	assert_eq(w.ready_count(), 1)
	w.submit(ReadyCommand.make(0, w.tick, 2, false))
	w.step()
	assert_eq(w.ready_count(), 0, "zurueckgenommen")
	w.submit(ReadyCommand.make(0, w.tick, 3, true))
	w.submit(ReadyCommand.make(1, w.tick, 1, true))
	w.step()
	assert_true(not w.director.in_build_phase(), "beide bereit")

func test_ignored_outside_build_phase_and_for_non_roster() -> void:
	var w := _ready_world([0])
	w.submit(ReadyCommand.make(2, 0, 1, true))   # nicht in der Liste
	w.step()
	assert_eq(w.ready_count(), 0)
	assert_true(w.director.in_build_phase())
	w.submit(ReadyCommand.make(0, w.tick, 2, true))
	w.step()
	assert_true(not w.try_ready(0, true), "in der Wellenphase wirkungslos")
	assert_eq(w.ready_count(), 0)

func test_roundtrip_wire_and_snapshot_keep_ready() -> void:
	var c := ReadyCommand.make(1, 7, 3, true)
	var back := Command.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	assert_true(back is ReadyCommand and (back as ReadyCommand).value and back.player_id == 1 and back.tick == 7)
	assert_true(Command.from_dict({"t": "ready", "p": 0, "k": 1, "s": 0, "v": 5}) == null, "ungueltiger Wert")
	var w := _ready_world([0, 1])
	w.submit(ReadyCommand.make(1, 0, 1, true))
	w.step()
	var r := SimWorld.from_dict(w.to_dict().duplicate(true), MazeUtil.rules().merged({"wave": w.rules["wave"], "start_gold": w.rules["start_gold"]}, true), MazeUtil.shop())
	assert_true(r != null)
	assert_eq(r.state_hash(), w.state_hash())
	assert_eq(r.roster, [0, 1] as Array[int])
	assert_true(r.is_ready(1) and not r.is_ready(0))

func test_snapshot_validation_rejects_bad_ready() -> void:
	var w := _ready_world([0])
	var d := w.to_dict()
	d["ready"] = [0, 2, 0, 0]
	assert_ne(SimWorld.snapshot_error(d, MazeUtil.shop(), w.rules), "")
	d = w.to_dict()
	d["roster"] = []
	assert_ne(SimWorld.snapshot_error(d, MazeUtil.shop(), w.rules), "")

func test_preview_build_is_read_only_and_matches_try_build() -> void:
	var w := MazeUtil.world(3)
	var h := w.state_hash()
	var v := w.map.fields_version
	var cell := Vector2i(20, 20)
	assert_eq(w.preview_build(0, "single", cell), "")
	assert_eq(w.preview_build(0, "single", Vector2i(2, 2)), "invalid", "Zone")
	assert_eq(w.state_hash(), h)
	assert_eq(w.map.fields_version, v)
	assert_true(not w.map.is_solid(cell))
	assert_eq(w.try_build(0, "single", cell), "")
	assert_eq(w.preview_build(0, "single", cell), "occupied")
	var p := w.map.path_cells_if_blocked(Vector2i(21, 20))
	assert_true(p.size() >= 2 and p[0] == w.map.spawn and p[-1] == w.map.goal)
	assert_eq(w.map.path_cells_if_blocked(Vector2i(2, 2)).size(), 0, "nicht bebaubar -> leer")
