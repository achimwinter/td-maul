extends "res://tests/test_case.gd"

func _world(seed_value := 1) -> RogueSimWorld:
	var r: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	r["map"]["width"] = 40
	r["map"]["height"] = 40
	r["map"]["margin"] = 6
	r["wave"]["first_tick"] = 100000   # keine automatischen Wellen in Einzeltests
	var w := RogueSimWorld.new(seed_value)
	w.setup(r, Registry.load_dir("res://data/rogue/shop"))
	return w

## Freie Kachel direkt neben der Straße 0 bei Index i.
func _beside_road(w: RogueSimWorld, i: int) -> Vector2i:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var c: Vector2i = w.map.roads[0][i] + d
		if w.can_build_at(c):
			return c
	return Vector2i(-1, -1)

func _buy(w: RogueSimWorld, item: String, cell: Vector2i, seq := 0) -> void:
	w.submit(RogueBuyCommand.make(0, w.tick, seq, item, cell))

func test_prices_rise_exponentially() -> void:
	var w := _world()
	assert_eq(w.price_of("single"), 20)
	w.record_purchase("single")
	assert_eq(w.price_of("single"), 23)
	w.record_purchase("single")
	assert_eq(w.price_of("single"), 26)
	assert_eq(w.price_of("area"), 40)  # unabhängig je Typ

func test_buy_places_building_and_charges() -> void:
	var w := _world()
	var c := _beside_road(w, 5)
	_buy(w, "single", c)
	w.step()
	assert_eq(w.gold, 50)
	assert_true(w.building_at(c) is RogueTower)
	assert_eq(w.price_of("single"), 23)

func test_invalid_purchases_rejected() -> void:
	var w := _world()
	_buy(w, "single", w.map.roads[0][3], 0)   # Straße
	_buy(w, "single", w.map.base, 1)          # Basis
	_buy(w, "nope", Vector2i(1, 1), 2)        # unbekannt
	w.step()
	assert_eq(w.gold, 70)
	var c := _beside_road(w, 5)
	_buy(w, "single", c, 0)
	_buy(w, "single", c, 1)                   # belegt
	w.step()
	assert_eq(w.gold, 50)
	w.gold = 5
	_buy(w, "single", _beside_road(w, 9))     # zu teuer
	w.step()
	assert_eq(w.gold, 5)

func test_single_tower_hits_only_nearest() -> void:
	var w := _world()
	var c := _beside_road(w, 6)
	_buy(w, "single", c)
	w.step()
	var near := w.spawn_enemy(0, 100)
	near.set_road_index(6)
	var far := w.spawn_enemy(0, 100)
	far.set_road_index(4)
	w.step()
	assert_eq(near.hp, 95)
	assert_eq(far.hp, 100)

func test_tower_ignores_out_of_range() -> void:
	var w := _world()
	_buy(w, "single", _beside_road(w, 6))
	w.step()
	var e := w.spawn_enemy(0, 100)
	e.set_road_index(20)  # weit entfernt
	var hp := e.hp
	w.step()
	assert_eq(e.hp, hp)

func test_area_tower_hits_group() -> void:
	var w := _world()
	w.gold = 100
	_buy(w, "area", _beside_road(w, 6))
	w.step()
	var a := w.spawn_enemy(0, 100)
	a.set_road_index(6)
	var b := w.spawn_enemy(0, 100)
	b.set_road_index(6)
	var far := w.spawn_enemy(0, 100)
	far.set_road_index(3)
	w.step()
	assert_eq(a.hp, 95)
	assert_eq(b.hp, 95)
	assert_eq(far.hp, 100)

func test_tower_kills_and_pays() -> void:
	var w := _world()
	_buy(w, "single", _beside_road(w, 6))
	w.step()
	var e := w.spawn_enemy(0, 10)
	e.set_road_index(6)
	var g := w.gold
	w.run(60)
	assert_true(not e.alive)
	assert_eq(w.gold, g + int(w.rules["enemy"]["gold"]))
	assert_eq(w.exp, int(w.rules["enemy"]["exp"]))

func test_utilities_generate_after_cooldown() -> void:
	var w := _world()
	w.gold = 200
	_buy(w, "gold_gen", Vector2i(2, 2), 0)
	_buy(w, "exp_gen", Vector2i(2, 4), 1)
	w.step()
	var g := w.gold
	w.run(39)
	assert_eq(w.gold, g)
	w.run(2)
	assert_eq(w.gold, g + 2)
	assert_eq(w.exp, 2)   # exp_gen amount 2 (Balancing v1)

func test_buy_command_serializes() -> void:
	var w := _world()
	var c := Command.from_dict(RogueBuyCommand.make(1, 0, 0, "single", _beside_road(w, 5)).to_dict())
	w.submit(c)
	w.step()
	assert_eq(w.gold, 50)

## Regression #37: Periode == cooldown Ticks (nicht cooldown + 1).
func test_utility_period_equals_cooldown() -> void:
	var w := _world()
	w.gold = 200
	_buy(w, "gold_gen", Vector2i(2, 2))
	var fire_ticks: Array[int] = []
	var last := w.gold
	for i in 130:
		w.step()
		if i == 0:
			last = w.gold
		elif w.gold != last:
			fire_ticks.append(i)
			last = w.gold
	assert_eq(fire_ticks, [40, 80, 120] as Array[int])

func test_tower_period_equals_cooldown() -> void:
	var w := _world()
	_buy(w, "single", _beside_road(w, 6))
	w.step()
	var e := w.spawn_enemy(0, 100000)
	e.set_road_index(6)
	var shots: Array[int] = []
	for i in 40:
		w.step()
		if w.fired.has(w.building_at(_beside_road_cell(w)).id):
			shots.append(i)
	assert_eq(shots[1] - shots[0], 10)
	assert_eq(shots[2] - shots[1], 10)

func _beside_road_cell(w: RogueSimWorld) -> Vector2i:
	for e in w.entities:
		if e is RogueTower:
			return (e as RogueTower).cell
	return Vector2i(-1, -1)
