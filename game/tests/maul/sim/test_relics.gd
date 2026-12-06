extends "res://tests/test_case.gd"
## Relikte (CORE_IDEA): Angebot nach jeder 10. Welle, Wahl per Command, teamweite Wirkung, Snapshot/Hash.

func _offered() -> SimWorld:
	var w := MazeUtil.world(3)
	w.director.wave = 10
	w.offer_relics(10)
	return w

func test_offer_only_on_every_tenth_wave() -> void:
	var w := MazeUtil.world(3)
	w.offer_relics(9)
	assert_eq(w.relic_offer.size(), 0)
	w.offer_relics(10)
	assert_eq(w.relic_offer.size(), 3)
	assert_eq(w.relic_offer.size(), Array(w.relic_offer).filter(func(x): return w.relic_def(x).size() > 0).size())

func test_pick_applies_and_clears_offer() -> void:
	var w := _offered()
	var id := w.relic_offer[1]
	w.submit(RelicCommand.make(0, w.tick, 1, 1))
	w.step()
	assert_eq(w.relics, [id] as Array[String])
	assert_eq(w.relic_offer.size(), 0)

func test_invalid_pick_ignored() -> void:
	var w := _offered()
	w.set_roster([0])
	w.submit(RelicCommand.make(1, w.tick, 1, 0))   # nicht im Roster
	w.submit(RelicCommand.make(0, w.tick, 2, 7))   # Index ausserhalb
	w.step()
	assert_eq(w.relics.size(), 0)
	assert_eq(w.relic_offer.size(), 3)

func test_effects() -> void:
	var w := MazeUtil.world(3)
	w.relics = ["gold_hoard", "war_drums"] as Array[String]
	assert_eq(w.relic_permille("gold"), 1250)
	assert_eq(w.relic_permille("damage"), 1250)
	assert_eq(w.relic_permille("range"), 1000)
	var l := w.lives
	w.relic_offer = ["heart_stone"] as Array[String]
	w.try_pick_relic(0, 0)
	assert_eq(w.lives, l + 10)

func test_no_duplicates_in_later_offers() -> void:
	var w := MazeUtil.world(3)
	for pick in 2:
		w.offer_relics(10)
		w.try_pick_relic(0, 0)
	var seen := {}
	for r in w.relics:
		assert_true(not seen.has(r), "kein Relikt doppelt")
		seen[r] = true

func test_snapshot_and_determinism() -> void:
	var a := _offered()
	var b := _offered()
	assert_eq(a.state_hash(), b.state_hash())
	a.try_pick_relic(0, 0)
	a.offer_relics(20)
	var r := MazeUtil.rules()
	r["wave"]["first_build_ticks"] = 10000000
	r["start_gold"] = 100000
	var c := SimWorld.from_dict(a.to_dict(), r, MazeUtil.shop())
	assert_true(c != null)
	assert_eq(c.relics, a.relics)
	assert_eq(c.relic_offer, a.relic_offer)
	assert_eq(c.state_hash(), a.state_hash())
	assert_true(a.state_hash() != b.state_hash())

func test_wire_roundtrip() -> void:
	var c := Command.from_dict(RelicCommand.make(0, 5, 1, 2).to_dict())
	assert_true(c is RelicCommand)
	assert_eq((c as RelicCommand).index, 2)
