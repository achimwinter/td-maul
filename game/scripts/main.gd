extends Node2D
## Platzhalter-Startszene. Hier später: Hauptmenü -> Lobby -> Run.

func _ready() -> void:
	var label := Label.new()
	label.text = "TD Rogue – Projekt läuft (Godot %s)" % Engine.get_version_info().string
	label.position = Vector2(40, 40)
	add_child(label)
