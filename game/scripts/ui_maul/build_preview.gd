class_name BuildPreview
extends RefCounted
## Vorschau eines Bauversuchs fuer Geisterbild und Meldungen (reine Logik, rein lesend auf der Sim,
## kein Zustand ausser dem Ergebnis). Die Sim entscheidet beim Ausfuehren des Commands erneut (Lockstep).

var ok := false
var reason := ""          ## "" = ok, sonst "zone", "rock", "area", "invalid", "occupied", "gold", "enemy", "blocked", "phase", "budget", "nohand"
var missing_gold := 0
var path: Array[Vector2i] = []   ## neuer kuerzester Weg inkl. Start (nur bei ok)
var old_len := -1         ## Weglaenge (Schritte) vorher
var new_len := -1         ## Weglaenge nachher (nur bei ok)
var cell := Vector2i(-1, -1)
var item := ""

static func evaluate(w: SimWorld, player: int, item_id: String, p_cell: Vector2i) -> BuildPreview:
	var p := BuildPreview.new()
	p.cell = p_cell
	p.item = item_id
	p.old_len = w.map.path_length()
	if not w.shop_defs.has(item_id) or not w.map.in_bounds(p_cell):
		p.reason = "invalid"
		return p
	if w.map.is_zone(p_cell):
		p.reason = "zone"
		return p
	p.reason = w.preview_build(player, item_id, p_cell, true)
	if p.reason == "gold":
		p.missing_gold = w.price_of(item_id) - w.gold_of(player)
	if p.reason == "":
		p.ok = true
		p.path = w.map.path_cells_if_blocked(p_cell)
		p.new_len = p.path.size() - 1
	return p

## Lokalisierter Ablehnungsgrund.
static func reason_text(reason: String, missing := 0) -> String:
	match reason:
		"zone": return tr_("Sperrzone: hier darf nicht gebaut werden.")
		"rock": return tr_("Felsen: hier kann nicht gebaut werden.")
		"area": return tr_("Fremder Bereich: hier baut ein anderer Spieler.")
		"invalid": return tr_("Hier kann nicht gebaut werden.")
		"occupied": return tr_("Die Kachel ist schon belegt.")
		"gold": return tr_("Zu teuer: es fehlen %d Gold.") % missing
		"enemy": return tr_("Ein Gegner steht im Weg.")
		"blocked": return tr_("Der Weg darf nicht komplett versperrt werden.")
		"phase": return tr_("Nur in der Bauphase")
		"nohand": return tr_("Diese Karte hast du nicht (mehr) auf der Hand.")
		"pending": return tr_("Erst die Ziehung entscheiden: einen Turm behalten.")
		"mismatch": return tr_("Nur zwei gleiche Türme gleicher Stufe lassen sich kombinieren.")
		"max": return tr_("Dieser Turm hat bereits die höchste Stufe.")
		"budget": return tr_("Zu viele Aktionen auf einmal, bitte kurz warten.")
	return ""

## Eine Zeile fuer HUD/Geisterbild: Grund bzw. neue Weglaenge.
func summary() -> String:
	if not ok:
		return reason_text(reason, missing_gold)
	var d := new_len - old_len
	if d == 0:
		return tr_("Weg bleibt gleich lang (%d Felder).") % new_len
	return tr_("Weg: %d Felder (%+d).") % [new_len, d]

static func tr_(s: String) -> String:
	return TranslationServer.translate(s)
