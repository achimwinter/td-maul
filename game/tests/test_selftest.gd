extends "res://tests/test_case.gd"

func test_assert_helpers_pass() -> void:
	assert_true(true)
	assert_eq(2 + 2, 4)
	assert_ne(1, 2)
