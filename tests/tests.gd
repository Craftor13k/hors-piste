extends Node
## godot --headless --path . res://tests/tests.tscn -- --suite=maze|story|chalet|descent|touch|crash|aim|catch|screen|controls|doors|view|hotbar|fight|chat|look|creative|clouds
## Sans --suite, tout est lancé. Code de sortie 1 en cas d'échec.
## Multijoueur : lancer --net=host et --net=join dans deux processus.
## Par internet : --net=online_host et --net=online_join, avec --relay=ws://…
## Comptes : --net=accounts, avec le même relais.
## Avec --shots=<dossier> (sans --headless), enregistre une image par phase.

const MainScene := preload("res://scenes/main.tscn")

var failures := 0
var main: Node


func _ready() -> void:
	Game.fast = true
	var suite := "all"
	var shots := ""
	var net := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--suite="):
			suite = arg.trim_prefix("--suite=")
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		if arg == "--low":
			Game.low_quality = true ## Réglages du téléphone.
		if arg.begins_with("--net="):
			net = arg.trim_prefix("--net=")
	main = MainScene.instantiate()
	add_child(main)
	await _frames(3)
	if not shots.is_empty():
		await _screenshots(shots)
	elif not net.is_empty():
		if net == "accounts":
			await _test_accounts()
		else:
			await _test_net(net.ends_with("host"), net.begins_with("online"))
		print("ECHECS : %d" % failures)
	else:
		for name: String in ["maze", "story", "chalet", "descent", "touch", "crash", "aim", "catch", "screen", "controls", "doors", "view", "hotbar", "fight", "chat", "look", "creative", "clouds"]:
			if suite == "all" or suite == name:
				print("== ", name)
				await call("_test_" + name)
		print("ECHECS : %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)


func check(ok: bool, what: String) -> void:
	print("  ok     " if ok else "  ECHEC  ", what)
	if not ok:
		failures += 1


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _until(condition: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if condition.call():
			return true
		await get_tree().physics_frame
	return condition.call()


func _open(phase: String) -> void:
	main.busy = false
	main.go(phase)
	await _frames(3)


func _release() -> void:
	for action: String in ["left", "right", "forward", "back", "run", "crouch", "jump"]:
		Input.action_release(action)


func _test_maze() -> void:
	var maze := Maze.new()
	for row in Maze.PLAN:
		check(row.length() == Maze.PLAN[0].length(), "ligne de largeur correcte")
	var start := Maze.world(Maze.find("P")[0])
	var reachable := 0
	for cell in maze.floors:
		if not maze.path(start, Maze.world(cell)).is_empty():
			reachable += 1
	check(reachable == maze.floors.size(), "toutes les cases sont accessibles (%d/%d)" % [reachable, maze.floors.size()])
	check(Maze.find("i").size() >= 3, "assez d'emplacements d'objets")
	for cell in Maze.find("h"):
		check(maze.beside(cell) != cell, "armoire %s accessible" % cell)


func _test_story() -> void:
	await _open("ski")
	var player: Player = main.player
	check(player.mode == Player.Mode.SKI, "on commence à ski")
	check(main.level._crowd.size() > 20, "la station est bondée le jour")
	# Première descente réellement skiée, tout droit.
	Input.action_press("forward")
	var arrived := await _until(func() -> bool: return main.level.runs == 1, 60 * 60)
	_release()
	check(arrived, "la piste se descend jusqu'en bas (z=%.0f)" % player.global_position.z)
	main.level._enter_lodge()
	await _frames(2)
	check(main.phase == "ski", "vestiaire refusé avant la fermeture")
	main.level._ride()
	await _frames(2)
	check(player.global_position.z > -10, "le télésiège remonte")
	player.global_position = main.level.ground(Vector3(0, 0, -265)) + Vector3.UP
	await _frames(3)
	check(main.level.closed, "la station ferme après deux descentes")
	main.level._enter_lodge()
	await _frames(3)
	check(main.phase == "locker", "entrée au vestiaire")
	main.level._leave()
	await _frames(2)
	check(main.phase == "locker", "sortie refusée avec l'équipement")
	for node in get_tree().get_nodes_in_group("interactable"):
		if node != main.level._exit:
			node.use()
	main.level._leave()
	await _frames(3)
	check(main.phase == "night" and main.level.night, "il fait nuit à la sortie")
	check(main.level._crowd.is_empty() and main.level._skiers.is_empty(), "la station est déserte")
	player = main.player
	check(player.mode == Player.Mode.WALK, "on est à pied")
	check(Sfx._music.stream == Sfx.streams["horror"], "la musique est passée à l'horreur")
	var goal: Vector3 = main.level.ground(main.level.CHALET) + Vector3(0, 0, 6.5)
	Input.action_press("forward")
	Input.action_press("run")
	var near := await _until(func() -> bool:
		player.look_at(Vector3(goal.x, player.global_position.y, goal.z))
		return player.target != null and player.target.prompt == "Entrer dans le chalet", 60 * 60)
	_release()
	check(near, "le chalet est accessible à pied (reste %.1f m)" % player.global_position.distance_to(goal))
	player.interact()
	await _frames(3)
	check(main.phase == "chalet", "entrée dans le chalet")


## Marche réellement le long du chemin calculé, collisions comprises.
func _walk_to(goal: Vector3) -> bool:
	var player: Player = main.player
	var path: PackedVector3Array = main.level.maze.path(player.global_position, goal)
	Input.action_press("forward")
	for point in path:
		var ok := await _until(func() -> bool:
			var flat := Vector3(point.x, player.global_position.y, point.z)
			if player.global_position.distance_to(flat) < 0.3:
				return true
			player.look_at(flat)
			return false, 400)
		if not ok:
			_release()
			return false
	_release()
	return true


func _test_chalet() -> void:
	await _open("chalet")
	var level: Node = main.level
	var player: Player = main.player
	var santa: Santa = level.santa
	santa.active = false
	check(Game.chances == 3, "trois chances au départ")
	level._try_exit()
	await _frames(2)
	check(main.phase == "chalet", "la sortie est verrouillée sans objet")
	for it: Interactable in level.pickups:
		var reached := await _walk_to(Vector3(it.global_position.x, 0, it.global_position.z))
		check(reached, "accès à pied : " + it.prompt)
		it.use()
	check(Game.items.size() == 3, "les trois objets sont ramassés")
	# Ouïe : un bruit proche attire, un bruit lointain non.
	santa.reset_to(Maze.world(Vector2i(8, 7)))
	santa.active = true
	santa.hear(santa.global_position + Vector3(20, 0, 0), 5.0)
	check(santa.state == Santa.State.PATROL, "bruit lointain ignoré")
	santa.hear(Maze.world(Vector2i(5, 5)), 30.0)
	check(santa.state == Santa.State.INVESTIGATE, "bruit proche : il enquête")
	check(Player.step_noise(true, false, 0) < Player.step_noise(false, false, 0), "accroupi, on est plus discret")
	# Vue : couloir dégagé, puis caché dans une armoire.
	santa.active = false
	santa.reset_to(Maze.world(Vector2i(14, 13)))
	santa.rotation.y = PI / 2
	player.place(Transform3D(Basis.IDENTITY, Maze.world(Vector2i(11, 13)) + Vector3.UP * 0.05))
	await _frames(3)
	check(santa.sees(player), "il voit le joueur dans le couloir")
	santa.rotation.y = -PI / 2
	check(not santa.sees(player), "il ne voit pas dans son dos")
	santa.rotation.y = PI / 2
	player.set_mode(Player.Mode.HIDDEN)
	check(not santa.sees(player), "un joueur caché est invisible")
	player.set_mode(Player.Mode.WALK)
	santa.active = true
	var got := await _until(func() -> bool: return Game.chances == 2, 60 * 8)
	check(got, "il poursuit et attrape")
	await _frames(3)
	check(player.global_position.distance_to(level.spawn().origin) < 1.5, "retour à l'entrée après capture")
	santa.active = false
	check(await _walk_to(Maze.world(Maze.find("X")[0])), "la porte du garage est accessible")
	for i in 4:
		level._try_exit()
	await _frames(3)
	check(main.phase == "descent", "l'évasion mène à la descente")
	await _open("chalet")
	for i in 3:
		main.level._on_caught(main.player)
		await _frames(3)
	check(main.phase == "menu", "trois captures : partie perdue")


## Pilote automatique : évite l'obstacle le plus proche devant.
func _steer(level: Node, obstacles: Array[Vector3], margin: float, look: float, home: float) -> void:
	var want := home
	var nearest := look
	for o in obstacles:
		var ahead: float = level.pos.z - o.z
		if ahead > -2.0 and ahead < nearest and absf(o.x - level.pos.x) < margin:
			nearest = ahead
			want = o.x + (margin + 1.0) * (1.0 if level.pos.x >= o.x else -1.0)
			if absf(want) > 22.0 and margin < 5.0:
				want = o.x - (margin + 1.0) * signf(want)
	var delta: float = want - level.pos.x
	Game.joystick.x = clampf(delta, -1.0, 1.0) if absf(delta) > 0.4 else 0.0


func _test_descent() -> void:
	await _open("descent")
	var level: Node = main.level
	Game.joystick = Vector2(0, 1)
	var before: float = level.gap
	await _frames(90)
	check(level.gap < before, "freiner laisse le Père Noël se rapprocher")
	level._start_sled()
	var flying := await _until(func() -> bool:
		_steer(level, level.trees, 2.6, 26.0, level.pos.x)
		Game.joystick.y = -1.0
		return level.stage == level.Stage.GLIDE, 60 * 60)
	check(flying, "la motoneige atteint la falaise")
	Game.joystick = Vector2.ZERO
	var landed := await _until(func() -> bool:
		if main.phase == "menu":
			return true
		_steer(main.level, main.level.pillars, 14.0, 70.0, main.level.pos.x)
		return false, 60 * 90)
	Game.joystick = Vector2.ZERO
	check(landed, "le deltaplane atteint la vallée et la fin")


func _shot(folder: String, name: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	print(name, " : ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " appels, ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " triangles")
	get_viewport().get_texture().get_image().save_png(folder.path_join(name + ".png"))


func _screenshots(folder: String) -> void:
	# La fenêtre ignore le clavier et la souris de la personne devant l'écran.
	get_window().unfocusable = true
	get_window().mouse_passthrough = true
	await _shot(folder, "0_menu")
	main.hud._controls.pressed.emit()
	await _shot(folder, "0_controles")
	main.hud.show_account()
	await _shot(folder, "0_profil")
	main.hud.show_wardrobe()
	await get_tree().create_timer(1.2).timeout
	await _shot(folder, "0_vestiaire")
	main.hud.show_home()
	main.set_process(false)
	main._camera.transform = Transform3D(Basis.from_euler(Vector3(0.06, 0, 0)), Vector3(0.6, 1.6, 3.4))
	main.hero.outline(true)
	for i in 30:
		main.hero.greet(true, 0.05)
	await _shot(folder, "0_survol")
	main.set_process(true)
	main.hud.show_together()
	await _shot(folder, "0_plusieurs")
	main.hud.show_code()
	await _shot(folder, "0_code")
	for phase: String in ["ski", "locker", "night", "chalet", "descent"]:
		main.hud.hide_menu()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		await _open(phase)
		if phase == "night":
			main.player._breath.restart()
			await _shot(folder, "2_buee")
		if phase == "chalet":
			main.level.santa.active = false
			main.level.santa.global_position = main.player.global_position + Vector3(3.4, 0, 0)
			main.level.santa.rotation.y = PI / 2
			main.player.rotation.y = -PI / 2
		if phase == "descent":
			Game.joystick = Vector2(0, -1)
		await _shot(folder, "1_" + phase)
		if phase == "ski":
			main.player._pitch = 0.45
			main.player.camera.rotation.x = 0.45
			await _shot(folder, "7_nuages")
			Net.creative[1] = true
			main.player.flying = true
			main.player.place(Transform3D(Basis.IDENTITY, Vector3(0, 150, -100)))
			await _shot(folder, "7_nuages_en_vol")
			main.player.place(Transform3D(Basis(Vector3.UP, PI), Vector3(0, 230, -300)))
			main.player._look(Vector2(0, 0.35))
			await _shot(folder, "7_nuages_dessus")
			Net.creative.clear()
			main.player.flying = false
			main.player.set_mode(Player.Mode.SKI)
			main.player.place(Transform3D(Basis.IDENTITY, main.level.ground(Vector3(0, 0, -262)) + Vector3.UP * 0.3))
			await _shot(folder, "2_village")
			main.player.place(Transform3D(Basis.IDENTITY, main.level.ground(Vector3(0, 0, -150)) + Vector3.UP * 0.2))
			main.player.ski_speed = 11.0
			await _frames(110)
			main.player.place(Transform3D(Basis(Vector3.UP, PI), main.player.global_position))
			await _shot(folder, "5_traces")
			main.player.place(Transform3D(Basis.IDENTITY, main.level.ground(Vector3(0, 0, -262)) + Vector3.UP * 0.3))
			var victim: Figure = main.level._crowd[0].node
			victim.position = main.level.ground(Vector3(-1.2, 0, -266))
			main.level._knock(victim, Vector3(2, 5, -5))
			var second: Figure = main.level._crowd[1].node
			second.position = main.level.ground(Vector3(1.4, 0, -267))
			main.level._knock(second, Vector3(-1, 3, -2))
			await _shot(folder, "3_ragdoll")
			main.player.place(Transform3D(Basis(Vector3.UP, 0.9), main.level.ground(Vector3(4, 0, -312)) + Vector3.UP * 0.3))
			await _shot(folder, "4_terrasse")
		if phase == "night":
			main.player._breath.restart()
			await _shot(folder, "2_buee")
		if phase == "chalet":
			main.player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(1, 5)) + Vector3.UP * 0.05))
			await _shot(folder, "2_couloir")
			main.player.place(Transform3D(Basis(Vector3.UP, PI / 2), Maze.world(Vector2i(16, 9)) + Vector3.UP * 0.05))
			await _shot(folder, "3_couloir")
			Game.fast = false
			main.level.santa.active = false
			main.level.santa.visible = false
			main.level.santa.process_mode = Node.PROCESS_MODE_DISABLED
			var here := Maze.world(Vector2i(9, 13)) + Vector3.UP * 0.05
			main.player.place(Transform3D(Basis(Vector3.UP, -PI / 2), here))
			_fake_player(here + Vector3(2.4, 0, 0.3))
			for it: Interactable in main.level.pickups:
				it.use()
			Net.chat_received.emit("Scorpion", "attention derrière toi !", Color("ffb060"))
			Net.chat_received.emit("", "Les commandes sont réservées aux admins.", Net.SYSTEM)
			for v in 3:
				Game.view = v
				await _shot(folder, "4_vue_%d" % v)
			Game.view = 0
			main.hud.hotbar.open()
			await _shot(folder, "5_inventaire")
			Net.creative[1] = true
			main.hud.hotbar.catalog = true
			await _shot(folder, "5_creatif")
			Net.creative.clear()
			main.hud.hotbar.close()
			Game.fast = true
			main.level.death(1, Vector3.UP * 2.0)
			var corpse: Corpse = main.level.corpses[1]
			corpse.figure.reset()
			corpse.figure.global_position = here + Vector3(2.0, 0, -0.4)
			corpse.figure.knock(Vector3(0.5, 1, 0))
			await get_tree().create_timer(5.0).timeout
			for i in 60:
				corpse.pull(here + Vector3(3.8, 0.3, 0.4))
				await get_tree().physics_frame
			await get_tree().create_timer(4.0).timeout
			main.player.place(Transform3D(Basis(Vector3.UP, -PI / 2), here))
			main.player._pitch = -0.35
			await _shot(folder, "6_cadavre")
			main.level.santa.visible = true
			main.level.santa.process_mode = Node.PROCESS_MODE_INHERIT
		if phase == "descent":
			main.level._start_glide()
			await get_tree().create_timer(2.0).timeout
			await _shot(folder, "2_glide")
	Game.joystick = Vector2.ZERO


func _finger(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = get_viewport().get_final_transform() * at
	event.pressed = pressed
	Input.parse_input_event(event)
	await _frames(3)


func _slide(index: int, at: Vector2, by: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = get_viewport().get_final_transform() * (at + by)
	event.relative = get_viewport().get_final_transform().basis_xform(by)
	Input.parse_input_event(event)
	await _frames(3)


func _test_touch() -> void:
	await _open("chalet")
	main.level.santa.active = false
	var pads: Array = main.hud._touch.get_children().filter(func(node: Node) -> bool: return node is TouchScreenButton)
	check(pads.any(func(pad: TouchScreenButton) -> bool: return pad.action == "pause"), "un bouton Pause existe au doigt")
	main.hud.hide_menu()
	main.hud._touch.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(3)
	var player: Player = main.player
	var screen := get_viewport().get_visible_rect().size
	var left := Vector2(180, screen.y - 180)
	var right := Vector2(screen.x * 0.6, screen.y * 0.4)
	player.rotation.y = -PI / 2
	var from := player.global_position
	await _finger(0, left, true)
	await _slide(0, left, Vector2(0, -90))
	check(Game.joystick.y < -0.9, "le joystick répond au pouce gauche")
	await _frames(40)
	check(player.global_position.distance_to(from) > 0.8, "le joueur avance")
	var yaw := player.rotation.y
	await _finger(1, right, true)
	await _slide(1, right, Vector2(80, 0))
	check(absf(player.rotation.y - yaw) > 0.2, "le pouce droit tourne la caméra en marchant")
	# Un navigateur mélange les doigts : « relative » y contient n'importe quoi.
	yaw = player.rotation.y
	from = player.global_position
	var mixed := InputEventScreenDrag.new()
	mixed.index = 1
	mixed.position = get_viewport().get_final_transform() * (right + Vector2(100, 0))
	mixed.relative = Vector2(-900, 400)
	Input.parse_input_event(mixed)
	await _frames(20)
	check(absf(angle_difference(player.rotation.y, yaw)) < 0.2 and player.rotation.y < yaw, "navigateur : la caméra suit le bon doigt")
	check(player.global_position.distance_to(from) > 0.2, "navigateur : on avance en même temps")
	for child in main.hud._touch.get_children():
		if child is TouchScreenButton and child.action in ["run", "crouch"]:
			await _finger(2, child.position + Vector2(55, 55), true)
			check(Input.is_action_pressed(child.action), "bouton tactile : " + child.action)
			await _finger(2, child.position + Vector2(55, 55), false)
			check(not Input.is_action_pressed(child.action), "bouton relâché : " + child.action)
	await _finger(1, right, false)
	await _finger(0, left, false)
	check(Game.joystick == Vector2.ZERO, "relâcher arrête le joueur")
	var lamp: bool = player.lamp.visible
	for child in main.hud._touch.get_children():
		if child is TouchScreenButton and child.action == "lamp":
			await _finger(0, child.position + Vector2(55, 55), true)
			await _finger(0, child.position + Vector2(55, 55), false)
	check(player.lamp.visible != lamp, "le bouton Lampe fonctionne")
	main._pause()
	check(get_tree().paused and main.hud._menu.visible, "la pause affiche le menu")
	main._on_play()
	check(not get_tree().paused, "Reprendre relance la partie")


## Percuter un passant : ragdoll, puis il se relève seul.
func _test_crash() -> void:
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	var victim: Figure = level._crowd[0].node
	var spot: Vector3 = level.ground(Vector3(0, 0, -262))
	victim.position = spot
	level._crowd[0].home = spot
	level._crowd[0].goal = spot
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(0, 0, -258.5)) + Vector3.UP * 0.1))
	player.ski_speed = 11.0
	player.velocity = Vector3(0, 0, -11)
	var hit := await _until(func() -> bool: return victim.down, 90)
	check(hit, "percuter quelqu'un à ski le fait tomber")
	check(player.ski_speed < 11.0, "le choc ralentit le joueur")
	await _frames(25)
	var head := victim.head().global_position
	check(victim._bodies.size() == 6, "le corps est un ragdoll de six membres")
	check(victim._parts[0].global_position.distance_to(spot + Vector3.UP * 0.9) > 0.8, "il est projeté")
	await _frames(70)
	check(victim.head().global_position.distance_to(head) > 0.01, "le ragdoll bouge")
	check(victim.head().global_position.y - level.ground(victim.head().global_position).y < 1.3, "il est au sol")
	var up := await _until(func() -> bool: return not victim.down, 60 * 9)
	check(up, "il se relève tout seul")
	check(victim._bodies.is_empty(), "les corps physiques sont retirés")
	check(absf(victim.head().global_position.y - victim.global_position.y - 1.66) < 0.1, "il est de nouveau debout")
	check(absf(victim.global_position.y - level.ground(victim.global_position).y) < 0.2, "il est posé sur la neige")
	player.ski_speed = 1.0
	victim.position = player.global_position + Vector3(0.4, 0, 0)
	level._bump()
	check(not victim.down, "à très basse vitesse, personne ne tombe")
	check(level._ski_tracks._next > 20, "les skis laissent des traces")


func _aim_at(player: Player, point: Vector3) -> void:
	var to := point - player.camera.global_position
	player.rotation.y = atan2(-to.x, -to.z)
	player._pitch = atan2(to.y, Vector2(to.x, to.z).length())


func _press(key: Key, alt := false) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.alt_pressed = alt
		event.pressed = down
		Input.parse_input_event(event)
		# Les touches sont traitées à l'image affichée, pas au pas de physique.
		await get_tree().process_frame
		await get_tree().process_frame


## Plein écran sur PC. Le mode réel n'est vérifiable qu'avec une fenêtre.
func _test_screen() -> void:
	main._title()
	check(main.hud._screen.visible, "le menu propose le plein écran")
	for alt: bool in [false, true]:
		var key := KEY_ENTER if alt else KEY_F11
		var before := Game.fullscreen
		for turn in 2:
			await _press(key, alt)
			check(Game.fullscreen == (before if turn == 1 else not before), "%s bascule l'affichage" % ("Alt+Entrée" if alt else "F11"))
			if DisplayServer.get_name() != "headless":
				await get_tree().create_timer(0.8).timeout
				check((DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN) == Game.fullscreen, "la fenêtre suit (%s)" % DisplayServer.window_get_size())
	check(main.phase == "menu" and not main.busy, "Alt+Entrée ne lance pas la partie")
	var was := Game.fullscreen
	main.hud._screen.pressed.emit()
	check(Game.fullscreen != was, "le bouton bascule aussi")
	main.hud._screen.pressed.emit()


## Il faut viser l'objet, et les murs bloquent.
func _test_aim() -> void:
	await _open("chalet")
	main.level.santa.active = false
	var player: Player = main.player
	var it: Interactable = main.level.pickups[0]
	var at := Vector3(it.global_position.x, 0.05, it.global_position.z)
	var side := Vector3.ZERO
	for dir: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if not main.level._is_wall(Maze.cell_of(at + dir * Maze.CELL)):
			side = dir
	player.place(Transform3D(Basis.IDENTITY, at + side * 1.4))
	_aim_at(player, it.global_position)
	await _frames(3)
	check(player.target == it, "viser l'objet permet de le prendre")
	player.rotation.y += 0.9
	await _frames(3)
	check(player.target != it, "regarder à côté ne suffit pas")
	_aim_at(player, it.global_position)
	var wall := LowPoly.solid_box(main.level, Vector3(1.5, 3, 1.5) * Vector3(0.1 if side.x != 0 else 1.0, 1, 0.1 if side.z != 0 else 1.0), at + side * 0.9 + Vector3.UP)
	await _frames(3)
	check(player.target != it, "un mur bloque la visée")
	wall.queue_free()
	await _frames(3)
	player.interact()
	check(Game.items.size() == 1, "l'interaction ramasse l'objet visé")


## Régression : le contact doit toujours attraper, surtout en sprint.
func _test_catch() -> void:
	await _open("chalet")
	var level: Node = main.level
	var santa: Santa = level.santa
	var player: Player = main.player
	var hall := Maze.world(Vector2i(11, 13))
	for case: Array in [["de face", PI / 2, 0.0], ["de dos", -PI / 2, 0.0], ["collé au mur", PI / 2, 0.9], ["de dos et collé au mur", -PI / 2, -0.9]]:
		Game.chances = 3
		santa.active = false
		player.set_mode(Player.Mode.WALK)
		santa.reset_to(hall)
		santa.rotation.y = case[1]
		player.place(Transform3D(Basis.IDENTITY, hall + Vector3(-0.8, 0.05, case[2])))
		await _frames(1)
		santa.active = true
		check(await _until(func() -> bool: return Game.chances == 2, 5), "contact %s : attrapé" % case[0])
		await _frames(3)
	# Le joueur sprinte droit sur lui et tente de le traverser.
	Game.chances = 3
	santa.active = false
	santa.reset_to(hall)
	santa.rotation.y = -PI / 2
	player.stamina = 1.0
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), hall + Vector3(-5.0, 0.05, 0.7)))
	Input.action_press("forward")
	Input.action_press("run")
	await _frames(20)
	santa.active = true
	var got := await _until(func() -> bool: return Game.chances == 2, 150)
	_release()
	check(got, "le traverser en sprintant ne marche plus")
	await _frames(3)
	# Immobile au bord d'une case : il doit venir jusqu'au joueur.
	Game.chances = 3
	santa.active = false
	santa.reset_to(hall + Vector3(6, 0, 0))
	santa.rotation.y = PI / 2
	player.place(Transform3D(Basis.IDENTITY, hall + Vector3(1.28, 0.05, 0.95)))
	await _frames(2)
	santa.active = true
	check(await _until(func() -> bool: return Game.chances == 2, 60 * 6), "il attrape un joueur au bord d'une case")
	await _frames(3)
	# Se cacher sous ses yeux ne sauve pas ; se cacher hors de vue, si.
	Game.chances = 3
	santa.active = false
	var closet := Maze.find("h")[0]
	santa.reset_to(Maze.world(level.maze.beside(closet)))
	player.place(Transform3D(Basis.IDENTITY, Maze.world(closet).lerp(santa.global_position, 0.4)))
	player.set_mode(Player.Mode.HIDDEN)
	santa.active = true
	await _frames(40)
	check(Game.chances == 3, "caché sans être vu : en sécurité")
	santa.state = Santa.State.CHASE
	santa._prey = player
	santa._unseen = 0.0
	check(await _until(func() -> bool: return Game.chances == 2, 120), "caché sous ses yeux : il ouvre l'armoire")
	await _frames(3)
	# Un mur protège toujours.
	santa.active = false
	santa.reset_to(Maze.world(Vector2i(1, 1)))
	player.set_mode(Player.Mode.WALK)
	player.place(Transform3D(Basis.IDENTITY, Maze.world(Vector2i(1, 1)) + Vector3(0.5, 0.05, 0)))
	var wall := LowPoly.solid_box(level, Vector3(0.1, 3, 2), Maze.world(Vector2i(1, 1)) + Vector3(0.25, 1.5, 0))
	await _frames(2)
	check(not santa.touches(player), "il n'attrape pas à travers un mur")
	wall.queue_free()


## Changer une touche, échanger en cas de conflit, enregistrer, réinitialiser.
func _test_controls() -> void:
	Controls.reset()
	main._title()
	main.hud._controls.pressed.emit()
	check(main.hud._panel.visible, "le menu ouvre l'écran des contrôles")
	main.hud._panel._wait_for("interact")
	await _press(KEY_G)
	check(Controls.keys.interact[0] == KEY_G, "la touche est changée")
	check(main.hud._panel._buttons["interact"].text.contains("G"), "le bouton affiche la nouvelle touche")
	Game.prompt_changed.emit("Ouvrir")
	check(main.hud._prompt.text.begins_with("[G]"), "l'aide à l'écran suit")
	var event := InputEventKey.new()
	event.physical_keycode = KEY_G
	check(event.is_action("interact"), "la nouvelle touche agit")
	event.physical_keycode = KEY_E
	check(not event.is_action("interact"), "l'ancienne n'agit plus")
	Controls.assign("lamp", KEY_G)
	check(Controls.keys.lamp[0] == KEY_G and Controls.keys.interact[0] == KEY_F, "deux actions échangent leur touche")
	Controls.assign("run", -MOUSE_BUTTON_RIGHT)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	check(click.is_action("run"), "un bouton de souris convient aussi")
	Controls.assign("forward", KEY_UP)
	check(Controls.keys.forward == [KEY_UP], "une touche de secours peut devenir principale")
	var saved := ConfigFile.new()
	Controls.save_to(saved)
	Controls.reset()
	check(Controls.keys == Controls.DEFAULTS, "retour aux touches par défaut")
	var copy := ConfigFile.new()
	copy.parse(saved.encode_to_text())
	Controls.load_from(copy)
	check(Controls.keys.lamp[0] == KEY_G and Controls.keys.run[0] == -MOUSE_BUTTON_RIGHT, "les touches sont enregistrées")
	saved.set_value("controls", "lamp", "n'importe quoi")
	Controls.reset()
	Controls.load_from(saved)
	check(Controls.keys.lamp.is_empty() and Controls.keys.interact == [KEY_F], "un réglage illisible est ignoré, sans voler une touche prise")
	check(Controls.name_of("lamp") == "aucune", "l'absence de touche est affichée")
	var stick := InputEventJoypadButton.new()
	stick.button_index = JOY_BUTTON_A
	check(stick.is_action("interact"), "la manette marche toujours")
	main.hud._panel._wait_for("interact")
	await _press(KEY_ESCAPE)
	check(main.hud._panel.waiting.is_empty(), "Échap annule")
	Controls.reset()


func _walk_into(from: Vector3, toward: Vector3, frames: int, done: Callable) -> bool:
	var player: Player = main.player
	player.place(Transform3D(Basis.IDENTITY, from).looking_at(Vector3(toward.x, from.y, toward.z)))
	Input.action_press("forward")
	var ok := await _until(done, frames)
	_release()
	return ok


## Se coller à une porte suffit à la franchir.
func _test_doors() -> void:
	await _open("locker")
	var count := [0]
	var exit: Interactable = main.level._exit
	var leave := exit.action
	exit.action = func() -> void:
		count[0] += 1
		leave.call()
	await _walk_into(Vector3(0, 0.05, -2.6), Vector3(0, 0, -5), 90, func() -> bool: return false)
	check(main.phase == "locker" and count[0] == 1, "porte refusée : un seul essai par contact (%d)" % count[0])
	main.level.removed = 3
	main.player.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -2.0)))
	await _frames(3)
	main.player.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -4.0)))
	await _frames(20)
	check(main.phase == "locker", "rester immobile devant la porte ne l'ouvre pas")
	main.player.rotation.y = PI
	Input.action_press("forward")
	await _frames(4)
	_release()
	check(main.phase == "locker", "s'en éloigner ne l'ouvre pas")
	check(await _walk_into(Vector3(0, 0.05, -2.6), Vector3(0, 0, -5), 120, func() -> bool: return main.phase == "night"), "vestiaire : on sort en marchant")
	var front: Vector3 = main.level.ground(main.level.CHALET)
	check(await _walk_into(front + Vector3(0, 0.3, 8), front, 200, func() -> bool: return main.phase == "chalet"), "chalet : on entre en marchant")
	await _frames(3)
	main.level.santa.active = false
	main.level.remaining.clear()
	var gate: Vector3 = main.level.exit_door.global_position
	check(await _walk_into(Vector3(gate.x - 1.8, 0.05, gate.z), gate, 150, func() -> bool: return main.phase == "descent"), "garage : on sort en marchant")
	await _open("ski")
	main.level.closed = true
	var lodge: Vector3 = main.level.ground(main.level.LODGE)
	main.player.place(Transform3D(Basis.IDENTITY, lodge + Vector3(0, 0.3, 9)))
	main.player.ski_speed = 5.0
	Input.action_press("forward")
	check(await _until(func() -> bool: return main.phase == "locker", 200), "vestiaire : on entre à ski")
	_release()


## Salon par internet : codes, refus et connexion.
func _test_room(hosting: bool) -> void:
	const CODE := "424242"
	var reasons: Array[String] = []
	var note := func(reason: String) -> void: reasons.append(reason)
	Net.lost.connect(note)
	if hosting:
		check(Net.host_online(), "un salon s'ouvre avec un code au hasard")
		check(await _until(func() -> bool: return Net.is_relay_host() and Net._joining == 0.0 and Net.online, 600), "le relais accepte le salon")
		check(Net.room.length() == 6 and main.hud._roster.text.contains(Hud.spaced(Net.room)), "le code est affiché")
		check(Net._open_room(CODE, true), "salon de test")
	else:
		check(Net.join_online("000001"), "essai avec un mauvais code")
		check(await _until(func() -> bool: return reasons.size() == 1, 600), "un code inconnu est refusé")
		check(reasons == [Net.REFUSALS.none], "le motif est expliqué %s" % [reasons])
		check(not Net.online, "on revient au menu")
		await get_tree().create_timer(2.0).timeout
		check(Net._open_room(CODE, true), "on demande un code déjà pris")
		check(await _until(func() -> bool: return Net.room != CODE and Net._joining == 0.0 and Net.online, 600), "un autre code est tiré")
		check(Net.join_online(CODE), "connexion avec le code")
	Net.lost.disconnect(note)


# --- Deux processus ---------------------------------------------------------------

func _other() -> Node3D:
	for node in get_tree().get_nodes_in_group("avatars"):
		if not node.is_queued_for_deletion():
			return node
	return null


func _in_phase(name: String) -> bool:
	return await _until(func() -> bool: return main.phase == name and main.level != null and not main.busy, 60 * 25)


## Les deux côtés déroulent le même scénario et vérifient ce qu'ils voient.
func _test_net(hosting: bool, online: bool) -> void:
	print("== net ", "hôte" if hosting else "invité")
	const TEST_PORT := 24599
	Game.look[Look.COAT] = 2 if hosting else 4
	var lines: Array[String] = []
	Net.chat_received.connect(func(author: String, text: String, _color: Color) -> void: lines.append(author + "|" + text))
	if online:
		var error := await Account.register("Craftor", "motdepasse", "code-de-test") if hosting else await Account.register("Testeur", "motdepasse", "")
		check(error.is_empty(), "identité obtenue " + error)
		await _test_room(hosting)
	elif hosting:
		check(Net.host(TEST_PORT), "la partie est hébergée")
	else:
		await get_tree().create_timer(1.0).timeout
		check(Net.join("127.0.0.1", TEST_PORT), "connexion à l'hôte")
	check(await _until(func() -> bool: return Net.peers().size() == 2, 60 * 20), "les deux joueurs sont connectés")
	var foe: int = Net.peers().filter(func(id: int) -> bool: return id != Net.me())[0]
	if online:
		check(await _until(func() -> bool: return Net.title(foe) == ("Testeur" if hosting else "Craftor"), 600), "chacun voit le pseudo de l'autre")
		check(Net.is_admin(1) and Net.is_admin(foe) != hosting, "seul Craftor est admin")
	check(await _until(func() -> bool: return Net.look(foe)[Look.COAT] == (4 if hosting else 2), 600), "chacun voit la tenue de l'autre")
	await get_tree().create_timer(0.5).timeout
	if hosting:
		main._on_play()
	check(await _in_phase("ski"), "la partie démarre chez les deux")
	check(await _until(func() -> bool: return _other() != null and _other().visible, 600), "chacun voit l'autre joueur")
	# Bousculade partagée, déclenchée par l'invité.
	var victim: Figure = main.level._crowd[3].node
	if not hosting:
		main.level._knock(victim, Vector3(0, 4, -4))
		Net.tell("knock", [false, 3, Vector3(0, 4, -4)])
	check(await _until(func() -> bool: return victim.down, 600), "la bousculade est vue par les deux")
	if not hosting:
		Net.request("close")
	check(await _until(func() -> bool: return main.level.closed, 600), "la fermeture est partagée")
	# L'hôte est prêt seul : personne ne part avant l'invité.
	if hosting:
		main.level._enter_lodge()
		await get_tree().create_timer(0.6).timeout
		check(main.phase == "ski", "on attend l'autre joueur")
	else:
		await get_tree().create_timer(1.6).timeout
		main.level._enter_lodge()
	check(await _in_phase("locker"), "vestiaire à deux")
	await get_tree().create_timer(0.4).timeout
	Net.ready_for("chalet")
	check(await _in_phase("chalet"), "chalet à deux")
	var level: Node = main.level
	check(Game.chances == 4, "une chance de plus à deux")
	check(level.santa.puppet != hosting, "un seul Père Noël, simulé par l'hôte")
	if hosting:
		level.santa.active = false
		level.santa.reset_to(Maze.world(Vector2i(3, 5)))
	var there := Maze.world(Vector2i(3, 5))
	check(await _until(func() -> bool: return level.santa.global_position.distance_to(there) < 0.5, 600), "même position du Père Noël")
	# Coup de poing de l'hôte : l'invité tombe chez les deux, puis se relève.
	await get_tree().create_timer(0.5).timeout
	if hosting:
		var to := _other().global_position
		main.player.look_at(Vector3(to.x, main.player.global_position.y, to.z))
		main.player.punch()
		check(await _until(func() -> bool: return _other().fallen(), 300), "le coup fait tomber l'autre")
		check(await _until(func() -> bool: return not _other().fallen(), 60 * 10), "il se relève")
	else:
		check(await _until(func() -> bool: return main.player.mode == Player.Mode.DOWN, 900), "je suis renversé")
		check(await _until(func() -> bool: return main.player.mode == Player.Mode.WALK, 60 * 10), "je me relève")
	# Chat, puis commandes : refusées à qui n'est pas admin.
	Net.chat("bonjour de l'hôte" if hosting else "bonjour de l'invité")
	check(await _until(func() -> bool: return lines.has("%s|bonjour de l'%s" % [Net.title(foe), "invité" if hosting else "hôte"]), 600), "le chat passe")
	if not hosting or not online:
		Net.chat("/chances 9")
		check(await _until(func() -> bool: return lines.has("|Les commandes sont réservées aux admins."), 600), "commande refusée")
		check(Game.chances != 9, "elle n'a aucun effet")
	if online:
		await get_tree().create_timer(1.0).timeout
		if hosting:
			Net.chat("/chances 5")
		check(await _until(func() -> bool: return Game.chances == 5, 900), "la commande de l'admin agit chez tous")
		await get_tree().create_timer(0.7).timeout
		if hosting:
			Net.chat("/chances 4")
		check(await _until(func() -> bool: return Game.chances == 4, 900), "chances rétablies")
	# En Wi-Fi, l'hôte ne croit que les preuves venues du serveur.
	if not online:
		var name := "Craftor" if hosting else "Voisin"
		var error := await Account.register(name, "motdepasse", "code-de-test")
		if error == "taken":
			error = await Account.login(name, "motdepasse")
		check(error.is_empty(), "compte pour le Wi-Fi " + error)
		if hosting:
			check(await _until(func() -> bool: return Net.title(foe) == "Voisin", 900) and not Net.is_admin(foe), "identité prouvée à l'hôte")
			Net.chat("/op Voisin")
			check(await _until(func() -> bool: return Net.is_admin(foe), 900), "/op en Wi-Fi")
			check(await _until(func() -> bool: return Net.is_creative(foe), 900), "l'invité utilise /gm")
			Net.chat("/deop Voisin")
			await _until(func() -> bool: return not Net.is_admin(foe), 900)
			await get_tree().create_timer(1.0).timeout
			check(not Net.is_admin(foe), "/deop en Wi-Fi")
		else:
			Net._send_proof()
			check(await _until(func() -> bool: return Account.admin, 1200), "je deviens admin")
			await get_tree().create_timer(0.7).timeout
			Net.chat("/gm 1")
			check(await _until(func() -> bool: return Net.is_creative(Net.me()), 900), "/gm 1 chez l'invité")
			check(await _until(func() -> bool: return not Account.admin, 1200), "puis je ne le suis plus")
		Net.creative.clear()
	# /op pendant la partie : l'invité devient admin sans se reconnecter, puis plus.
	if online:
		if hosting:
			await get_tree().create_timer(0.5).timeout
			Net.chat("/op Testeur")
		check(await _until(func() -> bool: return Net.is_admin(foe if hosting else Net.me()) and (hosting or Account.admin), 900), "/op agit tout de suite")
		if not hosting:
			Net.chat("/gm 1")
		check(await _until(func() -> bool: return Net.is_creative(foe if hosting else Net.me()), 900), "le nouvel admin passe en créatif")
		check(not Net.is_creative(Net.me() if hosting else foe), "lui seulement")
		if not hosting:
			await get_tree().create_timer(0.5).timeout
			Net.chat("/gm 0")
		check(await _until(func() -> bool: return not Net.is_creative(foe if hosting else Net.me()), 900), "et revient en survie")
		if hosting:
			await get_tree().create_timer(1.2).timeout
			Net.chat("/deop Testeur")
		check(await _until(func() -> bool: return not Net.is_admin(foe if hosting else Net.me()), 900), "/deop agit tout de suite")
	# L'invité prend tout ; l'hôte le voit et ne peut pas reprendre.
	if not hosting:
		for it: Interactable in level.pickups:
			it.use()
	check(await _until(func() -> bool: return level.pickups.all(func(it: Interactable) -> bool: return not it.enabled), 600), "les objets disparaissent chez les deux")
	check(Game.items.size() == (0 if hosting else 3), "un objet n'appartient qu'à un joueur")
	# Capture de l'invité, décidée par l'hôte.
	await get_tree().create_timer(0.5).timeout
	if hosting:
		level._on_caught(_other())
		level.santa.active = false
	check(await _until(func() -> bool: return Game.chances == 3, 600), "la capture est partagée")
	check(await _until(func() -> bool: return level.corpses.size() == 1, 300), "le cadavre est chez les deux")
	await get_tree().create_timer(1.5).timeout
	var corpse: Corpse = level.corpses[1]
	var lying := corpse.torso().global_position
	if not hosting:
		for i in 25:
			Net.share("drag", [1, lying + Vector3(1.2, 0.2, 0)], true)
			await get_tree().create_timer(0.05).timeout
	check(await _until(func() -> bool: return corpse.torso().global_position.distance_to(lying) > 0.6, 600), "le corps traîné bouge chez les deux")
	await get_tree().create_timer(0.5).timeout
	if hosting:
		level.santa.active = false
	else:
		check(main.player.mode == Player.Mode.WALK, "l'invité repart de l'entrée")
		for i in 3:
			level._try_exit()
			await get_tree().create_timer(0.3).timeout
	check(await _until(func() -> bool: return level.remaining.is_empty(), 900), "les serrures s'ouvrent chez les deux")
	if not hosting:
		level._try_exit()
	check(await _in_phase("descent"), "évasion à deux")
	check(await _until(func() -> bool: return main.level.others.size() == 1 and main.level.others.values()[0].visible, 600), "chacun voit la motoneige de l'autre")
	await get_tree().create_timer(0.5).timeout
	if hosting:
		main.level.stage = main.level.Stage.DONE
		Net.ready_for("win")
		await get_tree().create_timer(0.6).timeout
		check(main.phase == "descent", "la fin attend le dernier joueur")
	else:
		await get_tree().create_timer(1.6).timeout
		main.level.stage = main.level.Stage.DONE
		Net.ready_for("win")
	check(await _until(func() -> bool: return main.phase == "menu", 900), "fin commune")
	var reasons: Array[String] = []
	Net.lost.connect(func(reason: String) -> void: reasons.append(reason))
	if online and hosting:
		await get_tree().create_timer(0.5).timeout
		Net.kick(foe)
	elif online:
		check(await _until(func() -> bool: return reasons.size() == 1, 900) and reasons[0].contains("admin"), "expulsé avec une explication")
	if hosting:
		check(await _until(func() -> bool: return Net.peers().size() == 1, 60 * 10), "le départ de l'invité est détecté")
	else:
		await get_tree().create_timer(0.5).timeout
	Net.leave()


## Trois vues : intérieure, de dos, de face.
func _test_view() -> void:
	Game.view = 0
	await _open("chalet")
	main.level.santa.active = false
	var player: Player = main.player
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(11, 13)) + Vector3.UP * 0.05))
	await _frames(3)
	check(player.camera.current and not player.figure.visible, "première personne par défaut")
	await _press(KEY_APOSTROPHE)
	await _frames(3)
	var side := func() -> float: return (player.outer.global_position - player.global_position).dot(-player.global_basis.z)
	check(player.outer.current and player.figure.visible and side.call() < -1.0, "une pression : de dos")
	await _press(KEY_APOSTROPHE)
	await _frames(3)
	check(player.outer.current and side.call() > 1.0, "deux : de face")
	player.set_mode(Player.Mode.HIDDEN)
	await _frames(2)
	check(player.camera.current, "caché : on regarde par la fente")
	player.set_mode(Player.Mode.WALK)
	await _press(KEY_APOSTROPHE)
	await _frames(3)
	check(player.camera.current and Game.view == 0, "trois : retour à la première personne")
	# Dos au mur : la caméra ne traverse pas.
	Game.view = 1
	player.place(Transform3D(Basis.IDENTITY, Maze.world(Vector2i(11, 13)) + Vector3(0, 0.05, 0.9)))
	await _frames(5)
	check(not main.level._is_wall(Maze.cell_of(player.outer.global_position)), "la caméra reste dans le couloir")
	# De dos, on ramasse ce qui est au centre de l'écran.
	var it: Interactable = main.level.pickups[0]
	var at := Vector3(it.global_position.x, 0.05, it.global_position.z)
	for dir: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if not main.level._is_wall(Maze.cell_of(at + dir * Maze.CELL)):
			player.place(Transform3D(Basis.IDENTITY, at + dir * 1.4))
	_aim_at(player, it.global_position)
	var found := false
	for i in 30:
		await _frames(1)
		found = found or player.target == it
		player.rotation.y += 0.03
	check(found, "de dos, on peut viser un objet")
	Game.view = 0


func _click(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	main.hud.hotbar._gui_input(event)


func _test_hotbar() -> void:
	await _open("chalet")
	main.level.santa.active = false
	var bar: Hotbar = main.hud.hotbar
	check(bar.visible and bar.cell(0).position.x > 0 and absf(bar.cell(0).position.x + bar.cell(8).end.x - bar.size.x) < 1.0, "neuf cases centrées en bas")
	for it: Interactable in main.level.pickups:
		it.use()
	await _frames(2)
	check(Game.slots[0] == "Pied-de-biche" and Game.slots[2] == "Clé du garage", "les objets remplissent la barre")
	await _press(KEY_7)
	check(Game.selected == 6, "la touche 7 choisit la case 7")
	Controls.assign("slot_7", KEY_J)
	await _press(KEY_1)
	await _press(KEY_J)
	check(Game.selected == 6, "la touche d'une case est personnalisable")
	Controls.reset()
	await _press(KEY_B)
	check(bar.opened, "B ouvre l'inventaire")
	Input.action_press("forward")
	check(Game.move_vector() == Vector2.ZERO, "on ne marche pas en rangeant")
	_release()
	_click(bar.cell(0).get_center(), true)
	_click(bar.cell(4).get_center(), false)
	check(Game.slots[4] == "Pied-de-biche" and Game.slots[0].is_empty(), "glisser un objet")
	for down: bool in [true, false]:
		_click(bar.cell(4).get_center(), down)
	for down: bool in [true, false]:
		_click(bar.cell(12).get_center(), down)
	check(Game.slots[12] == "Pied-de-biche", "cliquer puis cliquer, jusque dans le sac")
	_click(bar.cell(1).get_center(), true)
	_click(bar.cell(2).get_center(), false)
	check(Game.slots[1] == "Clé du garage" and Game.slots[2] == "Fusible", "deux objets échangent leur place")
	await _press(KEY_ESCAPE)
	check(not bar.opened and main.phase == "chalet" and not main.hud.menu_open(), "Échap ferme l'inventaire, sans mettre en pause")
	check(Game.items.size() == 3 and Game.use_item("Pied-de-biche") and Game.items.size() == 2, "un objet rangé dans le sac reste utilisable")
	var player: Player = main.player
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(9, 13)) + Vector3.UP * 0.05))
	Input.action_press("forward")
	Input.action_press("run")
	await _frames(60)
	_release()
	check(player.stamina < 0.95 and bar.player == player, "la barre de sprint se vide en courant")


func _fake_player(at: Vector3) -> Avatar:
	var other := Avatar.create(99, main.level.skiing)
	other.add_to_group("avatars")
	main.add_child(other)
	other._apply(99, [at, 0.0, 0.0, Player.Mode.SKI if main.level.skiing else Player.Mode.WALK, false, false, 0.0])
	return other


## Coups, chocs à ski, cadavres et sang.
func _test_fight() -> void:
	await _open("ski")
	var player: Player = main.player
	var other := _fake_player(main.level.ground(Vector3(0, 0, -262)))
	player.place(Transform3D(Basis.IDENTITY, main.level.ground(Vector3(0, 0, -258.5)) + Vector3.UP * 0.1))
	player.ski_speed = 11.0
	player.velocity = Vector3(0, 0, -11)
	check(await _until(func() -> bool: return other.fallen(), 90), "percuter un joueur à ski le renverse")
	await _until(func() -> bool: return not other.fallen(), 600)
	check(other._figure.transform.is_equal_approx(Transform3D.IDENTITY), "il se relève à sa place")
	main._on_shared(99, "hit", [99, Vector3(NAN, 0, 0)])
	main._on_shared(99, "hit", ["x", 3])
	check(not other.fallen(), "un message truqué est ignoré")
	other._goal = player.global_position + Vector3(0, 0, -1)
	other.global_position = other._goal
	main._on_shared(99, "hit", [1, Vector3(0, 4, 5)])
	check(player.mode == Player.Mode.DOWN and player.figure.body() != null, "je deviens un ragdoll")
	await _frames(3)
	check(player.outer.current, "je me vois tomber")
	var frames := [0]
	check(await _until(func() -> bool:
		frames[0] += 1
		return player.mode == Player.Mode.SKI, 60 * 9), "je me relève à ski")
	check(frames[0] > 60 * 2, "même durée que les passants (%.1f s)" % (frames[0] / 60.0))
	check(not player.knock(Vector3.UP), "court répit après s'être relevé")
	await _open("chalet")
	var level: Node = main.level
	level.santa.active = false
	player = main.player
	var hall := Maze.world(Vector2i(9, 13)) + Vector3.UP * 0.05
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), hall))
	other = _fake_player(hall + Vector3(1.2, 0, 0))
	await _frames(3)
	player.punch()
	check(other.fallen(), "un coup de poing renverse")
	await _until(func() -> bool: return not other.fallen(), 600)
	player.rotation.y = PI / 2
	await _frames(40)
	player.punch()
	check(not other.fallen(), "frapper dans le vide ne touche personne")
	other.free()
	# Mort : le corps reste, la flaque grandit, la traîner l'étale.
	level.death(1, Vector3.UP)
	check(player.mode == Player.Mode.WALK and player.global_position.distance_to(level.spawn().origin) < 1.5, "le mort réapparaît au départ")
	var corpse: Corpse = level.corpses[1]
	check(await _until(func() -> bool: return corpse.pool_radius() > 0.05, 600), "du sang apparaît")
	var small := corpse.pool_radius()
	await _frames(240)
	check(corpse.pool_radius() > small * 1.8, "la flaque s'étend (%.2f m puis %.2f m)" % [small, corpse.pool_radius()])
	check(corpse.figure.down and corpse.torso() != null, "le cadavre reste au sol")
	var before := corpse.stains()
	var body := corpse.torso().global_position
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(body.x + 1.0, 0.05, body.z)))
	_aim_at(player, body)
	await _frames(3)
	check(player.target == corpse.handle, "on peut viser le corps")
	player.interact()
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), player.global_position))
	Input.action_press("forward")
	await _frames(100)
	_release()
	check(corpse.torso().global_position.distance_to(body) > 1.0, "on le traîne (%.1f m)" % corpse.torso().global_position.distance_to(body))
	check(corpse.stains() > before + 4, "le sang s'étale (%d taches)" % corpse.stains())
	player.interact()
	check(player.dragging == null, "on peut le lâcher")
	for i in 10:
		level.death(1, Vector3.UP)
	check(level.corpses.size() == 8, "le nombre de cadavres est limité")


func _type(text: String) -> void:
	main.hud.chat.entry.text_submitted.emit(text)
	await _frames(2)


func _test_chat() -> void:
	await _open("chalet")
	main.level.santa.active = false
	var lines: Array[String] = []
	Net.chat_received.connect(func(author: String, text: String, _color: Color) -> void: lines.append(author + "|" + text))
	var chat: ChatBox = main.hud.chat
	await _press(KEY_T)
	check(chat.opened and chat.entry.text.is_empty(), "T ouvre le chat, sans écrire « t »")
	Input.action_press("forward")
	check(Game.move_vector() == Vector2.ZERO, "écrire ne fait pas marcher")
	_release()
	await _type("salut [b]toi[/b]\nligne")
	check(lines == ["Joueur 1|salut [b]toi[/b]ligne"] and not chat.opened, "message sur une ligne, sans mise en forme %s" % [lines])
	var slash := InputEventKey.new()
	slash.keycode = KEY_SLASH
	slash.unicode = 47
	slash.pressed = true
	Input.parse_input_event(slash)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	check(chat.opened and chat.entry.text == "/", "« / » ouvre le chat avec /")
	await _press(KEY_ESCAPE)
	check(not chat.opened and not main.hud.menu_open(), "Échap ferme le chat")
	var refusal := "|Les commandes sont réservées aux admins."
	var commands := Commands.new(main)
	for name in commands.list:
		lines.clear()
		await _type("/%s moi" % name)
		check(lines == [refusal], "/%s refusée sans être admin" % name)
	Account.admin = true
	lines.clear()
	await _type("/aide")
	check(lines.size() == 1 and lines[0].contains("/expulser"), "/aide pour un admin")
	await _type("/chances 6")
	check(Game.chances == 6, "/chances")
	await _type("/vitesse 2 moi")
	check(main.player.speed_factor == 2.0, "/vitesse")
	await _type("/donner tout")
	check(Game.items.size() == 3, "/donner")
	await _type("/assommer moi")
	check(main.player.mode == Player.Mode.DOWN, "/assommer")
	await _type("/tuer moi")
	check(main.level.corpses.size() == 1 and main.player.mode == Player.Mode.WALK, "/tuer")
	await _type("/noel go")
	check(main.level.santa.active, "/noel")
	lines.clear()
	await _type("/inconnue")
	await _type("/tp personne")
	check(lines.size() == 2 and lines[0].contains("inconnue") and lines[1].contains("introuvable"), "erreurs expliquées")
	await _type("/phase nuit")
	await _frames(3)
	check(main.phase == "night", "/phase")
	Account.admin = false


func _double_jump() -> void:
	await _press(KEY_SPACE)
	await _press(KEY_SPACE)
	await _frames(2)


## Saut, /gm, vol, inventaire créatif.
func _test_creative() -> void:
	await _open("chalet")
	var player: Player = main.player
	var level: Node = main.level
	var bar: Hotbar = main.hud.hotbar
	level.santa.active = false
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(9, 13)) + Vector3.UP * 0.05))
	await _frames(20)
	var ground := player.global_position.y
	await _press(KEY_SPACE)
	var top := [ground]
	await _until(func() -> bool:
		top[0] = maxf(top[0], player.global_position.y)
		return player.is_on_floor() and top[0] > ground + 0.3, 90)
	check(top[0] > ground + 0.5 and top[0] < ground + 1.2 and player.is_on_floor(), "Espace fait sauter (%.2f m)" % (top[0] - ground))
	await _double_jump()
	check(not player.flying, "en survie, un double saut ne fait pas voler")
	await _type("/gm 1")
	check(not Net.is_creative(1), "/gm est réservée aux admins")
	bar.open()
	_click(bar.creative_button().get_center(), true)
	check(not bar.catalog_open(), "en survie, pas de page créative")
	bar.close()
	Account.admin = true
	await _type("/gm 2")
	check(not Net.is_creative(1), "/gm 2 n'existe pas")
	await _type("/gm 1")
	check(Net.is_creative(1), "/gm 1 passe en créatif")
	await _until(func() -> bool: return player.is_on_floor(), 60)
	await _double_jump()
	check(player.flying, "deux sauts : on vole")
	Input.action_press("jump")
	await _frames(90)
	_release()
	check(player.global_position.y > 0.9 and player.global_position.y < 1.5, "Espace monte, le plafond arrête (%.2f m)" % player.global_position.y)
	var height := player.global_position.y
	await _frames(60)
	check(absf(player.global_position.y - height) < 0.35, "on reste en l'air sans rien toucher")
	await _double_jump()
	check(not player.flying, "deux sauts encore : on retombe")
	await _until(func() -> bool: return player.is_on_floor(), 90)
	await _double_jump()
	await _frames(20)
	Input.action_press("crouch")
	await _until(func() -> bool: return not player.flying, 120)
	_release()
	check(not player.flying and player.is_on_floor(), "s'accroupir fait descendre et se poser")
	level.santa.global_position = player.global_position + Vector3(0.5, 0, 0)
	check(not level.santa.touches(player) and not level.santa.sees(player), "le Père Noël ignore un joueur créatif")
	bar.open()
	_click(bar.creative_button().get_center(), true)
	check(bar.catalog_open() and Game.ITEMS == level.LOCKS.keys(), "la page créative montre tous les objets")
	for i in Game.ITEMS.size():
		for down: bool in [true, false]:
			_click(bar.catalog_box(i).get_center(), down)
	await _frames(2)
	check(Game.items == Game.ITEMS, "toucher un objet le donne %s" % [Game.items])
	bar.close()
	check(level.pickups.all(func(it: Interactable) -> bool: return it.enabled), "ceux du chalet restent à leur place")
	await _type("/gm 0")
	check(not Net.is_creative(1) and not player.flying, "/gm 0 revient en survie")
	check(level.santa.touches(player), "le Père Noël redevient dangereux")
	bar.open()
	_click(bar.creative_button().get_center(), true)
	check(not bar.catalog_open(), "le bouton a disparu")
	bar.close()
	for i in 3:
		level._try_exit()
		await _frames(2)
	check(level.remaining.is_empty() and Game.items.is_empty(), "les objets reçus ouvrent la sortie")
	await _type("/gm 1")
	await _open("ski")
	player = main.player
	await _until(func() -> bool: return player.is_on_floor(), 120)
	await _double_jump()
	Input.action_press("jump")
	await _frames(120)
	_release()
	check(player.flying and player.global_position.y > main.level.ground(player.global_position).y + 8.0, "on vole aussi à skis")
	Net.leave()
	check(not Net.is_creative(1), "quitter la partie quitte le créatif")
	Account.admin = false


func _test_clouds() -> void:
	await _open("ski")
	var sky: BlockCloud
	for child in main.level.get_children():
		if child is BlockCloud:
			sky = child
	check(sky != null and sky._clouds.size() >= 8, "le ciel a des nuages")
	for i in BlockCloud.MESHES.size():
		var mesh: ArrayMesh = load("res://assets/clouds/%s.res" % BlockCloud.MESHES[i])
		check(mesh.surface_get_array_len(0) > 4000, "forme %d (%d faces)" % [i, mesh.surface_get_array_len(0) / 4])
	var cloud: Dictionary = sky._clouds[0]
	var before: Vector3 = cloud.at
	var edge: float = cloud.material.get_shader_parameter("erosion")
	sky._process(20.0)
	check(cloud.at.x != before.x and cloud.material.get_shader_parameter("erosion") != edge, "ils dérivent et changent de forme")
	cloud.at = Vector3(BlockCloud.REACH - 0.1, 100, 0)
	sky._process(0.01)
	check(not cloud.node.visible, "au bord du ciel, un nuage a fondu")
	sky._process(1.0)
	check(cloud.at.x < 0.0, "il revient de l'autre côté")


func _test_look() -> void:
	check(Look.clean([1, 2, 99, "x", -1, 3]) == [1, 2, 6, 5, 1, 3], "une tenue reçue est vérifiée")
	check(Look.clean("n'importe quoi") == Look.DEFAULT, "une tenue illisible est ignorée")
	main._title()
	await _frames(3)
	var spot: Vector2 = main._camera.unproject_position(main._hero_home.origin + Vector3.UP)
	check(main.hud.at_home() and main._hero_at(spot) and not main._hero_at(Vector2(200, 300)), "le personnage est repérable à la souris")
	main.hero.outline(true)
	for i in 30:
		main.hero.greet(true, 0.05)
	check(main.hero._shell.size() == 6 and main.hero._shell[0].visible and main.hero._parts[Figure.ARM_R].rotation.z > 1.5, "il salue, avec un contour")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = spot
	main._unhandled_input(click)
	check(main.hud.wardrobe.is_visible_in_tree(), "cliquer dessus ouvre le vestiaire")
	var old: Figure = main.hero
	main.hud.wardrobe.choose(Look.COAT, 3)
	main.hud.wardrobe.choose(Look.HEAD, 3)
	check(Game.look[Look.COAT] == 3 and main.hero != old, "la tenue change tout de suite")
	main._on_leave_lobby()
	check(main.hud.at_home(), "retour au menu")
	await _open("chalet")
	check(Net.look(1)[Look.COAT] == 3, "la tenue est portée en jeu")
	Game.look = Look.DEFAULT.duplicate()


## Pseudos uniques, comptes et admins, sur un vrai serveur.
func _test_accounts() -> void:
	print("== accounts")
	var name := "Test%d" % (randi() % 1000000)
	check(await Account.guest("ab") == "name", "pseudo trop court refusé")
	check(await Account.guest("a b c") == "name", "espace refusé")
	check(await Account.guest(name) == "" and Account.title == name and Account.kind == "guest", "un invité choisit son pseudo")
	var guest := Account.token
	Account.token = ""
	check(await Account.guest(name.to_upper()) == "taken", "personne d'autre ne peut l'avoir, même en majuscules")
	check(await Account.register(name, "motdepasse", "") == "taken", "ni en créant un compte")
	Account.token = guest
	check(await Account.guest(name + "b") == "", "un invité change de pseudo")
	Account.token = ""
	check(await Account.guest(name) == "", "l'ancien pseudo est libéré")
	check(await Account.register(name, "court", "") == "password", "mot de passe trop court refusé")
	check(await Account.register(name, "motdepasse", "") == "" and Account.kind == "account" and not Account.admin, "l'invité garde son pseudo en créant un compte")
	var token := Account.token
	Account.token = ""
	check(await Account.login(name, "mauvais-mdp") == "login", "mauvais mot de passe refusé")
	check(await Account.login("Inconnu%d" % randi_range(0, 99999), "motdepasse") == "login", "même réponse pour un compte inconnu")
	check(await Account.login(name.to_lower(), "motdepasse") == "" and Account.title == name and Account.token != token, "connexion depuis un autre appareil")
	var proof := await Account.ticket()
	check((await Account.ask({"op": "redeem", "ticket": proof})).get("name") == name, "un billet prouve l'identité")
	check((await Account.ask({"op": "redeem", "ticket": proof})).has("error"), "il ne sert qu'une fois")
	Account.token = ""
	check(await Account.guest("Scorpion") == "reserved", "un invité ne peut pas s'appeler Scorpion")
	check(await Account.register("scorpion", "motdepasse", "") == "code", "un pseudo d'admin demande le code secret")
	check(await Account.register("Scorpion", "motdepasse", "devine") == "code", "un mauvais code est refusé")
	check(await Account.register("Scorpion", "motdepasse", "code-de-test") == "" and Account.admin, "avec le code, Scorpion est admin")
	Account.admin = false
	await Account.refresh()
	check(Account.admin, "les droits sont revérifiés au lancement")
	# Droits donnés et retirés par un admin.
	var chief := Account.token
	var lines: Array[String] = []
	var reds: Array[String] = []
	Net.chat_received.connect(func(_author: String, text: String, color: Color) -> void:
		lines.append(text)
		if color == Commands.FORMER:
			reds.append(text))
	var order := func(text: String) -> void:
		var count := lines.size()
		Net.chat(text)
		await _until(func() -> bool: return lines.size() > count, 600)
		await get_tree().create_timer(0.2).timeout
	await order.call("/op Personne%d" % randi_range(0, 99999))
	check(lines[-1].contains("Aucun joueur"), "/op d'un pseudo inconnu : refusé")
	await order.call("/op '%s'" % name.to_lower())
	check(lines[-1] == name + " est maintenant admin.", "/op donne les droits " + lines[-1])
	await order.call("/deop Craftor")
	check(lines[-1].contains("toujours admins"), "Craftor ne peut pas être retiré")
	await order.call("/deop scorpion")
	check(lines[-1].contains("toujours admins"), "Scorpion non plus")
	await order.call("/op list")
	check(lines.has("• Scorpion") and lines.has("• Craftor") and lines.has("• " + name) and reds.is_empty(), "/op list montre les admins")
	Account.token = ""
	check(await Account.login(name, "motdepasse") == "" and Account.admin, "le joueur est admin")
	var helper := Account.token
	Account.token = chief
	await Account.refresh()
	await order.call("/deop " + name)
	check(lines[-1] == name + " n'est plus admin.", "/deop retire les droits")
	await order.call("/op list")
	check(reds == ["• " + name], "l'ancien admin est en rouge")
	Account.token = helper
	Account.admin = true # Un jeu truqué se croit admin : le serveur, lui, sait.
	await order.call("/op " + name)
	check(lines[-1] == Commands.REFUSED, "le serveur refuse un faux admin")
	Account.token = ""
	var visitor := "Invite%d" % (randi() % 1000000)
	await Account.guest(visitor)
	Account.token = chief
	await Account.refresh()
	await order.call("/op " + visitor)
	check(lines[-1].contains("invité"), "un invité doit d'abord créer un compte")
	var session := Account.token
	await Account.ask({"op": "logout", "token": session})
	await Account.refresh()
	check(Account.title.is_empty() and Account.token.is_empty() and not Account.admin, "une session fermée est oubliée")
