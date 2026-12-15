class_name HeroHelpPanel
extends OverlayPanel
## Hilfe-Seite des Hero-Modus: Spielprinzip kurz und Steuerung.

func min_width() -> float:
	return 560.0

func build() -> void:
	set_title(tr("Hilfe und Steuerung"))
	content.add_child(_text(tr("Hero Line Wars: Jeder Spieler hat eine Lane und einen Helden, den du direkt steuerst. Es gibt keine Türme. Du verteidigst deine Basis mit deinem Helden und schickst Einheiten über die Lane der Gegner. Gesendete Einheiten kosten Gold und erhöhen dauerhaft dein Einkommen; Kopfgeld und Erfahrung bekommt der Held, der sie besiegt. Mit Gold kaufst du außerdem Verbesserungen für Held, Einheiten und Einkommen. Erreicht eine Einheit die Basis, verliert das Team Leben; bei 0 scheidet es aus. Gewonnen hat das letzte Team. Fällt dein Held, wird er nach einer Wartezeit an seinem Startpunkt wiederbelebt. Im Solo-Spiel spielen Computergegner die anderen Teams.")))
	content.add_child(_text(tr("Steuerung\nLinksklick oder Rechtsklick auf deine Zone: Held läuft dorthin · 1-4: Fähigkeit einsetzen (Zielfähigkeit: danach Ziel anklicken, Rechtsklick/Esc bricht ab) · Umschalt+1-4: Fertigkeitspunkt einsetzen\nB: Einheiten- und Verbesserungsleiste ein/aus · H: Kamera auf deinen Helden · F: Kamera auf deine Zone/ganze Karte · Leertaste: Pause (nur Solo)\nMausrad: Zoom · Mittlere Maustaste oder WASD/Pfeiltasten: Karte verschieben\nTouch: Antippen = Held bewegen oder Ziel setzen, ein Finger ziehen = verschieben, zwei Finger = Zoom")))
	content.add_child(button(tr("Schließen"), close, "Primary"))

func _text(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(min_width() - 20, 0)
	return l
