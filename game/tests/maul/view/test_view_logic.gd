extends "res://tests/test_case.gd"
## Reine Logik der View: Zonen-Autotiling-Maske (muss zu tools/art/gen_terrain.py passen: N=1, O=2, S=4, W=8)
## und Upgrade-Stufe -> Optik-Tier.

func _map() -> MapDef:
	return MapDef.generate(RngStreams.new(1), MazeUtil.rules()["map"])

func test_zone_mask_straight_and_corner() -> void:
	var tv := TerrainView.new()
	var m := _map()   # Spawn (2,2), Zone-Radius 2 => Zone x/y 0..4
	assert_eq(tv.road_mask(m, Vector2i(3, 3)), 15)      # innen: alle Nachbarn Zone
	assert_eq(tv.road_mask(m, Vector2i(4, 2)), 1 | 4 | 8)   # O ist Wiese
	assert_eq(tv.road_mask(m, Vector2i(2, 4)), 1 | 2 | 8)   # S ist Wiese
	tv.free()

func test_zone_mask_map_edge() -> void:
	var tv := TerrainView.new()
	var m := _map()
	assert_eq(tv.road_mask(m, Vector2i(0, 0)), 15)      # Kartenrand zaehlt als Verbindung (N, W), Nachbarn O, S Zone
	assert_eq(tv.road_mask(m, Vector2i(0, 4)), 1 | 2 | 8)   # W Rand; S (0,5) Wiese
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
	for id in ["single", "area"]:
		for t in 4:
			assert_true(Art.has("building/%s/%d" % [id, t]), "%s/%d" % [id, t])
	for n in ["gold", "exp", "heart", "wave", "pause", "speed1", "speed2", "speed3"]:
		assert_true(Art.has("icon/" + n), n)
