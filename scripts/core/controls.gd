class_name Controls
extends RefCounted
## Touches du clavier et de la souris, personnalisables et enregistrées.
## Un code positif est une touche physique (indépendante de la disposition),
## un code négatif un bouton de souris. Le premier code est celui affiché ;
## les suivants (flèches) sont des secours.

const LABELS := {
	"forward": "Avancer / accélérer",
	"back": "Reculer / freiner",
	"left": "Gauche",
	"right": "Droite",
	"run": "Courir",
	"crouch": "S'accroupir",
	"interact": "Agir",
	"lamp": "Lampe",
	"pause": "Pause",
}
const DEFAULTS := {
	"forward": [KEY_W, KEY_UP],
	"back": [KEY_S, KEY_DOWN],
	"left": [KEY_A, KEY_LEFT],
	"right": [KEY_D, KEY_RIGHT],
	"run": [KEY_SHIFT],
	"crouch": [KEY_CTRL, KEY_C],
	"interact": [KEY_E],
	"lamp": [KEY_F],
	"pause": [KEY_ESCAPE],
}
const FRENCH := {
	KEY_SHIFT: "Maj", KEY_CTRL: "Ctrl", KEY_ALT: "Alt", KEY_ESCAPE: "Échap", KEY_SPACE: "Espace",
	KEY_ENTER: "Entrée", KEY_TAB: "Tab", KEY_BACKSPACE: "Retour arrière", KEY_CAPSLOCK: "Verr. Maj",
	KEY_UP: "Flèche haut", KEY_DOWN: "Flèche bas", KEY_LEFT: "Flèche gauche", KEY_RIGHT: "Flèche droite",
	-MOUSE_BUTTON_LEFT: "Clic gauche", -MOUSE_BUTTON_RIGHT: "Clic droit", -MOUSE_BUTTON_MIDDLE: "Clic molette",
	-MOUSE_BUTTON_WHEEL_UP: "Molette haut", -MOUSE_BUTTON_WHEEL_DOWN: "Molette bas",
}

static var keys: Dictionary = DEFAULTS.duplicate(true)


## Code d'une touche ou d'un bouton pressé, 0 si l'événement n'en est pas un.
static func code_of(event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		return key.physical_keycode if key.physical_keycode != 0 else key.keycode
	if event is InputEventMouseButton and event.pressed:
		return -(event as InputEventMouseButton).button_index
	return 0


static func name_of(action: String) -> String:
	var code: int = keys[action][0]
	if FRENCH.has(code):
		return FRENCH[code]
	if code < 0:
		return "Souris %d" % -code
	# Lettre réellement imprimée : physique W = Z sur un clavier AZERTY.
	var label := 0
	if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
		label = DisplayServer.keyboard_get_label_from_physical(code as Key)
	return OS.get_keycode_string((label if label != 0 else code) as Key)


## Attribue une touche. Si une autre action l'utilisait, elles s'échangent.
static func assign(action: String, code: int) -> void:
	var old: int = keys[action][0]
	for other: String in keys:
		var list: Array = keys[other]
		var at := list.find(code)
		if other == action or at < 0:
			continue
		if at == 0:
			list[0] = old
		else:
			list.remove_at(at)
	keys[action].erase(code)
	if keys[action].is_empty() or keys[action][0] != old:
		keys[action].push_front(code)
	else:
		keys[action][0] = code
	apply()


static func reset() -> void:
	keys = DEFAULTS.duplicate(true)
	apply()


static func apply() -> void:
	for action: String in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.25)
		Input.action_release(action)
		for event in InputMap.action_get_events(action):
			if event is InputEventKey or event is InputEventMouseButton:
				InputMap.action_erase_event(action, event)
		for code: int in keys[action]:
			if code > 0:
				var key := InputEventKey.new()
				key.physical_keycode = code as Key
				InputMap.action_add_event(action, key)
			else:
				var click := InputEventMouseButton.new()
				click.button_index = -code as MouseButton
				InputMap.action_add_event(action, click)


static func save_to(settings: ConfigFile) -> void:
	for action: String in keys:
		settings.set_value("controls", action, keys[action])


## Ignore tout ce qui n'a pas la forme attendue.
static func load_from(settings: ConfigFile) -> void:
	for action: String in DEFAULTS:
		var saved: Variant = settings.get_value("controls", action, null)
		if saved is Array and not saved.is_empty() and saved.all(func(code: Variant) -> bool: return code is int and code != 0):
			keys[action] = saved.duplicate()
	apply()
