class_name ControlsPanel
extends VBoxContainer
## Écran « Contrôles » : cliquer sur une action, puis appuyer sur la touche.

var waiting := "" ## Action dont on attend la nouvelle touche.
var _buttons: Dictionary[String, Button] = {}
var _help := Label.new()
var _sliders: Dictionary[String, HSlider] = {}
var _grid: GridContainer
var _named: Button ## Mon pseudo au-dessus de ma tête.
var _mic: Button
var _details: Button
var _again: Button ## Relancer le jeu, pour changer de moteur de rendu.


## make_button : fabrique de boutons du menu (texte, taille).
func setup(make_button: Callable) -> void:
	add_theme_constant_override("separation", 10)
	_help.add_theme_font_size_override("font_size", 20)
	Fonts.glow(_help)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD
	_help.custom_minimum_size.x = 640
	add_child(_help)
	_details = make_button.call("", 17)
	_details.custom_minimum_size = Vector2(420, 40)
	_details.pressed.connect(func() -> void:
		Game.quality = ((Game.quality + 1) % 3) as Quality.Mode
		Quality.choose_renderer(Game.quality)
		Game.save_settings()
		_show_details())
	_again = make_button.call("Relancer pour finir l'Ultra", 17)
	_again.custom_minimum_size = Vector2(320, 40)
	_again.pressed.connect(func() -> void:
		OS.set_restart_on_exit(true, OS.get_cmdline_args())
		get_tree().quit())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.add_child(_details)
	row.add_child(_again)
	add_child(row)
	_slider("Sensibilité", "sensitivity", 0.1, 3.0, 0.05, func(value: float) -> String: return "%d %%" % roundi(value * 100))
	_slider("Champ de vision (FOV)", "fov", 50, 100, 1, func(value: float) -> String: return "%d°" % roundi(value))
	var percent := func(value: float) -> String: return "%d %%" % roundi(value * 100)
	_slider("Volume de la musique", "music", 0.0, 1.0, 0.05, percent)
	_slider("Volume des bruitages", "sfx", 0.0, 1.0, 0.05, percent)
	_slider("Volume des voix", "voices", 0.0, 1.0, 0.05, percent)
	_mic = make_button.call("", 17)
	_mic.custom_minimum_size = Vector2(420, 40)
	_mic.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_mic.pressed.connect(func() -> void:
		Game.mic = ((Game.mic + 1) % 3) as Voice.Mode
		Game.save_settings()
		_show_mic())
	add_child(_mic)
	_named = GlowButton.create("Voir mon pseudo en troisième personne", 17, GlowButton.Kind.SWITCH)
	_named.custom_minimum_size = Vector2(520, 40)
	_named.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_named.toggled.connect(func(on: bool) -> void:
		Game.own_name = on
		Game.save_settings())
	add_child(_named)
	var grid := GridContainer.new()
	_grid = grid
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 5)
	add_child(grid)
	for action: String in Controls.LABELS:
		var button: Button = make_button.call("", 17)
		button.custom_minimum_size = Vector2(300, 40)
		button.pressed.connect(func() -> void: _wait_for(action))
		grid.add_child(button)
		_buttons[action] = button
	var reset: Button = make_button.call("Réglages par défaut", 17)
	reset.custom_minimum_size = Vector2(300, 40)
	reset.pressed.connect(func() -> void:
		Controls.reset()
		Game.sensitivity = 1.0
		Game.fov = 75.0
		Game.music = 1.0
		Game.sfx = 1.0
		Game.voices = 1.0
		Game.mic = Voice.Mode.OPEN
		Game.save_settings()
		_wait_for(""))
	grid.add_child(reset)
	visibility_changed.connect(func() -> void: _wait_for(""))
	_wait_for("")


## Réglette liée à une valeur de Game, enregistrée quand on la lâche.
func _slider(title: String, property: String, low: float, high: float, step: float, show_value: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var name_label := _label(title, 370)
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.scrollable = false # La molette fait défiler le menu.
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.custom_minimum_size = Vector2(320, 40)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number := _label("", 90)
	row.add_child(number)
	slider.value_changed.connect(func(value: float) -> void:
		Game.set(property, value)
		number.text = show_value.call(value))
	slider.drag_ended.connect(func(_changed: bool) -> void: Game.save_settings())
	slider.focus_exited.connect(func() -> void: Game.save_settings())
	slider.value = Game.get(property)
	number.text = show_value.call(slider.value)
	_sliders[property] = slider


func _show_details() -> void:
	_details.text = "Détails :  " + Quality.NAMES[Game.quality]
	# Jamais pendant une partie à plusieurs : relancer la quitterait.
	_again.visible = Quality.needs_restart() and not Net.online


## Comment le micro s'ouvre ; un clic passe au réglage suivant.
func _show_mic() -> void:
	_mic.text = "Micro :  " + ["maintenir « Parler »", "ouvert dès que je parle", "coupé"][Game.mic] + ("  (muet)" if Game.muted else "")
	if Game.mic == Voice.Mode.HOLD and Controls.keys.talk.is_empty() and not Game.touch:
		_mic.text += "  (choisis sa touche)"


func _label(text: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	label.add_theme_font_size_override("font_size", 19)
	Fonts.glow(label)
	return label


func _wait_for(action: String) -> void:
	waiting = action
	# Sur téléphone, il n'y a pas de touches à choisir.
	_grid.visible = not Game.touch
	_show_mic()
	_show_details()
	_named.set_pressed_no_signal(Game.own_name)
	for property in _sliders:
		_sliders[property].value = Game.get(property)
	if Game.touch:
		_help.text = "Pour jouer en plein écran sur iPhone : bouton Partager de Safari, puis « Sur l'écran d'accueil ». Lance le jeu depuis cette icône." if Game.needs_install() else ""
		_help.visible = not _help.text.is_empty()
		return
	_help.visible = true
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
