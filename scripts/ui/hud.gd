class_name Hud
extends CanvasLayer
## Interface : menu, objectif, messages, inventaire, fondus, commandes tactiles.

signal play_pressed

signal join_pressed(address: String)
signal leave_pressed
signal online_pressed
signal code_entered(code: String)
signal pod_pressed
signal quit_pressed
signal call_accepted(code: String)
signal lobby_wanted

var _root := Control.new()
var _objective := Label.new()
var _message := Label.new()
var _prompt := Label.new()
var _status := Label.new()
var _black := ColorRect.new()
var _loading := Label.new()
var _version := Label.new() ## En bas à gauche du menu principal.
var _menu := VBoxContainer.new()
var _head := VBoxContainer.new() ## Titre et sous-titre, en haut à gauche.
var _dim := ColorRect.new() ## En pause, assombrit le jeu derrière le menu.
var _shade := TextureRect.new() ## Ombre à gauche, sous les boutons.
var _wide := false ## Un grand panneau est ouvert.
var _escaped := false ## On ferme le menu avec Échap.
var escaped_at := -9999 ## Dernier appui sur Échap.
var _deaf_until := 0
var who := PlayerList.new()
var _title := Label.new()
var _subtitle := Label.new()
var _roster := Label.new()
var _note := Label.new()
var _calls := VBoxContainer.new() ## Invitations reçues, en haut de l'écran.
var _invite: Button
var _leave: Button

var _address := LineEdit.new()
var _play: Button

var _join: Button
var _connect: Button
var _back: Button
var _quit: Button

var _exit: Button
var _pod: Button
var _together: Button
var _online: Button
var _with_code: Button
var _controls: Button
var _panel := ControlsPanel.new()
var _profile: Button
var account := AccountPanel.new()
var wardrobe := Wardrobe.new()
var atelier := PaintRoom.new() ## On y peint son skin.
var hotbar := Hotbar.new()
var chat := ChatBox.new()
var rummage := Rummage.new() ## /invsee.
var map := MapView.new()

var _home := false
var _last_point := Vector2.ZERO ## Dernière position du doigt qui regarde.
var _keypad := GridContainer.new()
var _health := HealthBar.new()
var _voices := VoiceBar.new()
var _danger := Danger.new()
var _down := Label.new()
var _closed_at := -9999
var _rocket := ProgressBar.new() ## Fusée du deltaplane.
var _sail := ProgressBar.new() ## Vie de sa voile.
var _sail_fill := StyleBoxFlat.new()
var _sail_name := Label.new()
var _quake := 0.0 ## Tremblement de l'interface après un coup.
var _friends: Button
var _pads: Button
var _full: Button ## Plein écran : sur le site, au téléphone.
var mirror := HeroView.new() ## Mon personnage, pendant la pause.
var friends := FriendsPanel.new()
var ranking := Ranking.new()
var _ranks: Button ## Tout en bas du menu principal.
var _crew := LobbyNames.new()
var _games: Button ## Visible seulement par les admins.
var games := GamesPanel.new()
var _people: Button ## Visible seulement par les admins, lui aussi.
var people := GamesPanel.new()
var publics := GamesPanel.new()
var _create: Button
var _public := _switch("", 22) ## Partie publique ou privée.
var _mute := _switch("Muet", 20) ## Mon micro, dans le menu pause.
var _mute_row := MarginContainer.new() ## L'aligne avec les textes du menu.
var _sheet := ScrollContainer.new() ## Un menu plus haut que l'écran défile.
var _margin := MarginContainer.new()
var _shown: Array = [] ## Ce que le menu affiche.
var _vanish := _switch("Vanish", 20) ## Pour les admins, sur tous les menus.
var editor := TouchEditor.new()
var _code := ""
var _paused := false
var _crosshair := Control.new()
var _charge := 1.0 ## Celle du prochain coup, telle qu'elle est dessinée.
var _bar_seen := 0.0
var _aim_look := []
var _scope := Scope.new()
var petals: Petals
var _touch := Node2D.new()
var _knob := Node2D.new()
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
	_label(_objective, Control.PRESET_TOP_LEFT, Vector2(28, 60), 22, HORIZONTAL_ALIGNMENT_LEFT)
	_label(_status, Control.PRESET_TOP_RIGHT, Vector2(-428, 22), 22, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(_prompt, Control.PRESET_CENTER, Vector2(-350, 70), 24, HORIZONTAL_ALIGNMENT_CENTER, 700)
	_label(_message, Control.PRESET_CENTER_BOTTOM, Vector2(-450, -205), 26, HORIZONTAL_ALIGNMENT_CENTER, 900)
	_crosshair.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_crosshair)
	_root.add_child(_scope)
	_root.move_child(_scope, 0)
	_root.add_child(_crosshair)
	_root.add_child(_health)
	_root.add_child(_voices)
	_rocket.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_rocket.offset_left = -130
	_rocket.offset_right = 130
	_rocket.offset_top = -46
	_rocket.offset_bottom = -32
	_rocket.max_value = 1.0
	_rocket.step = 0.0
	_rocket.show_percentage = false
	_rocket.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fuel := StyleBoxFlat.new()
	fuel.bg_color = Color("ff8a2a")
	fuel.set_corner_radius_all(4)
	_rocket.add_theme_stylebox_override("fill", fuel)
	_rocket.visible = false
	_root.add_child(_rocket)
	_sail.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_sail.offset_left = -170
	_sail.offset_right = 170
	_sail.offset_top = 48
	_sail.offset_bottom = 64
	_sail.max_value = 1.0
	_sail.step = 0.0
	_sail.show_percentage = false
	_sail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sail_fill.set_corner_radius_all(6)
	_sail.add_theme_stylebox_override("fill", _sail_fill)
	_sail.visible = false
	_root.add_child(_sail)
	_label(_sail_name, Control.PRESET_CENTER_TOP, Vector2(-170, 18), 20, HORIZONTAL_ALIGNMENT_CENTER, 340)
	_label(_down, Control.PRESET_CENTER, Vector2(-350, 110), 24, HORIZONTAL_ALIGNMENT_CENTER, 700)
	_down.label_settings.font_color = Color("ff9a8e")
	_down.visible = false
	Game.hurt_taken.connect(func(_amount: float) -> void:
		if Game.health <= Game.DANGER:
			_quake = 1.0)
	_root.add_child(hotbar)
	_root.add_child(chat)
	_root.add_child(who)
	_root.add_child(rummage)
	_root.add_child(map)

	_build_touch()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_black)
	_label(_loading, Control.PRESET_CENTER, Vector2(-200, -20), 26, HORIZONTAL_ALIGNMENT_CENTER)
	_loading.text = "Chargement…"
	_loading.visible = false
	_build_menu()
	_calls.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_calls.position = Vector2(-280, 92)
	_calls.custom_minimum_size.x = 560
	_calls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_calls)
	Friends.invited.connect(show_call)
	editor.setup(self)
	editor.closed.connect(_leave_editor)
	add_child(editor)
	add_child(atelier)
	petals = Petals.create(self, browsing, func() -> Color: return Tiers.color(hotbar.tier()) if hotbar.opened and not menu_open() else Petals.RED) # En dernier : au-dessus de tous les menus.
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
	Fonts.glow(label, true)
	_root.add_child(label)


## Bouton des panneaux.
func _button(text: String, size := 24) -> Button:
	return GlowButton.create(text, size, GlowButton.Kind.BOX)


## Ligne d'un menu ; main : la plus importante, en rouge.
func _item(text: String, main := false) -> Button:
	return GlowButton.create(text, 54 if main else 32, GlowButton.Kind.MAIN if main else GlowButton.Kind.ITEM)


## Tous les menus sont à gauche, centrés en hauteur, quelle que soit leur taille.
func _place_menu() -> void:
	# Au vestiaire, le personnage doit rester bien éclairé.
	_dim.visible = _menu.visible and (not _home or (_wide and not wardrobe.visible))
	_frame_hero(wardrobe.visible)
	var screen := _root.size
	var need := _menu.get_combined_minimum_size()
	var long := need.y > screen.y - 16.0
	# Un menu qui tient à l'écran laisse passer les clics et les lueurs autour de lui.
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP if long else Control.MOUSE_FILTER_IGNORE
	_sheet.clip_contents = long
	_sheet.size = Vector2(minf(screen.x, need.x + 112.0), screen.y)
	var room := 24 if long else floori((screen.y - need.y) / 2.0)
	for side: String in ["margin_top", "margin_bottom"]:
		if _margin.get_theme_constant(side) != room:
			_margin.add_theme_constant_override(side, room)


## En pause, mon personnage est à droite, centré en hauteur ; au vestiaire, on ne
## voit que lui.
func _frame_hero(big: bool) -> void:
	mirror.anchor_left = 0.55 if big else 0.6
	mirror.anchor_right = 0.97 if big else 0.96
	mirror.anchor_top = 0.05 if big else 0.1
	mirror.anchor_bottom = 0.98 if big else 0.9


func _build_menu() -> void:
	_dim.color = Color(0.03, 0.05, 0.12, 0.5)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dim)
	var fade := Gradient.new()
	fade.set_color(0, Color(0.04, 0.07, 0.17, 0.88))
	fade.set_color(1, Color(0.04, 0.07, 0.17, 0.0))
	var slope := GradientTexture2D.new()
	slope.gradient = fade
	slope.fill_from = Vector2(0.05, 0)
	slope.fill_to = Vector2(0.62, 0)
	_shade.texture = slope
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_shade)
	_head.position = Vector2(56, 34)
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_head)
	_menu.visibility_changed.connect(func() -> void:
		for behind: Control in [_head, _shade, _dim, _sheet]:
			behind.visible = _menu.visible
		mirror.visible = mirror.visible and _menu.visible
		_objective.visible = not _menu.visible)
	_menu.custom_minimum_size.x = 440
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_theme_constant_override("separation", 10)
	_title.add_theme_font_size_override("font_size", 66)
	_title.add_theme_font_override("font", Fonts.title())
	_subtitle.add_theme_font_size_override("font_size", 22)
	_roster.add_theme_font_size_override("font_size", 22)
	_note.add_theme_font_size_override("font_size", 20)
	_note.add_theme_color_override("font_color", Color("ffc25c"))
	for label: Label in [_title, _subtitle, _roster, _note]:
		label.custom_minimum_size.x = 440
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		Fonts.glow(label)
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_address.placeholder_text = "Adresse : 192.168.1.20"
	_address.custom_minimum_size = Vector2(420, 54)
	_address.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_address.add_theme_font_size_override("font_size", 22)
	_play = _item("Lancer la partie", true)
	_together = _item("Jouer", true)
	_create = _item("Créer une partie")
	_create.pressed.connect(show_create)
	_online = _item("Créer la partie", true)
	_with_code = _item("Rejoindre une partie")
	_join = _item("Chercher une partie")
	_public.custom_minimum_size = Vector2(640, 54)
	_public.toggled.connect(_name_public)
	_name_public(false)
	_controls = _item("Contrôles")
	_together.pressed.connect(show_together)
	_online.pressed.connect(func() -> void: online_pressed.emit())
	_with_code.pressed.connect(show_code)
	_controls.pressed.connect(func() -> void: _show_only([_panel, _back]))
	_panel.setup(_button)
	account.setup(_button)
	account.note.connect(note)
	account.done.connect(show_home)
	wardrobe.setup(_button)
	atelier.setup(_button)
	wardrobe.paint_wanted.connect(atelier.open)
	atelier.closed.connect(func() -> void: wardrobe.look_changed.emit())
	_profile = _item("Profil")
	_profile.pressed.connect(show_account)
	_friends = _item("Amis")
	_friends.pressed.connect(show_friends)
	friends.setup(_button)
	friends.note.connect(note)
	friends.join_wanted.connect(func(code: String) -> void: code_entered.emit(code))
	Friends.changed.connect(_name_friends)
	_games = _item("Parties en cours")
	_games.pressed.connect(show_games)
	games.setup(_button)
	games.note.connect(note)
	games.join_wanted.connect(func(code: String) -> void: code_entered.emit(code))
	_people = _item("Joueurs")
	_people.pressed.connect(func() -> void:
		_show_only([people, _back])
		people.open())
	people.op = "players"
	publics.op = "public"
	for panel: GamesPanel in [people, publics]:
		panel.setup(_button)
		panel.note.connect(note)
	publics.join_wanted.connect(func(code: String) -> void: code_entered.emit(code))
	publics.wifi_wanted.connect(func(address: String) -> void: join_pressed.emit(address))
	_pads = _item("Boutons tactiles")
	_pads.pressed.connect(_enter_editor)
	Account.changed.connect(_name_profile)
	_name_profile()
	_build_keypad()
	_connect = _button("Se connecter")
	_back = _item("Retour")
	_quit = _item("Quitter la partie")
	_leave = _item("Oui, quitter", true)
	_leave.pressed.connect(func() -> void: quit_pressed.emit())
	_invite = _item("Inviter des amis")
	_invite.pressed.connect(show_invite)

	_full = _item("Plein écran")
	_full.pressed.connect(func() -> void: Game.set_fullscreen(not Game.fullscreen))
	Game.fullscreen_changed.connect(func() -> void: _full.text = "Quitter le plein écran" if Game.fullscreen else "Plein écran")
	_pod = _item("Retour au POD")
	_pod.pressed.connect(func() -> void: pod_pressed.emit())
	_exit = _item("Quitter le jeu")

	_exit.pressed.connect(func() -> void: get_tree().quit())
	_ranks = _item("Classement")
	_ranks.pressed.connect(func() -> void:
		_show_only([ranking, _back])
		ranking.open())
	ranking.note.connect(note)

	_head.add_child(_title)
	_head.add_child(_subtitle)
	for node: Control in [_roster, _crew, _keypad, publics, _pair([_address, _connect]), _mute_row, _play, _invite, _leave, _together, _create, _with_code, _join, _public, _online, _panel, account, friends, games, people, ranking, wardrobe, _profile, _friends, _controls, _pads, _full, _games, _people, _back, _quit, _exit, _ranks, _pod, _note]:
		_menu.add_child(node)
	_play.pressed.connect(func() -> void: play_pressed.emit())

	_join.pressed.connect(func() -> void: join_pressed.emit(""))
	_connect.pressed.connect(func() -> void:
		if not _address.text.strip_edges().is_empty():
			join_pressed.emit(_address.text.strip_edges()))
	_back.pressed.connect(go_back)
	_quit.pressed.connect(show_quit)
	mirror.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame_hero(false)
	mirror.clicked.connect(func() -> void:
		if mirror.greeting:
			show_wardrobe())
	_root.add_child(mirror)
	wardrobe.look_changed.connect(func() -> void:
		if mirror.visible:
			mirror.dye())
	_sheet.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sheet.follow_focus = true
	_sheet.scroll_deadzone = 12
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_theme_constant_override("margin_left", 56)
	_margin.add_theme_constant_override("margin_right", 40)
	_margin.add_child(_menu)
	_sheet.add_child(_margin)
	_root.add_child(_sheet)
	_mute.tooltip_text = "Les autres ne t'entendent plus"
	_mute.custom_minimum_size = Vector2(214, 48)
	_mute.toggled.connect(Net.voice.mute)
	_mute_row.add_theme_constant_override("margin_left", 34)
	_mute_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mute_row.add_child(_mute)
	_vanish.tooltip_text = "Personne ne te voit, et rien ne parle de toi"
	_vanish.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_vanish.position = Vector2(-242, 96)
	_vanish.custom_minimum_size = Vector2(214, 48)
	_vanish.visible = false
	_vanish.toggled.connect(Net.vanish)
	_root.add_child(_vanish)
	_label(_version, Control.PRESET_BOTTOM_LEFT, Vector2(10, -24), 13, HORIZONTAL_ALIGNMENT_LEFT, 90)
	_version.text = "V%s" % ProjectSettings.get_setting("application/config/version")
	_version.modulate.a = 0.75


## Deux boutons côte à côte : le menu tient en hauteur sur un téléphone.
func _pair(buttons: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for button: Control in buttons:
		if button is Button:
			button.custom_minimum_size.x = 260
		row.add_child(button)
	return row


## Revient à l'écran précédent ; depuis la pause, reprend la partie. Renvoie
## faux s'il n'y a rien derrière : on est à l'accueil.
func go_back() -> bool:
	if editor.opened:
		editor.close()
	elif atelier.visible:
		atelier.close()
	elif _paused and _play.visible:
		play_pressed.emit()
	elif _paused:
		_show_only(_pause_buttons())
	elif friends.inviting and friends.visible:
		friends.inviting = false
		lobby_wanted.emit()
	elif not _home:
		quit_pressed.emit()
	elif _profile.visible:
		return false
	else:
		# Un salon, un code ou une recherche viennent de « Jouer ».
		var inside := _roster.visible or publics.visible or _public.visible
		leave_pressed.emit()
		if inside:
			show_together()
	return true



func _name_profile() -> void:
	# Les droits arrivent du serveur, et peuvent changer pendant qu'on est au menu.
	if _people and at_home():
		for button: Control in [_games, _people]:
			button.visible = Account.admin
	elif (games.is_visible_in_tree() or people.is_visible_in_tree()) and not Account.admin:
		show_home()



func _name_friends() -> void:
	var waiting := Friends.waiting()
	_friends.text = "Amis" + (" (%d demande%s)" % [waiting, "s" if waiting > 1 else ""] if waiting > 0 else "")


func show_friends() -> void:
	_show_only([friends, _back])
	friends.open()


## Depuis le salon ou la pause : inviter des amis dans la partie en ligne.
func show_invite() -> void:
	_show_only([friends, _back])
	friends.open(true)


func can_invite() -> bool:
	return not Net.room.is_empty() and Net.is_boss(Net.me())


## Quitter demande une confirmation : la partie serait perdue.
func show_quit() -> void:
	_show_only([_roster, _leave, _back] + ([] if Game.on_web or Game.touch else [_exit]))
	_roster.text = "Quitter la partie ?" + ("\nLes autres joueurs pourront continuer sans toi." if Net.seen().size() > 1 else "\nLa partie en cours sera perdue.")
	_leave.grab_focus()


## Une invitation : on y répond au menu ou en pause, sans interrompre le jeu.
func show_call(from: String, code: String) -> void:
	for old in _calls.get_children():
		if old.get_meta("code") == code or _calls.get_child_count() >= 3:
			_calls.remove_child(old)
			old.queue_free()
	var box := PanelContainer.new()
	box.set_meta("code", code)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("14224ae8")
	style.border_color = Color("ffc25c")
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	box.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var label := Label.new()
	label.text = "%s t'invite dans sa partie." % from
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 19)
	Fonts.glow(label, true)
	row.add_child(label)
	for spec: Array in [["Rejoindre", 130], ["Non", 70]]:
		var button := _button(spec[0], 18)
		button.custom_minimum_size = Vector2(spec[1], 42)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void:
			box.queue_free()
			if spec[0] == "Rejoindre":
				call_accepted.emit(code))
		row.add_child(button)
	_calls.add_child(box)
	if not menu_open() and not Game.touch:
		Game.say("%s t'invite. Mets le jeu en pause pour répondre." % from)
	await get_tree().create_timer(90.0).timeout
	if is_instance_valid(box):
		box.queue_free()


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
	return _menu.visible and _home and _profile.visible


func player_changed(player: Player, with_bag := false) -> void:
	hotbar.player = player
	hotbar.alone = with_bag and player == null
	hotbar.close()
	chat.close()
	rummage.close(false)
	map.close(false)
	map.player = player
	hotbar.visible = hotbar.usable()
	_health.visible = player != null
	chat.visible = not _menu.visible


func _home_buttons() -> Array:
	return [_subtitle, _together, _profile, _friends, _controls] + ([_pads] if Game.touch else []) + ([_full] if Game.wants_full_button() else []) + ([_games, _people] if Account.admin else []) + ([] if Game.on_web or Game.touch else [_exit]) + [_ranks, _pod]


func _pause_buttons() -> Array:
	return [_subtitle, _mute_row, _play] + ([_invite] if can_invite() else []) + [_controls] + ([_pads] if Game.touch else []) + ([_full] if Game.wants_full_button() else []) + ([_quit] if hotbar.usable() or hotbar.player == null else ([] if Game.on_web or Game.touch else [_exit]))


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
	_show_only([_create, _with_code, _join, _back])


func show_create() -> void:
	_show_only([_public, _online, _back])


func wants_public() -> bool:
	return _public.button_pressed


## Un interrupteur, du même style que les boutons des panneaux.
static func _switch(text: String, size: int) -> GlowButton:
	return GlowButton.create(text, size, GlowButton.Kind.SWITCH)


func _name_public(on: bool) -> void:
	_public.text = "Partie publique : tout le monde la voit" if on else "Partie privée : il faut ton code"


func _show_only(nodes: Array) -> void:
	var late := 0
	for node: Control in [_subtitle, _roster, _crew, _keypad, publics, _address, _connect, _mute_row, _play, _invite, _leave, _together, _create, _with_code, _join, _public, _online, _panel, account, friends, games, people, ranking, wardrobe, _profile, _friends, _controls, _pads, _full, _games, _people, _back, _quit, _exit, _ranks, _pod]:
		var fresh := node in nodes and not node.is_visible_in_tree()
		node.visible = node in nodes
		if fresh and node is GlowButton:
			(node as GlowButton).enter(late * 0.035)
			late += 1
	(_address.get_parent() as Control).visible = _address.visible
	if nodes != _shown: # Un autre écran commence en haut.
		_shown = nodes.duplicate()
		_sheet.scroll_vertical = 0
	_note.text = ""
	_subtitle.visible = _subtitle in nodes and not _subtitle.text.is_empty()
	# Les panneaux larges prennent la place du titre.
	_wide = nodes.any(func(node: Control) -> bool: return node in [wardrobe, _panel, games, people, ranking, publics])
	# En pause, mon personnage est à droite ; au vestiaire, on le voit changer.
	mirror.greeting = wardrobe not in nodes
	mirror.visible = _paused and (_play in nodes or wardrobe in nodes)
	_title.visible = not _wide and not _title.text.is_empty()
	_place_menu()


func show_menu(title: String, subtitle: String, button: String, home: bool) -> void:
	_title.text = "" if home else title
	_subtitle.text = subtitle
	_play.text = button
	_paused = not home and button == "Reprendre"
	_home = home
	_menu.visible = true
	hotbar.close()
	chat.close()
	rummage.close(false)
	map.close(false)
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
	(_together if home else _play).grab_focus()


func show_home() -> void:
	_show_only(_home_buttons())


## Salon : liste des joueurs ; seul l'hôte peut lancer.
func show_lobby(text: String, can_start: bool) -> void:
	_roster.text = text
	_play.text = "Lancer la partie"
	if friends.inviting and friends.visible:
		return # On est en train d'inviter : ne pas fermer cet écran.
	_show_only([_roster, _crew] + ([_play] if can_start else []) + ([_invite] if can_invite() and Net._joining <= 0.0 else []) + [_back])


func show_join() -> void:
	# Un navigateur ne voit pas le Wi-Fi : seulement les parties par internet.
	_show_only([publics, _back] + ([] if Game.on_web else [_address, _connect]))
	publics.open()


func show_hosts(hosts: Dictionary) -> void:
	publics.hosts = hosts.duplicate(true)
	publics._fill(GamesPanel.EMPTY.public)


func note(text: String) -> void:
	_note.text = text


## Ferme l'inventaire ou le chat, à la place d'une pause. Faux si rien n'est ouvert.
func close_panels() -> bool:
	if not chat.opened and not hotbar.opened and not rummage.opened and not map.opened:
		return false
	_closed_at = Time.get_ticks_msec()
	chat.close()
	hotbar.close(not Game.on_web)
	rummage.close(not Game.on_web)
	map.close(not Game.on_web)
	return true


## Un panneau vient de se fermer : la souris relâchée ne demande pas une pause.
func closed_now() -> bool:
	return Time.get_ticks_msec() - _closed_at < 1000


func menu_open() -> bool:
	return _menu.visible or editor.opened


## La souris sert à autre chose qu'à regarder : menu, inventaire ou chat.
func browsing() -> bool:
	return menu_open() or hotbar.opened or chat.opened or rummage.opened or map.opened


func hide_menu(aiming := true) -> void:
	_menu.visible = false
	chat.visible = true
	hotbar.visible = hotbar.usable()
	_health.visible = hotbar.player != null
	_crosshair.visible = aiming
	_touch.visible = Game.touch
	# Un navigateur relâche la souris qu'on vient de lui prendre avec Échap, ce qui
	# remettait en pause aussitôt : Main la reprend un peu plus tard.
	if not _touch.visible and not (Game.on_web and _escaped):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_escaped = false


## La souris perdue vient d'ouvrir le menu : le même Échap ne doit pas le refermer.
func ignore_escape() -> void:
	_deaf_until = Time.get_ticks_msec() + 350


const USE := Color("ffc25c")
const HIT := Color("ff3b30")
const BAR := Vector2(46, 5) ## Charge du coup, sous le viseur.


## Couleur du viseur : rouge sur quelqu'un qu'on peut taper, dorée sur un objet
## utilisable, blanche sinon.
func aim_color() -> Color:
	var player := hotbar.player if is_instance_valid(hotbar.player) else null
	if player and not player.foe.is_empty():
		return HIT
	return Color.WHITE if _prompt.text.is_empty() else USE


## Petit viseur : un point, qui devient un cercle quand il y a quelque chose à faire.
func _draw_crosshair() -> void:
	var c := _crosshair.size / 2.0
	var color := aim_color()
	if color == Color.WHITE:
		_crosshair.draw_circle(c, 3.4, Color(0, 0, 0, 0.55))
		_crosshair.draw_circle(c, 2.2, Color(1, 1, 1, 0.9))
	else:
		_crosshair.draw_arc(c, 11, 0, TAU, 28, Color(0, 0, 0, 0.55), 5.0, true)
		_crosshair.draw_arc(c, 11, 0, TAU, 28, color, 2.6, true)
		_crosshair.draw_circle(c, 2.6, color)
	if _bar_seen > 0.0:
		var bar := Rect2(c + Vector2(-BAR.x / 2.0, 20), BAR)
		var full := _charge >= 1.0
		_crosshair.draw_rect(bar.grow(2), Color(0.02, 0.03, 0.06, 0.8 * _bar_seen))
		_crosshair.draw_rect(Rect2(bar.position, Vector2(BAR.x * _charge, BAR.y)), Color(HIT if full else Color.WHITE, _bar_seen))


## La barre n'apparaît que le temps de se remplir, après un coup, puis s'efface.
func _show_charge(player: Player, dt: float) -> void:
	_charge = player.charge() if player else 1.0
	if player and _charge < 1.0:
		_bar_seen = 1.0
	else:
		_bar_seen = move_toward(_bar_seen, 0.0, 5.0 * dt)
	var look := [aim_color(), _charge, _bar_seen]
	if look != _aim_look:
		_aim_look = look
		_crosshair.queue_redraw()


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
	_name_touch(hotbar.player if is_instance_valid(hotbar.player) else null)
	if _menu.visible:
		_place_menu()
	who.visible = not menu_open() and Game.held("players")
	_vanish.visible = Account.admin and ((_menu.visible and not editor.opened) or hotbar.opened)
	_vanish.set_pressed_no_signal(Net.vanishing)
	_mute.set_pressed_no_signal(Net.voice.is_mute())
	_vanish.position = Vector2(_root.size.x - 242.0, 96)
	if hotbar.opened and not _menu.visible:
		_vanish.position = hotbar.frame().position + Vector2(Hotbar.INSET, 142)
	elif _paused and _mute_row.visible: # Juste au-dessus de « Muet ».
		_vanish.position = _mute.global_position - _root.global_position + Vector2(0, -58)
	_objective.visible = not _menu.visible and not hotbar.opened
	_health.visible = hotbar.visible and not hotbar.alone and not hotbar.opened and not menu_open() and not Net.is_creative(Net.me())
	_version.visible = at_home()
	_message_left -= dt
	_message.modulate.a = clampf(_message_left, 0.0, 1.0)
	var player := hotbar.player if is_instance_valid(hotbar.player) else null
	_scope.follow(player if not menu_open() else null, dt)
	_crosshair.self_modulate.a = 0.0 if _scope.visible else 1.0
	_show_charge(player, dt)
	var alive := player != null and player.mode != Player.Mode.DEAD
	_down.visible = player != null and not alive and not menu_open()
	if _down.visible:
		_down.text = "Tu es à terre. Un autre joueur doit te réanimer." if Net.seen().size() > 1 else "Tu es à terre…"
		if Game.back_in >= 0.0:
			_down.text += "\nRetour au départ dans %d s." % ceili(Game.back_in)
	_danger.update(dt, player != null and not menu_open(), alive)
	_rocket.visible = Game.rocket >= 0.0 and not menu_open()
	_rocket.value = maxf(0.0, Game.rocket)
	_sail.visible = Game.sail >= 0.0 and not menu_open()
	_sail_name.visible = _sail.visible
	if _sail.visible:
		_sail.value = Game.sail
		_sail_name.text = "Voile : %d %%" % ceili(Game.sail * 100.0)
		_sail_fill.bg_color = Color("e2483d").lerp(Color("4fc77a"), clampf(Game.sail * 1.4 - 0.2, 0.0, 1.0))
	_quake = move_toward(_quake, 0.0, 2.2 * dt)
	offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 14.0 * _quake if _quake > 0.0 else Vector2.ZERO


## Chat, inventaire et cases de la barre. Les joueurs à pied et à ski s'en servent.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("mute") and not event.is_echo() and (_mute_row.is_visible_in_tree() or not (menu_open() or Game.ui_open)):
		_mute.button_pressed = not Net.voice.is_mute()
		if not menu_open():
			Game.say("Micro coupé." if Net.voice.is_mute() else "Micro rétabli.")
		return
	if menu_open() or (event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION):
		return
	var key := event as InputEventKey
	var typing := key != null and key.pressed and not key.echo
	if map.opened:
		if event.is_action_pressed("map"):
			map.close()
		return
	if rummage.opened:
		if event.is_action_pressed("inventory"):
			rummage.close()
		for i in 9:
			if event.is_action_pressed("slot_%d" % (i + 1)):
				rummage.send_to(i)
		return
	if hotbar.opened:
		if event.is_action_pressed("inventory"):
			hotbar.close()
		elif event.is_action_pressed("swap"):
			hotbar.send_to(Game.OFFHAND)
		elif event.is_action_pressed("second_bag"):
			get_viewport().set_input_as_handled()
			hotbar.turn_page()
		for i in 9:
			if event.is_action_pressed("slot_%d" % (i + 1)):
				hotbar.send_to(i)
		return
	if Game.ui_open:
		return
	if event.is_action_pressed("chat"):
		_open_chat("")
	elif event.is_action_pressed("near_chat"):
		_open_chat("", true)
	elif typing and _is_slash(key):
		_open_chat("/")
	elif event.is_action_pressed("map"):
		map.open()
	elif not hotbar.usable():
		return
	elif event.is_action_pressed("inventory"):
		hotbar.open()
	elif event.is_action_pressed("swap"):
		Game.swap_slots(Game.selected, Game.OFFHAND)
	elif event.is_action_pressed("slot_before") or event.is_action_pressed("slot_after"):
		hotbar.select(Game.selected + (1 if event.is_action_pressed("slot_after") else -1))
	else:
		for i in 9:
			if event.is_action_pressed("slot_%d" % (i + 1)):
				hotbar.select(i)
		var wheel := event as InputEventMouseButton
		if wheel and wheel.pressed and wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var up := wheel.button_index == MOUSE_BUTTON_WHEEL_UP
			if hotbar.alone or not hotbar.player.wheel(up):
				hotbar.select(Game.selected + (-1 if up else 1))


## « / » selon la disposition du clavier, sur sa touche ou au pavé numérique.
## Sur un clavier français, la touche « : / » suffit, avec ou sans Maj.
func _is_slash(key: InputEventKey) -> bool:
	return key.unicode == 47 or key.keycode in [KEY_SLASH, KEY_KP_DIVIDE] or (key.physical_keycode == KEY_PERIOD and Controls.azerty())


## Différé : la lettre qui ouvre le chat ne doit pas s'y écrire.
func _open_chat(start: String, near := false) -> void:
	get_viewport().set_input_as_handled()
	chat.open.call_deferred(start, near)


# --- Commandes tactiles -------------------------------------------------

func _build_touch() -> void:
	add_child(_touch)
	_knob.draw.connect(func() -> void:
		TouchPad.plate(_knob, Rect2(Vector2.ONE * -55, Vector2.ONE * 110), float(_knob.get_meta("chosen", false)))
		_knob.draw_set_transform(Vector2.ZERO, PI / 4)
		_knob.draw_rect(Rect2(-11, -11, 22, 22), GlowButton.PALE, false, 2.0)
		_knob.draw_rect(Rect2(-4, -4, 8, 8), GlowButton.RED))
	_touch.add_child(_knob)
	for spec: Array in [["interact", "Agir", Vector2(-120, -120)], ["run", "Courir", Vector2(-250, -90)], ["crouch", "Accroupi", Vector2(-120, -250)], ["pause", "Pause", Vector2(-120, -420)], ["hit", "Taper", Vector2(-380, -110)], ["jump", "Sauter", Vector2(-380, -240)], ["dash", "Roulade", Vector2(-250, -220)], ["talk", "Parler", Vector2(-250, -350)],
			["swap", "Main", -2.5], ["players", "Joueurs", 2.5], ["view", "Vue", -1.5], ["chat", "Chat", -0.5], ["near_chat", "Proches", 3.5], ["map", "Carte", 4.5], ["lights", "Phares", -3.5], ["hood", "Capuche", -3.5], ["inventory", "Sac", 0.5], ["", "Écran", 1.5]]:
		# Un nombre au lieu d'une position : rangée en haut au milieu.
		var top: bool = spec[2] is float
		if spec[0] == "" and not (Game.on_web and Game.can_fullscreen): # Jamais dans l'application.
			continue
		var side := 84 if top else 110
		var button := TouchPad.create(spec[1], side)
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
		button.set_meta("corner", spec[2])
		_touch.add_child(button)
	get_viewport().size_changed.connect(_layout_touch)
	_layout_touch()
	_touch.visible = false


func _sledding() -> bool:
	var descent := get_tree().get_first_node_in_group("descent")
	return descent != null and descent.stage == descent.Stage.SLED


## En véhicule, ou avec une arme en main, des boutons changent de rôle et de nom.
func _name_touch(player: Player) -> void:
	var talk: TouchPad = _touch.get_children().filter(func(child: Node) -> bool: return child.get_meta("id", "") == "talk")[0]
	talk.visible = editor.opened or (Net.online and Game.mic == Voice.Mode.HOLD and not Game.muted)
	for child in _touch.get_children(): # Seulement quand ils servent : ils partagent une place.
		if child.get_meta("id", "") == "hood":
			child.visible = editor.opened or (player != null and player.vehicle == null and (player.figure as Hero).can_hood())
		elif child.get_meta("id", "") == "lights":
			child.visible = not editor.opened and ((player != null and player.vehicle != null and player.seat == 0) or _sledding())
	if not _touch.visible or editor.opened:
		return
	var names := {"run": "Fusée"} if Game.rocket >= 0.0 else {}
	if player and player.vehicle:
		names["crouch"] = "Quitter"
		if player.vehicle.armed() and player.seat == 0:
			names["hit"] = "Tirer"
		if player.vehicle.kind == Vehicle.WING:
			names["crouch"] = "Lâcher"
		elif player.vehicle.flies():
			names.merge({"jump": "Monter", "run": "Baisser"})
	elif player:
		if player.mode == Player.Mode.SIT and player.level.belted:
			names["crouch"] = "Se lancer"
		var gun: Array = {Game.SNIPER: ["Tirer", "Viser"], Game.LOTUS: ["Tirer", "Viser"], Game.GRAVITY: ["Orange", "Bleu"], Game.PORTALS: ["Orange", "Bleu"], Game.BALL: ["Lancer", "Agir"]}.get(player.holding(), [])
		if not gun.is_empty():
			names["hit"] = gun[0]
			if player.target == null:
				names["interact"] = gun[1]
		if player.mode == Player.Mode.SKI or not player.is_on_floor():
			names["dash"] = "Dash"
	for child in _touch.get_children():
		if child is TouchPad:
			(child as TouchPad).title = names.get(child.get_meta("id"), child.get_meta("title"))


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
		if child is TouchPad:
			(child as TouchPad).chosen = _id_of(child) == id
		else:
			child.set_meta("chosen", _id_of(child) == id)
			child.queue_redraw()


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


func _on_button(point: Vector2) -> bool:
	for child in _touch.get_children():
		if child is TouchScreenButton and Rect2(child.position, Vector2.ONE * _side_of(child) * child.scale.x).has_point(point):
			return true
	return false


func _input(event: InputEvent) -> void:
	var pressed := event as InputEventKey
	var escape := pressed != null and pressed.pressed and pressed.keycode == KEY_ESCAPE
	if event.is_pressed() and (event is InputEventKey or event is InputEventJoypadButton):
		GlowButton.by_key = true
	elif event is InputEventMouse:
		GlowButton.by_key = false
	if escape and Time.get_ticks_msec() < _deaf_until:
		get_viewport().set_input_as_handled()
		return
	_escaped = escape
	if escape:
		escaped_at = Time.get_ticks_msec()
	if escape and pressed.echo and closed_now():
		get_viewport().set_input_as_handled() # Toujours le même appui.
		return
	if (escape or ((hotbar.opened or rummage.opened or map.opened) and event.is_action_pressed("pause"))) and close_panels():
		get_viewport().set_input_as_handled()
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
