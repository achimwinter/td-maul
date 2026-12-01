class_name Pathing
extends RefCounted
## Integer-only Wegsuche (ADR-0016): BFS-Flowfield mit 4er-Nachbarschaft, rueckwaerts vom Ziel.
## Tie-Break fest: Nachbarn werden in der Reihenfolge DIRS geprueft, bei gleicher Distanz gewinnt
## der erste (rechts, unten, links, oben). Keine Floats, keine Dictionary-Reihenfolge.

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const UNREACHABLE := -1

## Distanz (in Schritten) jeder Kachel zum Ziel; `solid[i] != 0` blockiert. Index = y * w + x.
## Unerreichbar = -1. Ein blockiertes Ziel liefert ein Feld voller -1.
static func flowfield(w: int, h: int, solid: PackedByteArray, target: Vector2i) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(w * h)
	dist.fill(UNREACHABLE)
	if target.x < 0 or target.y < 0 or target.x >= w or target.y >= h or solid[target.y * w + target.x] != 0:
		return dist
	var queue := PackedInt32Array()
	queue.resize(w * h)
	var head := 0
	var tail := 0
	var t := target.y * w + target.x
	dist[t] = 0
	queue[tail] = t
	tail += 1
	while head < tail:
		var cur := queue[head]
		head += 1
		var cx := cur % w
		var cy := cur / w
		var d := dist[cur] + 1
		if cx + 1 < w and dist[cur + 1] == UNREACHABLE and solid[cur + 1] == 0:
			dist[cur + 1] = d
			queue[tail] = cur + 1
			tail += 1
		if cy + 1 < h and dist[cur + w] == UNREACHABLE and solid[cur + w] == 0:
			dist[cur + w] = d
			queue[tail] = cur + w
			tail += 1
		if cx > 0 and dist[cur - 1] == UNREACHABLE and solid[cur - 1] == 0:
			dist[cur - 1] = d
			queue[tail] = cur - 1
			tail += 1
		if cy > 0 and dist[cur - w] == UNREACHABLE and solid[cur - w] == 0:
			dist[cur - w] = d
			queue[tail] = cur - w
			tail += 1
	return dist

## Naechste Kachel auf dem kuerzesten Weg (kleinste Distanz, Tie-Break DIRS-Reihenfolge).
## Gibt `cell` zurueck, wenn es keinen Nachbarn mit kleinerer Distanz gibt (am Ziel oder eingeschlossen).
static func next_step(field: PackedInt32Array, w: int, h: int, cell: Vector2i) -> Vector2i:
	var best := cell
	var best_d := field[cell.y * w + cell.x]
	if best_d <= 0:
		return cell
	for d in DIRS:
		var n := cell + d
		if n.x < 0 or n.y < 0 or n.x >= w or n.y >= h:
			continue
		var nd := field[n.y * w + n.x]
		if nd >= 0 and nd < best_d:
			best_d = nd
			best = n
	return best
