extends "res://tests/test_case.gd"
## Koop-Bauzonen (PO-Wunsch): im Koop baut jeder nur im eigenen Bereich, Solo ueberall; Bereiche decken die bebaubare
## Karte vollstaendig ab und lassen jedem Spieler genug Platz; Zuordnung seed-/rosterbasiert deterministisch.

func _world(seed_value: int, roster: Array, layout := "stripes") -> SimWorld:
	var r := MazeUtil.game_rules()
	r["wave"]["first_build_ticks"] = 10000000
	r["map"]["areas"]["layout"] = layout
	r["start_gold"] = 100000
	var w := SimWorld.new(seed_value)
	assert_true(w.setup(r, MazeUtil.shop()))
	w.set_roster(roster)
	return w

func _some_cell_of(w: SimWorld, p: int) -> Vector2i:
	for y in w.map.height:
		for x in w.map.width:
			var c := Vector2i(x, y)
			if w.map.area_owner(c) == p and w.can_build_at(c):
				return c
	return Vector2i(-1, -1)

func test_solo_builds_everywhere() -> void:
	var w := _world(1, [0])
	assert_true(not w.map.areas_active)
	for y in w.map.height:
		for x in w.map.width:
			assert_true(w.map.area_allows(0, Vector2i(x, y)))
	var c := Vector2i(12, 12)
	if w.can_build_at(c):
		assert_eq(w.preview_build(0, "stone", c, true), "")

func test_default_setup_roster_has_no_areas() -> void:
	var w := MazeUtil.world(1)
	assert_true(not w.map.areas_active, "ohne set_roster keine Zonen (Altverhalten, Tests)")

func test_coop_rejects_foreign_area_with_reason() -> void:
	for n in [2, 3, 4]:
		var roster: Array = range(n)
		var w := _world(5, roster)
		assert_true(w.map.areas_active)
		for p in roster:
			var own := _some_cell_of(w, p)
			assert_true(own.x >= 0, "n=%d Spieler %d hat bebaubare Kachel" % [n, p])
			assert_eq(w.preview_build(p, "stone", own, true), "", "eigener Bereich")
			for q in roster:
				if q != p:
					assert_eq(w.preview_build(q, "stone", own, true), "area", "n=%d Spieler %d in Bereich von %d" % [n, q, p])
					assert_eq(w.try_build(q, "stone", own), "area")
		assert_eq(w.buildings.size(), 0)

func test_player_outside_roster_cannot_build() -> void:
	var w := _world(2, [0, 1])
	var c := _some_cell_of(w, 0)
	assert_eq(w.preview_build(3, "stone", c, true), "area")

func test_build_command_in_foreign_area_rejected() -> void:
	var w := _world(3, [0, 1])
	var c := _some_cell_of(w, 0)
	w.submit(BuildCommand.make(1, 0, 0, "stone", c))
	w.submit(BuildCommand.make(0, 0, 0, "stone", c))
	w.step()
	assert_eq(w.buildings.size(), 1)
	assert_eq(w.buildings[0].owner_id, 0)
	var rejected := false
	for ev in w.events:
		if ev["type"] == "build_rejected" and ev["player"] == 1 and ev["reason"] == "area":
			rejected = true
	assert_true(rejected)

func test_sell_and_upgrade_only_in_own_area() -> void:
	var w := _world(4, [0, 1])
	var c := _some_cell_of(w, 0)
	assert_eq(w.try_build(0, "stone", c), "")
	assert_true(not w.try_sell(1, c), "fremder Turm/Bereich")
	var c2 := Vector2i(-1, -1)
	for y in w.map.height:
		for x in w.map.width:
			if c2.x < 0 and w.map.area_owner(Vector2i(x, y)) == 1 and w.can_build_at(Vector2i(x, y)):
				c2 = Vector2i(x, y)
	assert_eq(w.try_upgrade(1, c), "invalid", "fremder Turm")
	assert_true(w.try_sell(0, c))
	# Manipulation: Turm von Spieler 0 steht im Bereich von Spieler 1 (z.B. aus einem alten Zustand) => Upgrade/Verkauf abgelehnt
	w.golds[0] = 100000
	w.place_building(w.shop_defs["single"], c2, 0)
	assert_eq(w.preview_upgrade(0, c2), "area")
	assert_eq(w.try_upgrade(0, c2), "area")
	assert_true(not w.try_sell(0, c2))

func test_areas_partition_buildable_cells_and_leave_room() -> void:
	for layout in ["stripes", "quadrants"]:
		for n in [2, 3, 4]:
			for s in [1, 7, 23]:
				var w := _world(s, range(n), layout)
				var counts := {}
				for y in w.map.height:
					for x in w.map.width:
						var c := Vector2i(x, y)
						var o := w.map.area_owner(c)
						assert_true(o >= 0 and o < n, "jede Kachel hat genau einen Besitzer (%s n=%d)" % [layout, n])
						if not w.map.is_zone(c) and not w.map.is_rock(c):
							counts[o] = int(counts.get(o, 0)) + 1
				for p in n:
					assert_true(int(counts.get(p, 0)) >= w.rules["map"]["areas"]["min_cells"], "%s n=%d s=%d Spieler %d: %d" % [layout, n, s, p, counts.get(p, 0)])
				assert_true(w.map.path_exists())

func test_areas_do_not_make_path_unbuildable_every_player_can_reach_path() -> void:
	# Jeder Spieler hat mindestens eine bebaubare Kachel direkt neben dem Gegnerweg (Wege duerfen nicht ausserhalb aller Bereiche liegen)
	for n in [2, 3, 4]:
		for s in [3, 9]:
			var w := _world(s, range(n))
			var path := w.map.path_cells()
			for p in n:
				var found := false
				for c in path:
					for d in Pathing.DIRS:
						var nb: Vector2i = c + d
						if w.map.area_owner(nb) == p and w.can_build_at(nb):
							found = true
				assert_true(found, "n=%d s=%d: Spieler %d erreicht den Weg" % [n, s, p])

func test_assignment_deterministic_and_seed_dependent() -> void:
	var a := _world(11, [0, 1, 2])
	var b := _world(11, [0, 1, 2])
	for y in a.map.height:
		for x in a.map.width:
			assert_eq(a.map.area_owner(Vector2i(x, y)), b.map.area_owner(Vector2i(x, y)))
	var firsts := {}
	for s in 20:
		firsts[_world(s, [0, 1, 2]).map.area_owner(Vector2i(0, 12))] = true
	assert_true(firsts.size() >= 2, "Zuordnung haengt vom Seed ab")

func test_snapshot_restores_areas() -> void:
	var w := _world(8, [0, 1, 2])
	w.try_build(0, "stone", _some_cell_of(w, 0))
	var w2 := SimWorld.from_dict(w.to_dict(), w.rules, w.shop_defs)
	assert_true(w2 != null)
	assert_true(w2.map.areas_active)
	for y in w.map.height:
		for x in w.map.width:
			assert_eq(w2.map.area_owner(Vector2i(x, y)), w.map.area_owner(Vector2i(x, y)))
	assert_eq(w2.state_hash(), w.state_hash())

func test_too_small_areas_fall_back_to_no_zones() -> void:
	var r := MazeUtil.game_rules()
	r["map"]["areas"]["min_cells"] = 100000
	var w := SimWorld.new(1)
	assert_true(w.setup(r, MazeUtil.shop()))
	w.set_roster([0, 1, 2, 3])
	assert_true(not w.map.areas_active, "kein Spieler ohne Platz: lieber keine Zonen")

func test_area_data_validated() -> void:
	var r := MazeUtil.game_rules()
	r["map"]["areas"]["layout"] = "diagonal"
	assert_ne(SimWorld.data_error(r, MazeUtil.shop()), "")
	r = MazeUtil.game_rules()
	r["map"]["areas"].erase("min_cells")
	assert_ne(SimWorld.data_error(r, MazeUtil.shop()), "")

func test_reason_text_translated() -> void:
	assert_ne(BuildPreview.reason_text("area"), "")

func test_setup_assigns_areas_like_snapshot_restore() -> void:
	var r := MazeUtil.game_rules()
	var w := SimWorld.new(9)
	assert_true(w.setup(r, MazeUtil.shop()))   # kein set_roster: Roster = alle Slots
	assert_eq(w.map.areas_active, int(r["players"]) >= 2, "setup() setzt Zonen wie set_roster")
	var w2 := SimWorld.from_dict(w.to_dict(), w.rules, w.shop_defs)
	assert_true(w2 != null)
	assert_eq(w2.map.areas_hash(), w.map.areas_hash(), "identische Zonen")
	assert_eq(w2.state_hash(), w.state_hash())
	for y in w.map.height:
		for x in w.map.width:
			assert_eq(w2.map.area_owner(Vector2i(x, y)), w.map.area_owner(Vector2i(x, y)))

func test_areas_are_part_of_state_hash() -> void:
	var a := _world(5, [0, 1])
	var b := _world(5, [0, 1])
	assert_eq(a.state_hash(), b.state_hash())
	var h0 := b.state_hash()
	var o: Array[int] = [0, 1]
	if b.map.area_owner(Vector2i(0, 0)) == 0:
		o = [1, 0]
	b.map.assign_areas("stripes", o)   # abweichende Zuordnung
	assert_ne(b.map.areas_hash(), a.map.areas_hash())
	assert_ne(b.state_hash(), h0, "abweichende Zonen => Hash-Abweichung")
	var c := _world(5, [0, 1, 2])
	assert_ne(c.map.areas_hash(), a.map.areas_hash(), "anderes Roster => andere Zonen")

func test_snapshot_requires_roster() -> void:
	var w := _world(5, [0, 1])
	var d := w.to_dict()
	d.erase("roster")
	assert_eq(SimWorld.from_dict(d, w.rules, w.shop_defs), null)
	d = w.to_dict()
	d["roster"] = [0, 0]
	assert_eq(SimWorld.from_dict(d, w.rules, w.shop_defs), null, "doppelter Spieler")
