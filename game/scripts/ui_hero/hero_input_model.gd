class_name HeroInputModel
extends RefCounted
## Eingabelogik der Heldensteuerung (rein, ohne Nodes, rein lesend auf der Sim; testbar): Faehigkeitstasten und Klicks in
## Commands und Meldungen uebersetzen. Der Controller fuehrt das Ergebnis aus.
## Ergebnis-Dictionaries: {"action": "none|cast|arm|disarm|move|learn", "index", "x", "y", "toast"}.

static func _none(toast := "") -> Dictionary:
	return {"action": "none", "toast": toast}

## Taste/Knopf der Faehigkeit `index`: Zielfaehigkeiten werden "scharf" gestellt (naechster Klick wirkt), alle anderen sofort gewirkt.
## `armed` = bereits scharf gestellte Faehigkeit (-1 keine); dieselbe Taste nochmal nimmt zurueck.
static func ability_press(w: HeroWorld, local: int, index: int, armed: int) -> Dictionary:
	var pos := w.players.find(local)
	if pos < 0 or index < 0 or index >= HeroActor.RANKS:
		return _none()
	if armed == index:
		return {"action": "disarm", "toast": ""}
	var st := HeroHudModel.ability_state(w, pos, index)
	if not w.heroes[pos].alive:
		return _none(HeroHudModel.tr_("Dein Held ist gefallen"))
	if st["rank"] <= 0 or st["passive"]:
		return _none(st["why"])
	if st["cd_s"] > 0 or w.heroes[pos].mana < st["cost"]:
		return _none(st["why"])
	if st["needs_target"]:
		return {"action": "arm", "index": index, "toast": ""}
	return {"action": "cast", "index": index, "x": 0, "y": 0, "toast": ""}

## Klick/Tipp auf die Welt (Zentikacheln `wx`/`wy`). Mit scharfer Zielfaehigkeit wirkt sie dort (nur in Reichweite), sonst
## laeuft der Held hin. `right` = Rechtsklick: nimmt eine scharfe Faehigkeit zurueck, sonst Bewegung (wie WC3).
static func world_click(w: HeroWorld, local: int, armed: int, wx: int, wy: int, right: bool) -> Dictionary:
	var pos := w.players.find(local)
	if pos < 0:
		return _none()
	if armed >= 0:
		if right:
			return {"action": "disarm", "toast": ""}
		var h := w.heroes[pos]
		var ab: Dictionary = w.hero_def(pos)["abilities"][armed]
		if ab["kind"] == "blast" and HeroMath.dist2(h.x, h.y, wx, wy) > int(ab["range"]) * int(ab["range"]):
			return _none(HeroHudModel.tr_("Ziel zu weit entfernt"))
		return {"action": "cast", "index": armed, "x": wx, "y": wy, "toast": ""}
	if not in_own_zone(w, local, wx, wy):
		return _none()
	if not w.heroes[pos].alive:
		return _none(HeroHudModel.tr_("Dein Held ist gefallen"))
	return {"action": "move", "x": wx, "y": wy, "toast": ""}

## Liegt der Punkt in der eigenen Teamzone (nur dort kann der Held laufen)?
static func in_own_zone(w: HeroWorld, local: int, wx: int, wy: int) -> bool:
	var t := w.team_of(local)
	if t < 0:
		return false
	var dx := w.map.team_dx(t)
	return wx >= dx and wx <= dx + w.map.zone_w and wy >= 0 and wy <= w.map.zone_h

## Fertigkeitspunkt: Taste Umschalt+Zahl bzw. "+"-Knopf.
static func learn_press(w: HeroWorld, local: int, index: int) -> Dictionary:
	var pos := w.players.find(local)
	if pos < 0 or index < 0 or index >= HeroActor.RANKS:
		return _none()
	var st := HeroHudModel.ability_state(w, pos, index)
	if not st["can_learn"]:
		var h := w.heroes[pos]
		if h.points < 1:
			return _none(HeroHudModel.reject_text("learn:points"))
		return _none(HeroHudModel.reject_text("learn:max" if st["rank"] >= st["max_rank"] else "learn:level"))
	return {"action": "learn", "index": index, "toast": ""}
