extends "res://tests/test_case.gd"

class AddGold extends Command:
	var amount := 0
	func type_name() -> String: return "test_add_gold"
	func apply(w: SimBase) -> void: (w as SimWorld).golds[0] += amount
	func _to_payload() -> Dictionary: return {"a": amount}
	func _from_payload(d: Dictionary) -> void: amount = d["a"]

class Walker extends SimEntity:
	var pos := 0
	func kind() -> String: return "walker"
	func step(w: SimWorld) -> void:
		pos += w.rng.between("walk", 1, 3)
		if pos > 50: alive = false
	func state_ints() -> Array[int]: return [id, 1 if alive else 0, pos]

func _cmd(player: int, tick: int, seq: int, amount: int) -> AddGold:
	var c := AddGold.new()
	c.player_id = player; c.tick = tick; c.seq = seq; c.amount = amount
	return c

func test_commands_execute_at_their_tick() -> void:
	var w := MazeUtil.world(1, 0)
	w.submit(_cmd(0, 2, 0, 10))
	w.run(2)
	assert_eq(w.golds[0], 0)
	w.step()
	assert_eq(w.golds[0], 10)

func test_past_commands_rejected() -> void:
	var w := MazeUtil.world(1)
	w.run(5)
	assert_true(not w.submit(_cmd(0, 3, 0, 1)))

func test_command_roundtrip() -> void:
	Command.register(AddGold)
	var c := Command.from_dict(_cmd(1, 7, 2, 42).to_dict()) as AddGold
	assert_eq(c.amount, 42)
	assert_eq(c.player_id, 1)
	assert_eq(c.tick, 7)

func test_submit_order_does_not_matter() -> void:
	var a := MazeUtil.world(1)
	var b := MazeUtil.world(1)
	var cmds := [_cmd(1, 0, 0, 5), _cmd(0, 0, 0, 3), _cmd(0, 0, 1, 7)]
	for c in cmds: a.submit(c)
	for i in range(cmds.size() - 1, -1, -1): b.submit(cmds[i])
	a.run(3); b.run(3)
	assert_eq(a.state_hash(), b.state_hash())

func test_entities_step_and_cleanup() -> void:
	var w := MazeUtil.world(3)
	w.add_entity(Walker.new())
	w.run(200)
	assert_eq(w.entities.size(), 1, "nur der Director bleibt")

func test_hash_changes_with_state() -> void:
	var w := MazeUtil.world(3)
	var h0 := w.state_hash()
	w.add_entity(Walker.new())
	assert_ne(w.state_hash(), h0)
