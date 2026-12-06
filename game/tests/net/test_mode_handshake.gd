extends "res://tests/test_case.gd"
## Modus im Handshake (ADR-0019, Migration PR 4): Ablehnung falscher Modus, Registry-Isolation,
## Content-Hash unterscheidet Modi, PROTO.

## Zweiter Modus nur fuer Tests (nicht in ModeRegistry): gleiche Daten, anderer Command-Satz.
class OtherCmd:
	extends Command
	func type_name() -> String: return "other_cmd"
class OtherMode:
	extends GameMode
	func _init() -> void:
		id = "other"
		data_dir = "res://data/maul"
	func command_catalog() -> Array[GDScript]:
		return [OtherCmd]
	func rules_required_keys() -> Array[String]:
		return ["map"]
	func create_world(seed_value: int) -> SimBase:
		return SimWorld.new(seed_value)
	func world_from_dict(d: Dictionary, rules: Dictionary, shop: Dictionary) -> SimBase:
		return SimWorld.from_dict(d, rules, shop)
	func data_error(rules: Dictionary, shop: Dictionary) -> String:
		return SimWorld.data_error(rules, shop)

var _maul := ModeRegistry.get_mode("maul")
var _rules: Dictionary = _maul.load_rules()
var _shop: Dictionary = _maul.load_shop()

class Rig:
	extends RefCounted
	var hub: LoopbackHub
	var host: LockstepSession
	var client: LockstepSession
	var th: LoopbackTransport
	var tc: LoopbackTransport
	var host_fails: Array = []
	var client_fails: Array = []

func _rig(host_mode: GameMode, client_mode: GameMode) -> Rig:
	var r := Rig.new()
	r.hub = LoopbackHub.new(5)
	r.th = r.hub.create_host()
	r.tc = r.hub.create_client()
	r.host = LockstepSession.new(r.th, host_mode.content_hash(_rules, _shop), host_mode)
	r.client = LockstepSession.new(r.tc, client_mode.content_hash(_rules, _shop), client_mode)
	r.host.failed.connect(func(t: String): r.host_fails.append(t))
	r.client.failed.connect(func(t: String): r.client_fails.append(t))
	return r

func _pump(r: Rig, n := 10) -> void:
	for i in n:
		r.hub.step()
		r.host.poll()
		r.client.poll()

func _restore() -> void:
	_maul.register_commands()

func test_proto_was_bumped_for_mode_handshake() -> void:
	assert_true(LockstepSession.PROTO >= 2)

func test_same_mode_joins() -> void:
	var r := _rig(_maul, _maul)
	_pump(r)
	assert_eq(r.host.players, [0, 1])
	assert_eq(r.client.phase, LockstepSession.Phase.LOBBY)
	assert_eq(r.client_fails.size(), 0)

func test_host_rejects_client_with_other_mode() -> void:
	var other := OtherMode.new()
	var r := _rig(_maul, other)
	_pump(r)
	assert_eq(r.host.players, [0], "fremder Modus kommt nicht ins Roster")
	assert_eq(r.host.phase, LockstepSession.Phase.LOBBY, "Host bleibt in der Lobby")
	assert_eq(r.client.phase, LockstepSession.Phase.FAILED)
	assert_eq(r.client.fail_code, "mode")
	assert_eq(r.client_fails.size(), 1, str(r.client_fails))
	assert_true(r.client.fail_text.contains("maul"), r.client.fail_text)
	_restore()

func test_other_mode_host_rejects_maul_client() -> void:
	var r := _rig(OtherMode.new(), _maul)
	_pump(r)
	assert_eq(r.host.players, [0])
	assert_eq(r.client.fail_code, "mode")
	_restore()

func test_legacy_or_modeless_hello_is_rejected_cleanly() -> void:
	for hello in [
			{"k": "hello", "v": 1, "content": 1, "build": "x"},                                # PROTO 1 (alt)
			{"k": "hello", "v": LockstepSession.PROTO, "content": 1, "build": "x"},            # ohne Modus
			{"k": "hello", "v": LockstepSession.PROTO, "mode": 5, "content": 1, "build": "x"}, # Modus kein String
			{"k": "hello", "v": LockstepSession.PROTO, "mode": "other", "content": 1, "build": "x"}]:
		var hub := LoopbackHub.new(5)
		var th := hub.create_host()
		var tc := hub.create_client()
		var host := LockstepSession.new(th, _maul.content_hash(_rules, _shop), _maul)
		var got := []
		tc.message.connect(func(_p: int, data: PackedByteArray): got.append(Wire.decode(data)))
		for i in 3:
			hub.step()
			host.poll()
		tc.send(1, Wire.encode(hello))
		for i in 4:
			hub.step()
			host.poll()
			tc.poll()
		var rejects := got.filter(func(m): return m.get("k") == "reject")
		assert_eq(rejects.size(), 1, str(hello))
		assert_eq(host.players, [0], "kein Beitritt: %s" % str(hello))
		assert_eq(host.phase, LockstepSession.Phase.LOBBY)

func test_client_rejects_start_and_welcome_of_other_mode() -> void:
	var r := _rig(_maul, _maul)
	_pump(r)
	r.th.send(2, Wire.encode({"k": "start", "info": {"seed": 1, "rules": _rules, "shop": _shop, "delay": 4,
		"players": [0, 1], "mode": "other", "content": _maul.content_hash(_rules, _shop)}}))
	_pump(r, 3)
	assert_eq(r.client.phase, LockstepSession.Phase.FAILED)
	assert_eq(r.client.fail_code, "mode")
	assert_true(r.client.world == null)
	var r2 := _rig(_maul, _maul)
	_pump(r2)
	r2.th.send(2, Wire.encode({"k": "welcome", "p": 1, "mode": "other", "players": [0, 1]}))
	_pump(r2, 3)
	assert_eq(r2.client.fail_code, "mode")
	var r3 := _rig(_maul, _maul)   # Start ohne Modusfeld (alter Host)
	_pump(r3)
	r3.th.send(2, Wire.encode({"k": "start", "info": {"seed": 1, "rules": _rules, "shop": _shop, "delay": 4,
		"players": [0, 1], "content": _maul.content_hash(_rules, _shop)}}))
	_pump(r3, 3)
	assert_eq(r3.client.phase, LockstepSession.Phase.FAILED)

func test_content_hash_distinguishes_modes_and_commands() -> void:
	var other := OtherMode.new()
	assert_true(_maul.content_hash(_rules, _shop) != other.content_hash(_rules, _shop))
	assert_eq(_maul.content_hash(_rules, _shop), _maul.content_hash(_rules.duplicate(true), _shop))
	var r2 := _rules.duplicate(true)
	r2["start_gold"] += 1
	assert_true(_maul.content_hash(_rules, _shop) != _maul.content_hash(r2, _shop))
	assert_eq(_maul.command_type_names(), ["build", "ready", "relic", "sell", "upgrade"])

func test_registry_isolation_between_modes() -> void:
	var other := OtherMode.new()
	other.register_commands()
	assert_eq(Command._registry.keys(), ["other_cmd"])
	assert_true(Command.from_dict({"t": "build", "p": 0, "k": 1, "s": 0, "item": "stone", "x": 1, "y": 1}) == null, "fremder Typ faellt durch")
	assert_true(Command.from_dict({"t": "other_cmd", "p": 0, "k": 1, "s": 0}) != null)
	_maul.register_commands()
	assert_true(Command.from_dict({"t": "other_cmd", "p": 0, "k": 1, "s": 0}) == null)
	assert_true(Command._registry.has("build") and not Command._registry.has("other_cmd"))

func test_session_registers_only_its_mode_commands() -> void:
	var other := OtherMode.new()
	var r := _rig(other, other)
	assert_eq(Command._registry.keys(), ["other_cmd"])
	r.hub = null
	_restore()

func test_build_world_unknown_mode_is_null() -> void:
	var info := {"seed": 1, "rules": _rules, "shop": _shop, "players": [0], "mode": "gibt_es_nicht"}
	assert_true(LockstepSession.build_world(info) == null)
	info["mode"] = "maul"
	assert_true(LockstepSession.build_world(info) != null)
