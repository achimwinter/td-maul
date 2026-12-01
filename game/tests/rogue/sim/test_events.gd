extends "res://tests/test_case.gd"
## Darstellungs-Ereignisse der Sim (world.events): vorhanden, pro Tick geleert, nicht im Hash.

func _world() -> RogueSimWorld:
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	r["map"]["width"] = 40
	r["map"]["height"] = 40
	r["map"]["margin"] = 6
	var w := RogueSimWorld.new(1)
	w.setup(r, Registry.load_dir("res://data/rogue/shop"))
	return w

func _collect(w: RogueSimWorld, ticks: int) -> Array:
	var all := []
	for i in ticks:
		w.step()
		all.append_array(w.events)
	return all

func test_enemy_reached_base_event() -> void:
	var w := _world()
	var e := w.spawn_enemy(0, 10)
	var evs := _collect(w, (e.road.size() + 1) * RogueSimWorld.TICKS_PER_SECOND)
	var n := 0
	for ev in evs:
		if ev["type"] == "enemy_reached_base" and ev["id"] == e.id:
			n += 1
	assert_eq(n, 1)

func test_enemy_died_event_has_position() -> void:
	var w := _world()
	var e := w.spawn_enemy(0, 10)
	e.set_road_index(3)
	e.take_damage(w, 100)
	assert_eq(w.events.size(), 1)
	assert_eq(w.events[0]["type"], "enemy_died")
	assert_eq(w.events[0]["x"], e.x)

func test_events_cleared_each_step() -> void:
	var w := _world()
	var e := w.spawn_enemy(0, 10)
	e.take_damage(w, 100)
	w.step()
	assert_eq(w.events.size(), 0)

func test_utility_produced_event() -> void:
	var w := _world()
	w.gold = 1000
	var cell := Vector2i(-1, -1)
	for y in w.map.height:
		for x in w.map.width:
			if cell.x < 0 and w.can_build_at(Vector2i(x, y)):
				cell = Vector2i(x, y)
	var b := w.place_building(w.shop_defs["gold_gen"], cell, 0)
	var evs := _collect(w, 200)
	var found := false
	for ev in evs:
		if ev["type"] == "utility_produced" and ev["id"] == b.id and ev["kind"] == "gold":
			found = true
	assert_true(found)

func test_events_not_in_hash() -> void:
	var a := _world()
	var b := _world()
	a.events.append({"type": "x"})
	assert_eq(a.state_hash(), b.state_hash())
