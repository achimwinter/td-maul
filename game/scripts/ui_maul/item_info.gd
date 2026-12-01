class_name ItemInfo
extends RefCounted
## Reine Anzeige-Texte aus den Daten (Shop-Definitionen) und Gebaeude-/Gegnerzustand.
## Kein Zustand, keine Sim-Schreibzugriffe; vollstaendig ueber tr() lokalisiert.

const TPS := SimWorld.TICKS_PER_SECOND

## Kurzbeschreibung der Rolle eines Shop-Gegenstands.
static func role_text(def: Dictionary) -> String:
	if def.get("kind", "") == "tower":
		match def.get("mode", "single"):
			"area": return tr_("Trifft alle Gegner rund um das Ziel (Flächenschaden).")
			"slow": return tr_("Trifft den nächsten Gegner und verlangsamt ihn.")
			"poison": return tr_("Trifft den nächsten Gegner und vergiftet ihn (Schaden über Zeit).")
			"stone": return tr_("Reiner Wegblocker: schießt nicht, ist aber verkaufbar.")
			_: return tr_("Trifft den nächsten Gegner im Radius.")
	return ""

static func tr_(s: String) -> String:
	return TranslationServer.translate(s)

## Werte aus den Daten: "Schaden 5 · Reichweite 4.0 · Cooldown 0.50 s" bzw. Ertrag.
static func stat_line(def: Dictionary) -> String:
	if def.get("kind", "") == "tower" and def.get("mode", "") == "stone":
		return ""
	if def.get("kind", "") == "tower":
		var s := tr_("Schaden %d · Reichweite %.1f · Cooldown %.2f s") % [int(def["damage"]), Fx.to_float(int(def["range"])), float(def["cooldown"]) / TPS]
		if int(def.get("radius", 0)) > 0:
			s += "\n" + tr_("Explosionsradius %.1f") % Fx.to_float(int(def["radius"]))
		s += effect_line(def)
		return s + "\n" + damage_type_text(def.get("damage_type", "physical")) + "\n" + targets_text(def.get("targets", "ground"))
	return ""

## Zielart eines Turms (Daten `targets`): nur Boden oder Boden + Luft.
static func targets_text(targets: String) -> String:
	return tr_("Ziele: Boden + Luft") if targets == "both" else tr_("Ziele: nur Boden")

## Kurzform der Zielart fuer Knoepfe: "Boden + Luft" / "Nur Boden".
static func targets_short(targets: String) -> String:
	return tr_("Boden + Luft") if targets == "both" else tr_("Nur Boden")

## Hinweis, wenn ein Upgrade die Zielart erweitert (Boden -> Boden + Luft): "Stufe 4 Pfad B: greift jetzt auch Luft an"; sonst "".
static func air_change_note(old: Dictionary, nw: Dictionary) -> String:
	if old.get("targets", "ground") == "both" or nw.get("targets", "ground") != "both":
		return ""
	var path: String = nw.get("path", "")
	if path != "":
		return tr_("Stufe %d Pfad %s: greift jetzt auch Luft an") % [int(nw["tier"]), path.to_upper()]
	return tr_("Stufe %d: greift jetzt auch Luft an") % int(nw["tier"])

## Schadensart (Daten `damage_type`): Ruestung wirkt nur auf physischen Schaden.
static func damage_type_text(dt: String) -> String:
	return tr_("Schadensart: magisch (ignoriert Rüstung)") if dt == "magic" else tr_("Schadensart: physisch (Rüstung wirkt)")

## Zusatzzeilen fuer Effekte (Verlangsamung, Gift und die Fraktions-Spezialeffekte); leer, wenn der Turm keine hat.
## Die Zeilen folgen den Datenfeldern, nicht dem Modus (ein Flaechenturm kann auch vergiften).
static func effect_line(def: Dictionary) -> String:
	var s := ""
	if int(def.get("slow_permille", 0)) > 0:
		s += "\n" + tr_("Verlangsamung %d %% für %.1f s") % [int(def["slow_permille"]) / 10, float(def["slow_ticks"]) / TPS]
	if int(def.get("poison_dmg", 0)) > 0:
		s += "\n" + tr_("Gift %d alle 0,5 s für %.1f s") % [int(def["poison_dmg"]), float(def["poison_ticks"]) / TPS]
	if int(def.get("armor_pierce_permille", 0)) > 0:
		s += "\n" + tr_("Durchschlag: ignoriert %d %% der Rüstung") % (int(def["armor_pierce_permille"]) / 10)
	if int(def.get("air_bonus_permille", 0)) > 0:
		s += "\n" + tr_("Luftbonus: +%d %% Schaden gegen Flieger") % (int(def["air_bonus_permille"]) / 10)
	if int(def.get("execute_below_permille", 0)) > 0:
		s += "\n" + tr_("Hinrichtung: +%d %% Schaden gegen Gegner unter %d %% HP") % [int(def["execute_bonus_permille"]) / 10, int(def["execute_below_permille"]) / 10]
	if int(def.get("chain", 0)) > 0:
		s += "\n" + tr_("Kettenschaden: %d weitere Ziele mit %d %% Schaden") % [int(def["chain"]), int(def["chain_permille"]) / 10]
	if int(def.get("kill_bonus", 0)) > 0:
		s += "\n" + tr_("Kopfgeld: +%d Gold je Kill") % int(def["kill_bonus"])
	if int(def.get("multi", 0)) > 0:
		s += "\n" + tr_("Mehrfachschuss: %d weitere Ziele mit vollem Schaden") % int(def["multi"])
	if int(def.get("aura_slow_permille", 0)) > 0:
		s += "\n" + tr_("Aura: verlangsamt alle Gegner in Reichweite um %d %%") % (int(def["aura_slow_permille"]) / 10)
	if int(def.get("kill_bonus_permille", 0)) > 0:
		s += "\n" + tr_("Seelen-Ernte: +%d %% des Kill-Golds je Kill") % (int(def["kill_bonus_permille"]) / 10)
	return s

## Freischaltbedingungen als Text, z. B. "Freischaltung: Welle 26 + 30 Kills mit diesem Turm". `reqs`: [{kind, need}] (SimWorld.unlock_requirements).
static func unlock_text(reqs: Array) -> String:
	var parts: PackedStringArray = []
	for r in reqs:
		parts.append(tr_("Welle %d") % int(r["need"]) if r["kind"] == "wave" else tr_("%d Kills mit diesem Turm") % int(r["need"]))
	return tr_("Freischaltung: %s") % " + ".join(parts) if not parts.is_empty() else ""

## Warum eine Meisterstufe gesperrt ist: "Gesperrt: Welle 26 (jetzt 12), 30 Kills mit diesem Turm (jetzt 4)". `unmet`: SimWorld.unlock_unmet.
static func locked_text(unmet: Array) -> String:
	var parts: PackedStringArray = []
	for r in unmet:
		if r["kind"] == "wave":
			parts.append(tr_("Welle %d (jetzt %d)") % [int(r["need"]), int(r["have"])])
		else:
			parts.append(tr_("%d Kills mit diesem Turm (jetzt %d)") % [int(r["need"]), int(r["have"])])
	return tr_("Gesperrt: %s") % ", ".join(parts) if not parts.is_empty() else ""

## Kurzform fuer den Knopf: "Gesperrt: Welle 26 · 30 Kills".
static func locked_short(unmet: Array) -> String:
	var parts: PackedStringArray = []
	for r in unmet:
		parts.append(tr_("Welle %d") % int(r["need"]) if r["kind"] == "wave" else tr_("%d Kills") % int(r["need"]))
	return tr_("Gesperrt: %s") % " · ".join(parts) if not parts.is_empty() else ""

## Mehrzeiliger Tooltip fuer einen Shop-Button.
## `upgrades`: Preise der Verbesserungen (Stufe 2, 3) fuer die Zeile "Verbesserungen".
static func shop_tooltip(name: String, def: Dictionary, price: int, hotkey: int, upgrades: Array = [], overview := "") -> String:
	var head := name if def.get("mode", "") == "stone" else "%s · %s" % [name, targets_short(def.get("targets", "ground"))]
	var s := "%s  [%d]\n%s\n%s\n%s" % [head, hotkey, role_text(def), stat_line(def), tr_("Preis: %d Gold") % price]
	if overview != "":
		s += "\n" + overview
	elif not upgrades.is_empty():
		s += "\n" + tr_("Verbesserungen: %s Gold") % " / ".join(upgrades.map(func(c): return str(c)))
	return s

## Aenderungen einer Verbesserung (Stufe n -> n+1) als Zeilen: Schaden, Schussfolge, Reichweite, Radius; dann die neuen
## Effekte der Zielstufe (effect_line). Alles aus den Daten.
static func upgrade_diff(old: Dictionary, nw: Dictionary) -> String:
	var lines: PackedStringArray = []
	if int(nw["damage"]) != int(old["damage"]):
		lines.append(tr_("Schaden %d → %d") % [int(old["damage"]), int(nw["damage"])])
	if int(nw["cooldown"]) != int(old["cooldown"]):
		lines.append(tr_("Cooldown %.2f s → %.2f s") % [float(old["cooldown"]) / TPS, float(nw["cooldown"]) / TPS])
	if int(nw["range"]) != int(old["range"]):
		lines.append(tr_("Reichweite %.1f → %.1f") % [Fx.to_float(int(old["range"])), Fx.to_float(int(nw["range"]))])
	if int(nw.get("radius", 0)) != int(old.get("radius", 0)):
		lines.append(tr_("Explosionsradius %.1f → %.1f") % [Fx.to_float(int(old.get("radius", 0))), Fx.to_float(int(nw["radius"]))])
	var note := air_change_note(old, nw)
	if note != "":
		lines.append(tr_("Ziele: %s → %s") % [targets_short(old.get("targets", "ground")), targets_short(nw.get("targets", "ground"))])
	return "\n".join(lines)

## Uebersicht der Verbesserungen eines Shop-Turms fuer den Tooltip: Preis Stufe 2, danach je Pfad die Preise Stufe 3-5, die
## Zielart und ab welcher Stufe der Pfad auch Luft angreift. Leer, wenn der Turm nur lineare Stufen hat (neutrale Tuerme).
static func path_overview(w: SimWorld, id: String) -> String:
	var t2 := w.next_tier_id(id)
	if t2 == "" or w.upgrade_paths(t2).size() < 2:
		return ""
	var s := tr_("Stufe 2: %d Gold") % int(w.shop_defs[t2]["cost"])
	var base_targets: String = w.shop_defs[id].get("targets", "ground")
	for p in w.upgrade_paths(t2):
		var costs: Array = []
		var master: Array = []
		var master_wave := 0
		var cur := w.next_tier_id(t2, p)
		var air_from := 0
		var first_name := ""
		while cur != "":
			var d: Dictionary = w.shop_defs[cur]
			if first_name == "":
				first_name = String(d["name"]).rsplit(" ", true, 1)[0]
			if TowerLook.is_master(int(d["tier"])):
				master.append(str(int(d["cost"])))
				master_wave = master_wave if master_wave > 0 else int(d.get("unlock_wave", 0))
			else:
				costs.append(str(int(d["cost"])))
			if air_from == 0 and base_targets != "both" and d.get("targets", "ground") == "both":
				air_from = int(d["tier"])
			cur = w.next_tier_id(cur)
		var line := tr_("Pfad %s (%s): %s Gold") % [p.to_upper(), tr_(first_name), " / ".join(costs)]
		if base_targets == "both":
			line += " · " + tr_("Boden + Luft")
		elif air_from > 0:
			line += " · " + tr_("ab Stufe %d auch Luft") % air_from
		else:
			line += " · " + tr_("Nur Boden")
		s += "\n" + line
		if not master.is_empty():
			s += "\n  " + tr_("Meisterstufen 6-8: %s Gold (ab Welle %d)") % [" / ".join(master), master_wave]
	return s

static func building_stats(b: Building) -> String:
	var t := b as Tower
	if t.mode == "stone":
		return tr_("Reiner Wegblocker: schießt nicht, ist aber verkaufbar.")
	var s := tr_("Schaden %d · Reichweite %.1f · Cooldown %.2f s") % [t.damage, Fx.to_float(t.range_fx), float(t.cooldown) / TPS]
	s += effect_line({"slow_permille": t.slow_permille, "slow_ticks": t.slow_ticks, "poison_dmg": t.poison_dmg,
		"poison_ticks": t.poison_ticks, "armor_pierce_permille": t.armor_pierce, "air_bonus_permille": t.air_bonus,
		"execute_below_permille": t.execute_below, "execute_bonus_permille": t.execute_bonus, "chain": t.chain,
		"chain_permille": t.chain_permille, "kill_bonus": t.kill_bonus, "multi": t.multi, "aura_slow_permille": t.aura_slow,
		"kill_bonus_permille": t.kill_bonus_permille})
	var stage := tr_("Stufe %d") % t.tier if t.path == "" else tr_("Stufe %d · Pfad %s") % [t.tier, t.path.to_upper()]
	if t.tier >= SimWorld.MASTER_TIER - 1:   # ab Stufe 5: Kill-Zaehler fuer die Freischaltung der Meisterstufen
		stage += "\n" + tr_("Kills mit diesem Turm: %d") % t.kills
	return s + "\n" + damage_type_text(t.damage_type) + "\n" + targets_text(t.targets) + "\n" + stage

static func enemy_stats(e: Enemy) -> String:
	var s := tr_("HP %d / %d · Schaden an der Basis %d · Tempo %.1f") % [maxi(e.hp, 0), e.max_hp, e.damage, Fx.to_float(e.speed)]
	if e.flying:
		s += "\n" + tr_("Flieger: ignoriert Mauern; nur Türme mit Luftziel treffen ihn.")
	return s
