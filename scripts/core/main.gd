extends Node3D
## Chef d'orchestre : charge les phases et gère fondus, menu, salon et pause.
## Pour les développeurs :
##   godot --path . -- --phase=chalet   démarre sur une phase
##   godot --path . -- --code=123456   rejoint une partie en ligne
##   godot --path . -- --smoke          charge chaque phase puis quitte

const PHASES := {
	"pod": preload("res://scripts/world/space_pod.gd"),
	"ski": preload("res://scripts/world/resort.gd"),
	"locker": preload("res://scripts/world/locker_room.gd"),
	"night": preload("res://scripts/world/resort.gd"),
	"chalet": preload("res://scripts/world/chalet.gd"),
	"route": preload("res://scripts/world/getaway.gd"),
	"villa": preload("res://scripts/world/villa.gd"),
	"den": preload("res://scripts/world/den.gd"),
	"tour": preload("res://scripts/world/tour.gd"),
	"descent": preload("res://scripts/world/descent.gd"),
	"prison": preload("res://scripts/world/prison.gd"),
}

const MENU_VIEW := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0.9968, 0.0799), Vector3(0, -0.0799, 0.9968)), Vector3(0.7, 1.5, 11.5))

var hud := Hud.new()
var screamer := Screamer.new()
var jukebox := Jukebox.new()
var level: Level
var player: Player
var phase := ""
var busy := false
var _pending: Array = []
var _commands := Commands.new(self)
var hero: Figure ## Le personnage du menu : cliquer dessus ouvre le vestiaire.
var _hero_home := Transform3D.IDENTITY
var _camera: Camera3D
var _hovered := false
var _hero_turn := 0.0 ## Au vestiaire, on le fait tourner en glissant.
var _hero_spin := 0.0
var _hero_held := false
var _pause_asked := false ## Échap appuyé pendant un fondu.
var _held_mouse := false ## La souris était capturée à l'image précédente.
var _resumed_at := -9999
var _asking := false
var _grab_at := 0 ## Prochain essai pour reprendre la souris.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hud)
	screamer.hud = hud
	add_child(screamer)
	jukebox.main = self
	add_child(jukebox)
	hud.play_pressed.connect(_on_play)
	hud.quit_pressed.connect(_on_quit)
	hud.pod_pressed.connect(func() -> void:
		if not busy:
			Net.leave()
			go("pod"))

	hud.join_pressed.connect(_on_join)
	hud.leave_pressed.connect(_on_leave_lobby)
	hud.online_pressed.connect(_on_online)
	hud.code_entered.connect(_on_code)
	hud.lobby_wanted.connect(_update_lobby)
	hud.call_accepted.connect(func(code: String) -> void:
		if phase != "menu":
			_on_quit()
		_on_code(code))
	hud.wardrobe.look_changed.connect(_change_look)
	Net.commands = _commands.run
	Net.own_commands = _commands.run_own
	Net.hints = _commands.hints
	Game.item_wanted.connect(_on_item_wanted)
	Game.item_thrown.connect(func(slot: int) -> void:
		if level:
			level.throw_away(slot))
	Net.shared.connect(_on_shared)
	Net.effected.connect(_on_effect)
	Net.travelling.connect(go)
	Net.lost.connect(_on_lost)
	Net.roster_changed.connect(_update_lobby)
	Net.roster_changed.connect(_meet)
	Net.hosts_changed.connect(func() -> void: hud.show_hosts(Net.hosts))
	for arg in OS.get_cmdline_user_args():
		if arg == "--smoke":
			_smoke()
			return
		if arg.begins_with("--phase=") and PHASES.has(arg.trim_prefix("--phase=")):
			hud.hide_menu()
			go(arg.trim_prefix("--phase="))
			return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--code="):
			_title()
			_on_code(arg.trim_prefix("--code="))
			return
	if Game.fast:
		_title()
	else:
		go("pod")


## Une aventure choisie dans le POD : on arrive à son menu.
func _land(_name: String) -> void:
	if busy:
		return
	busy = true
	await hud.fade(1.0)
	_title()
	await hud.fade(0.0)
	busy = false


func _title() -> void:
	_menu("HORS-PISTE", "", "Lancer la partie")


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


## Il faut un pseudo pour jouer, sauf si le serveur est injoignable.
func _nameless() -> bool:
	if not Account.title.is_empty() or Game.fast or Account.has_meta("skip"):
		return false
	hud.show_account()
	hud.note("Choisis d'abord un pseudo.")
	return true


## Coups, réanimations et corps déplacés par un joueur (sender), dans toutes les phases.
func _on_shared(sender: int, what: String, args: Array) -> void:
	if player == null or level == null:
		return
	var from := level.body_of(sender)
	match what:
		"punch":
			if from is Avatar:
				from.punch()
		"hit", "bump":
			if args.size() < 2 or not args[0] is int or not args[1] is Vector3 or not args[1].is_finite():
				return
			var victim := level.body_of(args[0])
			# On ne peut frapper que de près : 6 m tolèrent le retard du réseau.
			if from == null or victim == null or from.global_position.distance_to(victim.global_position) > 6.0:
				return
			if what == "bump":
				_knock(victim, (args[1] as Vector3).limit_length(20.0))
				return
			var blow := Punch.read(args, 2)
			if blow[1]:
				Fx.critical(level, victim.global_position + Vector3.UP * 1.1)
			if victim is Player:
				victim.hurt((args[1] as Vector3).limit_length(Punch.MAX_PUSH), blow[0])
			elif not Net.is_creative(args[0]):
				(victim as Avatar).redden()
		"fell":
			if args.size() == 1 and args[0] is Vector3 and args[0].is_finite():
				level.death(sender, (args[0] as Vector3).limit_length(12.0))
		"revive":
			if args.size() != 1 or not args[0] is int or from == null or level.downed.has(sender) or not level.downed.has(args[0]):
				return
			if from.global_position.distance_to(level.downed[args[0]].torso().global_position) < 6.0:
				level.revive(args[0])
		"portal":
			if args.size() == 3 and args[0] is int and args[1] is Vector3 and args[1].is_finite() and args[2] is Vector3 and args[2].is_finite() and level.armed(sender, Game.PORTALS):
				level.portals.open(sender, clampi(args[0], 0, 1), args[1], args[2])
		"hold", "release":
			level.gravity.hear(sender, what, args)
		"shot":
			level.shots.hear(sender, args)
		"drag":
			if args.size() == 2 and args[0] is String and args[1] is Vector3 and level.corpses.has(args[0]):
				var corpse := level.corpses[args[0]]
				if corpse.torso() and corpse.torso().global_position.distance_to(args[1]) < 8.0:
					corpse.pull(args[1])


func _knock(victim: Node3D, impulse: Vector3) -> void:
	if victim is Player:
		if victim.knock(impulse):
			victim.shake(1.0)
	else:
		(victim as Avatar).knock(impulse)
	if level.snowy:
		Fx.burst(level, victim.global_position)


func _on_item_wanted(item: String) -> void:
	if player == null or not Net.is_creative(Net.me()):
		return
	level.conjure(item)


## Effets des commandes d'admin, décidés par l'hôte.
func _on_effect(what: String, args: Array) -> void:
	match what:
		"gm":
			Net.creative[args[0]] = args[1]
			if args[1] and level and level.downed.has(args[0]): # Debout, là où il est mort.
				level.revive(args[0])
			if args[0] == Net.me():
				if player:
					player.land(true)
				if args[1]:
					Game.health = Game.MAX_HEALTH
				Game.say("Mode créatif : saute deux fois pour voler." if args[1] else "Mode survie.")
		"say":
			Game.say(args[0])
			hud.chat.add_line("", args[0], Net.SYSTEM)
		"chances":
			Game.chances = args[0]
		"tp":
			if args[0] == Net.me() and player:
				player.get_off()
				player.set_mode(Player.Mode.WALK if player.mode == Player.Mode.HIDDEN else player.mode)
				player.global_position = args[1]
		"speed":
			if args[0] == Net.me() and player:
				player.speed_factor = args[1]
		"scream": # [admin, joueur visé] : l'un choisit un fichier, l'autre l'attend.
			if args[1] == Net.me():
				Net.parcels.expect(args[0])
			if args[0] == Net.me():
				screamer.aim(args[1])
		"invsee": # [admin, joueur regardé]
			Net.granted[args[1]] = true
			if args[1] == Net.me():
				Net.peek.allow(args[0])
			if args[0] == Net.me():
				Net.peek.look(args[1])
		"knock":
			if player and level.body_of(args[0]):
				_knock(level.body_of(args[0]), Vector3(randf_range(-2, 2), 4.5, randf_range(-2, 2)))
		"kill":
			if player:
				level.death(args[0], Vector3.UP * 2.0)


func _on_play() -> void:
	if phase != "menu":
		get_tree().paused = false
		_resumed_at = Time.get_ticks_msec()
		hud.hide_menu(phase != "descent")
		return
	if busy or _nameless():
		return
	if Net.online and not Net.is_host():
		hud.note("L'hôte doit lancer la partie.")
		return
	Net.travel("ski")


func _on_quit() -> void:
	get_tree().paused = false
	_pause_asked = false
	Net.leave()
	busy = false
	_title()


## Sans internet : un salon sur le Wi-Fi, qu'on peut lancer seul. Un navigateur ne
## peut pas héberger : la partie démarre aussitôt.
func _offline_game() -> void:
	Account.set_meta("skip", true) # Pas de pseudo à demander au serveur.
	if not Game.on_web and not Net.addresses().is_empty() and Net.host():
		_update_lobby()
		hud.note("Pas d'internet : joue seul, ou avec ceux qui sont sur ton Wi-Fi.")
		return
	Net.leave()
	_on_play()


## Avec internet, la partie est toujours en ligne ; sinon elle ne l'est pas.
func _on_online() -> void:
	if _asking:
		return
	_asking = true
	hud.note("Un instant…")
	var reached: bool = (await Account.ask({"op": "public", "token": Account.token})).get("error") != "offline"
	_asking = false
	if phase != "menu" or not hud._online.is_visible_in_tree():
		return # Le joueur a changé d'écran entre-temps.
	if not reached:
		_offline_game()
		return
	if Account.has_meta("skip"):
		Account.remove_meta("skip")
	if _nameless():
		return
	if Net.host_online(hud.wants_public()):
		hud.show_lobby("Création de la partie…", false)
	else:
		_no_relay()


func _on_code(code: String) -> void:
	if _nameless():
		return
	if Net.join_online(code):
		hud.show_lobby("Connexion à la partie %s…" % Hud.spaced(code), false)
	else:
		_no_relay()


func _no_relay() -> void:
	hud.note("Le jeu en ligne n'est pas encore disponible." if Net.relay_url.is_empty() else "Connexion impossible.")


func _on_join(address: String) -> void:
	if _nameless():
		return
	if address.is_empty():
		Net.leave()
		if not Game.on_web:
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
	_pause_asked = false
	busy = false
	_title()
	hud.note(reason)


func _update_lobby() -> void:
	if not Net.online or phase != "menu":
		return
	var text := "" if Net.room.is_empty() else "Code de la partie :   %s\n" % Hud.spaced(Net.room)
	if Net.is_host() and not Net.room.is_empty():
		text += "\nPartie publique : elle est dans la liste des parties." if Net.listed else "\nPartie privée."
		text += "\nDonne ce code aux autres joueurs, ou invite tes amis."
	elif Net.is_host():
		text += "\nTon adresse : " + ("  ou  ".join(Net.addresses()) if not Net.addresses().is_empty() else "aucun réseau")
	else:
		text += "\nEn attente du lancement par l'hôte…"
	hud.show_lobby(text.strip_edges(), Net.is_host())


func _menu(title: String, subtitle: String, button: String) -> void:
	_clear()
	phase = "menu"
	hud.show_menu(title, subtitle, button, title == "HORS-PISTE")
	hud.player_changed(null)
	level = Level.new()
	add_child(level)
	_menu_scene()


func _menu_scene() -> void:
	level.sky(Color("16244f"), Color("5a6ea8"), 0.55, Color("4a5c92"), 0.0016)
	# Champ de vision étroit, comme au cinéma : la lune et les sommets paraissent
	# énormes. La caméra recule d'autant pour garder la même scène.
	var moon := level.sun(Color("9fc4ff"), 0.75, Vector3(-13, 187, 0))
	var planet := Vector3(0.40, 0.27, -0.88)
	Scenery.night_sky(level, moon.basis.z, planet)
	Planet.create(level, planet, 14.5, moon.basis.z, Color("5a6ea8"), 0.45)
	Scenery.mountains(level, Vector3(0, 0, -40), 300.0, 14, Color("46557c"))
	Scenery.clouds(level, Vector3(0, -30, -120), moon.basis.z, 8, false, Color("8ea3dc"), Color("3a4a80"))
	Backdrop.create(level, Cumulus.night(Color("7f94d0"), Color("5a6ea8")), moon.basis.z, 0.45)
	var hill := func(x: float, z: float) -> float: return sin(x * 0.35) * 0.35 + sin(z * 0.3) * 0.3 - absf(z + 4.0) * 0.05 + maxf(0.0, absf(x) - 14.0) * 0.12
	LowPoly.terrain(level, hill, Vector2(-60, -80), Vector2(60, 25), 3.0, func(_x: float, _z: float) -> Color: return Color("e6eef8"), false)
	var spots: Array[Transform3D] = []
	for i in 70:
		var p := Vector3((LowPoly.rand(i, 1) - 0.5) * 80, 0, -9.0 - 55.0 * LowPoly.rand(i, 2))
		if absf(p.x - 3.0) < 5.0 and p.z > -22.0:
			continue
		p.y = hill.call(p.x, p.z)
		spots.append(Transform3D(Basis(Vector3.UP, i).scaled(Vector3.ONE * (0.8 + 0.9 * LowPoly.rand(i, 3))), p))
	LowPoly.forest(level, spots)
	level.breeze = Breeze.create(level, hill)
	Birds.create(level, true)
	var swarms: Array[Vector3] = []
	for at: Vector3 in [Vector3(-5.5, 0, -8), Vector3(7.5, 0, -14), Vector3(-12, 0, -17)]:
		swarms.append(Vector3(at.x, hill.call(at.x, at.z) + 1.1, at.z))
	Fireflies.create(level, swarms)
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
	level.breeze.snow = Fx.snowfall(level, 160)
	_hero_home = Transform3D(Basis(Vector3.UP, PI + 0.35), Vector3(2.9, hill.call(2.9, -3.0), -3.0))
	_dress_hero()
	var shadow := Noel.new()
	shadow.position = Vector3(1.2, hill.call(1.2, -13.0), -13)
	shadow.rotation.y = PI - 0.2
	level.add_child(shadow)
	_camera = Camera3D.new()
	_camera.transform = MENU_VIEW
	_camera.fov = 30.0
	_camera.far = 1500
	level.add_child(_camera)
	_camera.make_current()


## Au menu, ou pendant une partie : les autres le voient aussitôt.
func _change_look() -> void:
	if is_instance_valid(hero) and hero is Hero:
		(hero as Hero).dye(Net.look(Net.me()))
	else:
		_dress_hero()
	if player:
		player.change_clothes()
	Net.tell_look()


func _dress_hero() -> void:
	if phase != "menu":
		return
	if is_instance_valid(hero):
		hero.queue_free()
	hero = Figure.dressed(Net.look(Net.me()))
	hero.transform = _hero_home
	hero.rotation.y += _hero_turn
	level.add_child(hero)


## Survolé, le personnage salue et s'entoure de lumière.
func _menu_hero(dt: float) -> void:
	var dressing := hud.wardrobe.is_visible_in_tree()
	var view := MENU_VIEW
	if dressing:
		var front := _hero_home.origin - _hero_home.basis.z * 8.4 + Vector3.UP * 1.25
		view = Transform3D(Basis.IDENTITY, front).looking_at(_hero_home.origin + Vector3.UP * 1.0)
		view.origin -= view.basis.x * 0.95
	_camera.transform = _camera.transform.interpolate_with(view, minf(1.0, 5.0 * dt))
	if not dressing: # Il se remet de face.
		_hero_held = false
		_hero_spin = 0.0
		_hero_turn = lerp_angle(_hero_turn, 0.0, minf(1.0, 6.0 * dt))
	elif not _hero_held:
		_hero_turn += _hero_spin * dt
	_hero_spin = lerpf(_hero_spin, 0.0, minf(1.0, 4.0 * dt))
	hero.rotation.y = _hero_home.basis.get_euler().y + _hero_turn
	_hovered = hud.at_home() and not Game.touch and _hero_at(get_viewport().get_mouse_position())
	hero.outline(_hovered)
	hero.greet(_hovered, dt)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if _hovered else Input.CURSOR_ARROW)


func _hero_at(point: Vector2) -> bool:
	var top := _camera.unproject_position(_hero_home.origin + Vector3.UP * 2.05)
	var feet := _camera.unproject_position(_hero_home.origin)
	var half := (feet.y - top.y) * 0.24
	return Rect2(top.x - half, top.y, half * 2.0, feet.y - top.y).has_point(point)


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


func go(next: String, _seed := 0) -> void:
	if busy:
		_pending = [next, _seed]
		return
	busy = true
	hud.hide_menu(next != "descent" and not (next == "pod" and Game.on_web)) # Au lancement, un navigateur refuserait la souris.
	await hud.fade(1.0)
	hud.set_status("")
	Game.say("")
	Game.prompt_changed.emit("")
	if next == "win":
		_menu("JOYEUX NOËL !", "Les cadeaux sont livrés, le père Fouettard est sous les verrous. Au loin, un grelot tinte encore…", "Rejouer")
	elif next == "lose":
		_menu("CAPTURÉ", "Tu es sur sa liste, maintenant. Pour toujours.", "Réessayer")
	else:
		_load(next)
	await hud.fade(0.0)
	busy = false
	if not _pending.is_empty():
		var again := _pending
		_pending = []
		go(again[0], again[1])
	elif _pause_asked:
		_pause()


func _load(next: String) -> void:
	var kept := level.loot.kept() if level and phase != "menu" and Net.is_host() else []
	_clear()
	if next == "ski":
		Game.chances = Game.MAX_CHANCES
	if phase in ["", "menu"]: # Une nouvelle partie. Ensuite, le jeu ne touche plus aux inventaires.
		Game.clear_items()
	Game.back_in = -1.0
	Game.health = Game.MAX_HEALTH
	phase = next
	level = PHASES[next].new()
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	if next == "night":
		level.set("night", true)
	if level.needs_player:
		player = Player.new()
		player.process_mode = Node.PROCESS_MODE_PAUSABLE
		level.player = player
		player.level = level
		add_child(player)
	hud.player_changed(player, level.has_bag)
	add_child(level)
	if player:
		var start := level.spawn()
		start.origin += start.basis * level.spawn_offset(Net.slot(Net.me()))
		player.place(start)
	if level is SpacePod:
		(level as SpacePod).adventure.connect(_land)
	level.begin()
	_meet()
	Net.attach(level)
	for thing: Array in kept:
		Net.event("kept", thing)


## Chaque autre joueur a son personnage, même s'il arrive en cours de partie.
func _meet() -> void:
	if level and level.has_method("add_others"):
		level.call("add_others")
	if player == null or level == null:
		return
	for id in Net.peers():
		if id != Net.me() and Net.known(id) and level.body_of(id) == null:
			var avatar := Avatar.create(id)
			avatar.cold = player.cold
			avatar.add_to_group("avatars")
			add_child(avatar)
	# Un numéro provisoire, pendant un changement d'hôte, ne laisse pas de double.
	for avatar: Avatar in get_tree().get_nodes_in_group("avatars"):
		if avatar.peer not in Net.peers() and Net.online:
			avatar.remove_from_group("players")
			avatar.remove_from_group("avatars")
			avatar.queue_free()


func _process(dt: float) -> void:
	if phase == "menu" and level:
		_menu_hero(dt)
	if level and level.has_method("status"):
		hud.set_status(level.call("status"))
	_watch_mouse()


## Navigateur : le premier Échap libère la souris sans prévenir le jeu. On met
## donc en pause dès qu'elle s'échappe, au lieu d'attendre un second appui.
func _watch_mouse() -> void:
	var held := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if Game.on_web and not Game.touch and _held_mouse and not held and not Game.ui_open and not hud.menu_open() and not hud.closed_now():
		if Time.get_ticks_msec() - _resumed_at >= 700: # Sinon c'est une reprise refusée, pas une pause.
			_pause()
			hud.ignore_escape()
	elif Game.on_web and _held_mouse and not held and hud.chat.opened:
		hud.close_panels()
	_held_mouse = held
	_hold_mouse(held)


## En jeu, la souris revient toute seule, sans clic. Juste après Échap, un navigateur
## refuse de la rendre, puis attend une touche : on redemande donc sans cesse, et en
## attendant elle tourne quand même la vue.
func _hold_mouse(held: bool) -> void:
	var wanted := phase not in ["", "menu"] and level != null and not Game.touch and not Game.ui_open and not hud.menu_open()
	var free := wanted and not held and Game.on_web
	if free != Game.mouse_free:
		Game.mouse_free = free
		if OS.has_feature("web"):
			JavaScriptBridge.eval("document.documentElement.classList.toggle('sans-souris', %s)" % free, true)
	if held and Game.on_web and (hud.menu_open() or hud.hotbar.opened or hud.rummage.opened or hud.map.opened):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE # Rendue trop tard : un menu s'est ouvert.
	var now := Time.get_ticks_msec()
	if not wanted or held or now < _grab_at or now - hud.escaped_at < 350 or not DisplayServer.window_is_focused():
		return
	_grab_at = now + 250
	if OS.has_feature("web"):
		# Pas par Input : un refus y serait une erreur dans la page.
		JavaScriptBridge.eval("""(function() {
			if (document.pointerLockElement || !document.hasFocus()) return;
			const asked = document.getElementById("canvas").requestPointerLock();
			if (asked && asked.catch) asked.catch(function() {});
		})()""", true)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if phase == "menu":
		var click := event as InputEventMouseButton
		if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and hud.at_home() and _hero_at(click.position):
			hud.show_wardrobe()
		elif hud.wardrobe.is_visible_in_tree():
			_turn_hero(event)
	elif event.is_action_pressed("pause"):
		_pause()
	elif _both_keys(event):
		if Account.admin:
			get_viewport().set_input_as_handled()
			Net.chat("/gm 0" if Net.is_creative(Net.me()) else "/gm 1")
	elif Game.on_web and not Game.touch and event is InputEventMouseButton and event.pressed and not hud.menu_open() and not Game.ui_open:
		# Échap libère la souris dans un navigateur : un clic la reprend.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Glisser, à la souris ou au doigt, fait tourner le personnage.
func _turn_hero(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		_hero_held = click.pressed
		if click.pressed:
			_hero_spin = 0.0
	var motion := event as InputEventMouseMotion
	if motion and _hero_held:
		_hero_turn += motion.relative.x * HeroView.SPIN
		_hero_spin = motion.relative.x * HeroView.SPIN * 30.0


## F3 et F4 ensemble : survie ou créatif, pour les admins.
func _both_keys(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or hud.menu_open():
		return false
	return (key.keycode == KEY_F3 and Input.is_key_pressed(KEY_F4)) or (key.keycode == KEY_F4 and Input.is_key_pressed(KEY_F3))


## Bouton Retour d'Android, ou application mise en arrière-plan.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if hud.menu_open():
			if not hud.go_back():
				get_tree().quit()
		elif not hud.close_panels():
			_pause()
	elif what == NOTIFICATION_APPLICATION_PAUSED and is_inside_tree():
		_pause()


## À plusieurs, le menu s'ouvre mais la partie continue pour les autres.
func _pause() -> void:
	# Pendant un fondu, l'appui n'est pas perdu : la pause s'ouvre à la fin.
	_pause_asked = busy
	if phase != "menu" and phase != "" and not busy and not hud.menu_open():
		get_tree().paused = not Net.online
		hud.show_menu("", "", "Reprendre", false)
