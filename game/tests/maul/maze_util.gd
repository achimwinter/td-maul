class_name MazeUtil
extends RefCounted
## Testhilfen fuer Maze-Tests (kein Test selbst: Dateiname ohne test_-Praefix).

static func rules() -> Dictionary:
	return Registry.load_json("res://data/maul/rules.json")

static func shop() -> Dictionary:
	return Registry.load_dir("res://data/maul/shop")

## Welt ohne automatisch startende Welle (Bauphase praktisch endlos), viel Gold.
static func world(seed_value := 1, gold := 100000) -> SimWorld:
	var r := rules()
	r["wave"]["first_build_ticks"] = 10000000
	r["start_gold"] = gold
	var w := SimWorld.new(seed_value)
	w.setup(r, shop())
	return w

## Welt mit Standardregeln.
static func default_world(seed_value := 1) -> SimWorld:
	var w := SimWorld.new(seed_value)
	w.setup(rules(), shop())
	return w

## Baut Turm; true bei Erfolg.
static func build(w: SimWorld, cell: Vector2i, item := "single", player := 0) -> bool:
	return w.try_build(player, item, cell) == ""

## Waagerechte Mauer in Zeile y von x0 bis x1 (einschliesslich); Zonenkacheln werden uebersprungen.
static func wall_row(w: SimWorld, y: int, x0: int, x1: int) -> int:
	var n := 0
	for x in range(x0, x1 + 1):
		if w.map.is_buildable(Vector2i(x, y)) and build(w, Vector2i(x, y)):
			n += 1
	return n

## Kachel neben dem aktuellen kuerzesten Weg (Index `k` entlang des Weges), (-1, -1) wenn keine frei ist.
## Nur lesend auf der Welt: auf allen Peers identisch (deterministisch).
static func cell_near_path(w: SimWorld, k: int) -> Vector2i:
	var path := w.map.path_cells()
	var c := path[(6 + k * 2) % path.size()]
	for d in Pathing.DIRS:
		if w.can_build_at(c + d):
			return c + d
	return Vector2i(-1, -1)
