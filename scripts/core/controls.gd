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
	"jump": "Sauter / monter en vol",
	"crouch": "S'accroupir / descendre en vol",
	"interact": "Agir",
	"lamp": "Lampe",
	"hit": "Taper",
	"view": "Changer de vue",
	"inventory": "Inventaire",
	"chat": "Chat",
	"pause": "Pause",
	"slot_1": "Case 1", "slot_2": "Case 2", "slot_3": "Case 3",
	"slot_4": "Case 4", "slot_5": "Case 5", "slot_6": "Case 6",
	"slot_7": "Case 7", "slot_8": "Case 8", "slot_9": "Case 9",
}
static var DEFAULTS := _defaults()
const BASE := {
	"forward": [KEY_W, KEY_UP],
	"back": [KEY_S, KEY_DOWN],
	"left": [KEY_A, KEY_LEFT],
	"right": [KEY_D, KEY_RIGHT],
	"run": [KEY_SHIFT],
	"jump": [KEY_SPACE],
	"crouch": [KEY_CTRL, KEY_C],
	"interact": [KEY_E],
	"lamp": [KEY_F],
	"pause": [KEY_ESCAPE],
	"hit": [-MOUSE_BUTTON_LEFT],
	"view": [KEY_APOSTROPHE],
	"inventory": [KEY_B],
	"chat": [KEY_T],
}
## Position des lettres d'un clavier AZERTY, pour les afficher dans un navigateur.
const AZERTY := {KEY_Q: KEY_A, KEY_A: KEY_Q, KEY_W: KEY_Z, KEY_Z: KEY_W, KEY_SEMICOLON: KEY_M, KEY_M: KEY_COMMA}
const FRENCH := {
	KEY_SHIFT: "Maj", KEY_CTRL: "Ctrl", KEY_ALT: "Alt", KEY_ESCAPE: "Échap", KEY_SPACE: "Espace",
	KEY_ENTER: "Entrée", KEY_TAB: "Tab", KEY_BACKSPACE: "Retour arrière", KEY_CAPSLOCK: "Verr. Maj",
	KEY_UP: "Flèche haut", KEY_DOWN: "Flèche bas", KEY_LEFT: "Flèche gauche", KEY_RIGHT: "Flèche droite",
	-MOUSE_BUTTON_LEFT: "Clic gauche", -MOUSE_BUTTON_RIGHT: "Clic droit", -MOUSE_BUTTON_MIDDLE: "Clic molette",
	-MOUSE_BUTTON_WHEEL_UP: "Molette haut", -MOUSE_BUTTON_WHEEL_DOWN: "Molette bas",
}

static var keys: Dictionary = DEFAULTS.duplicate(true)


static func azerty() -> bool:
	if OS.has_feature("web"):
		# En texte : un booléen de la page revient sous la forme d'un nombre.
		return str(JavaScriptBridge.eval("String(/^fr(-(FR|BE))?$/i.test(navigator.language))", true)) == "true"
	return DisplayServer.get_name() != "headless" and DisplayServer.keyboard_get_label_from_physical(KEY_Q) == KEY_A


## La touche « ' » est celle du 4 sur un clavier français : la case 4 passe
## alors sur le pavé numérique (ou à la molette).
static func _defaults() -> Dictionary:
	var all := BASE.duplicate(true)
	for i in range(1, 10):
		all["slot_%d" % i] = [KEY_0 + i, KEY_KP_0 + i]
	if azerty():
		all.view = [KEY_4]
		all.slot_4 = [KEY_KP_4]
	return all


## Code d'une touche ou d'un bouton pressé, 0 si l'événement n'en est pas un.
static func code_of(event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		return key.physical_keycode if key.physical_keycode != 0 else key.keycode
	if event is InputEventMouseButton and event.pressed:
		return -(event as InputEventMouseButton).button_index
	return 0


static func name_of(action: String) -> String:
	if keys[action].is_empty():
		return "aucune"
	var code: int = keys[action][0]
	if code >= KEY_KP_0 and code <= KEY_KP_9:
		return "Pavé %d" % (code - KEY_KP_0)
	if code >= KEY_0 and code <= KEY_9:
		return "'" if code == KEY_4 and azerty() else str(code - KEY_0)
	if FRENCH.has(code):
		return FRENCH[code]
	if code < 0:
		return "Souris %d" % -code
	# Lettre réellement imprimée : physique W = Z sur un clavier AZERTY.
	var label := 0
	if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
		label = DisplayServer.keyboard_get_label_from_physical(code as Key)
	elif OS.has_feature("web") and azerty():
		label = AZERTY.get(code, 0)
	return OS.get_keycode_string((label if label != 0 else code) as Key)


## Version courte, pour les cases de la barre.
static func short_name(action: String) -> String:
	var text := name_of(action)
	return "" if text == "aucune" else text.replace("Pavé ", "P").left(6)


## Attribue une touche. Si une autre action l'utilisait, elles s'échangent.
static func assign(action: String, code: int) -> void:
	var old: int = keys[action][0] if not keys[action].is_empty() else 0
	for other: String in keys:
		var list: Array = keys[other]
		var at := list.find(code)
		if other == action or at < 0:
			continue
		if at == 0 and old != 0:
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
	var used: Array = []
	var fresh: Array[String] = []
	for action: String in DEFAULTS:
		var saved: Variant = settings.get_value("controls", action, [])
		if saved is Array and not saved.is_empty() and saved.all(func(code: Variant) -> bool: return code is int and code != 0):
			keys[action] = saved.duplicate()
			used.append_array(saved)
		else:
			fresh.append(action)
	# Une action ajoutée par une mise à jour ne vole pas une touche déjà choisie.
	for action in fresh:
		keys[action] = DEFAULTS[action].filter(func(code: int) -> bool: return code not in used)
	apply()
