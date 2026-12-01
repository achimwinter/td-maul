extends "res://tests/test_case.gd"
## Bau-/Verkaufs-Commands: Ablehnungsgruende, Pfadpflicht, Neuberechnung, Erstattung, Gold je Spieler.

func _ring(w: SimWorld) -> Array[Vector2i]:
	## Ring (Chebyshev-Abstand zone_radius + 1) um den Spawn: 11 Kacheln im Feld, schliesst ihn komplett ein.
	var s := w.map.spawn
	var r: int = w.map.zone_radius + 1
	var out: Array[Vector2i] = []
	for y in range(0, s.y + r + 1):
		for x in range(0, s.x + r + 1):
			if maxi(absi(x - s.x), absi(y - s.y)) == r:
				out.append(Vector2i(x, y))
	return out

func test_build_costs_gold_and_places_tower() -> void:
	var w := MazeUtil.world(1, 100)
	assert_eq(w.try_build(0, "single", Vector2i(20, 20)), "")
	assert_eq(w.gold_of(0), 100 - w.price_of("single"))
	assert_eq(w.gold_of(1), 100, "Gold ist je Spieler")
	var b := w.building_at(Vector2i(20, 20))
	assert_true(b != null and b.owner_id == 0)
	assert_true(w.map.is_solid(Vector2i(20, 20)))

func test_build_rejects_invalid_cells_items_and_players() -> void:
	var w := MazeUtil.world(1)
	assert_eq(w.try_build(0, "single", w.map.spawn), "invalid", "Zone")
	assert_eq(w.try_build(0, "single", w.map.goal), "invalid")
	assert_eq(w.try_build(0, "single", w.map.checkpoints[1]), "invalid")
	assert_eq(w.try_build(0, "single", Vector2i(-1, 3)), "invalid")
	assert_eq(w.try_build(0, "single", Vector2i(40, 3)), "invalid")
	assert_eq(w.try_build(0, "bogus", Vector2i(20, 20)), "invalid")
	assert_eq(w.try_build(9, "single", Vector2i(20, 20)), "invalid")
	assert_eq(w.try_build(-1, "single", Vector2i(20, 20)), "invalid")
	assert_eq(w.entities.size(), 1, "nur der Director")

func test_build_rejects_occupied_and_poor() -> void:
	var w := MazeUtil.world(1, 30)
	assert_eq(w.try_build(0, "single", Vector2i(20, 20)), "")
	assert_eq(w.try_build(1, "single", Vector2i(20, 20)), "occupied")
	assert_eq(w.try_build(0, "single", Vector2i(21, 20)), "gold", "10 Gold uebrig, Turm kostet 20")
	assert_eq(w.gold_of(0), 10)

func test_build_rejected_when_no_path_would_remain() -> void:
	var w := MazeUtil.world(1)
	var ring := _ring(w)
	assert_eq(ring.size(), 11)
	var rejected: Array[Vector2i] = []
	for c in ring:
		var gold := w.gold_of(0)
		var res := w.try_build(0, "single", c)
		if res == "":
			assert_true(w.map.path_exists(), "nach jedem Bau existiert ein Weg")
		else:
			assert_eq(res, "blocked")
			rejected.append(c)
			assert_eq(w.gold_of(0), gold, "keine Kosten bei Ablehnung")
			assert_true(w.building_at(c) == null)
			assert_true(not w.map.is_solid(c), "Hindernis zurueckgenommen")
	assert_eq(rejected.size(), 1, "4er-Nachbarschaft: die Ecke ist nicht noetig, genau eine Ringkachel schliesst den Spawn ein")
	assert_true(w.map.path_exists())

func test_rejected_build_emits_event_with_reason() -> void:
	var w := MazeUtil.world(1)
	w.submit(BuildCommand.make(0, 0, 0, "single", w.map.spawn))
	w.step()
	assert_eq(w.events.size(), 1)
	assert_eq(w.events[0]["type"], "build_rejected")
	assert_eq(w.events[0]["reason"], "invalid")

func test_blocking_is_decided_by_checkpoints_not_just_goal() -> void:
	# Checkpoint 2 komplett einschliessen: Ziel bleibt vom Spawn aus frei erreichbar, aber CP2 nicht.
	var w := MazeUtil.world(3)
	var cp: Vector2i = w.map.checkpoints[1]
	var r: int = w.map.zone_radius + 1
	var ring: Array[Vector2i] = []
	for y in range(cp.y - r, cp.y + r + 1):
		for x in range(cp.x - r, cp.x + r + 1):
			if maxi(absi(x - cp.x), absi(y - cp.y)) == r and w.map.in_bounds(Vector2i(x, y)):
				ring.append(Vector2i(x, y))
	var rejected := 0
	for c in ring:
		if w.try_build(0, "single", c) == "blocked":
			rejected += 1
	assert_true(rejected >= 1, "mindestens die letzte Ringkachel wird abgelehnt")
	assert_true(w.map.path_exists())

func test_build_rejected_when_enemy_stands_or_walks_there() -> void:
	var w := MazeUtil.world(1)
	var e := w.spawn_enemy(0, 100)
	assert_eq(w.try_build(0, "single", e.cur), "invalid" if w.map.is_zone(e.cur) else "enemy")
	# Gegner weiter ins freie Feld laufen lassen
	w.run(20 * 12)
	assert_true(e.alive)
	assert_eq(w.try_build(0, "single", e.cur), "enemy")
	assert_eq(w.try_build(0, "single", e.nxt), "enemy", "auch die Kachel, auf die er zuläuft")
	var other := Vector2i(e.cur.x + 3, e.cur.y + 3)
	if w.map.is_buildable(other) and other != e.cur and other != e.nxt:
		assert_true(w.try_build(0, "single", other) in ["", "blocked"])

func test_enemy_never_sealed_in() -> void:
	# Egal, wo gebaut wird: jeder lebende Gegner hat weiter einen Weg zu seinem Teilziel.
	var w := MazeUtil.world(4)
	for i in 6:
		w.spawn_enemy(0, 1000)
		w.run(10)
	var rng := RngStreams.new(77)
	for k in 300:
		w.try_build(0, "single", Vector2i(rng.range_int("t", 40), rng.range_int("t", 40)))
		w.run(2)
		for e in w.enemies:
			if e.alive:
				assert_true(w.map.field_at(e.leg, e.nxt) >= 0, "Gegner %d eingeschlossen" % e.id)
	assert_true(w.map.path_exists())

func test_sell_refunds_half_and_frees_cell() -> void:
	var w := MazeUtil.world(1, 100)
	w.try_build(0, "area", Vector2i(20, 20))   # 40 Gold
	assert_eq(w.gold_of(0), 60)
	assert_true(w.try_sell(0, Vector2i(20, 20)))
	assert_eq(w.gold_of(0), 80, "50 % von 40")
	assert_true(w.building_at(Vector2i(20, 20)) == null)
	assert_true(not w.map.is_solid(Vector2i(20, 20)))
	assert_eq(w.try_build(0, "single", Vector2i(20, 20)), "", "Kachel wieder frei")

func test_sell_only_own_tower_and_only_existing() -> void:
	var w := MazeUtil.world(1)
	w.try_build(0, "single", Vector2i(20, 20))
	assert_true(not w.try_sell(1, Vector2i(20, 20)), "fremder Turm")
	assert_true(not w.try_sell(0, Vector2i(21, 20)), "leere Kachel")
	assert_true(not w.try_sell(7, Vector2i(20, 20)))
	assert_true(w.building_at(Vector2i(20, 20)) != null)

func test_commands_roundtrip_and_apply_via_step() -> void:
	var w := MazeUtil.world(1, 100)
	var cmds := [BuildCommand.make(1, 0, 0, "stone", Vector2i(20, 20)), SellCommand.make(1, 5, 0, Vector2i(20, 20))]
	for c in cmds:
		var back := Command.from_dict(c.to_dict())
		assert_true(back != null and back.type_name() == c.type_name())
		w.submit(back)
	w.run(3)
	assert_true(w.building_at(Vector2i(20, 20)) != null)
	assert_eq(w.gold_of(1), 90, "Stein kostet 10")
	w.run(4)
	assert_true(w.building_at(Vector2i(20, 20)) == null)
	assert_eq(w.gold_of(1), 95, "50 % Erstattung")

func test_no_double_spend_in_one_tick() -> void:
	var w := MazeUtil.world(1, 10)
	w.submit(BuildCommand.make(0, 0, 0, "stone", Vector2i(20, 20)))
	w.submit(BuildCommand.make(0, 0, 1, "stone", Vector2i(21, 20)))
	w.step()
	assert_eq(w.gold_of(0), 0)
	assert_true(w.building_at(Vector2i(21, 20)) == null)

func test_fields_recomputed_only_on_change() -> void:
	var w := MazeUtil.world(1)
	var v := w.map.fields_version
	w.run(200)
	assert_eq(w.map.fields_version, v, "kein Turm geaendert => keine Neuberechnung")
	w.try_build(0, "single", Vector2i(20, 20))
	assert_eq(w.map.fields_version, v + 1)
	w.try_build(0, "single", w.map.spawn)   # abgelehnt
	assert_eq(w.map.fields_version, v + 1, "abgelehnter Bau rechnet nicht committed")
	w.try_sell(0, Vector2i(20, 20))
	assert_eq(w.map.fields_version, v + 2)

func test_towers_lengthen_the_path_and_enemies_reroute() -> void:
	var w := MazeUtil.world(1)
	var before := w.map.path_length()
	var e := w.spawn_enemy(0, 100000)
	w.run(60)
	# Querwand mit Luecke am Rand (y=30 liegt in keiner Zone; Checkpoint-Zonen werden uebersprungen)
	var placed := 0
	for x in range(0, 38):
		if w.try_build(0, "single", Vector2i(x, 30)) == "":
			placed += 1
	assert_true(placed > 20, "Wand gebaut: %d" % placed)
	assert_true(w.map.path_exists())
	assert_true(w.map.path_length() > before, "Labyrinth verlaengert den Weg: %d -> %d" % [before, w.map.path_length()])
	for c in w.map.path_cells():
		assert_true(not w.map.is_solid(c), "neuer Weg fuehrt nicht durch Tuerme")
	var lives := w.lives
	w.run(20 * (w.map.path_length() + 20))
	assert_true(not e.alive, "Gegner erreicht trotz Umweg das Ziel")
	assert_eq(w.lives, lives - 1)
