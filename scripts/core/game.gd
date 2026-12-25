extends Node
## État partagé et bus d'événements. Les niveaux et l'interface ne se
## connaissent pas : ils communiquent uniquement par ces signaux.

signal objective_changed(text: String)
signal message_shown(text: String)
signal prompt_changed(text: String)
signal inventory_changed
signal noise_made(position: Vector3, radius: float)

const MAX_CHANCES := 3

var items: Array[String] = []
var chances := MAX_CHANCES
var fast := false ## Vrai dans les tests : aucun fondu ni attente.
var low_quality := OS.has_feature("mobile") ## Moins de détails et d'ombres sur téléphone.
var joystick := Vector2.ZERO
var look_delta := Vector2.ZERO


func _ready() -> void:
	_action("left", [KEY_A, KEY_LEFT], JOY_AXIS_LEFT_X, -1.0)
	_action("right", [KEY_D, KEY_RIGHT], JOY_AXIS_LEFT_X, 1.0)
	_action("forward", [KEY_W, KEY_UP], JOY_AXIS_LEFT_Y, -1.0)
	_action("back", [KEY_S, KEY_DOWN], JOY_AXIS_LEFT_Y, 1.0)
	_action("run", [KEY_SHIFT], -1, 0.0, JOY_BUTTON_LEFT_STICK)
	_action("crouch", [KEY_CTRL, KEY_C], -1, 0.0, JOY_BUTTON_B)
	_action("interact", [KEY_E], -1, 0.0, JOY_BUTTON_A)
	_action("lamp", [KEY_F], -1, 0.0, JOY_BUTTON_Y)
	_action("pause", [KEY_ESCAPE], -1, 0.0, JOY_BUTTON_START)


## Touches physiques : ZQSD sur un clavier AZERTY, WASD sur un QWERTY.
func _action(action: String, keys: Array, axis := -1, value := 0.0, button := -1) -> void:
	InputMap.add_action(action, 0.25)
	for key: Key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)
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
