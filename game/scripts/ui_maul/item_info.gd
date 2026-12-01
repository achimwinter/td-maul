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
	return tr_("Ziele: Boden und Luft") if targets == "both" else tr_("Ziele: nur Boden")

## Schadensart (Daten `damage_type`): Ruestung wirkt nur auf physischen Schaden.
static func damage_type_text(dt: String) -> String:
	return tr_("Schadensart: magisch (ignoriert Rüstung)") if dt == "magic" else tr_("Schadensart: physisch (Rüstung wirkt)")

## Zusatzzeile fuer Verlangsamung/Gift (leer bei anderen Turmtypen).
static func effect_line(def: Dictionary) -> String:
	if def.get("mode", "") == "slow":
		return "\n" + tr_("Verlangsamung %d %% für %.1f s") % [int(def["slow_permille"]) / 10, float(def["slow_ticks"]) / TPS]
	if def.get("mode", "") == "poison":
		return "\n" + tr_("Gift %d alle 0,5 s für %.1f s") % [int(def["poison_dmg"]), float(def["poison_ticks"]) / TPS]
	return ""

## Mehrzeiliger Tooltip fuer einen Shop-Button.
static func shop_tooltip(name: String, def: Dictionary, price: int, hotkey: int) -> String:
	return "%s  [%d]\n%s\n%s\n%s" % [name, hotkey, role_text(def), stat_line(def), tr_("Preis: %d Gold") % price]

static func building_stats(b: Building) -> String:
	var t := b as Tower
	if t.mode == "stone":
		return tr_("Reiner Wegblocker: schießt nicht, ist aber verkaufbar.")
	var s := tr_("Schaden %d · Reichweite %.1f · Cooldown %.2f s") % [t.damage, Fx.to_float(t.range_fx), float(t.cooldown) / TPS]
	if t.mode == "slow":
		s += "\n" + tr_("Verlangsamung %d %% für %.1f s") % [t.slow_permille / 10, float(t.slow_ticks) / TPS]
	elif t.mode == "poison":
		s += "\n" + tr_("Gift %d alle 0,5 s für %.1f s") % [t.poison_dmg, float(t.poison_ticks) / TPS]
	return s + "\n" + damage_type_text(t.damage_type) + "\n" + targets_text(t.targets) + "\n" + tr_("Stufe %d") % t.tier

static func enemy_stats(e: Enemy) -> String:
	var s := tr_("HP %d / %d · Schaden an der Basis %d · Tempo %.1f") % [maxi(e.hp, 0), e.max_hp, e.damage, Fx.to_float(e.speed)]
	if e.flying:
		s += "\n" + tr_("Flieger: ignoriert Mauern; nur Türme mit Luftziel treffen ihn.")
	return s
