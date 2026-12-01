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
		if d["tier"] == 5 and d["faction"] != "":
			var d1: Dictionary = shop[d["type"]]
			# Stufe 5 hat mindestens einen Effekt mehr/staerker als Stufe 1 und eine schnellere Schussfolge
			var extra := 0
			for k in ["slow_permille", "poison_dmg", "armor_pierce_permille", "air_bonus_permille", "execute_below_permille", "chain", "kill_bonus"]:
				if int(d.get(k, 0)) > int(d1.get(k, 0)):
					extra += 1
			assert_true(extra >= 1, "%s: keine neuen/staerkeren Effekte" % id)
			assert_true(d["cooldown"] < d1["cooldown"], "%s: Schussfolge steigt" % id)

func test_tier_look_changes_with_tier() -> void:
	var shop := Registry.load_dir("res://data/maul/shop")
	assert_true(TowerLook.tier_scale(2) > TowerLook.tier_scale(1) and TowerLook.tier_scale(3) > TowerLook.tier_scale(2))
	assert_ne(TowerLook.tier_tint(shop["elves_ranger"], 1), TowerLook.tier_tint(shop["elves_ranger"], 3))

func test_targets_short_and_air_note_for_upgrades() -> void:
	TranslationServer.set_locale("de")
	var shop := Registry.load_dir("res://data/maul/shop")
	assert_eq(ItemInfo.targets_short("both"), "Boden + Luft")
	assert_eq(ItemInfo.targets_short("ground"), "Nur Boden")
	# Pfad B des Prismas erweitert die Zielart ab Stufe 3, Pfad A nicht
	assert_eq(ItemInfo.air_change_note(shop["elves_prism_2"], shop["elves_prism_3b"]), "Stufe 3 Pfad B: greift jetzt auch Luft an")
	assert_eq(ItemInfo.air_change_note(shop["elves_prism_2"], shop["elves_prism_3a"]), "")
	assert_eq(ItemInfo.air_change_note(shop["elves_starfall_3b"], shop["elves_starfall_4b"]), "Stufe 4 Pfad B: greift jetzt auch Luft an")
	assert_eq(ItemInfo.air_change_note(shop["elves_ranger"], shop["elves_ranger_2"]), "", "schon Luftturm: kein Hinweis")
	assert_true(ItemInfo.upgrade_diff(shop["elves_prism_2"], shop["elves_prism_3b"]).contains("Nur Boden → Boden + Luft"))
	TranslationServer.set_locale("en")
	assert_true(ItemInfo.air_change_note(shop["elves_prism_2"], shop["elves_prism_3b"]).contains("now also attacks air"))
	assert_eq(ItemInfo.targets_short("ground"), "Ground only")
	TranslationServer.set_locale("de")

func test_shop_tooltip_shows_target_kind_and_path_overview() -> void:
	TranslationServer.set_locale("de")
	var w := MazeUtil.world()
	var shop: Dictionary = w.shop_defs
	var tip := ItemInfo.shop_tooltip("Prisma", shop["elves_prism"], 45, 4, [], ItemInfo.path_overview(w, "elves_prism"))
	assert_true(tip.contains("Prisma · Nur Boden"), tip)
	assert_true(tip.contains("Pfad B") and tip.contains("ab Stufe 3 auch Luft"), tip)
	assert_true(tip.contains("Pfad A") and tip.contains("Nur Boden"), tip)
	var tip2 := ItemInfo.shop_tooltip("Jaeger", shop["elves_ranger"], 20, 1, [], ItemInfo.path_overview(w, "elves_ranger"))
	assert_true(tip2.contains("Jaeger · Boden + Luft"), tip2)
	assert_eq(ItemInfo.path_overview(w, "single"), "", "neutraler Turm ohne Pfade")
	assert_eq(ItemInfo.path_overview(w, "stone"), "")

func test_upgrade_button_text_mentions_air_change() -> void:
	TranslationServer.set_locale("de")
	var w := MazeUtil.world(2, 100000)
	w.set_factions([0], ["elves"])
	var c := Vector2i(20, 20)
	w.try_build(0, "elves_prism", c)
	w.try_upgrade(0, c)
	var opts: Array = HudModel.selection(w, w.building_at(c), 0)["options"]
	assert_true(not String(opts[0]["text"]).contains("Luft"), opts[0]["text"])
	assert_true(String(opts[1]["text"]).contains("Stufe 3 Pfad B: greift jetzt auch Luft an"), opts[1]["text"])
	assert_true(String(opts[1]["tip"]).contains("Ziele: Boden + Luft"), opts[1]["tip"])
	assert_true(String(opts[0]["tip"]).contains("Ziele: nur Boden"), opts[0]["tip"])

func test_building_stats_show_target_and_path() -> void:
	TranslationServer.set_locale("de")
	var w := MazeUtil.world(2, 100000)
	w.set_factions([0], ["elves"])
	var c := Vector2i(20, 20)
	w.try_build(0, "elves_prism", c)
	w.try_upgrade(0, c)
	w.try_upgrade(0, c, "b")
	var s := ItemInfo.building_stats(w.building_at(c))
	assert_true(s.contains("Boden + Luft") and s.contains("Stufe 3 · Pfad B"), s)

func test_air_icon_geometry_and_texture() -> void:
	assert_eq(AirIcon.polys(Vector2(10, 10), 5.0).size(), 4)
	var tex := AirIcon.texture()
	assert_eq(tex.get_width(), 24)
	var img := tex.get_image()
	var opaque := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				opaque += 1
	assert_true(opaque > 60 and opaque < 400, "Symbol gezeichnet: %d Pixel" % opaque)
	assert_true(AirIcon.texture() == tex, "Textur geteilt")
