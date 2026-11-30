extends "res://tests/test_case.gd"

func test_mul_div() -> void:
	assert_eq(Fx.mul(Fx.from_int(3), 500), 1500)   # 3 * 0.5
	assert_eq(Fx.div(Fx.from_int(3), Fx.from_int(2)), 1500)

func test_isqrt() -> void:
	assert_eq(Fx.isqrt(0), 0)
	assert_eq(Fx.isqrt(16), 4)
	assert_eq(Fx.isqrt(17), 4)
	assert_eq(Fx.isqrt(1000000), 1000)

func test_length_3_4_5() -> void:
	assert_eq(Fx.length(Fx.from_int(3), Fx.from_int(4)), Fx.from_int(5))

func test_div_by_zero_and_saturation() -> void:
	assert_eq(Fx.div(Fx.from_int(3), 0), 0)
	assert_eq(Fx.mulpermille(Fx.SAT, 1500), Fx.SAT)
	assert_eq(Fx.mulpermille(Fx.SAT * 8, 1500), Fx.SAT)
	assert_eq(Fx.mulpermille(1000, 1150), 1150)
