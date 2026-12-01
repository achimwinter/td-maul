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

func test_upgrade_diff_and_shop_upgrade_prices() -> void:
	var shop := Registry.load_dir("res://data/maul/shop")
	var diff := ItemInfo.upgrade_diff(shop["elves_ranger"], shop["elves_ranger_2"])
	assert_true(diff.contains("→"), diff)
	assert_true(diff.contains("Cooldown"), "Feuerrate wird gezeigt")
	var tip := ItemInfo.shop_tooltip("X", shop["elves_ranger"], 20, 1, [50, 160])
	assert_true(tip.contains("50 / 160"), tip)
	assert_true(tip.contains("Boden + Luft"), "Zielart deutlich")
	assert_true(ItemInfo.stat_line(shop["orcs_axe"]).contains("nur Boden"))

func test_every_faction_tower_has_visible_tier_progression() -> void:
	var shop := Registry.load_dir("res://data/maul/shop")
	for id in shop:
		var d: Dictionary = shop[id]
		if d["tier"] == 3 and d["faction"] != "":
			var d2: Dictionary = shop[d["type"] + "_2"]
			var d1: Dictionary = shop[d["type"]]
			# Stufe 3 hat mindestens einen Effekt mehr als Stufe 1 (neue Datenfelder > 0) und eine schnellere Schussfolge
			var extra := 0
			for k in ["slow_permille", "poison_dmg", "armor_pierce_permille", "air_bonus_permille", "execute_below_permille", "chain", "kill_bonus"]:
				if int(d.get(k, 0)) > int(d1.get(k, 0)):
					extra += 1
			assert_true(extra >= 1 or d["mode"] == "single" and int(d.get("armor_pierce_permille", 0)) > int(d1.get("armor_pierce_permille", 0)), "%s: keine neuen/staerkeren Effekte" % id)
			assert_true(d["cooldown"] < d2["cooldown"] and d2["cooldown"] < d1["cooldown"], "%s: Schussfolge steigt je Stufe" % id)

func test_tier_look_changes_with_tier() -> void:
	var shop := Registry.load_dir("res://data/maul/shop")
	assert_true(TowerLook.tier_scale(2) > TowerLook.tier_scale(1) and TowerLook.tier_scale(3) > TowerLook.tier_scale(2))
	assert_ne(TowerLook.tier_tint(shop["elves_ranger"], 1), TowerLook.tier_tint(shop["elves_ranger"], 3))
