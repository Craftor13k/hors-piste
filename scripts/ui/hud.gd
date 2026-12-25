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

var _exit: Button
var _together: Button
var _online: Button
var _with_code: Button
var _controls: Button
var _panel := ControlsPanel.new()
var _profile: Button
var account := AccountPanel.new()
var wardrobe := Wardrobe.new()
var hotbar := Hotbar.new()
var chat := ChatBox.new()
var _hint := Label.new()
var _home := false
var _last_point := Vector2.ZERO ## Dernière position du doigt qui regarde.
var _keypad := GridContainer.new()
var _health := HealthBar.new()
var _danger := Danger.new()
var _down := Label.new()
var _quake := 0.0 ## Tremblement de l'interface après un coup.
var _friends: Button
var _pads: Button
var friends := FriendsPanel.new()
var _games: Button ## Visible seulement par les admins.
var games := GamesPanel.new()
var editor := TouchEditor.new()
var _code := ""
var _paused := false
var _crosshair := Control.new()
var _touch := Node2D.new()
var _knob := Sprite2D.new()
var _stick_finger := -1
var _look_finger := -1
var _stick_origin := Vector2.ZERO
var _message_left := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_danger)
	add_child(_root)
	_label(_objective, Control.PRESET_TOP_LEFT, Vector2(28, 22), 22, HORIZONTAL_ALIGNMENT_LEFT)
	_label(_status, Control.PRESET_TOP_RIGHT, Vector2(-428, 60), 22, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(_prompt, Control.PRESET_CENTER, Vector2(-350, 70), 24, HORIZONTAL_ALIGNMENT_CENTER, 700)
	_label(_message, Control.PRESET_CENTER_BOTTOM, Vector2(-450, -205), 26, HORIZONTAL_ALIGNMENT_CENTER, 900)
	_crosshair.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_crosshair)
	_root.add_child(_crosshair)
	_root.add_child(_health)
	_label(_down, Control.PRESET_CENTER, Vector2(-350, 110), 24, HORIZONTAL_ALIGNMENT_CENTER, 700)
	_down.add_theme_color_override("font_color", Color("ff9a8e"))
	_down.visible = false
	Game.hurt_taken.connect(func(_amount: float) -> void:
		if Game.health <= Game.DANGER:
			_quake = 1.0)
	_root.add_child(hotbar)
	_root.add_child(chat)
	_label(_hint, Control.PRESET_TOP_RIGHT, Vector2(-628, 22), 20, HORIZONTAL_ALIGNMENT_RIGHT, 600)
	_hint.text = ("Touche" if Game.touch else "Clique sur") + " ton personnage pour ouvrir le vestiaire"
	_build_touch()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_black)
	_label(_loading, Control.PRESET_CENTER, Vector2(-200, -20), 26, HORIZONTAL_ALIGNMENT_CENTER)
	_loading.text = "Chargement…"
	_loading.visible = false
	_build_menu()
	editor.setup(self)
	editor.closed.connect(_leave_editor)
	add_child(editor)
	Game.objective_changed.connect(func(text: String) -> void: _objective.text = text)
	Game.prompt_changed.connect(func(text: String) -> void:
		_prompt.text = "" if text.is_empty() else ("[Agir]  " if _touch.visible else "[%s]  " % Controls.name_of("interact")) + text
		_crosshair.queue_redraw())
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
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	_join = _button("Chercher sur mon Wi-Fi")
	_host = _button("Créer une partie sur mon Wi-Fi", 20)
	_controls = _button("Contrôles", 20)
	_together.pressed.connect(show_together)
	_online.pressed.connect(func() -> void: online_pressed.emit())
	_with_code.pressed.connect(show_code)
	_controls.pressed.connect(func() -> void: _show_only([_panel, _back]))
	_panel.setup(_button)
	account.setup(_button)
	account.note.connect(note)
	account.done.connect(show_home)
	wardrobe.setup(_button)
	_profile = _button("Profil", 20)
	_profile.pressed.connect(show_account)
	_friends = _button("Amis", 20)
	_friends.pressed.connect(show_friends)
	friends.setup(_button)
	friends.note.connect(note)
	friends.join_wanted.connect(func(code: String) -> void: code_entered.emit(code))
	Friends.changed.connect(_name_friends)
	_games = _button("Parties en cours", 20)
	_games.pressed.connect(show_games)
	games.setup(_button)
	games.note.connect(note)
	games.join_wanted.connect(func(code: String) -> void: code_entered.emit(code))
	_pads = _button("Boutons tactiles", 20)
	_pads.pressed.connect(_enter_editor)
	Account.changed.connect(_name_profile)
	_name_profile()
	_build_keypad()
	_connect = _button("Se connecter")
	_back = _button("Retour")
	_quit = _button("Menu principal")

	_exit = _button("Quitter le jeu", 20)

	_exit.pressed.connect(func() -> void: get_tree().quit())

	for node: Control in [_title, _subtitle, _roster, _keypad, _found, _address, _connect, _play, _together, _online, _with_code, _join, _host, _panel, account, friends, games, wardrobe, _pair([_profile, _friends]), _pair([_controls, _pads]), _games, _back, _quit, _exit, _note]:
		_menu.add_child(node)
	_play.pressed.connect(func() -> void: play_pressed.emit())
	_host.pressed.connect(func() -> void: host_pressed.emit())
	_join.pressed.connect(func() -> void: join_pressed.emit(""))
	_connect.pressed.connect(func() -> void:
		if not _address.text.strip_edges().is_empty():
			join_pressed.emit(_address.text.strip_edges()))
	_back.pressed.connect(go_back)
	_quit.pressed.connect(func() -> void: quit_pressed.emit())
	_root.add_child(_menu)


## Deux boutons côte à côte : le menu tient en hauteur sur un téléphone.
func _pair(buttons: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for button: Button in buttons:
		button.custom_minimum_size.x = 260
		row.add_child(button)
	return row


## Revient à l'écran précédent ; depuis la pause, reprend la partie. Renvoie
## faux s'il n'y a rien derrière : on est à l'accueil.
func go_back() -> bool:
	if editor.opened:
		editor.close()
	elif _paused and _play.visible:
		play_pressed.emit()
	elif _paused:
		_show_only(_pause_buttons())
	elif not _home:
		quit_pressed.emit()
	elif _play.visible and _profile.visible:
		return false
	else:
		# Un salon, un code ou une recherche viennent de « Jouer à plusieurs ».
		var inside := _roster.visible
		leave_pressed.emit()
		if inside:
			show_together()
	return true



func _name_profile() -> void:
	# Les droits arrivent du serveur, et peuvent changer pendant qu'on est au menu.
	if _games and at_home():
		_games.visible = Account.admin
	elif games.is_visible_in_tree() and not Account.admin:
		show_home()
	_profile.text = "Profil : " + (Account.title if not Account.title.is_empty() else "choisir un pseudo")


func _name_friends() -> void:
	var waiting := Friends.waiting()
	_friends.text = "Amis" + (" (%d demande%s)" % [waiting, "s" if waiting > 1 else ""] if waiting > 0 else "")


func show_friends() -> void:
	_show_only([friends, _back])
	friends.open()


func show_games() -> void:
	_show_only([games, _back])
	games.open()


func show_account() -> void:
	_show_only([account, _back])
	if not Game.touch and account.pseudo.visible:
		account.pseudo.grab_focus()


func show_wardrobe() -> void:
	_show_only([wardrobe, _back])


## L'accueil est affiché : on peut cliquer sur le personnage.
func at_home() -> bool:
	return _menu.visible and _home and _play.visible and _profile.visible


func player_changed(player: Player) -> void:
	hotbar.player = player
	hotbar.close()
	chat.close()
	hotbar.visible = player != null
	_health.visible = player != null
	chat.visible = not _menu.visible


func _home_buttons() -> Array:
	return [_subtitle, _play, _together, _profile, _friends, _controls] + ([_pads] if Game.touch else []) + ([_games] if Account.admin else []) + ([] if Game.on_web or Game.touch else [_exit])


func _pause_buttons() -> Array:
	return [_subtitle, _play, _quit, _controls] + ([_pads] if Game.touch else [])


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
	_show_only([_online, _with_code, _back] if Game.on_web else [_online, _with_code, _join, _host, _back])


func _show_only(nodes: Array) -> void:
	for node: Control in [_subtitle, _roster, _keypad, _found, _address, _connect, _play, _together, _online, _with_code, _host, _join, _panel, account, friends, games, wardrobe, _profile, _friends, _games, _controls, _pads, _back, _quit, _exit]:
		node.visible = node in nodes
	for row: Array in [[_profile, _friends], [_controls, _pads]]:
		(row[0].get_parent() as Control).visible = row.any(func(button: Button) -> bool: return button.visible)
	_note.text = ""
	_hint.visible = at_home()
	_subtitle.visible = _subtitle in nodes and not _subtitle.text.is_empty()
	# Les longs écrans se passent du titre.
	_title.visible = wardrobe not in nodes and _panel not in nodes


func show_menu(title: String, subtitle: String, button: String, home: bool) -> void:
	_title.text = title
	_subtitle.text = subtitle
	_play.text = button
	_paused = not home and button == "Reprendre"
	_home = home
	_menu.visible = true
	hotbar.close()
	chat.close()
	if home:
		chat.clear()
	hotbar.visible = false
	_health.visible = false
	chat.visible = false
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
	show_hosts({})


func show_hosts(hosts: Dictionary) -> void:
	for child in _found.get_children():
		child.queue_free()
	_roster.text = "Recherche de parties sur le Wi-Fi…" if hosts.is_empty() else "Parties sur ton Wi-Fi :"
	for address: String in hosts:
		var game: Dictionary = hosts[address]
		var button := _button("%s   %d/%d   %s" % [game.name, game.count, Net.MAX_PLAYERS, "en cours" if game.playing else "au salon"], 21)
		button.custom_minimum_size.x = 420
		button.pressed.connect(func() -> void: join_pressed.emit(address))
		_found.add_child(button)


func note(text: String) -> void:
	_note.text = text


func menu_open() -> bool:
	return _menu.visible or editor.opened


func hide_menu(aiming := true) -> void:
	_menu.visible = false
	_hint.visible = false
	chat.visible = true
	hotbar.visible = hotbar.player != null
	_health.visible = hotbar.visible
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


func fade(to: float, seconds := 0.7) -> void:
	if Game.fast:
		_black.color.a = to
		return
	_loading.visible = false
	var tween := create_tween()
	tween.tween_property(_black, "color:a", to, seconds)
	await tween.finished
	if to == 1.0:
		_loading.visible = true
		# Deux images pour que le texte soit affiché avant le chargement.
		await get_tree().process_frame
		await get_tree().process_frame


func _show_message(text: String) -> void:
	_message.text = text
	_message_left = 2.0 + text.length() * 0.05


func _process(dt: float) -> void:
	_message_left -= dt
	_message.modulate.a = clampf(_message_left, 0.0, 1.0)
	var player := hotbar.player if is_instance_valid(hotbar.player) else null
	var alive := player != null and player.mode != Player.Mode.DEAD
	_down.visible = player != null and not alive and not menu_open()
	if _down.visible:
		_down.text = "Tu es à terre. Un autre joueur doit te réanimer." if Net.peers().size() > 1 else "Tu es à terre…"
	_danger.update(dt, player != null and not menu_open(), alive)
	_quake = move_toward(_quake, 0.0, 2.2 * dt)
	offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 14.0 * _quake if _quake > 0.0 else Vector2.ZERO


## Chat, inventaire et cases de la barre. Les joueurs à pied et à ski s'en servent.
func _unhandled_input(event: InputEvent) -> void:
	if menu_open() or (event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION):
		return
	var key := event as InputEventKey
	var typing := key != null and key.pressed and not key.echo
	if hotbar.opened:
		if event.is_action_pressed("inventory"):
			hotbar.close()
		for i in 9:
			if event.is_action_pressed("slot_%d" % (i + 1)):
				hotbar.send_to(i)
		return
	if Game.ui_open:
		return
	if event.is_action_pressed("chat"):
		_open_chat("")
	elif typing and _is_slash(key):
		_open_chat("/")
	elif hotbar.player == null:
		return
	elif event.is_action_pressed("inventory"):
		hotbar.open()
	elif event.is_action_pressed("slot_before") or event.is_action_pressed("slot_after"):
		hotbar.select(Game.selected + (1 if event.is_action_pressed("slot_after") else -1))
	else:
		for i in 9:
			if event.is_action_pressed("slot_%d" % (i + 1)):
				hotbar.select(i)
		var wheel := event as InputEventMouseButton
		if wheel and wheel.pressed and wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			hotbar.select(Game.selected + (1 if wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))


## « / » selon la disposition du clavier, sur sa touche ou au pavé numérique.
## Sur un clavier français, la touche « : / » suffit, avec ou sans Maj.
func _is_slash(key: InputEventKey) -> bool:
	return key.unicode == 47 or key.keycode in [KEY_SLASH, KEY_KP_DIVIDE] or (key.physical_keycode == KEY_PERIOD and Controls.azerty())


## Différé : la lettre qui ouvre le chat ne doit pas s'y écrire.
func _open_chat(start: String) -> void:
	get_viewport().set_input_as_handled()
	chat.open.call_deferred(start)


# --- Commandes tactiles -------------------------------------------------

func _build_touch() -> void:
	add_child(_touch)
	_knob.texture = _disc(110)
	_knob.self_modulate = Color(0.08, 0.14, 0.3, 0.55)
	_touch.add_child(_knob)
	for spec: Array in [["interact", "Agir", Vector2(-120, -120)], ["run", "Courir", Vector2(-250, -90)], ["crouch", "Accroupi", Vector2(-120, -250)], ["lamp", "Lampe", Vector2(-250, -220)], ["pause", "Pause", Vector2(-120, -420)], ["hit", "Taper", Vector2(-380, -110)], ["jump", "Sauter", Vector2(-380, -240)],
			["view", "Vue", -1.5], ["chat", "Chat", -0.5], ["inventory", "Sac", 0.5], ["", "Écran", 1.5]]:
		# Un nombre au lieu d'une position : rangée en haut au milieu.
		var top: bool = spec[2] is float
		if spec[0] == "" and not (Game.on_web and Game.can_fullscreen):
			continue
		var side := 84 if top else 110
		var button := TouchScreenButton.new()
		button.texture_normal = _disc(side)
		button.action = spec[0]
		button.set_meta("action", spec[0])
		button.set_meta("id", spec[0] if spec[0] != "" else "écran")
		button.set_meta("title", spec[1])
		button.set_meta("side", side)
		if spec[0] == "":
			# Au relâchement : les navigateurs refusent le plein écran avant.
			button.released.connect(func() -> void:
				if not editor.opened:
					Game.set_fullscreen(not Game.fullscreen))
		button.self_modulate = Color(0.08, 0.14, 0.3, 0.6)
		button.set_meta("corner", spec[2])
		var label := Label.new()
		label.text = spec[1]
		label.size = Vector2(side, side)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Color.WHITE)
		button.add_child(label)
		_touch.add_child(button)
	get_viewport().size_changed.connect(_layout_touch)
	_layout_touch()
	_touch.visible = false


## Place chaque commande : à l'endroit choisi par le joueur, sinon par défaut.
func _layout_touch() -> void:
	var screen := get_viewport().get_visible_rect().size
	for child: Node2D in _touch.get_children():
		var side := _side_of(child)
		var center := Vector2(170, screen.y - 170)
		if child is TouchScreenButton:
			var corner: Variant = child.get_meta("corner")
			center = Vector2(screen.x / 2 + corner * 96.0, 52) if corner is float else screen + (corner as Vector2) + Vector2(35, 35)
		var factor := 1.0
		var saved: Variant = Game.pads.get(_id_of(child))
		if saved:
			center = Vector2(saved[0], saved[1]) * screen
			factor = saved[2]
		var half := Vector2.ONE * side * factor / 2
		center = center.clamp(half, screen - half)
		child.scale = Vector2.ONE * factor
		child.position = center - half if child is TouchScreenButton else center


func _id_of(child: Node2D) -> String:
	if child == _knob:
		return "joystick"
	return child.get_meta("id")


func _side_of(child: Node2D) -> float:
	return 110.0 if child == _knob else float(child.get_meta("side"))


## Centre, taille et nom affiché d'une commande.
func pad(id: String) -> Dictionary:
	for child: Node2D in _touch.get_children():
		if _id_of(child) == id:
			var half := Vector2.ONE * _side_of(child) * child.scale.x / 2
			return {"center": child.position + (half if child is TouchScreenButton else Vector2.ZERO), "scale": child.scale.x, "half": half.x,
				"title": child.get_meta("title") if child is TouchScreenButton else "Joystick"}
	return {}


func pad_at(point: Vector2) -> String:
	for child: Node2D in _touch.get_children():
		var spot := pad(_id_of(child))
		if point.distance_to(spot.center) < spot.half * 1.15:
			return _id_of(child)
	return ""


func highlight(id: String) -> void:
	for child: Node2D in _touch.get_children():
		child.self_modulate = Color("ff7a1acc") if _id_of(child) == id else Color(0.08, 0.14, 0.3, 0.6)


## Pendant le réglage, les boutons ne déclenchent rien.
func _enter_editor() -> void:
	_menu.visible = false
	_touch.visible = true
	for child in _touch.get_children():
		if child is TouchScreenButton:
			child.action = ""
	editor.open()


func _leave_editor() -> void:
	for child in _touch.get_children():
		if child is TouchScreenButton:
			child.action = child.get_meta("action")
	_touch.visible = false
	_menu.visible = true
	_show_only(_pause_buttons() if _paused else _home_buttons())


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
		if child is TouchScreenButton and Rect2(child.position, Vector2.ONE * _side_of(child) * child.scale.x).has_point(point):
			return true
	return false


func _input(event: InputEvent) -> void:
	var pressed := event as InputEventKey
	if pressed and pressed.pressed and pressed.keycode == KEY_ESCAPE and (chat.opened or hotbar.opened):
		get_viewport().set_input_as_handled()
		chat.close()
		hotbar.close()
		return
	if _wants_back(event) and go_back():
		get_viewport().set_input_as_handled()
		return
	_follow_device(event)
	if _keypad.is_visible_in_tree() and event is InputEventKey and event.pressed and not event.echo:
		var typed := char((event as InputEventKey).unicode)
		if typed.is_valid_int():
			_type_code(typed)
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_type_code("OK")
		elif event.keycode == KEY_BACKSPACE:
			_type_code("Effacer")
	if not _touch.visible or editor.opened:
		return
	if Game.ui_open:
		_stick_finger = -1
		_look_finger = -1
		Game.joystick = Vector2.ZERO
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
		elif hotbar.visible and hotbar.cell_at(touch.position) >= 0:
			hotbar.select(hotbar.cell_at(touch.position))
		elif _on_button(touch.position):
			return
		elif _stick_finger < 0 and _on_stick_side(touch.position):
			_stick_finger = touch.index
			_stick_origin = touch.position
		elif not _on_button(touch.position):
			_look_finger = touch.index
			_last_point = touch.position
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _stick_finger:
			var throw := 90.0 * _knob.scale.x
			Game.joystick = ((drag.position - _stick_origin) / throw).limit_length()
			_knob.position = _stick_origin + Game.joystick * throw
		elif drag.index == _look_finger:
			# Pas drag.relative : dans un navigateur, Godot y mélange les doigts, et la
			# caméra saute dès qu'un autre doigt tient le joystick.
			Game.look_delta += drag.position - _last_point
			_last_point = drag.position


## Le joystick peut être déplacé à droite : le regard passe alors à gauche.
func _on_stick_side(point: Vector2) -> bool:
	var width := get_viewport().get_visible_rect().size.x
	return point.x < width * 0.45 if pad("joystick").center.x < width / 2 else point.x > width * 0.55


## Échap, ou la touche choisie pour la pause, sauf quand on écrit.
func _wants_back(event: InputEvent) -> bool:
	if not menu_open() or not event.is_pressed() or event.is_echo():
		return false
	if event is InputEventKey and event.keycode == KEY_ESCAPE:
		return true
	return event.is_action_pressed("pause") and not get_viewport().gui_get_focus_owner() is LineEdit


## Navigateur : un PC à écran tactile passe du doigt à la souris, et inversement.
func _follow_device(event: InputEvent) -> void:
	if not Game.on_web or menu_open():
		return
	if Game.touch and event is InputEventKey and event.pressed and not Game.ui_open and event.physical_keycode != 0:
		Game.touch = false
		_touch.visible = false
	elif not Game.touch and event is InputEventScreenTouch and event.pressed:
		Game.touch = true
		_touch.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
