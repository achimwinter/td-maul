extends "res://tests/test_case.gd"
## Reine Logik der View: Weg-Autotiling-Maske (muss zu tools/art/gen_terrain.py passen: N=1, O=2, S=4, W=8)
## und Upgrade-Stufe -> Optik-Tier.

func _map() -> RogueMapDef:
	var m := RogueMapDef.new()
	m.width = 10
	m.height = 10
	m.base = Vector2i(5, 8)
	# Straße: (5,2) -> (5,3) -> (6,3) -> (6,4) ... ; zusätzlich Randkachel (0,5) und Kachel (5,7) vor der Basis
	for c in [Vector2i(5, 2), Vector2i(5, 3), Vector2i(6, 3), Vector2i(6, 4), Vector2i(0, 5), Vector2i(5, 7)]:
		m._road_cells[c] = 0
	return m

func test_road_mask_straight_and_corner() -> void:
	var tv := RogueTerrainView.new()
	var m := _map()
	assert_eq(tv.road_mask(m, Vector2i(5, 2)), 4)       # nur S (Nachbar (5,3))
	assert_eq(tv.road_mask(m, Vector2i(5, 3)), 1 | 2)   # N und O
	assert_eq(tv.road_mask(m, Vector2i(6, 3)), 8 | 4)   # W und S
	assert_eq(tv.road_mask(m, Vector2i(6, 4)), 1)       # nur N
	tv.free()

func test_road_mask_base_and_map_edge() -> void:
	var tv := RogueTerrainView.new()
	var m := _map()
	assert_eq(tv.road_mask(m, Vector2i(5, 7)), 4)       # Basis (5,8) zählt als Weg -> S
	assert_eq(tv.road_mask(m, Vector2i(0, 5)), 8)       # Kartenrand links zählt als Verbindung -> W
	tv.free()

func test_art_tier_boundaries() -> void:
	assert_eq(Art.tier(0), 0)
	assert_eq(Art.tier(1), 1)
	assert_eq(Art.tier(2), 1)
	assert_eq(Art.tier(3), 2)
	assert_eq(Art.tier(5), 2)
	assert_eq(Art.tier(6), 3)
	assert_eq(Art.tier(40), 3)

func test_atlas_has_all_building_tiers_and_icons() -> void:
	for id in ["single", "area", "gold_gen", "exp_gen"]:
		for t in 4:
			assert_true(Art.has("building/%s/%d" % [id, t]), "%s/%d" % [id, t])
	for n in ["gold", "exp", "heart", "wave", "pause", "speed1", "speed2", "speed3"]:
		assert_true(Art.has("icon/" + n), n)
