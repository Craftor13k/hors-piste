class_name Wardrobe
extends VBoxContainer
## Le vestiaire du menu : chaque pastille change l'apparence du personnage.

signal look_changed

var _choices: Array[Array] = []


func setup(make_button: Callable) -> void:
	add_theme_constant_override("separation", 6)
	for part in Look.PARTS.size():
		var label := Label.new()
		label.text = Look.PARTS[part]
		label.add_theme_font_size_override("font_size", 19)
		label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.1, 0.9))
		label.add_theme_constant_override("outline_size", 8)
		add_child(label)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		add_child(row)
		var buttons: Array[Button] = []
		for i in Look.count(part):
			var button: Button
			if part == Look.HEAD:
				button = make_button.call(Look.HEADS[i], 17)
				button.custom_minimum_size = Vector2(112, 40)
			else:
				button = Button.new()
				button.custom_minimum_size = Vector2(42, 42)
			button.focus_mode = Control.FOCUS_NONE
			button.pressed.connect(func() -> void: choose(part, i))
			row.add_child(button)
			buttons.append(button)
		_choices.append(buttons)
	_refresh()


func choose(part: int, value: int) -> void:
	Game.look[part] = value
	Game.save_settings()
	_refresh()
	look_changed.emit()


func _refresh() -> void:
	for part in _choices.size():
		for i in _choices[part].size():
			var chosen: bool = Game.look[part] == i
			var button: Button = _choices[part][i]
			if part == Look.HEAD:
				button.modulate = Color.WHITE if chosen else Color(1, 1, 1, 0.6)
				continue
			for state: String in ["normal", "hover", "pressed"]:
				var style := StyleBoxFlat.new()
				style.bg_color = Look.SKINS[i] if part == Look.SKIN else Look.CLOTH[i]
				style.set_corner_radius_all(8)
				style.set_border_width_all(4 if chosen else 2)
				style.border_color = Color.WHITE if chosen or state == "hover" else Color(0.03, 0.05, 0.1, 0.7)
				button.add_theme_stylebox_override(state, style)
