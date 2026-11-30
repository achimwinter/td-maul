class_name Fx
extends RefCounted
## Fixed-Point-Mathe für die Sim (ADR-0008). Werte sind Integer in 1/1000 Einheiten.
## Nur Integer-Operationen => plattformunabhängig deterministisch.

const ONE := 1000

static func from_int(v: int) -> int:
	return v * ONE

static func mul(a: int, b: int) -> int:
	return (a * b) / ONE

static func div(a: int, b: int) -> int:
	return (a * ONE) / b

## Ganzzahlige Quadratwurzel (floor) für n >= 0, Newton-Verfahren.
static func isqrt(n: int) -> int:
	if n <= 0:
		return 0
	var x := n
	var y := (x + 1) / 2
	while y < x:
		x = y
		y = (x + n / x) / 2
	return x

## Länge eines Vektors (Fixed-Point) aus Fixed-Point-Komponenten.
static func length(x: int, y: int) -> int:
	return isqrt(x * x + y * y)

## Nur für die Darstellung (view/ui), niemals in der Sim verwenden.
static func to_float(v: int) -> float:
	return float(v) / ONE
