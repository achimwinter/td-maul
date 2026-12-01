class_name Fx
extends RefCounted
## Fixed-Point-Mathe für die Sim (ADR-0008). Werte sind Integer in 1/1000 Einheiten.
## Nur Integer-Operationen => plattformunabhängig deterministisch.

const ONE := 1000

static func from_int(v: int) -> int:
	return v * ONE

## Obergrenze für saturierende Werte (HP, Preise, Schaden, EXP-Schwellen): 2^40.
## `v * permille` passt in int64, solange permille < 2^23 (2^40 * 2^23 = 2^63) - harte Grenze.
const SAT := 1 << 40

## Obergrenze für Promille-Faktoren in Daten (rules/shop): bewusst 2^22, also Faktor 2 Sicherheitsabstand
## zur harten Grenze 2^23. `SimWorld.data_error` lehnt Daten darüber ab.
const PERMILLE_MAX := 1 << 22

## Rundet zur Null (GDScript-Integerdivision), also asymmetrisch zu negativen Werten. Kein Überlaufschutz:
## nur für kleine Operanden (|a * b| < 2^63) verwenden; für Promille-Faktoren `mulpermille`.
static func mul(a: int, b: int) -> int:
	return (a * b) / ONE

## Division durch 0 ergibt 0 (statt Skriptfehler) - Aufrufer müssen b != 0 sicherstellen.
static func div(a: int, b: int) -> int:
	if b == 0:
		return 0
	return (a * ONE) / b

## v * permille / 1000, abgerundet, saturiert bei SAT (nur für v >= 0 und 0 <= permille < 2^23; Daten sind auf Fx.PERMILLE_MAX = 2^22 begrenzt,
## bei größeren Faktoren läuft das Produkt über int64 und der Wert wird negativ).
static func mulpermille(v: int, permille: int) -> int:
	return mini(mini(v, SAT) * permille / 1000, SAT)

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
