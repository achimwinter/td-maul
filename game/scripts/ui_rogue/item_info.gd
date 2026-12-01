class_name RogueItemInfo
extends RefCounted
## Reine Anzeige-Texte aus den Daten (Shop-Definitionen) und Gebaeude-/Gegnerzustand.
## Kein Zustand, keine Sim-Schreibzugriffe; vollstaendig ueber tr() lokalisiert.

const TPS := RogueSimWorld.TICKS_PER_SECOND

## Kurzbeschreibung der Rolle eines Shop-Gegenstands.
static func role_text(def: Dictionary) -> String:
	if def.get("kind", "") == "tower":
		return tr_("Trifft den nächsten Gegner im Radius.") if def.get("mode", "single") == "single" \
			else tr_("Trifft alle Gegner rund um das Ziel (Flächenschaden).")
	return tr_("Erzeugt regelmäßig Gold. Kein Angriff.") if def.get("produces", "") == "gold" \
		else tr_("Erzeugt regelmäßig Erfahrung. Kein Angriff.")

static func tr_(s: String) -> String:
	return TranslationServer.translate(s)

## Werte aus den Daten: "Schaden 5 · Reichweite 4.0 · Cooldown 0.50 s" bzw. Ertrag.
static func stat_line(def: Dictionary) -> String:
	if def.get("kind", "") == "tower":
		var s := tr_("Schaden %d · Reichweite %.1f · Cooldown %.2f s") % [int(def["damage"]), Fx.to_float(int(def["range"])), float(def["cooldown"]) / TPS]
		if int(def.get("radius", 0)) > 0:
			s += "\n" + tr_("Explosionsradius %.1f") % Fx.to_float(int(def["radius"]))
		return s
	return tr_("+%d %s alle %.1f s") % [int(def["amount"]), tr_("Gold") if def.get("produces", "") == "gold" else tr_("EXP"), float(def["cooldown"]) / TPS]

## Mehrzeiliger Tooltip fuer einen Shop-Button.
static func shop_tooltip(name: String, def: Dictionary, price: int, hotkey: int) -> String:
	return "%s  [%d]\n%s\n%s\n%s" % [name, hotkey, role_text(def), stat_line(def), tr_("Preis: %d Gold (steigt mit jedem Kauf)") % price]

static func building_stats(b: RogueBuilding) -> String:
	if b is RogueTower:
		var t := b as RogueTower
		return tr_("Schaden %d · Reichweite %.1f · Cooldown %.2f s") % [t.damage, Fx.to_float(t.range_fx), float(t.cooldown) / TPS]
	var u := b as RogueUtility
	return tr_("+%d %s alle %.1f s") % [u.amount, tr_("Gold") if u.produces == "gold" else tr_("EXP"), float(u.cooldown) / TPS]

static func enemy_stats(e: RogueEnemy) -> String:
	return tr_("HP %d / %d · Schaden an der Basis %d · Tempo %.1f") % [maxi(e.hp, 0), e.max_hp, e.damage, Fx.to_float(e.speed)]
