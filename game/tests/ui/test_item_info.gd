extends "res://tests/test_case.gd"
## Anzeige-Texte aus den Daten (ItemInfo): Werte muessen aus den Shop-Definitionen kommen.

func test_tower_texts_from_data() -> void:
	var shop := Registry.load_dir("res://data/shop")
	var single: Dictionary = shop["single"]
	var line := ItemInfo.stat_line(single)
	assert_true(line.contains("%d" % int(single["damage"])), line)
	assert_true(line.contains("%.1f" % Fx.to_float(int(single["range"]))), line)
	assert_true(line.contains("%.2f" % (float(single["cooldown"]) / SimWorld.TICKS_PER_SECOND)), line)
	var area: Dictionary = shop["area"]
	assert_true(ItemInfo.stat_line(area).contains("%.1f" % Fx.to_float(int(area["radius"]))))
	assert_ne(ItemInfo.role_text(single), ItemInfo.role_text(area))

func test_utility_texts_and_tooltip() -> void:
	var shop := Registry.load_dir("res://data/shop")
	var gold: Dictionary = shop["gold_gen"]
	assert_true(ItemInfo.stat_line(gold).contains("+%d" % int(gold["amount"])))
	assert_ne(ItemInfo.role_text(gold), ItemInfo.role_text(shop["exp_gen"]))
	var tip := ItemInfo.shop_tooltip("Goldmine", gold, 33, 3)
	assert_true(tip.contains("33") and tip.contains("[3]") and tip.contains("Goldmine"), tip)

func test_every_shop_item_has_description() -> void:
	var shop := Registry.load_dir("res://data/shop")
	for id in shop:
		assert_true(ItemInfo.role_text(shop[id]) != "", id)
		assert_true(ItemInfo.stat_line(shop[id]) != "", id)
