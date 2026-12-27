extends Node
## État partagé et bus d'événements. Les niveaux et l'interface ne se
## connaissent pas : ils communiquent uniquement par ces signaux.

signal objective_changed(text: String)
signal message_shown(text: String)
signal prompt_changed(text: String)
signal inventory_changed
signal item_wanted(item: String) ## Pris dans l'inventaire créatif.
signal item_thrown(slot: int) ## Jeté hors de l'inventaire.
signal fullscreen_changed
signal styled ## Le style cartoon, la couleur des boutons ou mon pseudo ont changé.
signal hurt_taken(amount: float)
signal noise_made(position: Vector3, radius: float)

const MAX_CHANCES := 3
const MUSIC := &"Musique" ## Pistes du son, voir _set_bus().
const JOLT := 400.0 ## Au-delà, en un seul mouvement de souris, c'est un à-coup du navigateur.
const STUCK := 250 ## Un gel plus long, en ms, a accumulé des mouvements.
const LOUDEST := 0.3 ## Force réelle de la musique quand son réglage est à 100 %.
const SFX := &"Bruitages"
const SETTINGS := "user://settings.cfg"

## Tous les objets du jeu, proposés dans l'inventaire créatif.
const ITEMS: Array[String] = ["Pied-de-biche", "Fusible", "Clé du garage", "Clé du grenier", "Clé du coffre", CAPE, PORTALS, GRAVITY, SNIPER, LOTUS,
	"Casque", "Plastron", "Pantalon", "Bottes", SKIS, JAR, LIT_JAR, BALL,
	"Moto", "Vélo", "Ancienne Porsche", "Ferrari 458 Italia", "Ferrari F40", "Lamborghini Huracan", "Porsche 911", "Vieille Porsche", "Voiture de police", "Car", "Cheval", "Renne", "Traîneau", "Bateau", "Dauphin", "Sous-marin", "Avion", "Hélicoptère", "Tank", "Jetski", "Motoneige", "Kit neige",
	"Marteau", "Pince coupante", "Tournevis", "Clé principale", "Pile", "Bidon d'essence", "Bougie", "Batterie", "Clé à molette", "Clé de voiture",
	"Manivelle", "Engrenage", "Carotte", "Boule de Noël", GLIDER, TORN,
	"Cuillère", "Oreiller", "Linge", "Perruque", COP, "Corde", "Clé du cachot", "Clé du toit", "Clé des cellules", "Clé du directeur", GIFT]
## À poser par terre, eux aussi introuvables sur la carte.
const VEHICLES: Array[String] = ["Moto", "Vélo", "Ancienne Porsche", "Ferrari 458 Italia", "Ferrari F40", "Lamborghini Huracan", "Porsche 911", "Vieille Porsche", "Voiture de police", "Car", "Cheval", "Renne", "Traîneau", "Bateau", "Dauphin", "Sous-marin", "Avion", "Hélicoptère", "Tank", "Jetski", "Motoneige"]
const TILT_REST := 0.07 ## Radians d'inclinaison du téléphone sans effet.
const TILT_FULL := 0.5 ## Inclinaison qui braque à fond.
## N'existent que dans l'inventaire créatif : aucune phase ne les pose sur la carte.
const CAPE := "Cape d'invisibilité"
const PORTALS := "Pistolet à portails"
const GRAVITY := "Gravity gun"
const SNIPER := "Sniper" ## Se trouve aussi dans la station et dans le chalet.
const LOTUS := "Sniper Lotus" ## Le même, sculpté comme un dragon.
const SNIPERS: Array[String] = [SNIPER, LOTUS]
const SKIS := "Skis" ## Se portent à la place des bottes.
const JAR := "Bocal"
const LIT_JAR := "Bocal de lucioles"
const BALL := "Ball" ## Lancée, elle s'ouvre. Voir scripts/player/ball.gd.
const COP := "Tenue de policier" ## Se porte à la place du pantalon : on nous prend pour un gardien.
const GIFT := "Cadeau" ## Pris dans la hotte du Père Noël, à poser sous un sapin.
const GLIDER := "Deltaplane" ## Se porte à la place du plastron.
const TORN := "Deltaplane déchiré"
const MAX_HEALTH := 100.0
const DANGER := 30.0 ## En dessous, l'écran et le cœur préviennent.
const REST := 10000 ## Millisecondes sans coup avant de récupérer.
const BAG_SIZE := 36 ## 9 cases de barre + 27 de sac.
const GEAR := 36 ## Puis quatre cases d'armure, de la tête aux pieds…
const OFFHAND := 40 ## … la seconde main…
const CURSOR := 41 ## … et ce qui est au bout de la souris, inventaire ouvert.
const STACK := 16 ## Exemplaires d'un même objet dans une case.
const ARMOR: Array[String] = ["Casque", "Plastron", "Pantalon", "Bottes"]
const GUARD := 0.1 ## Part des dégâts arrêtée par chaque pièce d'armure.

## Une case vide contient "".
var slots: Array[String] = []
var counts: Array[int] = [] ## Combien il y en a dans chaque case, voir count_in().
var selected := 0
## Les objets portés, dans l'ordre des cases, un par exemplaire (copie en lecture).
var items: Array[String]:
	get:
		var all: Array[String] = []
		for slot in slots.size():
			for i in count_in(slot):
				all.append(slots[slot])
		return all
var look: Array[int] = Look.DEFAULT.duplicate()
var view := 0 ## 0 première personne, 1 de dos, 2 de face.
## Navigateur : il n'a pas encore rendu la souris, mais elle tourne déjà la vue.
var mouse_free := false
var ui_open := false ## Chat ou inventaire ouvert : le personnage n'obéit plus.
var explained: Array[String] = [] ## Objets dont le mode d'emploi a déjà été dit.
var chances := MAX_CHANCES
var back_in := -1.0 ## À terre : secondes avant de revenir seul, négatif si ce n'est pas prévu.
var health := MAX_HEALTH
var _hurt_at := -REST
var fast := false ## Vrai dans les tests : aucun fondu ni attente.
var on_web := OS.has_feature("web")
## Commandes tactiles : téléphones, et navigateurs de téléphone (iPhone).
var touch := OS.has_feature("mobile")
var quality := Quality.Mode.MEDIUM: ## Mode de détails, voir Quality.
	set(value):
		quality = value
		low_quality = value == Quality.Mode.LOW or (value == Quality.Mode.MEDIUM and Quality.weak_device())
		if is_inside_tree():
			Quality.apply(get_tree())
## Paliers de lumière, traits de crayon et contours à l'encre, ou lumière douce.
var cartoon := true:
	set(value):
		cartoon = value
		LowPoly.refresh()
		styled.emit()
## La couleur de tous les boutons.
var accent := GlowButton.FIRST:
	set(value):
		accent = Color(value, 1.0)
		GlowButton.RED = accent
		Fonts.tint()
		styled.emit()
var hooded := false ## Ma capuche est relevée.
var own_name := false: ## Mon pseudo au-dessus de ma tête, à la troisième personne.
	set(value):
		own_name = value
		styled.emit()
var low_quality := Quality.weak_device() ## Moins de détails et d'ombres : dépend du mode et de l'appareil.
var can_fullscreen := not OS.has_feature("mobile") and not OS.has_feature("web")
var fullscreen := false
var pads := {} ## Boutons tactiles déplacés : nom -> [x, y, taille].
var joystick := Vector2.ZERO
var look_delta := Vector2.ZERO
var sensitivity := 1.0 ## Souris, toucher et manette.
var fov := 75.0
## Volumes, de 0 à 1, chacun sur sa piste.
var music := 1.0:
	set(value):
		music = value
		_set_bus(MUSIC, value * LOUDEST)
var sfx := 1.0:
	set(value):
		sfx = value
		_set_bus(SFX, value)
var voices := 1.0 ## Volume de la voix des autres.
var mic := Voice.Mode.OPEN
var muted := false ## Micro coupé d'une touche ou depuis la pause, quel que soit son mode.
var last_rumble := 0.0
var rocket := -1.0 ## Réserve de la fusée du deltaplane, -1 ailleurs.
var sail := -1.0 ## État de sa voile, -1 ailleurs.
var _listening := false ## La page suit l'inclinaison du téléphone.
var tilting := false ## En véhicule : le téléphone sert de volant.
var sensor := Vector3.ZERO ## Direction du bas, dans le repère de l'écran.
var _pad := -1 ## Manette en cours d'utilisation, -1 si on joue autrement.


func _ready() -> void:
	for bus: StringName in [MUSIC, SFX]:
		_set_bus(bus, LOUDEST if bus == MUSIC else 1.0)
	Fonts.apply()
	_gamepad("left", JOY_AXIS_LEFT_X, -1.0)
	_gamepad("right", JOY_AXIS_LEFT_X, 1.0)
	_gamepad("forward", JOY_AXIS_LEFT_Y, -1.0)
	_gamepad("back", JOY_AXIS_LEFT_Y, 1.0)
	_gamepad("look_left", JOY_AXIS_RIGHT_X, -1.0)
	_gamepad("look_right", JOY_AXIS_RIGHT_X, 1.0)
	_gamepad("look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_gamepad("look_down", JOY_AXIS_RIGHT_Y, 1.0)
	_gamepad("slot_before", -1, 0.0, JOY_BUTTON_DPAD_LEFT)
	_gamepad("slot_after", -1, 0.0, JOY_BUTTON_DPAD_RIGHT)
	_gamepad("run", -1, 0.0, JOY_BUTTON_LEFT_STICK)
	_gamepad("crouch", -1, 0.0, JOY_BUTTON_B)
	_gamepad("dash", -1, 0.0, JOY_BUTTON_Y)
	_gamepad("jump", -1, 0.0, JOY_BUTTON_RIGHT_SHOULDER)
	_gamepad("interact", -1, 0.0, JOY_BUTTON_A)
	_gamepad("zoom", -1, 0.0, JOY_BUTTON_LEFT_SHOULDER)
	_gamepad("pause", -1, 0.0, JOY_BUTTON_START)
	_gamepad("hit", -1, 0.0, JOY_BUTTON_X)
	_gamepad("view", -1, 0.0, JOY_BUTTON_RIGHT_STICK)
	_gamepad("inventory", -1, 0.0, JOY_BUTTON_BACK)
	slots.resize(CURSOR + 1)
	counts.resize(CURSOR + 1)
	if on_web:
		# Un PC à écran tactile a aussi une souris : on regarde l'usage principal.
		touch = _page("matchMedia('(pointer: coarse)').matches")
		can_fullscreen = _page("!!(document.fullscreenEnabled || document.webkitFullscreenEnabled)")
		# Les boutons 4 et 5 de la souris choisissent une case : ils ne doivent pas
		# faire reculer le navigateur, ni le clic droit ouvrir son menu.
		# Pas « pointerdown » : l'annuler supprimerait aussi le clic lui-même.
		JavaScriptBridge.eval("""for (const type of ['mousedown', 'mouseup', 'auxclick'])
			addEventListener(type, (e) => { if (e.button >= 3) e.preventDefault(); }, true);
			addEventListener('contextmenu', (e) => { if (e.target.tagName !== 'INPUT') e.preventDefault(); });""", true)
	Controls.apply()
	process_mode = Node.PROCESS_MODE_ALWAYS
	var settings := ConfigFile.new()
	if DisplayServer.get_name() != "headless" and settings.load(SETTINGS) == OK:
		Controls.load_from(settings)
		sensitivity = _number(settings.get_value("commandes", "sensibilité", 1.0), 0.1, 3.0, 1.0)
		fov = _number(settings.get_value("commandes", "fov", 75.0), 50.0, 100.0, 75.0)
		music = _number(settings.get_value("son", "volume_musique", minf(1.0, _number(settings.get_value("son", "musique", 1.0), 0.0, 1.0, 1.0) / LOUDEST)), 0.0, 1.0, 1.0)
		sfx = _number(settings.get_value("son", "bruitages", 1.0), 0.0, 1.0, 1.0)
		voices = _number(settings.get_value("son", "voix", 1.0), 0.0, 1.0, 1.0)
		muted = settings.get_value("son", "muet", false) == true
		mic = Voice.chosen(settings)
		quality = int(_number(settings.get_value("affichage", "détails", Quality.Mode.MEDIUM), 0.0, 2.0, 1.0)) as Quality.Mode
		look = Look.clean(settings.get_value("joueur", "look", []))
		look[Look.PAINT] = Paints.restore(look[Look.PAINT])
		own_name = settings.get_value("joueur", "pseudo", false) == true
		cartoon = settings.get_value("affichage", "cartoon", true) == true
		var shade: Variant = settings.get_value("affichage", "boutons", GlowButton.FIRST)
		if shade is Color:
			accent = shade
		pads = TouchEditor.clean(settings.get_value("tactile", "boutons", {}))
		if can_fullscreen and not on_web and settings.get_value("display", "fullscreen", false):
			set_fullscreen(true)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--details="): # Pour comparer les modes, sans toucher aux réglages.
			quality = clampi(int(arg.trim_prefix("--details=")), 0, 2) as Quality.Mode
	Quality.apply(get_tree())


## Règle le volume d'une piste, qu'on crée au besoin.
func _set_bus(bus: StringName, volume: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		i = AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, bus)
	AudioServer.set_bus_volume_linear(i, volume)
	AudioServer.set_bus_mute(i, volume <= 0.0)


func _number(value: Variant, low: float, high: float, other: float) -> float:
	return clampf(value, low, high) if (value is float or value is int) and is_finite(value) else other


## La souris tourne la vue et tape : elle ne sert pas à un menu.
func aiming() -> bool:
	return mouse_free or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _page(question: String) -> bool:
	# En texte : le résultat ne dépend pas de la conversion des booléens.
	return str(JavaScriptBridge.eval("String(!!(%s))" % question, true)) == "true"


## Un téléphone ou une tablette, sur le site : là seulement, un bouton met en plein écran.
func wants_full_button() -> bool:
	return on_web and touch and can_fullscreen


## iPhone : Safari refuse le plein écran aux pages, sauf depuis l'écran d'accueil.
func needs_install() -> bool:
	return on_web and not can_fullscreen and not _page("matchMedia('(display-mode: standalone)').matches || matchMedia('(display-mode: fullscreen)').matches || navigator.standalone === true")


## Dans un navigateur, Échap quitte le plein écran sans prévenir le jeu.
func _process(_dt: float) -> void:
	if tilting and touch:
		_read_tilt()
	if on_web and can_fullscreen and Engine.get_process_frames() % 20 == 0:
		var now := _page("!!(document.fullscreenElement || document.webkitFullscreenElement)")
		if now != fullscreen:
			fullscreen = now
			fullscreen_changed.emit()


## F11 ou Alt+Entrée. Traité avant l'interface, pour qu'Entrée n'active rien.
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		_pad = event.device
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch:
		_pad = -1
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
	settings.set_value("affichage", "détails", quality)
	settings.set_value("affichage", "cartoon", cartoon)
	settings.set_value("affichage", "boutons", accent)
	settings.set_value("joueur", "look", look)
	settings.set_value("joueur", "pseudo", own_name)
	settings.set_value("tactile", "boutons", pads)
	settings.set_value("commandes", "sensibilité", sensitivity)
	settings.set_value("commandes", "fov", fov)
	settings.set_value("son", "volume_musique", music)
	settings.set_value("son", "bruitages", sfx)
	settings.set_value("son", "voix", voices)
	settings.set_value("son", "micro", mic)
	settings.set_value("son", "muet", muted)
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


## Appelé en montant dans un véhicule et en descendant.
func start_tilt(on: bool) -> void:
	tilting = on
	if not on:
		sensor = Vector3.ZERO


## Dans un navigateur, l'iPhone demande la permission de lire l'inclinaison, et
## seulement pendant un appui.
func _listen_tilt() -> void:
	JavaScriptBridge.eval("""(function() {
			if (window.hpTilt || typeof DeviceMotionEvent === 'undefined') return;
			window.hpTilt = '';
			const listen = () => addEventListener('devicemotion', (e) => {
				const a = e.accelerationIncludingGravity;
				if (!a || a.x === null) return;
				const turn = (screen.orientation && screen.orientation.angle !== undefined) ? screen.orientation.angle : (window.orientation || 0);
				const t = ((turn % 360) + 360) % 360;
				const x = t === 90 ? -a.y : t === 270 ? a.y : t === 180 ? -a.x : a.x;
				const y = t === 90 ? a.x : t === 270 ? -a.x : t === 180 ? -a.y : a.y;
				window.hpTilt = [-x, -y, -a.z].join(',');
			});
			listen();
		if (!DeviceMotionEvent.requestPermission) return;
			addEventListener('touchend', () => DeviceMotionEvent.requestPermission().then((r) => { if (r === 'granted') listen(); }).catch(() => {}), { once: true });
		})()""", true)


func _read_tilt() -> void:
	var down := Vector3.ZERO
	if on_web:
		if not _listening:
			_listening = true
			_listen_tilt()
		var parts := str(JavaScriptBridge.eval("window.hpTilt || ''", true)).split_floats(",")
		if parts.size() == 3:
			down = Vector3(parts[0], parts[1], parts[2])
	else:
		down = Input.get_gravity()
		if down.length() < 1.0:
			down = Input.get_accelerometer()
	if down.length() > 1.0:
		sensor = sensor.lerp(down, 0.35) if sensor.length() > 1.0 else down


## Braquage, de -1 à 1, pour cette direction du bas. Tous les téléphones ne
## comptent pas dans le même sens : l'écran est face au joueur, cela le révèle.
static func roll(down: Vector3) -> float:
	if down.length() < 1.0:
		return 0.0
	var way := down.normalized()
	if way.y + way.z > 0.0:
		way = -way
	var angle := asin(clampf(way.x, -1.0, 1.0))
	return signf(angle) * clampf((absf(angle) - TILT_REST) / (TILT_FULL - TILT_REST), 0.0, 1.0)


## Volant des véhicules : l'inclinaison du téléphone, sinon les touches, le
## stick ou le joystick (téléphone sans capteur, ou permission refusée).
func steer() -> float:
	if ui_open:
		return 0.0
	return roll(sensor) if touch and sensor.length() > 1.0 else move_vector().x


## Mouvement de souris, en radians. Un navigateur en envoie parfois un énorme d'un coup,
## ou rend d'un bloc tous ceux d'un gel : la vue sauterait. stepped : dernier pas de jeu, en ms.
func glance(move: Vector2, stepped: int) -> Vector2:
	if on_web and (move.length() > JOLT or Time.get_ticks_msec() - stepped > STUCK):
		return Vector2.ZERO
	return move * 0.0022 * sensitivity


## Stick droit de la manette, en radians par seconde. Doux près du centre.
func stick_look() -> Vector2:
	if ui_open:
		return Vector2.ZERO
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.15)
	return stick * stick.length() * Vector2(3.4, 2.4) * sensitivity


## Fait vibrer la manette utilisée ou le téléphone, s'ils le permettent.
func rumble(strength: float, seconds: float) -> void:
	last_rumble = strength
	if _pad >= 0:
		Input.start_joy_vibration(_pad, strength * 0.7, strength, seconds)
	elif touch:
		Input.vibrate_handheld(int(seconds * 1000), strength)


## Touche maintenue, sauf si on est en train d'écrire ou de ranger.
func held(action: String) -> bool:
	return not ui_open and Input.is_action_pressed(action)


func clear_items() -> void:
	slots.fill("")
	counts.fill(0)
	inventory_changed.emit()


## La place d'une pièce d'armure, 0 à 3, -1 pour un autre objet. La cape se met
## à la place du plastron, et les skis à celle des bottes.
static func piece_of(item: String) -> int:
	return {CAPE: 1, GLIDER: 1, TORN: 1, COP: 2, SKIS: 3}.get(item, ARMOR.find(item))


## Combien tiennent dans une case : ce qui se porte, les armes et les clés restent seuls.
static func most(item: String) -> int:
	return 1 if piece_of(item) >= 0 or item in Loot.GUNS or item.begins_with("Clé") else STACK


func count_in(slot: int) -> int:
	return 0 if slots[slot].is_empty() else maxi(1, counts[slot])


## Remplit une case, ou la vide avec 0. À annoncer ensuite par inventory_changed.
func fill(slot: int, item: String, many: int) -> void:
	slots[slot] = item if many > 0 else ""
	counts[slot] = many if not item.is_empty() else 0


func fits(item: String, slot: int) -> bool:
	return item.is_empty() or slot < GEAR or slot >= OFFHAND or piece_of(item) == slot - GEAR


## Enfile l'objet de cette case ; ce qui était porté prend sa place.
func equip(slot: int) -> bool:
	var piece := piece_of(slots[slot])
	if piece < 0 or slot == GEAR + piece:
		return false
	swap_slots(slot, GEAR + piece)
	return true


## Un objet qui se porte, pris là où il attendait : enfilé si la place est libre,
## sinon rangé dans le sac.
func pick_up(item: String) -> void:
	var piece := GEAR + piece_of(item)
	if piece >= GEAR and slots[piece].is_empty():
		fill(piece, item, 1)
		inventory_changed.emit()
	else:
		add_item(item)


## Ce que les autres voient : un bit par pièce d'armure. La cape n'en est pas une.
func worn() -> int:
	var mask := 0
	for i in 4:
		if slots[GEAR + i] == ARMOR[i]:
			mask |= 1 << i
	return mask


## Habillé en policier.
func disguised() -> bool:
	return slots[GEAR + 2] == COP


func has_room(item := "") -> bool:
	return slots.find("") in range(BAG_SIZE) or _pile(item) >= 0


## Une case du sac où cet objet peut encore s'empiler, -1 sinon.
func _pile(item: String, among: Array = range(BAG_SIZE)) -> int:
	if not item.is_empty() and most(item) > 1:
		for slot: int in among:
			if slots[slot] == item and count_in(slot) < STACK:
				return slot
	return -1


func swap_slots(a: int, b: int) -> void:
	if not fits(slots[a], b) or not fits(slots[b], a):
		return
	var item := slots[a]
	var many := count_in(a)
	fill(a, slots[b], count_in(b))
	fill(b, item, many)
	inventory_changed.emit()


## Pose tout ou partie d'une case sur une autre : s'empile, sinon échange les deux.
func pour(from: int, to: int, many := STACK) -> void:
	var item := slots[from]
	var some := mini(many, count_in(from))
	if from == to or some == 0 or not fits(item, to):
		return
	if slots[to].is_empty() or (slots[to] == item and most(item) > 1):
		some = mini(some, most(item) - count_in(to))
		if some > 0:
			fill(to, item, count_in(to) + some)
			fill(from, item, count_in(from) - some)
			inventory_changed.emit()
	elif some == count_in(from):
		swap_slots(from, to)


## Verse une case dans celles-ci : sur les piles commencées, puis dans la première vide.
func stow(from: int, among: Array) -> void:
	var item := slots[from]
	while count_in(from) > 0:
		var to := _pile(item, among.filter(func(slot: int) -> bool: return slot != from))
		if to < 0:
			break
		pour(from, to)
	for slot: int in among:
		if slots[slot].is_empty():
			pour(from, slot)
			return


## Maj + clic : enfile l'objet s'il se porte, sinon l'envoie dans la barre, sinon le plus
## en haut à gauche du sac.
func quick(slot: int) -> void:
	var piece := piece_of(slots[slot])
	if slots[slot].is_empty():
		return
	if slot < GEAR and piece >= 0 and slots[GEAR + piece] != slots[slot]:
		equip(slot)
	elif slot >= GEAR:
		stow(slot, range(9, GEAR) + range(9))
	elif slot < 9:
		stow(slot, range(9, GEAR))
	else:
		stow(slot, range(9))
		stow(slot, range(9, slot))


## L'inventaire se ferme : ce que tenait la souris revient dans le sac. Faux s'il est plein.
func let_go() -> bool:
	stow(CURSOR, range(9) + range(9, GEAR))
	return slots[CURSOR].is_empty()


func hurt(amount: float) -> void:
	health = maxf(0.0, health - amount)
	_hurt_at = Time.get_ticks_msec()
	hurt_taken.emit(amount)
	rumble(0.6, 0.2)


## Au calme, la vie revient doucement.
func rest(dt: float) -> void:
	if health < MAX_HEALTH and Time.get_ticks_msec() - _hurt_at > REST:
		health = minf(MAX_HEALTH, health + 3.0 * dt)


func add_item(item: String) -> void:
	if not has_room(item):
		return
	var slot := _pile(item)
	if slot < 0:
		slot = slots.find("")
	fill(slot, item, count_in(slot) + 1)
	inventory_changed.emit()


## Range un objet dans cette case si elle est libre et lui convient.
func put_item(item: String, slot: int) -> void:
	if slot in range(slots.size()) and (slots[slot].is_empty() or (slots[slot] == item and count_in(slot) < most(item))) and fits(item, slot):
		fill(slot, item, count_in(slot) + 1)
		inventory_changed.emit()
	else:
		add_item(item)


## Un objet que je porte en devient un autre, à la même place. Celui que j'ai en
## main d'abord.
func turn_into(item: String, other: String) -> void:
	for slot: int in [selected, OFFHAND, slots.find(item)]:
		if slot >= 0 and slots[slot] == item:
			if count_in(slot) > 1: # Un seul de la pile change.
				fill(slot, item, count_in(slot) - 1)
				add_item(other)
				return
			slots[slot] = other
			inventory_changed.emit()
			return


## Celui de cette case s'il y est, sinon celui que tient la souris, sinon le premier trouvé.
func use_item(item: String, slot := -1) -> bool:
	if not slots.has(item):
		return false
	if slot not in range(slots.size()) or slots[slot] != item:
		slot = CURSOR if slots[CURSOR] == item else slots.find(item)
	fill(slot, item, count_in(slot) - 1)
	inventory_changed.emit()
	return true


func objective(text: String) -> void:
	objective_changed.emit(text)


func say(text: String) -> void:
	message_shown.emit(text)


func noise(position: Vector3, radius: float) -> void:
	noise_made.emit(position, radius)
