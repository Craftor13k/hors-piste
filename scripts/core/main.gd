extends Node3D
## Chef d'orchestre : charge les phases et gère fondus, menu, salon et pause.
## Pour les développeurs :
##   godot --path . -- --phase=chalet   démarre sur une phase
##   godot --path . -- --code=123456   rejoint une partie en ligne
##   godot --path . -- --smoke          charge chaque phase puis quitte

const PHASES := {
	"ski": preload("res://scripts/world/resort.gd"),
	"locker": preload("res://scripts/world/locker_room.gd"),
	"night": preload("res://scripts/world/resort.gd"),
	"chalet": preload("res://scripts/world/chalet.gd"),
	"descent": preload("res://scripts/world/descent.gd"),
}

var hud := Hud.new()
var level: Level
var player: Player
var phase := ""
var busy := false
var _pending: Array = []
var _trip := 0 ## Numéro de transition : une transition annulée ne reprend pas.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hud)
	hud.play_pressed.connect(_on_play)
	hud.quit_pressed.connect(_on_quit)
	hud.host_pressed.connect(_on_host)
	hud.join_pressed.connect(_on_join)
	hud.leave_pressed.connect(_on_leave_lobby)
	hud.online_pressed.connect(_on_online)
	hud.code_entered.connect(_on_code)
	Net.travelling.connect(go)
	Net.lost.connect(_on_lost)
	Net.roster_changed.connect(_update_lobby)
	Net.hosts_changed.connect(func() -> void: hud.show_hosts(Net.hosts.keys()))
	for arg in OS.get_cmdline_user_args():
		if arg == "--smoke":
			_smoke()
			return
		if arg.begins_with("--phase=") and PHASES.has(arg.trim_prefix("--phase=")):
			hud.hide_menu()
			go(arg.trim_prefix("--phase="))
			return
	_title()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--code="):
			_on_code(arg.trim_prefix("--code="))


func _title() -> void:
	_menu("HORS-PISTE", "La dernière descente de la journée n'est pas celle que tu crois.", "Jouer seul")


## Vérifie que l'application exportée charge toutes ses phases (CI).
func _smoke() -> void:
	Game.fast = true
	for name: String in PHASES:
		go(name)
		for i in 30:
			await get_tree().physics_frame
		if phase != name or level == null:
			push_error("Phase non chargée : " + name)
			get_tree().quit(1)
			return
		print("smoke ok : ", name)
	get_tree().quit(0)


func _on_play() -> void:
	if phase != "menu":
		get_tree().paused = false
		hud.hide_menu(phase != "descent")
		return
	if busy:
		return
	if Net.online and not Net.is_host():
		hud.note("L'hôte doit lancer la partie.")
		return
	Net.travel("ski")


func _on_quit() -> void:
	get_tree().paused = false
	Net.leave()
	_cancel_trip()
	_title()


func _on_host() -> void:
	if Net.host():
		_update_lobby()
	else:
		hud.note("Impossible d'héberger : le port est déjà utilisé.")


func _on_online() -> void:
	if Net.host_online():
		hud.show_lobby("Création de la partie…", false)
	else:
		_no_relay()


func _on_code(code: String) -> void:
	if Net.join_online(code):
		hud.show_lobby("Connexion à la partie %s…" % Hud.spaced(code), false)
	else:
		_no_relay()


func _no_relay() -> void:
	hud.note("Le jeu en ligne n'est pas encore disponible." if Net.relay_url.is_empty() else "Connexion impossible.")


func _on_join(address: String) -> void:
	if address.is_empty():
		Net.leave()
		Net.search()
		hud.show_join()
	elif Net.join(address):
		hud.show_lobby("Connexion à %s…" % address, false)
	else:
		hud.note("Adresse invalide.")


func _on_leave_lobby() -> void:
	Net.leave()
	hud.show_home()


func _on_lost(reason: String) -> void:
	get_tree().paused = false
	_cancel_trip()
	_title()
	hud.note(reason)


func _update_lobby() -> void:
	if not Net.online or phase != "menu":
		return
	var text := "" if Net.room.is_empty() else "Code de la partie :   %s\n\n" % Hud.spaced(Net.room)
	for id in Net.peers():
		text += "•  %s%s\n" % [Net.title(id), "  (toi)" if id == Net.me() else ""]
	if Net.is_host() and not Net.room.is_empty():
		text += "\nDonne ce code aux autres joueurs."
	elif Net.is_host():
		text += "\nTon adresse : " + ("  ou  ".join(Net.addresses()) if not Net.addresses().is_empty() else "aucun réseau")
	else:
		text += "\nEn attente du lancement par l'hôte…"
	hud.show_lobby(text, Net.is_host())


func _menu(title: String, subtitle: String, button: String) -> void:
	_clear()
	phase = "menu"
	hud.show_menu(title, subtitle, button, title == "HORS-PISTE")
	Sfx.music("chill" if title == "HORS-PISTE" else "")
	level = Level.new()
	add_child(level)
	_menu_scene()


func _menu_scene() -> void:
	level.sky(Color("16244f"), Color("5a6ea8"), 0.55, Color("4a5c92"), 0.0016)
	var moon := level.sun(Color("9fc4ff"), 0.75, Vector3(-30, 205, 0))
	Scenery.night_sky(level, moon.basis.z)
	Scenery.mountains(level, Vector3(0, 0, -40), 300.0, 14, Color("46557c"))
	Scenery.clouds(level, Vector3(0, -30, -120), moon.basis.z, 8, false, Color("8ea3cc"))
	var hill := func(x: float, z: float) -> float: return sin(x * 0.35) * 0.35 + sin(z * 0.3) * 0.3 - absf(z + 4.0) * 0.05 + maxf(0.0, absf(x) - 14.0) * 0.12
	LowPoly.terrain(level, hill, Vector2(-60, -80), Vector2(60, 12), 3.0, func(_x: float, _z: float) -> Color: return Color("e6eef8"), false)
	var spots: Array[Transform3D] = []
	for i in 70:
		var p := Vector3((LowPoly.rand(i, 1) - 0.5) * 80, 0, -9.0 - 55.0 * LowPoly.rand(i, 2))
		if absf(p.x - 3.0) < 5.0 and p.z > -22.0:
			continue
		p.y = hill.call(p.x, p.z)
		spots.append(Transform3D(Basis(Vector3.UP, i).scaled(Vector3.ONE * (0.8 + 0.9 * LowPoly.rand(i, 3))), p))
	LowPoly.forest(level, spots)
	var lp := LowPoly.new()
	var glow := LowPoly.new()
	Scenery.campfire(lp.at(Vector3(4.6, hill.call(4.6, -4.5), -4.5)), glow.at(Vector3(4.6, hill.call(4.6, -4.5), -4.5)))
	Scenery.tent(lp.at(Vector3(8.0, hill.call(8.0, -8.0), -8.0), -0.7), Color("d8662c"))
	Scenery.log_pile(lp.at(Vector3(6.9, hill.call(6.9, -4.0), -4.0), 0.5))
	for i in 9:
		var p := Vector3(-7.0 + i * 2.1, 0, -2.0 - 6.0 * LowPoly.rand(i, 7))
		lp.at(Vector3(p.x, hill.call(p.x, p.z), p.z)).rock(0.3 + 0.5 * LowPoly.rand(i), Vector3.ZERO, Scenery.STONE, i)
	lp.node(level)
	glow.node(level, Vector3.ZERO, "glow")
	level.bulb(Vector3(4.6, 1.3, -4.3), Color("ff9a3c"), 3.2, 11)
	Fx.embers(level, Vector3(4.6, 0.7, -4.5))
	Fx.snowfall(level, 160)
	var hero := Figure.climber()
	hero.position = Vector3(2.9, hill.call(2.9, -3.0), -3.0)
	hero.rotation.y = PI + 0.35
	level.add_child(hero)
	var shadow := Figure.santa()
	shadow.position = Vector3(1.2, hill.call(1.2, -13.0), -13)
	shadow.rotation.y = PI - 0.2
	level.add_child(shadow)
	var camera := Camera3D.new()
	camera.position = Vector3(0.6, 1.6, 3.4)
	camera.rotation.x = 0.06
	camera.far = 1500
	level.add_child(camera)
	camera.make_current()


func _clear() -> void:
	Net.detach()
	for node in get_tree().get_nodes_in_group("avatars"):
		node.remove_from_group("players")
		node.queue_free()
	if level:
		remove_child(level)
		level.queue_free()
		level = null
	if player:
		remove_child(player)
		player.queue_free()
		player = null


## Abandonne le changement de phase en cours et rend l'écran visible.
func _cancel_trip() -> void:
	_trip += 1
	_pending = []
	busy = false
	hud.fade(0.0)


func go(next: String, _seed := 0) -> void:
	if busy:
		_pending = [next, _seed]
		return
	busy = true
	_trip += 1
	var trip := _trip
	hud.hide_menu(next != "descent")
	await hud.fade(1.0)
	if trip != _trip:
		return
	hud.set_status("")
	Game.say("")
	Game.prompt_changed.emit("")
	if next == "win":
		_menu("LIBRE !", "Le soleil se lève sur la vallée. Derrière toi, un grelot tinte encore…", "Rejouer")
	elif next == "lose":
		_menu("CAPTURÉ", "Tu es sur sa liste, maintenant. Pour toujours.", "Réessayer")
	else:
		_load(next)
	await hud.fade(0.0)
	if trip != _trip:
		return
	busy = false
	if not _pending.is_empty():
		var again := _pending
		_pending = []
		go(again[0], again[1])


func _load(next: String) -> void:
	_clear()
	if next == "ski":
		Game.reset()
	phase = next
	level = PHASES[next].new()
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	if next == "night":
		level.set("night", true)
	if level.needs_player:
		player = Player.new()
		player.process_mode = Node.PROCESS_MODE_PAUSABLE
		level.player = player
		add_child(player)
	add_child(level)
	if player:
		var start := level.spawn()
		start.origin += start.basis * level.spawn_offset(Net.slot(Net.me()))
		player.place(start)
		for id in Net.peers():
			if id != Net.me():
				var avatar := Avatar.create(id, level.skiing)
				avatar.cold = player.cold
				avatar.add_to_group("avatars")
				add_child(avatar)
	level.begin()
	Net.attach(level)


func _process(_dt: float) -> void:
	if level and level.has_method("status"):
		hud.set_status(level.call("status"))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_pause()
	elif Game.on_web and not Game.touch and event is InputEventMouseButton and event.pressed and not hud.menu_open():
		# Échap libère la souris dans un navigateur : un clic la reprend.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Bouton Retour d'Android, ou application mise en arrière-plan.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if phase == "menu" or hud.menu_open():
			get_tree().quit()
		else:
			_pause()
	elif what == NOTIFICATION_APPLICATION_PAUSED and is_inside_tree():
		_pause()


## À plusieurs, le menu s'ouvre mais la partie continue pour les autres.
func _pause() -> void:
	if phase != "menu" and phase != "" and not busy and not hud.menu_open():
		get_tree().paused = not Net.online
		hud.show_menu("PAUSE", "La partie continue pour les autres joueurs." if Net.online else "", "Reprendre", false)
