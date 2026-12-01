class_name RogueTutorial
extends CanvasLayer
## Interaktives Solo-RogueTutorial: blendet pro Schritt Text und Hervorhebung (Rahmen + Pfeil) ein.
## Beobachtet nur (Sim-Lesezugriffe, HUD-/Kamera-Zustand) und steuert hoechstens die Zeit ueber
## `runner.speed` (nur Solo erlaubt). Keine Sonderregeln in der Sim (CORE_IDEA/ADR-0005).

signal finished(skipped: bool)

const PANEL_W := 330.0
const CAM_MOVE_PX := 150.0
const CAM_ZOOM_REL := 0.1

var model: RogueTutorialModel
var runner: LevelRunner
var sim_world: RogueSimWorld:   ## die Rogue-Welt des Runners (der Runner selbst kennt nur SimBase)
	get: return runner.sim as RogueSimWorld
var hud: RogueHud
var cam: CameraRig
var active := false

var _panel: PanelContainer
var _title: Label
var _text: Label
var _extra: Label
var _next: Button
var _skip_step: Button
var _end: Button
var _hl: Control
var _t := 0.0
var _last_index := -1
var _cam_ref_pos := Vector2.ZERO
var _cam_ref_zoom := 1.0
var _build_spot := Vector2i(-1, -1)
var _pending_pace := -1   ## Zeitlauf des Schritts; wird nicht hinter einem offenen Menue angewandt

func _init() -> void:
	layer = 6
	visible = false

func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	add_child(root)
	_hl = Control.new()
	_hl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hl.draw.connect(_draw_highlight)
	root.add_child(_hl)
	_panel = PanelContainer.new()
	_panel.theme_type_variation = "PanelAccent"
	_panel.position = Vector2(10, 84)
	root.add_child(_panel)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(PANEL_W, 0)
	vb.add_theme_constant_override("separation", 8)
	_panel.add_child(vb)
	_title = Label.new()
	_title.theme_type_variation = "Big"
	vb.add_child(_title)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(PANEL_W, 0)
	vb.add_child(_text)
	_extra = Label.new()
	_extra.theme_type_variation = "Hint"
	_extra.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_extra.custom_minimum_size = Vector2(PANEL_W, 0)
	_extra.add_theme_color_override("font_color", UiTheme.GOLD)
	vb.add_child(_extra)
	_next = _button("", func(): model.advance(), "Primary")
	vb.add_child(_next)
	_skip_step = _button("", func(): model.advance())
	vb.add_child(_skip_step)
	_end = _button("", func(): model.skip_all())
	vb.add_child(_end)

## Setzt alle sprachabhaengigen Texte des aktuellen Schritts (bei Schrittwechsel und Sprachwechsel).
func _apply_texts() -> void:
	if model == null or _title == null:
		return
	var step := model.current()
	_title.text = tr("Tutorial %d/%d") % [model.index + 1, model.count()]
	_text.text = RogueTutorialModel.step_text(String(step["id"]))
	_next.text = tr("Los geht's!") if step["id"] == "finish" else tr("Weiter")
	_skip_step.text = tr("Schritt überspringen")
	_end.text = tr("Tutorial beenden")

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_apply_texts()

func _button(text: String, cb: Callable, variation := "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(cb)
	return b

func start(p_runner: LevelRunner, p_hud: RogueHud, p_cam: CameraRig) -> void:
	runner = p_runner
	hud = p_hud
	cam = p_cam
	model = RogueTutorialModel.new()
	active = true
	visible = true
	_last_index = -1
	_build_spot = Vector2i(-1, -1)
	_enter_step()

## Beendet ohne Status zu speichern (z.B. Rueckkehr ins Menue).
func stop() -> void:
	active = false
	visible = false

func _finish() -> void:
	var skipped := model.skipped
	active = false
	visible = false
	if runner != null and sim_world != null:
		runner.speed = 1
	UiPrefs.set_value("tutorial_done", true)
	finished.emit(skipped)

func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	_panel.position.y = hud.top_bar_bottom() + 8.0
	var w := sim_world
	if w == null or w.is_lost():
		stop()
		return
	_apply_pace()
	model.update(_observe(w))
	if model.finished:
		_finish()
		return
	if model.index != _last_index:
		_enter_step()
	_update_extra(w)
	_hl.queue_redraw()

# --- Beobachtung (nur lesend) ---------------------------------------------------

func _tower_item(w: RogueSimWorld) -> String:
	var fallback := ""
	for id in w.shop_order():
		var d: Dictionary = w.shop_defs[id]
		if d.get("kind", "") == "tower":
			if d.get("mode", "") == "single":
				return id
			if fallback == "":
				fallback = id
	return fallback

func _utility_item(w: RogueSimWorld) -> String:
	var fallback := ""
	for id in w.shop_order():
		var d: Dictionary = w.shop_defs[id]
		if d.get("kind", "") == "utility":
			if d.get("produces", "") == "gold":
				return id
			if fallback == "":
				fallback = id
	return fallback

func _observe(w: RogueSimWorld) -> Dictionary:
	var towers := 0
	var utils := 0
	var max_lvl := 0
	for e in w.entities:
		if e is RogueTower:
			towers += 1
		elif e is RogueUtility:
			utils += 1
		if e is RogueBuilding:
			max_lvl = maxi(max_lvl, (e as RogueBuilding).level)
	var sel_tower := false
	if hud.selected_building != 0:
		sel_tower = w.get_entity(hud.selected_building) is RogueTower
	return {
		"cam_moved": cam.position.distance_to(_cam_ref_pos) > CAM_MOVE_PX,
		"cam_zoomed": absf(cam.zoom.x / _cam_ref_zoom - 1.0) > CAM_ZOOM_REL,
		"selected_item": hud.selected_item,
		"tower_item": _tower_item(w),
		"selected_is_tower": sel_tower,
		"towers": towers,
		"utilities": utils,
		"max_upgrade_level": max_lvl,
		"pending_choices": w.pending_choices.size(),
		"level": w.level,
	}

# --- Schritte ---------------------------------------------------------------------

func _apply_pace() -> void:
	if _pending_pace < 0 or OverlayPanel.any_open():
		return
	match _pending_pace:
		RogueTutorialModel.Pace.PAUSE: runner.speed = 0
		RogueTutorialModel.Pace.RUN: runner.speed = 1
		RogueTutorialModel.Pace.FAST: runner.speed = 3
	_pending_pace = -1

func _enter_step() -> void:
	_last_index = model.index
	var step := model.current()
	var w := sim_world
	match step["id"]:
		"base":
			var b := Vector2(w.map.base) * RogueWorldView.TILE + Vector2.ONE * RogueWorldView.TILE * 0.5
			cam.focus(b, 0.9)
		"camera":
			_cam_ref_pos = cam.position
			_cam_ref_zoom = cam.zoom.x
		"place_tower":
			_build_spot = _find_build_spot(w)
	_pending_pace = int(step["pace"])
	_apply_pace()
	_apply_texts()
	var info: bool = step["kind"] == "info"
	_next.visible = info
	_skip_step.visible = not info
	_end.visible = step["id"] != "finish"

## Extra-Zeile: fehlendes Gold fuer den aktuellen Schritt.
func _update_extra(w: RogueSimWorld) -> void:
	var missing := 0
	match String(model.current()["id"]):
		"upgrade_buy":
			for e in w.entities:
				if e is RogueTower:
					missing = w.upgrade_price(e as RogueBuilding) - w.gold
					break
		"utility":
			missing = w.price_of(_utility_item(w)) - w.gold
		"select_tower", "place_tower":
			missing = w.price_of(_tower_item(w)) - w.gold
	var text := ""
	if String(model.current()["id"]) == "place_tower" and hud.selected_item == "":
		text = tr("Der Turm ist nicht ausgewählt: wähle ihn zuerst im Shop (Taste 1).")
	elif missing > 0:
		text = tr("Dir fehlen noch %d Gold – das Spiel läuft, gleich reicht es.") % missing
	_extra.text = text
	_extra.visible = text != ""

## Freie Kachel direkt neben der Strasse, ein Stueck vor der Basis (stabil, einmal gewaehlt).
func _find_build_spot(w: RogueSimWorld) -> Vector2i:
	var road: Array = w.map.roads[0]
	for off in [8, 10, 6, 12, 5, 14]:
		var i: int = road.size() - off
		if i < 0:
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var c: Vector2i = Vector2i(road[i]) + d
			if w.can_build_at(c):
				return c
	return Vector2i(-1, -1)

# --- Hervorhebung --------------------------------------------------------------------

func _target_world_pos(target: String) -> Variant:
	var w := sim_world
	match target:
		"world:base":
			return (Vector2(w.map.base) + Vector2(0.5, 0.5)) * RogueWorldView.TILE
		"world:build_spot":
			if _build_spot.x < 0:
				return null
			return (Vector2(_build_spot) + Vector2(0.5, 0.5)) * RogueWorldView.TILE
		"world:tower":
			for e in w.entities:
				if e is RogueTower:
					return (Vector2((e as RogueBuilding).cell) + Vector2(0.5, 0.5)) * RogueWorldView.TILE
	return null

func _target_rect(w: RogueSimWorld, target: String) -> Rect2:
	if target == "shop:tower":
		return hud.target_rect("shop:" + _tower_item(w))
	if target == "shop:utility":
		return hud.target_rect("shop:" + _utility_item(w))
	if target.begins_with("ui:") or target.begins_with("shop:"):
		return hud.target_rect(target.substr(3) if target.begins_with("ui:") else target)
	return Rect2()

func _draw_highlight() -> void:
	if not active or runner == null or sim_world == null:
		return
	var target := String(model.current()["target"])
	if target == "":
		return
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	var col := Color(UiTheme.GOLD.r, UiTheme.GOLD.g, UiTheme.GOLD.b, 0.65 + 0.35 * pulse)
	if target.begins_with("world:"):
		var wp = _target_world_pos(target)
		if wp == null:
			return
		var p: Vector2 = get_viewport().get_canvas_transform() * (wp as Vector2)
		var r := RogueWorldView.TILE * cam.zoom.x * (0.7 + 0.1 * pulse)
		if target == "world:build_spot":
			var half := Vector2.ONE * RogueWorldView.TILE * cam.zoom.x * 0.5
			_hl.draw_rect(Rect2(p - half, half * 2.0), Color(col.r, col.g, col.b, 0.22))
			_hl.draw_rect(Rect2(p - half, half * 2.0), col, false, 3.0)
		else:
			_hl.draw_arc(p, r, 0.0, TAU, 48, col, 3.0, true)
		_arrow(p + Vector2(0, -r - 6), Vector2.DOWN, col)
	else:
		var rect := _target_rect(sim_world, target)
		if rect.size == Vector2.ZERO:
			return
		_hl.draw_rect(rect.grow(4.0 + 3.0 * pulse), col, false, 3.0)
		if rect.get_center().y < get_viewport().get_visible_rect().size.y * 0.5:
			_arrow(Vector2(rect.get_center().x, rect.end.y + 10.0), Vector2.UP, col)
		else:
			_arrow(Vector2(rect.get_center().x, rect.position.y - 10.0), Vector2.DOWN, col)

## Pfeilspitze bei `tip` zeigt in Richtung `dir` (Spitze liegt am Ziel, Koerper wippt davon weg).
func _arrow(tip: Vector2, dir: Vector2, col: Color) -> void:
	var bob := 6.0 * sin(_t * 6.0)
	var t := tip - dir * (4.0 + absf(bob))
	var side := dir.orthogonal()
	_hl.draw_colored_polygon(PackedVector2Array([t, t - dir * 22.0 + side * 12.0, t - dir * 22.0 - side * 12.0]), col)
	_hl.draw_line(t - dir * 22.0, t - dir * 44.0, col, 5.0)
