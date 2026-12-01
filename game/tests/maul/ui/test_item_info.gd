extends "res://tests/test_case.gd"
## Anzeige-Texte aus den Daten (ItemInfo): Werte muessen aus den Shop-Definitionen kommen.

func test_tower_texts_from_data() -> void:
	var shop := Registry.load_dir("res://data/maul/shop")
	var single: Dictionary = shop["single"]
	var line := ItemInfo.stat_line(single)
	assert_true(line.contains("%d" % int(single["damage"])), line)
	assert_true(line.contains("%.1f" % Fx.to_float(int(single["range"]))), line)
	assert_true(line.contains("%.2f" % (float(single["cooldown"]) / SimWorld.TICKS_PER_SECOND)), line)
	var area: Dictionary = shop["area"]
	assert_true(ItemInfo.stat_line(area).contains("%.1f" % Fx.to_float(int(area["radius"]))))
	assert_ne(ItemInfo.role_text(single), ItemInfo.role_text(area))

func test_tooltip_contains_name_hotkey_and_price() -> void:
	var shop := Registry.load_dir("res://data/maul/shop")
	var tip := ItemInfo.shop_tooltip("Einzelturm", shop["single"], 33, 1)
	assert_true(tip.contains("33") and tip.contains("[1]") and tip.contains("Einzelturm"), tip)

func test_every_shop_item_has_description() -> void:
	var shop := Registry.load_dir("res://data/maul/shop")
	for id in shop:
		assert_true(ItemInfo.role_text(shop[id]) != "", id)
		assert_true(ItemInfo.stat_line(shop[id]) != "" or shop[id]["mode"] == "stone", id)

func test_target_kind_shown_in_tooltip_and_stats() -> void:
	var shop := Registry.load_dir("res://data/maul/shop")
	assert_ne(ItemInfo.targets_text("both"), ItemInfo.targets_text("ground"))
	assert_true(ItemInfo.stat_line(shop["single"]).contains(ItemInfo.targets_text("both")))
	assert_true(ItemInfo.stat_line(shop["area"]).contains(ItemInfo.targets_text("ground")))
	var w := MazeUtil.world()
	w.try_build(0, "stone", Vector2i(20, 20))
	var t := Tower.new(shop["single"], Vector2i(21, 20), 0)
	assert_true(ItemInfo.building_stats(t).contains(ItemInfo.targets_text("both")))
