class_name StateHash
extends RefCounted
## FNV-1a (64 Bit) über eine Folge von Integern. Reihenfolge ist Teil des Hashes.

var _h: int = -3750763034362895579  # 0xCBF29CE484222325

func add(v: int) -> void:
	for i in 8:
		_h = (_h ^ ((v >> (i * 8)) & 0xFF)) * 1099511628211

func add_all(values: Array) -> void:
	for v in values:
		add(v)

func add_string(s: String) -> void:
	add(s.length())
	for b in s.to_utf8_buffer():
		add(b)

func value() -> int:
	return _h
