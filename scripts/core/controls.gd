class_name Controls
extends RefCounted
## Touches du clavier et de la souris, personnalisables et enregistrées.
## Un code positif est une touche physique (indépendante de la disposition),
## un code négatif un bouton de souris. Le premier code est celui affiché ;
## les suivants (flèches, chiffres) sont des secours.

const LABELS := {
	"forward": "Avancer / accélérer",
	"back": "Reculer / freiner",
	"left": "Gauche",
	"right": "Droite",
	"run": "Courir",
	"jump": "Sauter / monter",
	"crouch": "S'accroupir",
	"dash": "Roulade / dash",
	"interact": "Agir",
	"zoom": "Zoom (maintenir)",
	"hit": "Taper",
	"view": "Changer de vue",
	"inventory": "Inventaire",
	"swap": "Échanger les mains",
	"lights": "Phares du véhicule",
	"hood": "Mettre / enlever la capuche",
	"second_bag": "Inventaire créatif / sac de conversion",
	"players": "Liste des joueurs",
	"map": "Carte",
	"chat": "Chat",
	"near_chat": "Chat de proximité",
	"talk": "Parler (maintenir)",
	"mute": "Couper / rétablir le micro",
	"pause": "Pause",
	"slot_1": "Case 1", "slot_2": "Case 2", "slot_3": "Case 3",
	"slot_4": "Case 4", "slot_5": "Case 5", "slot_6": "Case 6",
	"slot_7": "Case 7", "slot_8": "Case 8", "slot_9": "Case 9",
}
## Ajouté au code de Maj, Ctrl ou Alt pour désigner seulement la touche de droite.
const RIGHT_SIDE := 1 << 30
const VERSION := 8 ## Version des touches par défaut, voir _without_old().
static var DEFAULTS := _defaults()
const BASE := {
	"forward": [KEY_W, KEY_UP],
	"back": [KEY_S, KEY_DOWN],
	"left": [KEY_A, KEY_LEFT],
	"right": [KEY_D, KEY_RIGHT],
	"run": [KEY_X],
	"jump": [KEY_SPACE],
	"crouch": [KEY_SHIFT],
	"dash": [KEY_TAB],
	"interact": [-MOUSE_BUTTON_RIGHT],
	"zoom": [KEY_V],
	"pause": [KEY_ESCAPE],
	"hit": [-MOUSE_BUTTON_LEFT],
	"view": [KEY_APOSTROPHE],
	"inventory": [KEY_B],
	"swap": [KEY_Z],
	"lights": [KEY_MINUS, KEY_KP_SUBTRACT],
	"hood": [KEY_EQUAL], # Avec Maj, la touche de gauche donne « _ ».
	"second_bag": [KEY_TAB],
	"players": [KEY_P],
	"map": [KEY_QUOTELEFT], # La touche « ² », sous Échap.
	"chat": [KEY_T],
	"near_chat": [KEY_Y],
	"talk": [], # Le micro s'ouvre tout seul.
	"mute": [KEY_K],
	# KEY_SECTION est la touche « < », à côté de Maj gauche. KEY_Q porte un A en AZERTY.
	"slot_1": [-MOUSE_BUTTON_XBUTTON2],
	"slot_2": [KEY_SECTION],
	"slot_3": [KEY_E],
	"slot_4": [KEY_R],
	"slot_5": [KEY_F],
	"slot_6": [KEY_C],
	"slot_7": [KEY_G],
	"slot_8": [KEY_Q],
	"slot_9": [-MOUSE_BUTTON_XBUTTON1],
}
## Touches principales jusqu'à la version 0.6, quand elles ont changé. Pour
## s'accroupir, « Maj » compte aussi : on ne pouvait pas encore choisir laquelle.
const OLD := {
	"forward": [KEY_W],
	"run": [KEY_SHIFT],
	"crouch": [KEY_CTRL, KEY_SHIFT],
	"interact": [KEY_E],
	"view": [KEY_APOSTROPHE, KEY_4],
}
## Position des lettres d'un clavier AZERTY, pour les afficher dans un navigateur.
const AZERTY := {KEY_Q: KEY_A, KEY_A: KEY_Q, KEY_W: KEY_Z, KEY_Z: KEY_W, KEY_SEMICOLON: KEY_M, KEY_M: KEY_COMMA}
const FRENCH := {
	KEY_SHIFT: "Maj gauche", KEY_CTRL: "Ctrl", KEY_ALT: "Alt", KEY_ESCAPE: "Échap", KEY_SPACE: "Espace",
	KEY_ENTER: "Entrée", KEY_TAB: "Tab", KEY_BACKSPACE: "Retour arrière", KEY_CAPSLOCK: "Verr. Maj",
	KEY_UP: "Flèche haut", KEY_DOWN: "Flèche bas", KEY_LEFT: "Flèche gauche", KEY_RIGHT: "Flèche droite",
	-MOUSE_BUTTON_LEFT: "Clic gauche", -MOUSE_BUTTON_RIGHT: "Clic droit", -MOUSE_BUTTON_MIDDLE: "Clic molette",
	-MOUSE_BUTTON_WHEEL_UP: "Molette haut", -MOUSE_BUTTON_WHEEL_DOWN: "Molette bas",
	-MOUSE_BUTTON_XBUTTON1: "Souris 4", -MOUSE_BUTTON_XBUTTON2: "Souris 5",
	KEY_SHIFT | RIGHT_SIDE: "Maj droite", KEY_CTRL | RIGHT_SIDE: "Ctrl droite", KEY_ALT | RIGHT_SIDE: "Alt Gr",
	KEY_SECTION: "<", KEY_MINUS: "-", KEY_EQUAL: "=", KEY_KP_SUBTRACT: "Pavé -", KEY_QUOTELEFT: "²",
}

## Ne sert que dans l'inventaire : sa touche peut servir à autre chose dehors.
const INSIDE := ["second_bag"]

static var keys: Dictionary = DEFAULTS.duplicate(true)


static func azerty() -> bool:
	if OS.has_feature("web"):
		# En texte : un booléen de la page revient sous la forme d'un nombre.
		return str(JavaScriptBridge.eval("String(/^fr(-(FR|BE))?$/i.test(navigator.language))", true)) == "true"
	return DisplayServer.get_name() != "headless" and DisplayServer.keyboard_get_label_from_physical(KEY_Q) == KEY_A


## Les chiffres restent des secours pour les cases. Sur un clavier français, la
## touche « ' » est celle du 4, et « W » est à la place du Z anglais : on avance
## avec W, et la touche Z (le W anglais) échange les mains.
static func _defaults(french := azerty()) -> Dictionary:
	var all := BASE.duplicate(true)
	for i in range(1, 10):
		all["slot_%d" % i].append_array([KEY_0 + i, KEY_KP_0 + i])
	if french:
		all.view = [KEY_4]
		all.slot_4.erase(KEY_4)
		all.players = [KEY_7] # La touche « è ».
		all.slot_7.erase(KEY_7)
		all.lights = [KEY_6, KEY_KP_SUBTRACT] # La touche « - »…
		all.slot_6.erase(KEY_6)
		all.hood = [KEY_8] # … et la touche « _ ».
		all.slot_8.erase(KEY_8)
		all.forward = [KEY_Z, KEY_UP]
		all.swap = [KEY_W]
	return all


## Touches enregistrées par une ancienne version : celles que le joueur n'avait
## pas changées laissent la place aux nouvelles, et les secours d'alors aussi.
static func _without_old(action: String, saved: Array, version: int) -> Array:
	if version >= 2:
		# S'accroupir est passé de Maj droite à Maj gauche dans la 0.9.
		var moved: bool = action == "crouch" and version < 4 and saved[0] == KEY_SHIFT | RIGHT_SIDE
		# Dans la 0.10.1, échanger les mains est passé de H à Z.
		if moved or (action == "swap" and saved[0] == KEY_H):
			return []
		# Dans la 23, K coupe le micro (c'était M), et « Parler » n'a plus de touche.
		if (action == "mute" and saved[0] in [KEY_M, KEY_SEMICOLON]) or (action == "talk" and saved[0] == KEY_H):
			return []
		# Cette touche était un secours pour avancer sur un clavier français.
		if action == "forward" and KEY_W in DEFAULTS.swap:
			saved = saved.filter(func(code: int) -> bool: return code != KEY_W or code == saved[0])
		# Depuis la 0.10, « è » montre les joueurs : ce n'est plus un secours de la case 7.
		if action == "slot_7" and KEY_7 in DEFAULTS.players:
			return saved.filter(func(code: int) -> bool: return code != KEY_7 or code == saved[0])
		# Depuis la 24, « - » allume les phares et « _ » met la capuche.
		for change: Array in [["slot_6", KEY_6, "lights"], ["slot_8", KEY_8, "hood"]]:
			if action == change[0] and change[1] in DEFAULTS[change[2]]:
				return saved.filter(func(code: int) -> bool: return code != change[1] or code == saved[0])
		return saved
	var i := int(action.right(1)) if action.begins_with("slot_") else 0
	if saved[0] in ([KEY_0 + i, KEY_KP_0 + i] if i > 0 else OLD.get(action, [])):
		return []
	return saved.filter(func(code: int) -> bool: return code == saved[0] or code in DEFAULTS[action])


## Code d'une touche ou d'un bouton pressé, 0 si l'événement n'en est pas un.
static func code_of(event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		var code: int = key.physical_keycode if key.physical_keycode != 0 else key.keycode
		return code | RIGHT_SIDE if key.location == KEY_LOCATION_RIGHT and code in [KEY_SHIFT, KEY_CTRL, KEY_ALT] else code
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
		return {KEY_4: "'", KEY_6: "-", KEY_7: "è", KEY_8: "_"}.get(code, str(code - KEY_0)) if azerty() else str(code - KEY_0)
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



## Attribue une touche. Si une autre action l'utilisait, elles s'échangent.
static func assign(action: String, code: int) -> void:
	var old: int = keys[action][0] if not keys[action].is_empty() else 0
	for other: String in keys:
		var list: Array = keys[other]
		var at := list.find(code)
		if other == action or at < 0 or (other in INSIDE) != (action in INSIDE):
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
	var used := []
	for list: Array in keys.values():
		used.append_array(list)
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
				key.physical_keycode = (code & ~RIGHT_SIDE) as Key
				if code & RIGHT_SIDE:
					key.location = KEY_LOCATION_RIGHT
				elif used.has(code | RIGHT_SIDE):
					key.location = KEY_LOCATION_LEFT # Celle de droite sert à autre chose.
				InputMap.action_add_event(action, key)
			else:
				var click := InputEventMouseButton.new()
				click.button_index = -code as MouseButton
				InputMap.action_add_event(action, click)


static func save_to(settings: ConfigFile) -> void:
	settings.set_value("controls", "version", VERSION)
	for action: String in keys:
		settings.set_value("controls", action, keys[action])


## Ignore tout ce qui n'a pas la forme attendue.
static func load_from(settings: ConfigFile) -> void:
	var used: Array = []
	var fresh: Array[String] = []
	var version: int = settings.get_value("controls", "version", 1) if settings.get_value("controls", "version", 1) is int else 1
	for action: String in DEFAULTS:
		var saved: Variant = settings.get_value("controls", action, [])
		if saved is Array and not saved.is_empty() and saved.all(func(code: Variant) -> bool: return code is int and code != 0):
			keys[action] = saved.duplicate() if version >= VERSION else _without_old(action, saved, version).duplicate()
		else:
			keys[action] = []
		if keys[action].is_empty():
			fresh.append(action)
		if action not in INSIDE:
			used.append_array(keys[action])
	# Une action ajoutée par une mise à jour ne vole pas une touche déjà choisie.
	for action in fresh:
		keys[action] = DEFAULTS[action].filter(func(code: int) -> bool: return code not in used or action in INSIDE)
	if keys.crouch.is_empty() and KEY_SHIFT | RIGHT_SIDE not in used:
		keys.crouch = [KEY_SHIFT | RIGHT_SIDE] # Maj gauche sert déjà à autre chose.
	if keys.swap.is_empty() and KEY_H not in used:
		keys.swap = [KEY_H] # Z aussi.
	apply()
