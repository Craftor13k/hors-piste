extends Node
## État partagé et bus d'événements. Les niveaux et l'interface ne se
## connaissent pas : ils communiquent uniquement par ces signaux.

signal objective_changed(text: String)
signal message_shown(text: String)
signal prompt_changed(text: String)
signal inventory_changed
signal fullscreen_changed
signal noise_made(position: Vector3, radius: float)

const MAX_CHANCES := 3
const SETTINGS := "user://settings.cfg"

var items: Array[String] = []
var chances := MAX_CHANCES
var fast := false ## Vrai dans les tests : aucun fondu ni attente.
var on_web := OS.has_feature("web")
## Commandes tactiles : téléphones, et navigateurs de téléphone (iPhone).
var touch := OS.has_feature("mobile") or (OS.has_feature("web") and DisplayServer.is_touchscreen_available())
var low_quality := OS.has_feature("mobile") or OS.has_feature("web") ## Moins de détails et d'ombres sur téléphone.
var can_fullscreen := not OS.has_feature("mobile") and not OS.has_feature("web")
var fullscreen := false
var joystick := Vector2.ZERO
var look_delta := Vector2.ZERO


func _ready() -> void:
	_gamepad("left", JOY_AXIS_LEFT_X, -1.0)
	_gamepad("right", JOY_AXIS_LEFT_X, 1.0)
	_gamepad("forward", JOY_AXIS_LEFT_Y, -1.0)
	_gamepad("back", JOY_AXIS_LEFT_Y, 1.0)
	_gamepad("look_left", JOY_AXIS_RIGHT_X, -1.0)
	_gamepad("look_right", JOY_AXIS_RIGHT_X, 1.0)
	_gamepad("look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_gamepad("look_down", JOY_AXIS_RIGHT_Y, 1.0)
	_gamepad("run", -1, 0.0, JOY_BUTTON_LEFT_STICK)
	_gamepad("crouch", -1, 0.0, JOY_BUTTON_B)
	_gamepad("interact", -1, 0.0, JOY_BUTTON_A)
	_gamepad("lamp", -1, 0.0, JOY_BUTTON_Y)
	_gamepad("pause", -1, 0.0, JOY_BUTTON_START)
	Controls.apply()
	process_mode = Node.PROCESS_MODE_ALWAYS
	var settings := ConfigFile.new()
	if DisplayServer.get_name() != "headless" and settings.load(SETTINGS) == OK:
		Controls.load_from(settings)
		if can_fullscreen and settings.get_value("display", "fullscreen", false):
			set_fullscreen(true)


## F11 ou Alt+Entrée. Traité avant l'interface, pour qu'Entrée n'active rien.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not can_fullscreen:
		return
	if key.keycode == KEY_F11 or (key.alt_pressed and key.keycode in [KEY_ENTER, KEY_KP_ENTER]):
		get_viewport().set_input_as_handled()
		set_fullscreen(not fullscreen)


func set_fullscreen(on: bool) -> void:
	fullscreen = on
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	fullscreen_changed.emit()
	save_settings()


func save_settings() -> void:
	if fast:
		return
	var settings := ConfigFile.new()
	settings.set_value("display", "fullscreen", fullscreen)
	Controls.save_to(settings)
	settings.save(SETTINGS)


## Manette. Le clavier et la souris sont gérés par Controls.
func _gamepad(action: String, axis := -1, value := 0.0, button := -1) -> void:
	InputMap.add_action(action, 0.25)
	if axis >= 0:
		var motion := InputEventJoypadMotion.new()
		motion.axis = axis as JoyAxis
		motion.axis_value = value
		InputMap.action_add_event(action, motion)
	if button >= 0:
		var press := InputEventJoypadButton.new()
		press.button_index = button as JoyButton
		InputMap.action_add_event(action, press)


## x : gauche/droite, y : avant (-1) / arrière (+1).
func move_vector() -> Vector2:
	return (Input.get_vector("left", "right", "forward", "back") + joystick).limit_length()


## Stick droit : lent près du centre pour viser, rapide à fond.
func look_vector() -> Vector2:
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	return stick * stick.length()


func reset() -> void:
	items.clear()
	chances = MAX_CHANCES
	inventory_changed.emit()


func add_item(item: String) -> void:
	items.append(item)
	inventory_changed.emit()


func use_item(item: String) -> bool:
	if not items.has(item):
		return false
	items.erase(item)
	inventory_changed.emit()
	return true


func objective(text: String) -> void:
	objective_changed.emit(text)


func say(text: String) -> void:
	message_shown.emit(text)


func noise(position: Vector3, radius: float) -> void:
	noise_made.emit(position, radius)
