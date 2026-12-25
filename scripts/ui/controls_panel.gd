class_name ControlsPanel
extends VBoxContainer
## Écran « Contrôles » : cliquer sur une action, puis appuyer sur la touche.

var waiting := "" ## Action dont on attend la nouvelle touche.
var _buttons: Dictionary[String, Button] = {}
var _help := Label.new()


## make_button : fabrique de boutons du menu (texte, taille).
func setup(make_button: Callable) -> void:
	add_theme_constant_override("separation", 10)
	_help.add_theme_font_size_override("font_size", 20)
	_help.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.1, 0.9))
	_help.add_theme_constant_override("outline_size", 10)
	add_child(_help)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	add_child(grid)
	for action: String in Controls.LABELS:
		var button: Button = make_button.call("", 20)
		button.custom_minimum_size = Vector2(400, 48)
		button.pressed.connect(func() -> void: _wait_for(action))
		grid.add_child(button)
		_buttons[action] = button
	var reset: Button = make_button.call("Touches par défaut", 20)
	reset.custom_minimum_size = Vector2(400, 48)
	reset.pressed.connect(func() -> void:
		Controls.reset()
		Game.save_settings()
		_wait_for(""))
	grid.add_child(reset)
	visibility_changed.connect(func() -> void: _wait_for(""))
	_wait_for("")


func _wait_for(action: String) -> void:
	waiting = action
	_help.text = "Clique sur une action pour changer sa touche." if action.is_empty() else "Appuie sur la nouvelle touche…  (Échap : annuler)"
	for name: String in _buttons:
		_buttons[name].text = "%s :  %s" % [Controls.LABELS[name], "…" if name == action else Controls.name_of(name)]


func _input(event: InputEvent) -> void:
	if waiting.is_empty() or not is_visible_in_tree():
		return
	var code := Controls.code_of(event)
	if code == 0:
		return
	get_viewport().set_input_as_handled()
	if code == KEY_F11:
		return # Réservée au plein écran.
	if code != KEY_ESCAPE or waiting == "pause":
		Controls.assign(waiting, code)
		Game.save_settings()
	_wait_for("")
