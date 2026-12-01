extends "res://tests/test_case.gd"
## Darstellungs-Ereignisse der Sim (world.events): vorhanden, pro Tick geleert, nicht im Hash.

func _collect(w: SimWorld, ticks: int) -> Array:
	var all := []
	for i in ticks:
		w.step()
		all.append_array(w.events)
	return all

func test_enemy_reached_goal_event() -> void:
	var w := MazeUtil.world()
	var e := w.spawn_enemy(0, 10)
	var evs := _collect(w, (w.map.path_length() + 2) * SimWorld.TICKS_PER_SECOND)
	var n := 0
	for ev in evs:
		if ev["type"] == "enemy_reached_goal" and ev["id"] == e.id:
			n += 1
	assert_eq(n, 1)

func test_enemy_died_event_has_position() -> void:
	var w := MazeUtil.world()
	var e := w.spawn_enemy(0, 10)
	e.take_damage(w, 100, 0)
	assert_eq(w.events.size(), 1)
	assert_eq(w.events[0]["type"], "enemy_died")
	assert_eq(w.events[0]["x"], e.x)

func test_events_cleared_each_step() -> void:
	var w := MazeUtil.world()
	var e := w.spawn_enemy(0, 10)
	e.take_damage(w, 100, 0)
	w.step()
	assert_eq(w.events.size(), 0)

func test_build_and_sell_events() -> void:
	var w := MazeUtil.world()
	w.submit(BuildCommand.make(0, 0, 0, "single", Vector2i(20, 20)))
	w.submit(SellCommand.make(0, 1, 0, Vector2i(20, 20)))
	w.step()
	assert_eq(w.events[0]["type"], "tower_built")
	w.step()
	assert_eq(w.events[0]["type"], "tower_sold")

func test_events_not_in_hash() -> void:
	var a := MazeUtil.world()
	var b := MazeUtil.world()
	a.events.append({"type": "x"})
	assert_eq(a.state_hash(), b.state_hash())
