class_name HudModel
extends RefCounted
## Anzeige-Texte und -Zustaende des HUD aus dem Sim-Zustand (reine Logik, rein lesend, ohne Nodes; testbar).

const TPS := SimWorld.TICKS_PER_SECOND

static func tr_(s: String) -> String:
	return TranslationServer.translate(s)

static func phase_text(w: SimWorld) -> String:
	if w.director.in_build_phase():
		return tr_("Bauphase: %d s") % ((w.build_ticks_left() + TPS - 1) / TPS)
	return tr_("Welle läuft: %d Gegner") % w.enemy_count()

## Zusatz zur Phasenanzeige im Solo-Pausemodus (Tempo 0): "Pausiert - Bauen moeglich" nur in der Bauphase.
static func pause_suffix(frozen: bool, building: bool) -> String:
	if not frozen:
		return ""
	return " · " + (tr_("Pausiert – Bauen möglich") if building else tr_("Pausiert"))

static func wave_text(w: SimWorld) -> String:
	return tr_("Welle %d / %d") % [w.wave_number(), int(w.rules["wave"]["win_wave"])]

static func path_text(w: SimWorld) -> String:
	return tr_("Weg: %d Felder") % maxi(w.map.path_length(), 0)

static func lives_text(w: SimWorld) -> String:
	return "%d / %d" % [maxi(w.lives, 0), int(w.rules["lives"])]

## Gold der Mitspieler, z.B. "S2: 120 · S3: 80" (leer im Solo).
static func others_gold_text(w: SimWorld, local: int) -> String:
	var parts: PackedStringArray = []
	for p in w.roster:
		if p != local:
			parts.append(tr_("S%d: %d") % [p + 1, w.gold_of(p)])
	return " · ".join(parts)

## Zustand des Bereit-Knopfes: {visible, pressed, text}. Sichtbar nur in der Bauphase fuer Spieler der Liste.
static func ready_state(w: SimWorld, local: int) -> Dictionary:
	var vis := w.director.in_build_phase() and not w.director.is_finished() and w.roster.has(local)
	var text := tr_("Bereit")
	if w.roster.size() > 1:
		text = tr_("Bereit (%d/%d)") % [w.ready_count(), w.roster.size()]
	return {"visible": vis, "pressed": w.is_ready(local), "text": text}

## Erstattung beim Verkauf (wie SimWorld.try_sell).
static func refund(w: SimWorld, b: Building) -> int:
	return Fx.mulpermille(b.paid, int(w.rules["sell_permille"]))

## Auswahl-Zeile fuer einen Turm: {text, can_sell (eigener Turm), sell_enabled (zusaetzlich Bauphase), sell_text,
## can_upgrade (eigener Turm mit naechster Stufe), upgrade_enabled (Bauphase, Gold, Bereich), upgrade_text, upgrade_tip,
## options}. `options` = Liste der Verbesserungen {path ("" linear, "a"/"b" Pfadwahl), cost, enabled, text, tip}: ein Eintrag bei
## linearer Verbesserung, zwei bei der Pfadwahl (Stufe 2 -> 3), keiner auf der hoechsten Stufe. Die Felder `upgrade_*` gelten
## fuer die erste Option (Kompatibilitaet).
static func selection(w: SimWorld, b: Building, local: int) -> Dictionary:
	var own := b.owner_id == local
	var who := tr_("Dein Turm") if own else tr_("Turm von Spieler %d") % (b.owner_id + 1)
	var options := upgrade_options(w, b, local) if own else []
	var first: Dictionary = options[0] if not options.is_empty() else {}
	return {
		"text": "%s: %s" % [who, tr_(w.shop_name(b.def_id))],
		"can_sell": own,
		"sell_enabled": own and w.in_build_phase(),
		"can_upgrade": not options.is_empty(),
		"upgrade_enabled": not first.is_empty() and first["enabled"],
		"upgrade_text": first.get("text", ""),
		"upgrade_tip": first.get("tip", ""),
		"options": options,
		"sell_text": tr_("Verkaufen (+%d Gold)") % refund(w, b) if w.in_build_phase() else tr_("Nur in der Bauphase"),
	}

## Verbesserungs-Optionen des Turms (siehe `selection`).
static func upgrade_options(w: SimWorld, b: Building, local: int) -> Array:
	var out := []
	var paths := w.upgrade_paths(b.def_id)
	for p in paths:
		var nid := w.next_tier_id(b.def_id, p)
		var nd: Dictionary = w.shop_defs[nid]
		var reason := w.preview_upgrade(local, b.cell, p)
		var cost := int(nd["cost"])
		var label := tr_("Verbessern (%d Gold)") % cost
		if p != "":
			label = tr_("Pfad %s: %s (%d Gold)") % [p.to_upper(), tr_(nd["name"]), cost]
		var note := ItemInfo.air_change_note(w.shop_defs[b.def_id], nd)
		if note != "":
			label += "\n" + note
		if reason == "locked":
			label += "\n" + ItemInfo.locked_short(w.upgrade_unmet(b.cell, p))
		out.append({"path": p, "cost": cost, "enabled": reason == "", "text": label, "tip": upgrade_tip(w, b, reason, p)})
	return out

## Tooltip eines Verbessern-Knopfes: Werte der naechsten Stufe (Pfad `path`) bzw. Grund, warum es nicht geht.
static func upgrade_tip(w: SimWorld, b: Building, reason: String, path := "") -> String:
	var nid := w.next_tier_id(b.def_id, path)
	if nid == "":
		return ""
	var nd: Dictionary = w.shop_defs[nid]
	var air := ItemInfo.air_change_note(w.shop_defs[b.def_id], nd)
	var tip := "%s  [%s]\n%s%s\n%s" % [tr_(nd["name"]), "I" if path == "b" else "U", ItemInfo.upgrade_diff(w.shop_defs[b.def_id], nd),
		ItemInfo.effect_line(nd), tr_("Kosten: %d Gold") % int(nd["cost"])]
	tip += "\n" + ItemInfo.targets_text(nd.get("targets", "ground")) + ("  (%s)" % air if air != "" else "")
	if path != "":
		tip += "\n" + tr_("Pfadwahl ist dauerhaft.")
	var reqs := w.unlock_requirements(nid)
	if not reqs.is_empty():
		tip += "\n" + tr_("Meisterstufe") + " · " + ItemInfo.unlock_text(reqs)
	if reason == "locked":
		tip += "\n" + ItemInfo.locked_text(w.upgrade_unmet(b.cell, path))
	if reason == "gold":
		tip += "\n" + tr_("Zu teuer: es fehlen %d Gold.") % (int(nd["cost"]) - w.gold_of(b.owner_id))
	elif reason == "phase":
		tip += "\n" + tr_("Nur in der Bauphase")
	return tip

## "" (läuft), "lost" oder "won".
static func over_state(w: SimWorld) -> String:
	if w.is_lost():
		return "lost"
	return "won" if w.is_won() else ""

static func over_title(state: String) -> String:
	return tr_("Sieg! Alle Wellen überstanden") if state == "won" else tr_("Die Basis ist gefallen")

static func over_stats(w: SimWorld) -> String:
	return tr_("Erreichte Welle: %d   ·   Gegner besiegt: %d") % [w.wave_number(), w.kills]
