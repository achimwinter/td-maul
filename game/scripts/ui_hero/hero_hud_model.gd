class_name HeroHudModel
extends RefCounted
## Anzeige-Texte und -Zustaende des Hero-HUD aus dem Sim-Zustand (reine Logik, rein lesend, ohne Nodes; testbar).
## Positionen (`pos`) sind Indizes in `HeroWorld.players`; `local` ist die Spieler-id.

const TPS := SimBase.TICKS_PER_SECOND
const TILE_UNITS := 100   ## Zentikacheln je Kachel (nur Anzeige: Reichweiten in Kacheln)

static func tr_(s: String) -> String:
	return TranslationServer.translate(s)

static func secs(ticks: int) -> int:
	return (maxi(ticks, 0) + TPS - 1) / TPS

## Einkommen pro Zahlung und Abstand in Sekunden.
static func income_text(w: HeroWorld, local: int) -> String:
	return tr_("+%d alle %d s") % [w.income_of(local), int(w.rules["income_every"]) / TPS]

## Sekunden bis zur naechsten Einkommenszahlung.
static func income_in(w: HeroWorld) -> int:
	var every := int(w.rules["income_every"])
	return secs(every - w.tick % every)

## Eine Zeile je Team: {team, text, own, lives, max, alive}. Eigenes Team zuerst.
static func team_lines(w: HeroWorld, local: int) -> Array[Dictionary]:
	var mine := w.team_of(local)
	var out: Array[Dictionary] = []
	var others := w.team_count() - 1
	var order: Array[int] = [mine]
	for t in w.team_count():
		if t != mine:
			order.append(t)
	for t in order:
		if t < 0:
			continue
		var name := tr_("Dein Team") if t == mine else (tr_("Gegner") if others == 1 else tr_("Team %d") % (t + 1))
		var alive := w.is_team_alive(t)
		var text := "%s: %d / %d" % [name, w.team_lives[t], int(w.rules["team_lives"])] if alive else "%s: %s" % [name, tr_("ausgeschieden")]
		out.append({"team": t, "text": text, "own": t == mine, "lives": w.team_lives[t], "max": int(w.rules["team_lives"]), "alive": alive})
	return out

## Zustand des Helden: Name, Level, XP (Promille bis zum naechsten Level), HP/Mana, Tot-Anzeige, freie Punkte.
static func hero_state(w: HeroWorld, pos: int) -> Dictionary:
	var h := w.heroes[pos]
	var def := w.hero_def(pos)
	var need := w.xp_to_next(pos)
	var prev := 0 if h.level <= 1 else int(w.rules["hero"]["xp"][h.level - 2])
	var frac := 1000 if need <= 0 else clampi((h.xp - prev) * 1000 / maxi(need - prev, 1), 0, 1000)
	var hp_max := w.hero_max_hp(pos)
	var mana_max := w.hero_max_mana(pos)
	return {
		"name": tr_(str(def.get("name", ""))),
		"level": h.level,
		"level_text": tr_("Stufe %d") % h.level,
		"xp_pm": frac,
		"xp_text": tr_("EP %d / %d") % [h.xp, need] if need > 0 else tr_("Höchststufe"),
		"hp": h.hp, "hp_max": hp_max, "hp_text": "%d / %d" % [h.hp, hp_max],
		"mana": h.mana, "mana_max": mana_max, "mana_text": "%d / %d" % [h.mana, mana_max],
		"alive": h.alive,
		"respawn_s": secs(h.respawn_left),
		"status": "" if h.alive else tr_("Gefallen – Wiederbelebung in %d s") % secs(h.respawn_left),
		"points": h.points,
		"points_text": tr_("Fertigkeitspunkte: %d") % h.points if h.points > 0 else "",
		"kills": h.kills,
		"invuln": w.hero_invulnerable(pos),
	}

## Reichweite/Radius in Kacheln als Text ("6" oder "2,5").
static func tiles(units: int) -> String:
	var t10 := units * 10 / TILE_UNITS
	return "%d" % (t10 / 10) if t10 % 10 == 0 else ("%d,%d" % [t10 / 10, t10 % 10])

## Faehigkeit `i` des Helden `pos`: Name, Rang, Kosten, Abklingzeit, Zielart, Knopf-Zustaende, Tooltip.
static func ability_state(w: HeroWorld, pos: int, i: int) -> Dictionary:
	var h := w.heroes[pos]
	var ab: Dictionary = w.hero_def(pos)["abilities"][i]
	var rank: int = h.ranks[i]
	var max_rank := int(ab["max_rank"])
	var kind: String = ab["kind"]
	var show_rank := maxi(rank, 1)
	var cost := HeroMath.rank_val(ab, "mana", show_rank)
	var cd_total := HeroMath.rank_val(ab, "cooldown", show_rank)
	var learn_need := int(ab["req_level"]) + int(ab["req_step"]) * rank
	var can_learn := h.points > 0 and rank < max_rank and h.level >= learn_need and w.is_team_alive(w.team_of_pos(pos))
	var passive := kind == "passive"
	var ready := rank > 0 and not passive and h.cds[i] <= 0 and h.mana >= cost and h.alive
	var why := ""
	if rank <= 0:
		why = tr_("Noch nicht gelernt")
	elif passive:
		why = tr_("Passiv")
	elif not h.alive:
		why = tr_("Gefallen")
	elif h.cds[i] > 0:
		why = tr_("Abklingzeit: %d s") % secs(h.cds[i])
	elif h.mana < cost:
		why = tr_("Zu wenig Mana")
	var line := tr_("Rang %d/%d") % [rank, max_rank]
	if rank > 0 and not passive:
		line += " · " + tr_("%d Mana") % cost
	return {
		"index": i, "name": tr_(str(ab.get("name", ""))), "kind": kind, "rank": rank, "max_rank": max_rank,
		"line": line, "cost": cost, "cd_s": secs(h.cds[i]), "cd_pm": 0 if cd_total <= 0 else clampi(h.cds[i] * 1000 / cd_total, 0, 1000),
		"passive": passive, "ready": ready, "needs_target": kind == "blast", "can_learn": can_learn,
		"learn_text": tr_("Lernen"), "why": why, "learn_need": learn_need,
		"tip": ability_tip(ab, show_rank, rank, learn_need, h.level),
	}

## Tooltip einer Faehigkeit fuer `rank` (0 = noch nicht gelernt: zeigt Rang 1).
static func ability_tip(ab: Dictionary, show_rank: int, rank: int, learn_need: int, level: int) -> String:
	var parts: PackedStringArray = [tr_(str(ab.get("name", ""))), tr_(str(ab.get("text", "")))]
	var kind: String = ab["kind"]
	var v := func(key: String) -> int: return HeroMath.rank_val(ab, key, show_rank)
	if kind != "passive":
		parts.append(tr_("Mana %d · Abklingzeit %d s") % [v.call("mana"), secs(v.call("cooldown"))])
	if kind == "blast":
		parts.append(tr_("Reichweite %s · Radius %s") % [tiles(int(ab["range"])), tiles(v.call("radius"))])
	elif kind == "nova":
		parts.append(tr_("Radius %s") % tiles(v.call("radius")))
	if v.call("damage") > 0 and kind in ["blast", "nova"]:
		parts.append(tr_("Schaden %d") % v.call("damage"))
	if kind == "heal":
		parts.append(tr_("Heilung %d") % v.call("heal"))
	if kind == "buff":
		parts.append(tr_("Dauer %d s") % secs(v.call("duration")))
	if v.call("stun") > 0:
		parts.append(tr_("Betäubung %d s") % secs(v.call("stun")))
	if v.call("slow_pm") > 0:
		parts.append(tr_("Verlangsamung %d %%") % (v.call("slow_pm") / 10))
	if rank < int(ab["max_rank"]):
		parts.append(tr_("Nächster Rang ab Stufe %d") % learn_need + (" " + tr_("(erreicht)") if level >= learn_need else ""))
	return "\n".join(parts)

## Einheitentypen in Anzeigereihenfolge (Feld `order`, dann id): Array von unit_ids.
static func unit_order(w: HeroWorld) -> Array[String]:
	var ids: Array[String] = []
	for id in w.unit_ids:
		ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		var oa := int(w.shop_defs[a].get("order", 0))
		var ob := int(w.shop_defs[b].get("order", 0))
		return oa < ob if oa != ob else a < b)
	return ids

## Kaufknopf einer Einheit: Text (2 Zeilen), Kosten, aktiv?, Tooltip. `count` = Anzahl je Klick, `target` = Spieler-id.
static func unit_state(w: HeroWorld, local: int, unit_id: String, count: int, target: int) -> Dictionary:
	var d: Dictionary = w.shop_defs[unit_id]
	var pos := w.players.find(local)
	var cost := int(d["cost"]) * count
	var gold := w.golds[pos] if pos >= 0 else 0
	var tpos := w.players.find(target)
	var q_ok: bool = tpos >= 0 and w.queues[tpos].size() / 2 + count <= int(w.rules["queue_max"])
	var alive := pos >= 0 and w.is_team_alive(w.team_of_pos(pos))
	var reason := ""
	if not alive:
		reason = tr_("Ausgeschieden")
	elif tpos < 0 or w.team_of_pos(tpos) == w.team_of_pos(pos) or not w.is_team_alive(w.team_of_pos(tpos)):
		reason = tr_("Kein Ziel")
	elif not q_ok:
		reason = tr_("Warteschlange voll")
	elif gold < cost:
		reason = tr_("Zu wenig Gold")
	var title := tr_(str(d["name"])) + ("  ×%d" % count if count > 1 else "")
	return {
		"id": unit_id, "title": title, "cost": cost, "affordable": gold >= cost,
		"text": "%s · %s\n%s" % [title, tr_("%d Gold") % cost, tr_("Einkommen +%d · Leben %d · Schaden %d") % [int(d["income"]) * count, int(d["hp"]), int(d["damage"])]],
		"enabled": reason == "", "why": reason,
		"tip": unit_tip(d, count),
	}

static func unit_tip(d: Dictionary, count: int) -> String:
	var parts: PackedStringArray = [tr_(str(d["name"]))]
	parts.append(tr_("Kosten %d Gold") % (int(d["cost"]) * count))
	parts.append(tr_("Einkommen +%d dauerhaft") % (int(d["income"]) * count))
	parts.append(tr_("Leben %d · Schaden %d · Rüstung %d") % [int(d["hp"]), int(d["damage"]), int(d["armor"])])
	parts.append(tr_("Reichweite %s · Tempo %d") % [tiles(int(d["range"])), int(d["speed"])])
	parts.append(tr_("Kostet bei Ankunft in der Basis %d Leben") % int(d["leak"]))
	parts.append(tr_("Kopfgeld %d Gold · %d EP für den Töter") % [int(d["bounty"]), int(d["xp"])])
	return "\n".join(parts)

## Upgrades nach id sortiert (wie `HeroWorld.upgrade_ids`).
static func upgrade_effect(d: Dictionary) -> String:
	var n := int(d["per_level"])
	match "%s.%s" % [d["scope"], d["stat"]]:
		"hero.damage": return tr_("Held: Schaden +%d") % n
		"hero.armor": return tr_("Held: Rüstung +%d") % n
		"hero.life": return tr_("Held: Leben +%d") % n
		"units.life_pm": return tr_("Einheiten: Leben +%d %%") % (n / 10)
		"units.damage_pm": return tr_("Einheiten: Schaden +%d %%") % (n / 10)
		"units.armor": return tr_("Einheiten: Rüstung +%d") % n
		"economy.income": return tr_("Einkommen +%d") % n
	return ""

## Upgrade-Knopf: Name, Stufe, Kosten der naechsten Stufe, aktiv?, Text, Tooltip.
static func upgrade_state(w: HeroWorld, local: int, upgrade_id: String) -> Dictionary:
	var d: Dictionary = w.shop_defs[upgrade_id]
	var pos := w.players.find(local)
	var lvl := w.upgrade_level(local, upgrade_id)
	var costs: Array = d["costs"]
	var maxed := lvl >= costs.size()
	var cost := 0 if maxed else int(costs[lvl])
	var gold := w.golds[pos] if pos >= 0 else 0
	var alive := pos >= 0 and w.is_team_alive(w.team_of_pos(pos))
	var why := ""
	if maxed:
		why = tr_("Höchste Stufe")
	elif not alive:
		why = tr_("Ausgeschieden")
	elif gold < cost:
		why = tr_("Zu wenig Gold")
	var name := tr_(str(d["name"]))
	var eff := upgrade_effect(d)
	var line2 := tr_("Stufe %d/%d") % [lvl, costs.size()] + (" · " + tr_("%d Gold") % cost if not maxed else "")
	return {
		"id": upgrade_id, "name": name, "level": lvl, "max": costs.size(), "cost": cost, "maxed": maxed,
		"affordable": maxed or gold >= cost, "enabled": why == "", "why": why,
		"text": "%s\n%s · %s" % [name, eff, line2],
		"tip": "%s\n%s\n%s" % [name, eff, line2],
	}

## Gegnerische Spieler-ids, die als Ziel fuer gesendete Einheiten in Frage kommen (anderes, lebendes Team).
static func targets(w: HeroWorld, local: int) -> Array[int]:
	var out: Array[int] = []
	var mine := w.team_of(local)
	for p in w.players:
		var t := w.team_of(p)
		if t != mine and w.is_team_alive(t):
			out.append(p)
	return out

## Gueltiges Ziel: `current`, wenn noch moeglich, sonst das erste.
static func fix_target(w: HeroWorld, local: int, current: int) -> int:
	var ts := targets(w, local)
	if ts.is_empty():
		return -1
	return current if ts.has(current) else ts[0]

static func target_text(p: int) -> String:
	return tr_("Spieler %d") % (p + 1)

## "" (laeuft), "win" oder "lose" (Team ausgeschieden bzw. Gegner uebrig).
static func over_state(w: HeroWorld, local: int) -> String:
	var t := w.team_of(local)
	if t < 0:
		return ""
	if not w.is_team_alive(t):
		return "lose"
	if w.is_over() and w.winner_team() == t:
		return "win"
	return ""

static func over_title(state: String) -> String:
	return tr_("Sieg!") if state == "win" else tr_("Niederlage")

static func over_stats(w: HeroWorld, local: int) -> String:
	var pos := w.players.find(local)
	if pos < 0:
		return ""
	var h := w.heroes[pos]
	return tr_("Held Stufe %d · %d Einheiten besiegt · Zeit %d:%02d") % [h.level, h.kills, w.tick / TPS / 60, (w.tick / TPS) % 60]

## Meldung zu einer abgelehnten Aktion ("<was>:<grund>", siehe `HeroMode.rejection_of`).
static func reject_text(code: String) -> String:
	match code:
		"cast:mana": return tr_("Zu wenig Mana")
		"cast:cooldown": return tr_("Fähigkeit lädt noch")
		"cast:rank": return tr_("Fähigkeit noch nicht gelernt")
		"cast:range": return tr_("Ziel zu weit entfernt")
		"cast:dead", "move:dead": return tr_("Dein Held ist gefallen")
		"cast:passive": return tr_("Passive Fähigkeit")
		"learn:points": return tr_("Keine Fertigkeitspunkte")
		"learn:level": return tr_("Heldenstufe zu niedrig")
		"learn:max": return tr_("Höchster Rang erreicht")
		"send:gold", "upgrade:gold": return tr_("Zu wenig Gold")
		"send:queue": return tr_("Warteschlange des Ziels ist voll")
		"send:target": return tr_("Kein gültiges Ziel")
		"upgrade:max": return tr_("Höchste Stufe erreicht")
		"move:eliminated", "cast:eliminated", "send:eliminated", "upgrade:eliminated", "learn:eliminated": return tr_("Dein Team ist ausgeschieden")
	return ""
