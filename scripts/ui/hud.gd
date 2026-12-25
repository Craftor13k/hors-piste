class_name Hud
extends CanvasLayer
## Interface : menu, objectif, messages, inventaire, fondus, commandes tactiles.

signal play_pressed
signal host_pressed
signal join_pressed(address: String)
signal leave_pressed
signal online_pressed
signal code_entered(code: String)
signal quit_pressed

var _root := Control.new()
var _objective := Label.new()
var _message := Label.new()
var _prompt := Label.new()
var _items := Label.new()
var _status := Label.new()
var _black := ColorRect.new()
var _loading := Label.new()
var _menu := VBoxContainer.new()
var _title := Label.new()
var _subtitle := Label.new()
var _roster := Label.new()
var _note := Label.new()
var _found := VBoxContainer.new()
var _address := LineEdit.new()
var _play: Button
var _host: Button
var _join: Button
var _connect: Button
var _back: Button
var _quit: Button
var _screen: Button
var _exit: Button
var _together: Button
var _online: Button
var _with_code: Button
var _controls: Button
var _panel := ControlsPanel.new()
var _keypad := GridContainer.new()
var _code := ""
var _paused := false
var _crosshair := Control.new()
var _touch := Node2D.new()
var _knob := Sprite2D.new()
var _stick_finger := -1
var _look_finger := -1
var _stick_origin := Vector2.ZERO
var _message_left := 0.0
var _fading: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_label(_objective, Control.PRESET_TOP_LEFT, Vector2(28, 22), 22, HORIZONTAL_ALIGNMENT_LEFT)
	_label(_status, Control.PRESET_TOP_RIGHT, Vector2(-428, 22), 22, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(_items, Control.PRESET_BOTTOM_LEFT, Vector2(28, -56), 20, HORIZONTAL_ALIGNMENT_LEFT)
	_label(_prompt, Control.PRESET_CENTER, Vector2(-350, 70), 24, HORIZONTAL_ALIGNMENT_CENTER, 700)
	_label(_message, Control.PRESET_CENTER_BOTTOM, Vector2(-450, -150), 26, HORIZONTAL_ALIGNMENT_CENTER, 900)
	_crosshair.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_crosshair)
	_root.add_child(_crosshair)
	_build_touch()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_black)
	_label(_loading, Control.PRESET_CENTER, Vector2(-200, -20), 26, HORIZONTAL_ALIGNMENT_CENTER)
	_loading.text = "Chargement…"
	_loading.visible = false
	_build_menu()
	Game.objective_changed.connect(func(text: String) -> void: _objective.text = text)
	Game.prompt_changed.connect(func(text: String) -> void:
		_prompt.text = "" if text.is_empty() else ("[Agir]  " if _touch.visible else "[%s]  " % Controls.name_of("interact")) + text
		_crosshair.queue_redraw())
	Game.inventory_changed.connect(_show_items)
	Game.message_shown.connect(_show_message)


func _label(label: Label, preset: Control.LayoutPreset, offset: Vector2, size: int, align: HorizontalAlignment, width := 400.0) -> void:
	label.set_anchors_preset(preset)
	label.position = offset
	label.custom_minimum_size.x = width
	label.horizontal_alignment = align
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.1, 0.9))
	label.add_theme_constant_override("outline_size", 7)
	_root.add_child(label)


func _button(text: String, size := 24) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(320, 54)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.add_theme_font_size_override("font_size", size)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = {"normal": Color("1d2c55d8"), "hover": Color("2f4a8ce8"), "pressed": Color("ff7a1a"), "focus": Color(0, 0, 0, 0)}[state]
		style.border_color = Color("8fb4f0")
		style.set_border_width_all(2 if state != "focus" else 3)
		style.set_corner_radius_all(6)
		button.add_theme_stylebox_override(state, style)
	return button


func _build_menu() -> void:
	_menu.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_menu.position = Vector2(80, -270)
	_menu.custom_minimum_size.x = 520
	_menu.add_theme_constant_override("separation", 12)
	_title.add_theme_font_size_override("font_size", 74)
	_subtitle.add_theme_font_size_override("font_size", 22)
	_roster.add_theme_font_size_override("font_size", 22)
	_note.add_theme_font_size_override("font_size", 20)
	_note.add_theme_color_override("font_color", Color("ffc25c"))
	for label: Label in [_title, _subtitle, _roster, _note]:
		label.custom_minimum_size.x = 520
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.1, 0.9))
		label.add_theme_constant_override("outline_size", 10)
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_address.placeholder_text = "Adresse de l'hôte, ex. 192.168.1.20"
	_address.custom_minimum_size = Vector2(420, 54)
	_address.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_address.add_theme_font_size_override("font_size", 22)
	_play = _button("Jouer seul", 26)
	_together = _button("Jouer à plusieurs")
	_online = _button("Créer une partie en ligne")
	_with_code = _button("Rejoindre avec un code")
	_host = _button("Même Wi-Fi : héberger", 20)
	_join = _button("Même Wi-Fi : rejoindre", 20)
	_controls = _button("Contrôles", 20)
	_together.pressed.connect(show_together)
	_online.pressed.connect(func() -> void: online_pressed.emit())
	_with_code.pressed.connect(show_code)
	_controls.pressed.connect(func() -> void: _show_only([_panel, _back]))
	_panel.setup(_button)
	_build_keypad()
	_connect = _button("Se connecter")
	_back = _button("Retour")
	_quit = _button("Menu principal")
	_screen = _button("", 20)
	_exit = _button("Quitter le jeu", 20)
	_screen.pressed.connect(func() -> void: Game.set_fullscreen(not Game.fullscreen))
	_exit.pressed.connect(func() -> void: get_tree().quit())
	Game.fullscreen_changed.connect(_update_screen_button)
	_update_screen_button()
	for node: Control in [_title, _subtitle, _roster, _keypad, _found, _address, _connect, _play, _together, _online, _with_code, _host, _join, _panel, _controls, _screen, _back, _quit, _exit, _note]:
		_menu.add_child(node)
	_play.pressed.connect(func() -> void: play_pressed.emit())
	_host.pressed.connect(func() -> void: host_pressed.emit())
	_join.pressed.connect(func() -> void: join_pressed.emit(""))
	_connect.pressed.connect(func() -> void:
		if not _address.text.strip_edges().is_empty():
			join_pressed.emit(_address.text.strip_edges()))
	_back.pressed.connect(func() -> void:
		if _paused:
			_show_only(_pause_buttons())
		else:
			leave_pressed.emit())
	_quit.pressed.connect(func() -> void: quit_pressed.emit())
	_root.add_child(_menu)


func _update_screen_button() -> void:
	_screen.text = ("Mode fenêtré" if Game.fullscreen else "Plein écran") + "  (F11)"


func _home_buttons() -> Array:
	return [_subtitle, _play, _together] + ([] if Game.touch else [_controls]) + ([_screen, _exit] if Game.can_fullscreen else [])


func _pause_buttons() -> Array:
	return [_subtitle, _play, _quit] + ([] if Game.touch else [_controls]) + ([_screen] if Game.can_fullscreen else [])


func _build_keypad() -> void:
	_keypad.columns = 3
	_keypad.add_theme_constant_override("h_separation", 10)
	_keypad.add_theme_constant_override("v_separation", 10)
	for key: String in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "Effacer", "0", "OK"]:
		var button := _button(key)
		button.custom_minimum_size = Vector2(120, 58)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void: _type_code(key))
		_keypad.add_child(button)


## Code au pavé affiché (le clavier des iPhone est peu fiable) ou au clavier.
func _type_code(key: String) -> void:
	if key == "Effacer":
		_code = _code.left(-1)
	elif key == "OK":
		if _code.length() == 6:
			code_entered.emit(_code)
		else:
			note("Le code a 6 chiffres.")
		return
	elif _code.length() < 6:
		_code += key
	_roster.text = "Code de la partie :   " + spaced(_code + "______".left(6 - _code.length()))


static func spaced(code: String) -> String:
	return code.left(3) + " " + code.substr(3)


func show_code() -> void:
	_show_only([_roster, _keypad, _back])
	_code = ""
	_type_code("Effacer")


func show_together() -> void:
	_show_only([_online, _with_code, _back] if Game.on_web else [_online, _with_code, _host, _join, _back])


func _show_only(nodes: Array) -> void:
	for node: Control in [_subtitle, _roster, _keypad, _found, _address, _connect, _play, _together, _online, _with_code, _host, _join, _panel, _controls, _back, _quit, _screen, _exit]:
		node.visible = node in nodes
	_note.text = ""


func show_menu(title: String, subtitle: String, button: String, home: bool) -> void:
	_title.text = title
	_subtitle.text = subtitle
	_play.text = button
	_paused = not home and button == "Reprendre"
	_menu.visible = true
	_crosshair.visible = false
	_show_only(_home_buttons() if home else _pause_buttons())
	_touch.visible = false
	_stick_finger = -1
	_look_finger = -1
	Game.joystick = Vector2.ZERO
	if home:
		_objective.text = ""
	_status.text = ""
	_prompt.text = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_play.grab_focus()


func show_home() -> void:
	_play.text = "Jouer seul"
	_show_only(_home_buttons())


## Salon : liste des joueurs ; seul l'hôte peut lancer.
func show_lobby(text: String, can_start: bool) -> void:
	_roster.text = text
	_play.text = "Lancer la partie"
	_show_only([_roster, _play, _back] if can_start else [_roster, _back])


func show_join() -> void:
	_roster.text = "Recherche de parties sur le Wi-Fi…"
	_show_only([_roster, _found, _address, _connect, _back])
	show_hosts([])


func show_hosts(hosts: Array) -> void:
	for child in _found.get_children():
		child.queue_free()
	for address: String in hosts:
		var button := _button("Rejoindre " + address)
		button.pressed.connect(func() -> void: join_pressed.emit(address))
		_found.add_child(button)


func note(text: String) -> void:
	_note.text = text


func menu_open() -> bool:
	return _menu.visible


func hide_menu(aiming := true) -> void:
	_menu.visible = false
	_crosshair.visible = aiming
	_touch.visible = Game.touch
	if not _touch.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Petit viseur : un point, qui devient un cercle doré sur un objet utilisable.
func _draw_crosshair() -> void:
	var c := _crosshair.size / 2.0
	if _prompt.text.is_empty():
		_crosshair.draw_circle(c, 3.4, Color(0, 0, 0, 0.55))
		_crosshair.draw_circle(c, 2.2, Color(1, 1, 1, 0.9))
	else:
		_crosshair.draw_arc(c, 11, 0, TAU, 28, Color(0, 0, 0, 0.55), 5.0, true)
		_crosshair.draw_arc(c, 11, 0, TAU, 28, Color("ffc25c"), 2.6, true)
		_crosshair.draw_circle(c, 2.6, Color("ffc25c"))

func set_status(text: String) -> void:
	_status.text = text


## Un nouveau fondu remplace celui en cours.
func fade(to: float, seconds := 0.7) -> void:
	if _fading:
		_fading.kill()
	if Game.fast:
		_black.color.a = to
		return
	_loading.visible = false
	_fading = create_tween()
	_fading.tween_property(_black, "color:a", to, seconds)
	await _fading.finished
	if to == 1.0:
		_loading.visible = true
		# Deux images pour que le texte soit affiché avant le chargement.
		await get_tree().process_frame
		await get_tree().process_frame


func _show_items() -> void:
	_items.text = "" if Game.items.is_empty() else "Sac : " + ", ".join(Game.items)


func _show_message(text: String) -> void:
	_message.text = text
	_message_left = 2.0 + text.length() * 0.05


func _process(dt: float) -> void:
	_message_left -= dt
	_message.modulate.a = clampf(_message_left, 0.0, 1.0)


# --- Commandes tactiles -------------------------------------------------

func _build_touch() -> void:
	add_child(_touch)
	_knob.texture = _disc(110)
	_knob.self_modulate = Color(0.08, 0.14, 0.3, 0.55)
	_touch.add_child(_knob)
	for spec: Array in [["interact", "Agir", Vector2(-120, -120)], ["run", "Courir", Vector2(-250, -90)], ["crouch", "Accroupi", Vector2(-120, -250)], ["lamp", "Lampe", Vector2(-250, -220)], ["pause", "Pause", Vector2(-120, -420)]]:
		var button := TouchScreenButton.new()
		button.texture_normal = _disc(110)
		button.action = spec[0]
		button.self_modulate = Color(0.08, 0.14, 0.3, 0.6)
		button.set_meta("corner", spec[2])
		var label := Label.new()
		label.text = spec[1]
		label.size = Vector2(110, 110)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Color.WHITE)
		button.add_child(label)
		_touch.add_child(button)
	get_viewport().size_changed.connect(_layout_touch)
	_layout_touch()
	_touch.visible = false


func _layout_touch() -> void:
	var screen := get_viewport().get_visible_rect().size
	_knob.position = Vector2(170, screen.y - 170)
	for child in _touch.get_children():
		if child is TouchScreenButton:
			(child as TouchScreenButton).position = screen + (child.get_meta("corner") as Vector2) - Vector2(20, 20)


func _disc(size: int) -> Texture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.94, Color.WHITE)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = size
	texture.height = size
	return texture


func _on_button(point: Vector2) -> bool:
	for child in _touch.get_children():
		if child is TouchScreenButton and Rect2((child as TouchScreenButton).position, Vector2(110, 110)).has_point(point):
			return true
	return false


func _input(event: InputEvent) -> void:
	if _keypad.is_visible_in_tree() and event is InputEventKey and event.pressed and not event.echo:
		var typed := char((event as InputEventKey).unicode)
		if typed.is_valid_int():
			_type_code(typed)
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_type_code("OK")
		elif event.keycode == KEY_BACKSPACE:
			_type_code("Effacer")
	if not _touch.visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed:
			if touch.index == _stick_finger:
				_stick_finger = -1
				Game.joystick = Vector2.ZERO
				_layout_touch()
			elif touch.index == _look_finger:
				_look_finger = -1
		elif touch.position.x < get_viewport().get_visible_rect().size.x * 0.45:
			_stick_finger = touch.index
			_stick_origin = touch.position
		elif not _on_button(touch.position):
			_look_finger = touch.index
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _stick_finger:
			Game.joystick = ((drag.position - _stick_origin) / 90.0).limit_length()
			_knob.position = _stick_origin + Game.joystick * 90.0
		elif drag.index == _look_finger:
			Game.look_delta += drag.relative
