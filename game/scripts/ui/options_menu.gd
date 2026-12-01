class_name OptionsMenu
extends OverlayPanel
## Optionen: Lautstaerke, Effekte, Vollbild, Sprache, UI-Skalierung. Schreibt in Settings (Audio/Effekte) bzw. UiPrefs.

func min_width() -> float:
	return 460.0

func build() -> void:
	set_title(tr("Optionen"))
	content.add_child(_slider_row(tr("Gesamtlautstärke"), "volume_master"))
	content.add_child(_slider_row(tr("Musik"), "volume_music"))
	content.add_child(_slider_row(tr("Effekte (Ton)"), "volume_sfx"))
	content.add_child(_check_row(tr("Visuelle Effekte reduzieren"), "reduce_effects"))
	content.add_child(_check_row(tr("Bildschirmwackeln"), "screen_shake"))
	content.add_child(_check_row(tr("Vollbild"), "fullscreen"))
	content.add_child(_option_row(tr("Sprache"), ["Deutsch", "English"], UiPrefs.LOCALES.find(UiPrefs.get_value("locale")), func(i: int):
		UiPrefs.set_value("locale", UiPrefs.LOCALES[i])))
	content.add_child(_option_row(tr("UI-Größe"), ["100 %", "125 %", "150 %"], _scale_index(), func(i: int):
		UiPrefs.set_value("ui_scale", UiPrefs.SCALES[i])))
	content.add_child(button(tr("Schließen"), close, "Primary"))

## Audio-/Effekt-Schluessel gehoeren dem Settings-Autoload, UI-Schluessel (Vollbild ...) UiPrefs.
func _opt(key: String):
	return Settings.get_value(key) if Settings.DEFAULTS.has(key) else UiPrefs.get_value(key)

func _set_opt(key: String, v) -> void:
	if Settings.DEFAULTS.has(key):
		Settings.set_value(key, v)
	else:
		UiPrefs.set_value(key, v)

func _scale_index() -> int:
	var i := UiPrefs.SCALES.find(UiPrefs.get_value("ui_scale"))
	return maxi(i, 0)

func _row(label: String) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(190, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	return hb

func _slider_row(label: String, key: String) -> HBoxContainer:
	var hb := _row(label)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = float(_opt(key))
	s.custom_minimum_size = Vector2(200, 44)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(v: float): _set_opt(key, v))
	hb.add_child(s)
	return hb

func _check_row(label: String, key: String) -> HBoxContainer:
	var hb := _row(label)
	var c := CheckButton.new()
	c.button_pressed = bool(_opt(key))
	c.custom_minimum_size = Vector2(0, 44)
	c.toggled.connect(func(on: bool): _set_opt(key, on))
	hb.add_child(c)
	return hb

func _option_row(label: String, items: Array, selected: int, cb: Callable) -> HBoxContainer:
	var hb := _row(label)
	var o := OptionButton.new()
	for it in items:
		o.add_item(it)
	o.select(maxi(selected, 0))
	o.custom_minimum_size = Vector2(200, 44)
	o.item_selected.connect(cb)
	hb.add_child(o)
	return hb
