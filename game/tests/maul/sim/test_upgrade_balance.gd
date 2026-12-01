extends "res://tests/test_case.gd"
## Kosten-Balance der Upgrades (ADR-0023): Kennzahl "Effektwert je Gold" (tools/tower_value.gd). Regel: ein Upgrade bringt pro Gold
## nie mehr Effektwert als ein neuer Stufe-1-Turm desselben Typs (Neukauf-Referenz), und der Gesamtwert eines ausgebauten Turms
## ist pro Gold ebenfalls nicht besser. Neutrale Test-Tuerme (single/area/slow/poison) sind ausgenommen (nur Testdaten).

func test_upgrade_never_more_efficient_than_new_tower() -> void:
	var shop := MazeUtil.shop()
	var r := MazeUtil.game_rules()
	for f in r["factions"]:
		for id in f["pool"]:
			var ch := TowerValue.chains(shop, shop[id]["type"])
			assert_eq(ch.size(), 2, "%s: zwei Pfade" % id)
			for p in ch:
				var chain: Array = ch[p]
				assert_eq(chain.size(), 5, "%s %s: fuenf Stufen" % [id, p])
				var ref: float = TowerValue.effect_value(chain[0]) / float(chain[0]["cost"])
				var paid := 0
				var prev := 0.0
				for i in chain.size():
					var d: Dictionary = chain[i]
					var ev := TowerValue.effect_value(d)
					paid += int(d["cost"])
					if i > 0:
						var marginal := (ev - prev) / float(d["cost"])
						assert_true(marginal <= ref * 1.0, "%s %s Stufe %d: Upgrade effizienter als Neukauf (%.2f > %.2f)" % [id, p, i + 1, marginal, ref])
						assert_true(ev / float(paid) <= ref * 1.0, "%s %s Stufe %d: Gesamtwert je Gold ueber Neukauf" % [id, p, i + 1])
					prev = ev

func test_upgrades_are_not_traps() -> void:
	## Untergrenze: jedes Upgrade bringt mindestens 15 % des Neukauf-Wertes je Gold (sonst lohnt sich nie)
	var shop := MazeUtil.shop()
	var r := MazeUtil.game_rules()
	for f in r["factions"]:
		for id in f["pool"]:
			var ch := TowerValue.chains(shop, shop[id]["type"])
			for p in ch:
				var chain: Array = ch[p]
				var ref: float = TowerValue.effect_value(chain[0]) / float(chain[0]["cost"])
				for i in range(1, chain.size()):
					var gain := TowerValue.effect_value(chain[i]) - TowerValue.effect_value(chain[i - 1])
					assert_true(gain / float(chain[i]["cost"]) >= ref * 0.15, "%s %s Stufe %d: Upgrade lohnt kaum" % [id, p, i + 1])

func test_tier_three_is_not_a_cheap_double_firerate() -> void:
	var shop := MazeUtil.shop()
	var r := MazeUtil.game_rules()
	for f in r["factions"]:
		for id in f["pool"]:
			var t1: Dictionary = shop[id]
			for tier in range(2, 6):
				for p in ["a", "b"]:
					var d: Dictionary = shop.get("%s_%d" % [id, tier] if tier == 2 else "%s_%d%s" % [id, tier, p], {})
					assert_true(d["cooldown"] * 100 >= t1["cooldown"] * 50, "%s: Cooldown unter der Haelfte" % d["id"])
			# Stufe 3: Gesamtkosten mindestens das 3,3-fache des Kaufpreises
			assert_true(int(t1["cost"]) + int(shop[id + "_2"]["cost"]) + int(shop[id + "_3a"]["cost"]) >= 33 * int(t1["cost"]) / 10, id)
