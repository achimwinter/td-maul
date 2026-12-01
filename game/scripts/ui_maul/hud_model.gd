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
## can_upgrade (eigener Turm mit naechster Stufe), upgrade_enabled (Bauphase, Gold, Bereich), upgrade_text, upgrade_tip}.
static func selection(w: SimWorld, b: Building, local: int) -> Dictionary:
	var own := b.owner_id == local
	var who := tr_("Dein Turm") if own else tr_("Turm von Spieler %d") % (b.owner_id + 1)
	var cost := w.upgrade_cost(b.cell)
	var reason := w.preview_upgrade(local, b.cell) if own else "invalid"
	return {
		"text": "%s: %s" % [who, tr_(w.shop_name(b.def_id))],
		"can_sell": own,
		"sell_enabled": own and w.in_build_phase(),
		"can_upgrade": own and cost >= 0,
		"upgrade_enabled": reason == "",
		"upgrade_text": tr_("Verbessern (%d Gold)") % cost if cost >= 0 else "",
		"upgrade_tip": upgrade_tip(w, b, reason),
		"sell_text": tr_("Verkaufen (+%d Gold)") % refund(w, b) if w.in_build_phase() else tr_("Nur in der Bauphase"),
	}

## Tooltip des Verbessern-Knopfes: Werte der naechsten Stufe bzw. Grund, warum es nicht geht.
static func upgrade_tip(w: SimWorld, b: Building, reason: String) -> String:
	var nid := w.next_tier_id(b.def_id)
	if nid == "":
		return ""
	var nd: Dictionary = w.shop_defs[nid]
	var tip := "%s  [U]\n%s%s\n%s" % [tr_(nd["name"]), ItemInfo.upgrade_diff(w.shop_defs[b.def_id], nd), ItemInfo.effect_line(nd),
		tr_("Kosten: %d Gold") % int(nd["cost"])]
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
