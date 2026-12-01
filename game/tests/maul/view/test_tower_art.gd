extends "res://tests/test_case.gd"
## Turmoptik (Issue #73): jeder Turm hat ein eigenes Sprite je Stufe, die 16 Basisdesigns (4 Fraktionen x 4 Typen) sind
## paarweise verschieden, ebenso ihre Stufen; Mapping (Sprite, Kopf, Projektil, Treffer) kommt aus den Turmdaten.

const FACTIONS := ["elves", "humans", "orcs", "undead"]
const ATLAS := "res://assets/sprites/world.png"

var _shop: Dictionary = MazeUtil.shop()
var _atlas: Image

func _pixels(name: String) -> String:
	if _atlas == null:
		_atlas = Image.load_from_file(ATLAS)
	var r := Art.region(name)
	return _atlas.get_region(Rect2i(int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y))).get_data().hex_encode()

func _faction_defs() -> Array:
	var out := []
	for id in _shop:
		if _shop[id].get("faction", "") != "":
			out.append(_shop[id])
	return out

func test_every_faction_tower_file_has_existing_sprites() -> void:
	var n := 0
	for d in _faction_defs():
		n += 1
		var base := TowerLook.sprite_base(d)
		assert_true(Art.has("building/%s/%d" % [base, TowerLook.tier_index(int(d["tier"]))]), "%s: Sprite %s" % [d["id"], base])
		var head := TowerLook.head_sprite(d)
		assert_true(["aim", "orb", "none"].has(TowerLook.head_mode(d)), d["id"])
		if TowerLook.head_mode(d) != "none":
			assert_true(head != "" and Art.has("head/%s/%d" % [head, TowerLook.tier_index(int(d["tier"]))]), "%s: Kopf %s" % [d["id"], head])
		if TowerLook.projectile(d) != "":
			assert_true(Art.has("fx/proj/" + TowerLook.projectile(d)), "%s: Projektil" % d["id"])
		assert_true(ParticleFx.KINDS.has(TowerLook.hit_kind(d)), "%s: Treffer-Partikel" % d["id"])
	assert_eq(n, 16 * 14, "16 Basisdesigns x 14 Definitionen (Stufe 1, 2, 3-8 je Pfad A/B)")

func test_sixteen_base_designs_are_pairwise_different() -> void:
	var seen := {}
	for d in _faction_defs():
		if int(d["tier"]) != 1:
			continue
		var base := TowerLook.sprite_base(d)
		var px := _pixels("building/%s/0" % base)
		assert_true(not seen.has(px), "%s gleicht %s" % [d["id"], seen.get(px, "")])
		seen[px] = d["id"]
	assert_eq(seen.size(), 16)

func test_tiers_of_each_design_look_different() -> void:
	for d in _faction_defs():
		if int(d["tier"]) != 1:
			continue
		var base := TowerLook.sprite_base(d)
		var a := _pixels("building/%s/0" % base)
		var b := _pixels("building/%s/1" % base)
		var c := _pixels("building/%s/2" % base)
		assert_true(a != b and b != c and a != c, "%s: Stufen unterscheidbar" % base)
		if TowerLook.head_mode(d) != "none":
			var h := TowerLook.head_sprite(d)
			assert_true(_pixels("head/%s/0" % h) != _pixels("head/%s/2" % h), "%s: Kopf Stufe 1 vs 3" % h)

func test_heads_and_projectiles_are_distinct() -> void:
	var heads := {}
	var projs := {}
	for d in _faction_defs():
		var h := TowerLook.head_sprite(d)
		if h != "" and TowerLook.head_mode(d) != "none":
			heads[_pixels("head/%s/0" % h)] = h
		if TowerLook.projectile(d) != "":
			projs[_pixels("fx/proj/" + TowerLook.projectile(d))] = TowerLook.projectile(d)
	assert_eq(heads.size(), 15, "15 Koepfe (Soeldnerlager ohne Kopf)")
	assert_true(projs.size() >= 5, "Projektilstile: Pfeil, Bolzen, Axt, Seelenfeuer, Stein")

func test_mapping_lives_in_data_not_in_view() -> void:
	for d in _faction_defs():
		assert_eq(d["look_art"], d["type"], "Sprite-Name = Turmtyp (Daten)")
		assert_eq(TowerLook.body_mod(d), Color.WHITE, "eigene Farbwelt wird nicht getoent")
