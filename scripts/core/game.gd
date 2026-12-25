extends Node
## État partagé et bus d'événements. Les niveaux et l'interface ne se
## connaissent pas : ils communiquent uniquement par ces signaux.

signal objective_changed(text: String)
signal message_shown(text: String)
signal prompt_changed(text: String)
signal inventory_changed
signal item_wanted(item: String) ## Pris dans l'inventaire créatif.
signal fullscreen_changed
signal hurt_taken(amount: float)
signal noise_made(position: Vector3, radius: float)

const MAX_CHANCES := 3
const SETTINGS := "user://settings.cfg"

## Tous les objets du jeu, proposés dans l'inventaire créatif.
const ITEMS: Array[String] = ["Pied-de-biche", "Fusible", "Clé du garage", "Clé du grenier", "Clé du coffre"]
const MAX_HEALTH := 100.0
const DANGER := 30.0 ## En dessous, l'écran et le cœur préviennent.
const REST := 10000 ## Millisecondes sans coup avant de récupérer.
const BAG_SIZE := 27 ## 9 cases de barre + 18 de sac.

## Une case vide contient "".
var slots: Array[String] = []
var selected := 0
## Les objets portés, dans l'ordre des cases (copie en lecture).
var items: Array[String]:
	get:
		return slots.filter(func(item: String) -> bool: return not item.is_empty())
var look: Array[int] = Look.DEFAULT.duplicate()
var view := 0 ## 0 première personne, 1 de dos, 2 de face.
var ui_open := false ## Chat ou inventaire ouvert : le personnage n'obéit plus.
var chances := MAX_CHANCES
var health := MAX_HEALTH
var _hurt_at := -REST
var fast := false ## Vrai dans les tests : aucun fondu ni attente.
var on_web := OS.has_feature("web")
## Commandes tactiles : téléphones, et navigateurs de téléphone (iPhone).
var touch := OS.has_feature("mobile")
var low_quality := OS.has_feature("mobile") or OS.has_feature("web") ## Moins de détails et d'ombres sur téléphone.
var can_fullscreen := not OS.has_feature("mobile") and not OS.has_feature("web")
var fullscreen := false
var pads := {} ## Boutons tactiles déplacés : nom -> [x, y, taille].
var joystick := Vector2.ZERO
var look_delta := Vector2.ZERO


func _ready() -> void:
	_gamepad("left", JOY_AXIS_LEFT_X, -1.0)
	_gamepad("right", JOY_AXIS_LEFT_X, 1.0)
	_gamepad("forward", JOY_AXIS_LEFT_Y, -1.0)
	_gamepad("back", JOY_AXIS_LEFT_Y, 1.0)
	_gamepad("run", -1, 0.0, JOY_BUTTON_LEFT_STICK)
	_gamepad("crouch", -1, 0.0, JOY_BUTTON_B)
	_gamepad("jump", -1, 0.0, JOY_BUTTON_RIGHT_SHOULDER)
	_gamepad("interact", -1, 0.0, JOY_BUTTON_A)
	_gamepad("lamp", -1, 0.0, JOY_BUTTON_Y)
	_gamepad("pause", -1, 0.0, JOY_BUTTON_START)
	_gamepad("hit", -1, 0.0, JOY_BUTTON_X)
	_gamepad("view", -1, 0.0, JOY_BUTTON_RIGHT_STICK)
	_gamepad("inventory", -1, 0.0, JOY_BUTTON_BACK)
	slots.resize(BAG_SIZE)
	if on_web:
		# Un PC à écran tactile a aussi une souris : on regarde l'usage principal.
		touch = _page("matchMedia('(pointer: coarse)').matches")
		can_fullscreen = _page("!!(document.fullscreenEnabled || document.webkitFullscreenEnabled)")
	Controls.apply()
	process_mode = Node.PROCESS_MODE_ALWAYS
	var settings := ConfigFile.new()
	if DisplayServer.get_name() != "headless" and settings.load(SETTINGS) == OK:
		Controls.load_from(settings)
		look = Look.clean(settings.get_value("joueur", "look", []))
		pads = TouchEditor.clean(settings.get_value("tactile", "boutons", {}))
		if can_fullscreen and not on_web and settings.get_value("display", "fullscreen", false):
			set_fullscreen(true)


func _page(question: String) -> bool:
	# En texte : le résultat ne dépend pas de la conversion des booléens.
	return str(JavaScriptBridge.eval("String(!!(%s))" % question, true)) == "true"


## iPhone : Safari refuse le plein écran aux pages, sauf depuis l'écran d'accueil.
func needs_install() -> bool:
	return on_web and not can_fullscreen and not _page("matchMedia('(display-mode: standalone)').matches || matchMedia('(display-mode: fullscreen)').matches || navigator.standalone === true")


## Dans un navigateur, Échap quitte le plein écran sans prévenir le jeu.
func _process(_dt: float) -> void:
	if on_web and can_fullscreen and Engine.get_process_frames() % 20 == 0:
		var now := _page("!!(document.fullscreenElement || document.webkitFullscreenElement)")
		if now != fullscreen:
			fullscreen = now
			fullscreen_changed.emit()


## F11 ou Alt+Entrée. Traité avant l'interface, pour qu'Entrée n'active rien.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not can_fullscreen:
		return
	if key.keycode == KEY_F11 or (key.alt_pressed and key.keycode in [KEY_ENTER, KEY_KP_ENTER]):
		get_viewport().set_input_as_handled()
		set_fullscreen(not fullscreen)


func set_fullscreen(on: bool) -> void:
	if on_web:
		# Toute la page, pas seulement le jeu : la saisie de texte reste visible.
		JavaScriptBridge.eval("""(function(on) {
			const root = document.documentElement;
			const quiet = (p) => { if (p && p.catch) p.catch(() => {}); return p; };
			if (!on) { quiet((document.exitFullscreen || document.webkitExitFullscreen).call(document)); return; }
			const asked = quiet((root.requestFullscreen || root.webkitRequestFullscreen).call(root));
			if (asked && asked.then && screen.orientation && screen.orientation.lock)
				asked.then(() => { quiet(screen.orientation.lock('landscape')); }, () => {});
		})(%s)""" % ("true" if on else "false"), true)
		return
	fullscreen = on
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	fullscreen_changed.emit()
	save_settings()


func save_settings() -> void:
	if fast:
		return
	var settings := ConfigFile.new()
	settings.set_value("display", "fullscreen", fullscreen and not on_web)
	settings.set_value("joueur", "look", look)
	settings.set_value("tactile", "boutons", pads)
	Controls.save_to(settings)
	settings.save(SETTINGS)


## Manette. Le clavier et la souris sont gérés par Controls.
func _gamepad(action: String, axis := -1, value := 0.0, button := -1) -> void:
	if not InputMap.has_action(action):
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
	if ui_open:
		return Vector2.ZERO
	return (Input.get_vector("left", "right", "forward", "back") + joystick).limit_length()


## Touche maintenue, sauf si on est en train d'écrire ou de ranger.
func held(action: String) -> bool:
	return not ui_open and Input.is_action_pressed(action)


func clear_items() -> void:
	slots.fill("")
	inventory_changed.emit()


func swap_slots(a: int, b: int) -> void:
	var item := slots[a]
	slots[a] = slots[b]
	slots[b] = item
	inventory_changed.emit()


func hurt(amount: float) -> void:
	health = maxf(0.0, health - amount)
	_hurt_at = Time.get_ticks_msec()
	hurt_taken.emit(amount)


## Au calme, la vie revient doucement.
func rest(dt: float) -> void:
	if health < MAX_HEALTH and Time.get_ticks_msec() - _hurt_at > REST:
		health = minf(MAX_HEALTH, health + 3.0 * dt)


func reset() -> void:
	slots.fill("")
	chances = MAX_CHANCES
	inventory_changed.emit()


func add_item(item: String) -> void:
	var free := slots.find("")
	if free < 0:
		return
	slots[free] = item
	inventory_changed.emit()


func use_item(item: String) -> bool:
	if not slots.has(item):
		return false
	slots[slots.find(item)] = ""
	inventory_changed.emit()
	return true


func objective(text: String) -> void:
	objective_changed.emit(text)


func say(text: String) -> void:
	message_shown.emit(text)


func noise(position: Vector3, radius: float) -> void:
	noise_made.emit(position, radius)
