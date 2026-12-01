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
var _solid := PackedByteArray()  ## 1 = Turm oder Fels (beides blockiert Gegner und Bau)
var _area := PackedByteArray()   ## Koop-Bauzonen: je Kachel Spieler-id, NO_AREA = niemand (nur nach assign_areas)
var areas_active := false
var _areas_hash := -1   ## Cache der Zonen-Pruefsumme, -1 = ungueltig
const NO_AREA := 255
var _rock := PackedByteArray()   ## 1 = natuerlicher Fels (unbebaubar, unueberquerbar, bleibt immer)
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
	d._place_rocks(rng, m)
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
	_rock.resize(width * height)
	_rock.fill(0)
	rebuild_fields()

func _place_rocks(rng: RngStreams, m: Dictionary) -> void:
	_rock = MapGen.rocks(rng, m, _zone, spawn, _targets)
	for i in _rock.size():
		if _rock[i] != 0:
			_solid[i] = 1
	_fingerprint = 0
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

## Bauzonen je Spieler (Koop). `owners` = Spieler-ids in Zonenreihenfolge (Reihenfolge = Position: Streifen von links nach
## rechts bzw. Raster zeilenweise). layout: "stripes" (senkrechte Streifen) oder "quadrants" (Raster, Spalten = ceil(sqrt(n))).
## Weniger als 2 Besitzer => keine Zonen (Solo: ueberall bauen). Reine Integer-Mathe, nur Funktion der Argumente.
func assign_areas(layout: String, owners: Array[int]) -> void:
	_area.resize(width * height)
	_area.fill(NO_AREA)
	_areas_hash = -1
	areas_active = owners.size() >= 2
	if not areas_active:
		return
	var n := owners.size()
	var cols := 1
	while cols * cols < n:
		cols += 1
	var rows := (n + cols - 1) / cols
	for y in height:
		for x in width:
			var slot := x * n / width
			if layout == "quadrants":
				slot = mini(n - 1, (y * rows / height) * cols + x * cols / width)
			_area[y * width + x] = owners[slot]

## Besitzer der Bauzone der Kachel (-1 = niemand/keine Zonen aktiv).
func area_owner(cell: Vector2i) -> int:
	if not areas_active or not in_bounds(cell):
		return -1
	var v := _area[cell.y * width + cell.x]
	return -1 if v == NO_AREA else v

## Darf `player` auf `cell` bauen/verkaufen? Ohne aktive Zonen ueberall.
func area_allows(player: int, cell: Vector2i) -> bool:
	return not areas_active or area_owner(cell) == player

## Bebaubare Kacheln (weder Zone noch Fels) der Bauzone von `player`.
func area_cells(player: int) -> int:
	var n := 0
	for y in height:
		for x in width:
			var c := Vector2i(x, y)
			if area_owner(c) == player and not is_zone(c) and not is_rock(c):
				n += 1
	return n

func is_rock(cell: Vector2i) -> bool:
	return in_bounds(cell) and _rock[cell.y * width + cell.x] != 0

func rock_count() -> int:
	var n := 0
	for v in _rock:
		n += v
	return n

func is_solid(cell: Vector2i) -> bool:
	return in_bounds(cell) and _solid[cell.y * width + cell.x] != 0

## Bebaubar: im Feld, nicht in einer Zone, nicht schon belegt (Wegbedingung prueft `SimWorld.try_build`).
func is_buildable(cell: Vector2i) -> bool:
	return in_bounds(cell) and _zone[cell.y * width + cell.x] == 0 and _solid[cell.y * width + cell.x] == 0

func set_solid(cell: Vector2i, v: bool) -> void:
	_probe_cell = Vector2i(-1, -1)
	_solid[cell.y * width + cell.x] = 1 if v else 0

func _compute_fields() -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	for t in _targets:
		out.append(Pathing.flowfield(width, height, _solid, t))
	return out

func rebuild_fields() -> void:
	_fields = _compute_fields()
	fields_version += 1
	_probe_cell = Vector2i(-1, -1)

var fast_path_enabled := true    ## nur Tests (Gegenprobe Schnellpfad = volle BFS)
var fast_hits := 0               ## Statistik fuer Tests/Bench, nicht im Hash
var slow_runs := 0
var _probe_cell := Vector2i(-1, -1)
var _probe_fields: Array[PackedInt32Array] = []

## Felder, wenn `cell` zusaetzlich blockiert waere (#4). Rein lesend (arbeitet auf einer Kopie der Hindernisse) und
## mit Ergebnis-Teilung: Vorschau, Pruefung und der echte Bau derselben Kachel rechnen nur einmal
## (Cache: letzte Kachel, verworfen bei jeder Aenderung der Hindernisse). Je Teilstrecke gilt ein exakter Schnellpfad
## (`_leg_unaffected`): aendert die Kachel kein Feld ausser sich selbst, wird nur kopiert statt neu gerechnet;
## sonst BFS nur fuer diese Teilstrecke. Leeres Array: Kachel nicht bebaubar.
func fields_if_blocked(cell: Vector2i) -> Array[PackedInt32Array]:
	if not is_buildable(cell):
		return []
	if cell == _probe_cell:
		return _probe_fields
	var idx := cell.y * width + cell.x
	var solid2 := _solid.duplicate()
	solid2[idx] = 1
	var out: Array[PackedInt32Array] = []
	for leg in _targets.size():
		var f: PackedInt32Array = _fields[leg]
		if fast_path_enabled and _leg_unaffected(f, cell):
			var g := f.duplicate()
			g[idx] = Pathing.UNREACHABLE
			out.append(g)
			fast_hits += 1
		else:
			out.append(Pathing.flowfield(width, height, solid2, _targets[leg]))
			slow_runs += 1
	_probe_cell = cell
	_probe_fields = out
	return out

## Probe-Cache leeren (Tests/Bench).
func invalidate_probe() -> void:
	_probe_cell = Vector2i(-1, -1)

## Exakter Schnellpfad: Aendert das Blockieren von `cell` das Feld `f` fuer keine andere Kachel? Das gilt, wenn `cell`
## unerreichbar ist oder jeder Nachbar mit Distanz(cell)+1 noch einen weiteren Nachbarn mit Distanz(cell) hat
## (dann behaelt jede Kachel einen kuerzesten Weg an `cell` vorbei, per Induktion ueber die Distanz).
func _leg_unaffected(f: PackedInt32Array, cell: Vector2i) -> bool:
	var d := f[cell.y * width + cell.x]
	if d < 0:
		return true
	for dir in Pathing.DIRS:
		var n := cell + dir
		if not in_bounds(n) or f[n.y * width + n.x] != d + 1:
			continue
		var has_other := false
		for dir2 in Pathing.DIRS:
			var m := n + dir2
			if m != cell and in_bounds(m) and f[m.y * width + m.x] == d:
				has_other = true
				break
		if not has_other:
			return false
	return true

## Hindernis setzen, wenn der Weg bleibt und `check` (Callable(fields) -> bool) ok ist; bei Erfolg bleiben Hindernis
## und Felder (aus dem geteilten Probe-Ergebnis), sonst aendert sich nichts. Rein lesende Variante: `can_block`.
func try_block(cell: Vector2i, check: Callable) -> bool:
	var f := fields_if_blocked(cell)
	if f.is_empty() or not path_exists_in(f) or not check.call(f):
		return false
	set_solid(cell, true)
	_fields = f
	fields_version += 1
	_probe_cell = Vector2i(-1, -1)
	return true

## true, wenn `cell` blockiert werden duerfte (Weg bleibt, `check` ok). Rein lesend, teilt das Ergebnis mit try_block.
func can_block(cell: Vector2i, check: Callable) -> bool:
	var f := fields_if_blocked(cell)
	return not f.is_empty() and path_exists_in(f) and check.call(f)

## Kuerzester Weg (wie path_cells), wenn `cell` zusaetzlich blockiert waere; leer, wenn kein Weg bliebe. Rein lesend.
func path_cells_if_blocked(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var f := fields_if_blocked(cell)
	if not f.is_empty() and path_exists_in(f):
		out = _trace(f)
	return out

## Weglaenge (Schritte Spawn -> Checkpoints -> Ziel), wenn `cell` zusaetzlich blockiert waere; -1 = kein Weg.
## Rein lesend (fuer Bots/Vorschau); Gegner werden hier nicht beruecksichtigt.
func path_length_if_blocked(cell: Vector2i) -> int:
	var f := fields_if_blocked(cell)
	if f.is_empty():
		return -1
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
		for i in _rock.size():
			if _rock[i] != 0:
				h.add(i)
		_fingerprint = h.value()
		if _fingerprint == 0:
			_fingerprint = 1
	return _fingerprint

## Pruefsumme der Bauzonen-Zuordnung (aktiv-Flag + Besitzer je Kachel). Gehoert in den State-Hash: gleicher Hash => gleiches Bauverhalten (#50).
func areas_hash() -> int:
	if _areas_hash < 0:
		var h := StateHash.new()
		h.add(1 if areas_active else 0)
		if areas_active:
			for v in _area:
				h.add(v)
		_areas_hash = h.value() & 0x7FFFFFFF
	return _areas_hash

## Mittelpunkt der Kachel in Fixed-Point.
static func cell_center(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x * Fx.ONE + Fx.ONE / 2, cell.y * Fx.ONE + Fx.ONE / 2)
