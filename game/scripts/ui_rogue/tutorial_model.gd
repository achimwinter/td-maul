class_name RogueTutorialModel
extends RefCounted
## Zustandsmaschine des Solo-Tutorials (reine Logik, ohne Nodes). Sie BEOBACHTET nur: der Controller
## fuettert pro Frame ein Beobachtungs-Dictionary (aus Sim-Lesezugriffen und UI-Zustand); es gibt keine
## Sonderregeln in der Sim. Texte sind tr()-Schluessel (siehe locale/translations.csv).
##
## Beobachtung (`obs`): cam_moved, cam_zoomed (bool), selected_item (String), tower_item (String),
## selected_is_tower (bool), towers, utilities, max_upgrade_level, pending_choices, level (int).

enum Pace { PAUSE, RUN, FAST }   ## Zeitlauf waehrend des Schritts (nur ueber runner.speed, Solo)

## Schritt: id, kind ("info" = Weiter-Knopf, "action" = wartet auf Spieler), target (Hervorhebung), pace.
const STEPS := [
	{"id": "welcome", "kind": "info", "target": "", "pace": Pace.PAUSE},
	{"id": "base", "kind": "info", "target": "world:base", "pace": Pace.PAUSE},
	{"id": "camera", "kind": "action", "target": "", "pace": Pace.PAUSE},
	{"id": "select_tower", "kind": "action", "target": "shop:tower", "pace": Pace.PAUSE},
	{"id": "place_tower", "kind": "action", "target": "world:build_spot", "pace": Pace.RUN},
	{"id": "upgrade_select", "kind": "action", "target": "world:tower", "pace": Pace.RUN},
	{"id": "upgrade_buy", "kind": "action", "target": "ui:upgrade", "pace": Pace.RUN},
	{"id": "utility", "kind": "action", "target": "shop:utility", "pace": Pace.RUN},
	{"id": "wave", "kind": "info", "target": "ui:wave", "pace": Pace.PAUSE},
	{"id": "levelup_wait", "kind": "action", "target": "ui:exp", "pace": Pace.FAST},
	{"id": "levelup_choose", "kind": "action", "target": "ui:levelup", "pace": Pace.RUN},
	{"id": "finish", "kind": "info", "target": "", "pace": Pace.PAUSE},
]

var index := 0
var finished := false      ## beendet (fertig oder uebersprungen)
var skipped := false

func count() -> int:
	return STEPS.size()

func current() -> Dictionary:
	return STEPS[mini(index, STEPS.size() - 1)]

## Info-Schritt bestaetigt (Weiter-Knopf) bzw. beliebigen Schritt ueberspringen.
func advance() -> void:
	if finished:
		return
	index += 1
	if index >= STEPS.size():
		finished = true

func skip_all() -> void:
	finished = true
	skipped = true

## Wertet die Beobachtung aus; schaltet Aktionsschritte weiter, deren Bedingung erfuellt ist.
## Gibt true zurueck, wenn sich der aktuelle Schritt geaendert hat.
func update(obs: Dictionary) -> bool:
	var changed := false
	while not finished and current()["kind"] == "action" and is_done(String(current()["id"]), obs):
		advance()
		changed = true
	return changed

static func is_done(step_id: String, obs: Dictionary) -> bool:
	match step_id:
		"camera":
			return bool(obs.get("cam_moved", false)) or bool(obs.get("cam_zoomed", false))
		"select_tower":
			return obs.get("selected_item", "") == obs.get("tower_item", "#") or int(obs.get("towers", 0)) >= 1
		"place_tower":
			return int(obs.get("towers", 0)) >= 1
		"upgrade_select":
			return bool(obs.get("selected_is_tower", false)) or int(obs.get("max_upgrade_level", 0)) >= 1
		"upgrade_buy":
			return int(obs.get("max_upgrade_level", 0)) >= 1
		"utility":
			return int(obs.get("utilities", 0)) >= 1
		"levelup_wait":
			return int(obs.get("pending_choices", 0)) > 0 or int(obs.get("level", 1)) >= 2
		"levelup_choose":
			return int(obs.get("pending_choices", 0)) == 0
	return false

static func tr_(s: String) -> String:
	return TranslationServer.translate(s)

## Anzeigetext (lokalisiert) eines Schritts.
static func step_text(id: String) -> String:
	match id:
		"welcome": return tr_("Willkommen! Gegner marschieren über die Straße zu deiner Basis. Verteidige sie mit Türmen, bevor deine Lebenspunkte aufgebraucht sind. Während Erklärungen läuft das Spiel nicht.")
		"base": return tr_("Das ist deine Basis. Erreicht ein Gegner sie, verlierst du Lebenspunkte (Herz oben). Die braune Straße ist der Weg der Gegner.")
		"camera": return tr_("Verschiebe die Karte: WASD/Pfeiltasten, mittlere Maustaste ziehen oder mit einem Finger wischen. Zoom: Mausrad oder zwei Finger.")
		"select_tower": return tr_("Wähle im Shop unten den Einzelturm (Taste 1). Türme kosten Gold; dein Gold steht oben links.")
		"place_tower": return tr_("Klicke auf die markierte Kachel neben der Straße, um den Turm zu bauen. Der Kreis zeigt seine Reichweite.")
		"upgrade_select": return tr_("Klicke deinen Turm an. Rechts öffnet sich das Upgrade-Fenster.")
		"upgrade_buy": return tr_("Kaufe ein Upgrade: mehr Schaden, kürzerer Cooldown oder mehr Reichweite. Jede Stufe macht das nächste Upgrade teurer.")
		"utility": return tr_("Hilfsgebäude greifen nicht an, liefern aber Gold oder Erfahrung. Wähle die Goldmine (Taste 3) und baue sie auf eine freie Kachel.")
		"wave": return tr_("Oben läuft der Countdown bis zur nächsten Welle. Jede Welle bringt mehr und stärkere Gegner. Baue und rüste rechtzeitig auf.")
		"levelup_wait": return tr_("Besiegte Gegner geben Erfahrung (violette Leiste). Ist sie voll, steigst du auf. Die Zeit läuft jetzt schneller; baue währenddessen weiter aus.")
		"levelup_choose": return tr_("Stufe aufgestiegen! Wähle eine von drei Belohnungen. Sie wirkt sofort und dauerhaft.")
		"finish": return tr_("Geschafft! Baue Türme, rüste auf, sammle Gold und Erfahrung. Das Tutorial kannst du im Menü jederzeit wiederholen. Viel Erfolg!")
	return ""
