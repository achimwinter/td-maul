extends "res://tests/test_case.gd"
## Oekonomie (PO-Wunsch): Kill-Gold waechst mit der Welle, Rundenbonus je Spieler, alles aus den Daten.

func test_kill_gold_grows_with_wave() -> void:
	var w := MazeUtil.world()
	var base: int = w.rules["enemy_types"][0]["gold"]
	assert_eq(w.kill_gold(base, 0), base)
	assert_true(w.kill_gold(base, 20) > w.kill_gold(base, 5))
	assert_true(w.kill_gold(base, 5) >= base)

func test_spawned_enemy_gold_depends_on_wave() -> void:
	var w := MazeUtil.world()
	w.director.wave = 1
	var e1 := w.spawn_enemy(0, 10)
	w.director.wave = 31
	var e2 := w.spawn_enemy(0, 10)
	assert_eq(e1.gold, w.rules["enemy_types"][0]["gold"])
	assert_true(e2.gold > e1.gold)

func test_kill_pays_scaled_gold_to_owner() -> void:
	var w := MazeUtil.world()
	w.director.wave = 21
	var e := w.spawn_enemy(0, 1)
	var before: int = w.golds[0]
	e.take_damage(w, 5, 0)
	assert_eq(w.golds[0] - before, e.gold)
	assert_true(e.gold > w.rules["enemy_types"][0]["gold"])

func test_round_bonus_scales_and_pays_roster() -> void:
	var w := MazeUtil.world()
	w.set_roster([0, 2])
	var b1 := w.round_bonus(1)
	assert_eq(b1, w.rules["economy"]["round_bonus_base"])
	assert_true(w.round_bonus(10) > b1)
	var g := w.golds.duplicate()
	w.pay_round_bonus(10)
	assert_eq(w.golds[0], g[0] + w.round_bonus(10))
	assert_eq(w.golds[2], g[2] + w.round_bonus(10))
	assert_eq(w.golds[1], g[1], "nicht im Roster: kein Bonus")

func test_round_bonus_paid_on_wave_cleared() -> void:
	var r := MazeUtil.rules()
	r["wave"]["first_build_ticks"] = 1
	r["start_gold"] = 0
	var w := SimWorld.new(3)
	w.setup(r, MazeUtil.shop())
	var seen := false
	for i in 20 * 60 * 10:
		w.step()
		for ev in w.events:
			if ev["type"] == "round_bonus":
				seen = true
				assert_eq(ev["gold"], w.round_bonus(1))
		if seen or w.is_over():
			break
	assert_true(seen, "Rundenbonus nach der ersten Welle")
	assert_true(w.golds[0] >= w.round_bonus(1))

func test_enemy_gold_in_snapshot_roundtrip() -> void:
	var w := MazeUtil.world(5)
	w.director.wave = 16
	var e := w.spawn_enemy(0, 10)
	var w2 := SimWorld.from_dict(w.to_dict(), w.rules, w.shop_defs)
	assert_true(w2 != null)
	assert_eq(w2.enemies[0].gold, e.gold)
	assert_eq(w2.state_hash(), w.state_hash())

func test_economy_data_validated() -> void:
	var r := MazeUtil.rules()
	r.erase("economy")
	assert_ne(SimWorld.data_error(r, MazeUtil.shop()), "")
	r = MazeUtil.rules()
	r["economy"]["round_bonus_base"] = -1
	assert_ne(SimWorld.data_error(r, MazeUtil.shop()), "")
