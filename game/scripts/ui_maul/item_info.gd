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
	return s

## Mehrzeiliger Tooltip fuer einen Shop-Button.
## `upgrades`: Preise der Verbesserungen (Stufe 2, 3) fuer die Zeile "Verbesserungen".
static func shop_tooltip(name: String, def: Dictionary, price: int, hotkey: int, upgrades: Array = []) -> String:
	var s := "%s  [%d]\n%s\n%s\n%s" % [name, hotkey, role_text(def), stat_line(def), tr_("Preis: %d Gold") % price]
	if not upgrades.is_empty():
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
	return "\n".join(lines)

static func building_stats(b: Building) -> String:
	var t := b as Tower
	if t.mode == "stone":
		return tr_("Reiner Wegblocker: schießt nicht, ist aber verkaufbar.")
	var s := tr_("Schaden %d · Reichweite %.1f · Cooldown %.2f s") % [t.damage, Fx.to_float(t.range_fx), float(t.cooldown) / TPS]
	s += effect_line({"slow_permille": t.slow_permille, "slow_ticks": t.slow_ticks, "poison_dmg": t.poison_dmg,
		"poison_ticks": t.poison_ticks, "armor_pierce_permille": t.armor_pierce, "air_bonus_permille": t.air_bonus,
		"execute_below_permille": t.execute_below, "execute_bonus_permille": t.execute_bonus, "chain": t.chain,
		"chain_permille": t.chain_permille, "kill_bonus": t.kill_bonus})
	return s + "\n" + damage_type_text(t.damage_type) + "\n" + targets_text(t.targets) + "\n" + tr_("Stufe %d") % t.tier

static func enemy_stats(e: Enemy) -> String:
	var s := tr_("HP %d / %d · Schaden an der Basis %d · Tempo %.1f") % [maxi(e.hp, 0), e.max_hp, e.damage, Fx.to_float(e.speed)]
	if e.flying:
		s += "\n" + tr_("Flieger: ignoriert Mauern; nur Türme mit Luftziel treffen ihn.")
	return s
