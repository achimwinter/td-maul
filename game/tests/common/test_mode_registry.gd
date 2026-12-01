extends "res://tests/test_case.gd"
## GameMode/ModeRegistry/SimBase (ADR-0019, Migration PR 3).

func test_registry_has_unique_ids_and_default() -> void:
	var ids := ModeRegistry.ids()
	assert_true(ids.has("maul"))
	var seen := {}
	for i in ids:
		assert_true(not (seen.has(i)), "doppelte Modus-ID %s" % i)
		seen[i] = true
		assert_eq(ModeRegistry.get_mode(i).id, i)
	assert_eq(ModeRegistry.default_mode().id, "maul")
	assert_eq(ModeRegistry.get_mode("gibt_es_nicht"), null)
	assert_true(not (ModeRegistry.has_mode("")))

func test_maul_mode_data_and_world() -> void:
	var m := ModeRegistry.get_mode("maul")
	var rules := m.load_rules()
	var shop := m.load_shop()
	assert_true(not (rules.is_empty()))
	assert_true(not (shop.is_empty()))
	assert_eq(m.data_error(rules, shop), "")
	for k in m.rules_required_keys():
		assert_true(rules.has(k), "Pflichtschluessel %s" % k)
	assert_true(m.content_hash(rules, shop) != SimWorld.content_hash_of(rules, shop), "Modus+Commands fliessen in den Hash ein")
	assert_eq(m.content_hash(rules, shop), m.content_hash(rules.duplicate(true), shop))
	var w := m.create_world(5)
	assert_true(w is SimBase)
	assert_true(w.setup(rules.duplicate(true), shop))
	w.set_roster([0])
	for i in 40:
		w.step()
	assert_eq(w.tick, 40)
	assert_true(not (w.is_lost()))
	var h := w.state_hash()
	var w2 := m.world_from_dict(w.to_dict(), rules.duplicate(true), shop)
	assert_true(w2 != null)
	assert_eq(w2.state_hash(), h)
	assert_eq(w2.tick, 40)

func test_mode_via_interface_matches_direct_world() -> void:
	var m := ModeRegistry.default_mode()
	var rules := m.load_rules()
	var shop := m.load_shop()
	var a := m.create_world(11)
	var b := SimWorld.new(11)
	assert_true(a.setup(rules.duplicate(true), shop))
	assert_true(b.setup(rules.duplicate(true), shop))
	for i in 100:
		a.step()
		b.step()
	assert_eq(a.state_hash(), b.state_hash())

func test_register_commands_isolates_registry() -> void:
	var m := ModeRegistry.default_mode()
	Command._registry["fremd"] = BuildCommand   # Rest eines anderen Modus/Tests
	m.register_commands()
	assert_true(not (Command._registry.has("fremd")))
	var names := []
	for t in Command._registry:
		names.append(t)
	names.sort()
	var want := []
	for s in m.command_catalog():
		want.append(s.new().type_name())
	want.sort()
	assert_eq(names, want)

func test_no_duplicate_class_names() -> void:
	var seen := {}
	for root in ["res://scripts", "res://tools", "res://tests"]:
		_scan(root, seen)

func _scan(dir_path: String, seen: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for f in dir.get_files():
		if f.ends_with(".gd"):
			var p := dir_path.path_join(f)
			for line in FileAccess.get_file_as_string(p).split("\n"):
				if line.begins_with("class_name "):
					var n := line.substr(11).strip_edges().split(" ")[0]
					assert_true(not seen.has(n), "class_name %s doppelt: %s und %s" % [n, seen.get(n, ""), p])
					seen[n] = p
					break
	for d in dir.get_directories():
		_scan(dir_path.path_join(d), seen)
