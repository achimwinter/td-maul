class_name MapDef
extends RefCounted
## Maze-Feld (CORE_IDEA.md): festes Raster, Spawn, 3 Checkpoints in fester Reihenfolge, Ziel.
## Turmkacheln sind Hindernisse; Zonen um Spawn/Checkpoints/Ziel sind nicht bebaubar. Die Flowfields
## (je Teilstrecke eines, ADR-0016) werden nur bei Aenderung der Hindernisse neu berechnet.

var width: int
var height: int
var spawn: Vector2i
var goal: Vector2i
var checkpoints: Array[Vector2i] = []
var zone_radius := 2
var fields_version := 0          ## zaehlt Neuberechnungen (Tests/Bench, nicht im Hash)
var _zone := PackedByteArray()   ## 1 = nicht bebaubar
var _solid := PackedByteArray()  ## 1 = Turm
var _fields: Array[PackedInt32Array] = []   ## je Teilstrecke: Distanz zum jeweiligen Ziel
var _targets: Array[Vector2i] = []          ## CP1, CP2, CP3, Ziel
var _fingerprint := 0

static func generate(rng: RngStreams, m: Dictionary) -> MapDef:
	var g := MapGen.generate(rng, m)
	var d := MapDef.new()
	d.width = m["width"]
	d.height = m["height"]
	d.zone_radius = m["zone_radius"]
	d.spawn = g["spawn"]
	d.goal = g["goal"]
	d.checkpoints = g["checkpoints"]
	d._init_grid()
	return d

func _init_grid() -> void:
	_targets = checkpoints.duplicate()
	_targets.append(goal)
	_zone.resize(width * height)
	_zone.fill(0)
	_solid.resize(width * height)
	_solid.fill(0)
	var centers: Array[Vector2i] = [spawn]
	centers.append_array(_targets)
	for c in centers:
		for y in range(maxi(0, c.y - zone_radius), mini(height, c.y + zone_radius + 1)):
			for x in range(maxi(0, c.x - zone_radius), mini(width, c.x + zone_radius + 1)):
				_zone[y * width + x] = 1
	rebuild_fields()

## Ziele der Teilstrecken: Checkpoints in Reihenfolge, zuletzt das Ziel.
func targets() -> Array[Vector2i]:
	return _targets

func leg_count() -> int:
	return _targets.size()

func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height

func is_zone(cell: Vector2i) -> bool:
	return in_bounds(cell) and _zone[cell.y * width + cell.x] != 0

func is_solid(cell: Vector2i) -> bool:
	return in_bounds(cell) and _solid[cell.y * width + cell.x] != 0

## Bebaubar: im Feld, nicht in einer Zone, nicht schon belegt (Wegbedingung prueft `SimWorld.try_build`).
func is_buildable(cell: Vector2i) -> bool:
	return in_bounds(cell) and _zone[cell.y * width + cell.x] == 0 and _solid[cell.y * width + cell.x] == 0

func set_solid(cell: Vector2i, v: bool) -> void:
	_solid[cell.y * width + cell.x] = 1 if v else 0

func _compute_fields() -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	for t in _targets:
		out.append(Pathing.flowfield(width, height, _solid, t))
	return out

func rebuild_fields() -> void:
	_fields = _compute_fields()
	fields_version += 1

## Probeweise Hindernisse setzen (`cell` blockiert), pruefen, ob `check` mit den neuen Feldern ok ist
## (Callable(fields) -> bool); bei Erfolg bleiben Hindernis und Felder, sonst Rueckgabe zum alten Stand.
func try_block(cell: Vector2i, check: Callable) -> bool:
	set_solid(cell, true)
	var f := _compute_fields()
	if not path_exists_in(f) or not check.call(f):
		set_solid(cell, false)
		return false
	_fields = f
	fields_version += 1
	return true

## Wie try_block, aber ohne Aenderung: true, wenn `cell` blockiert werden duerfte (Weg bleibt, `check` ok).
func can_block(cell: Vector2i, check: Callable) -> bool:
	if not is_buildable(cell):
		return false
	set_solid(cell, true)
	var f := _compute_fields()
	set_solid(cell, false)
	return path_exists_in(f) and check.call(f)

## Kuerzester Weg (wie path_cells), wenn `cell` zusaetzlich blockiert waere; leer, wenn kein Weg bliebe. Rein lesend.
func path_cells_if_blocked(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not is_buildable(cell):
		return out
	set_solid(cell, true)
	var f := _compute_fields()
	set_solid(cell, false)
	if path_exists_in(f):
		out = _trace(f)
	return out

## Weglaenge (Schritte Spawn -> Checkpoints -> Ziel), wenn `cell` zusaetzlich blockiert waere; -1 = kein Weg.
## Rein lesend (fuer Bots/Vorschau); Gegner werden hier nicht beruecksichtigt.
func path_length_if_blocked(cell: Vector2i) -> int:
	if not is_buildable(cell):
		return -1
	set_solid(cell, true)
	var f := _compute_fields()
	set_solid(cell, false)
	var from := spawn
	var total := 0
	for i in f.size():
		var d: int = f[i][from.y * width + from.x]
		if d < 0:
			return -1
		total += d
		from = _targets[i]
	return total

## Hindernis entfernen und Felder neu berechnen.
func clear_solid(cell: Vector2i) -> void:
	set_solid(cell, false)
	rebuild_fields()

## Existiert Spawn -> CP1 -> CP2 -> CP3 -> Ziel?
func path_exists() -> bool:
	return path_exists_in(_fields)

func path_exists_in(f: Array[PackedInt32Array]) -> bool:
	var from := spawn
	for i in f.size():
		if f[i][from.y * width + from.x] < 0:
			return false
		from = _targets[i]
	return true

## Weglaenge in Schritten ueber alle Teilstrecken (-1 = kein Weg).
func path_length() -> int:
	var from := spawn
	var total := 0
	for i in _fields.size():
		var d := _fields[i][from.y * width + from.x]
		if d < 0:
			return -1
		total += d
		from = _targets[i]
	return total

func field_at(leg: int, cell: Vector2i) -> int:
	return _fields[leg][cell.y * width + cell.x]

static func field_in(f: Array[PackedInt32Array], leg: int, cell: Vector2i, w: int) -> int:
	return f[leg][cell.y * w + cell.x]

## Naechste Kachel fuer einen Gegner auf Teilstrecke `leg`.
func next_step(leg: int, cell: Vector2i) -> Vector2i:
	return Pathing.next_step(_fields[leg], width, height, cell)

## Der kuerzeste Weg (Kachelliste inkl. Start) ueber alle Teilstrecken, nur fuer Anzeige/Tests.
func path_cells() -> Array[Vector2i]:
	return _trace(_fields)

func _trace(f: Array[PackedInt32Array]) -> Array[Vector2i]:
	var out: Array[Vector2i] = [spawn]
	var cur := spawn
	for leg in f.size():
		var guard := width * height
		while cur != _targets[leg] and guard > 0:
			var n := Pathing.next_step(f[leg], width, height, cur)
			if n == cur:
				return out
			cur = n
			out.append(cur)
			guard -= 1
	return out

## Pruefsumme der statischen Karte (Masse, Spawn, Ziel, Checkpoints, Zonenradius).
func fingerprint() -> int:
	if _fingerprint == 0:
		var h := StateHash.new()
		h.add_all([width, height, zone_radius, spawn.x, spawn.y, goal.x, goal.y, checkpoints.size()])
		for c in checkpoints:
			h.add_all([c.x, c.y])
		_fingerprint = h.value()
		if _fingerprint == 0:
			_fingerprint = 1
	return _fingerprint

## Mittelpunkt der Kachel in Fixed-Point.
static func cell_center(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x * Fx.ONE + Fx.ONE / 2, cell.y * Fx.ONE + Fx.ONE / 2)
