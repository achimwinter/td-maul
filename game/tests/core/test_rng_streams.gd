extends "res://tests/test_case.gd"

func _take(r: RngStreams, stream: String, n: int) -> Array:
	var out := []
	for i in n:
		out.append(r.next_u32(stream))
	return out

func test_same_seed_same_sequence() -> void:
	assert_eq(_take(RngStreams.new(42), "waves", 20), _take(RngStreams.new(42), "waves", 20))

func test_different_seed_differs() -> void:
	assert_ne(_take(RngStreams.new(1), "waves", 5), _take(RngStreams.new(2), "waves", 5))

func test_streams_independent() -> void:
	var a := RngStreams.new(7)
	var b := RngStreams.new(7)
	_take(a, "loot", 50)  # Verbrauch in anderem Stream
	assert_eq(_take(a, "waves", 10), _take(b, "waves", 10))

func test_range_bounds() -> void:
	var r := RngStreams.new(99)
	for i in 500:
		var v := r.between("x", 3, 7)
		assert_true(v >= 3 and v <= 7, "Wert %d" % v)

func test_state_roundtrip() -> void:
	var a := RngStreams.new(5)
	_take(a, "s", 10)
	var b := RngStreams.new(0)
	b.set_state(a.get_state())
	assert_eq(_take(a, "s", 10), _take(b, "s", 10))
