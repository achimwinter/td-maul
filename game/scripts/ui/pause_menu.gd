class_name PauseMenu
extends OverlayPanel
## Pausenmenue (Esc / Menue-Knopf). Im Solo haelt main die Sim an (runner.speed = 0), im Koop
## ist es nur ein Overlay ohne Pause (ADR-0014). Sendet nur Signale, haelt keinen Zustand.

signal menu_requested
signal tutorial_requested

var options: OptionsMenu
var help: HelpPanel
var coop := false:
	set(v):
		coop = v
		if content != null:
			_rebuild()
var tutorial_available := false   # PR Tutorial schaltet frei

func setup(p_options: OptionsMenu, p_help: HelpPanel) -> void:
	options = p_options
	help = p_help

func build() -> void:
	set_title(tr("Pause") if not coop else tr("Menü"))
	if coop:
		var l := Label.new()
		l.text = tr("Im Koop läuft das Spiel weiter.")
		l.theme_type_variation = "Hint"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(l)
	content.add_child(button(tr("Fortsetzen"), close, "Primary"))
	content.add_child(button(tr("Optionen"), func(): options.open()))
	content.add_child(button(tr("Hilfe"), func(): help.open()))
	if not coop and tutorial_available:
		content.add_child(button(tr("Tutorial wiederholen"), func():
			close()
			tutorial_requested.emit()))
	content.add_child(button(tr("Hauptmenü"), func():
		close()
		menu_requested.emit()))
