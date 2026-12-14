class_name HeroMath
extends RefCounted
## Ganzzahl-Hilfen der Hero-Sim (ADR-0008): Wurzel, Abstand, Wegpunkt-Interpolation. Keine Floats.

## Ganzzahl-Wurzel (abgerundet), Newton-Verfahren.
static func isqrt(n: int) -> int:
	if n <= 0:
		return 0
	var x := n
	var y := (x + 1) / 2
	while y < x:
		x = y
		y = (x + n / x) / 2
	return x

static func dist2(ax: int, ay: int, bx: int, by: int) -> int:
	var dx := ax - bx
	var dy := ay - by
	return dx * dx + dy * dy

## Wert des Rang-Arrays `key` der Fähigkeit `ab` für `rank` (1-basiert, Rest wird auf den letzten Eintrag geklemmt); 0 ohne Eintrag.
static func rank_val(ab: Dictionary, key: String, rank: int) -> int:
	var a = ab.get(key)
	if not a is Array or a.is_empty() or rank < 1:
		return 0
	return int(a[mini(rank, a.size()) - 1])

## Rüstung senkt Schaden: dmg * 100 / (100 + scale * armor), mindestens 1.
static func reduce(dmg: int, armor: int, scale: int) -> int:
	if dmg <= 0:
		return 0
	return maxi(1, dmg * 100 / (100 + scale * maxi(armor, 0)))
