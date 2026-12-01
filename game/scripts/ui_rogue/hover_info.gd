class_name RogueHoverInfo
extends PanelContainer
## Kleines Info-Panel am Mauszeiger: Werte des Gebaeudes bzw. Gegners unter der Maus (nur Anzeige).

const ENEMY_PICK_RADIUS := 0.6   ## in Kacheln

var _title: Label
var _body: Label

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vb)
	_title = Label.new()
	_title.theme_type_variation = "Big"
	vb.add_child(_title)
	_body = Label.new()
	_body.theme_type_variation = "Hint"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(310, 0)
	vb.add_child(_body)

## `tile_pos` = Mausposition in Kachel-Einheiten, `cell` = Kachel darunter; `active` = false blendet aus.
func update_for(w: RogueSimWorld, tile_pos: Vector2, cell: Vector2i, mouse: Vector2, active: bool) -> void:
	if not active or w == null:
		visible = false
		return
	var b := w.building_at(cell)
	var e: RogueEnemy = null
	if b == null:
		e = _enemy_near(w, tile_pos)
	if b != null:
		_title.text = tr("%s  (Stufe %d)") % [tr(w.shop_name(b.def_id)), b.level]
		_body.text = RogueItemInfo.building_stats(b)
	elif e != null:
		_title.text = tr("Gegner")
		_body.text = RogueItemInfo.enemy_stats(e)
	else:
		visible = false
		return
	visible = true
	var vp := get_viewport_rect().size
	size = Vector2.ZERO
	var pos := mouse + Vector2(18, 18)
	pos.x = minf(pos.x, vp.x - size.x - 8.0)
	pos.y = minf(pos.y, vp.y - size.y - 8.0)
	position = pos

func _enemy_near(w: RogueSimWorld, tile_pos: Vector2) -> RogueEnemy:
	var best: RogueEnemy = null
	var best_d := ENEMY_PICK_RADIUS * ENEMY_PICK_RADIUS
	for ent in w.entities:
		var e := ent as RogueEnemy
		if e == null or not e.alive:
			continue
		var d := Vector2(Fx.to_float(e.x), Fx.to_float(e.y)).distance_squared_to(tile_pos)
		if d < best_d:
			best_d = d
			best = e
	return best
