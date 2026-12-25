extends Node
## godot --headless --path . res://tests/tests.tscn -- --suite=maze|puzzles|story|chalet|descent|sleds|touch|pads|escape|crash|aim|catch|screen|controls|doors|view|hotbar|loot|fight|life|chat|look|creative|clouds
## Sans --suite, tout est lancé. Code de sortie 1 en cas d'échec.
## Multijoueur : lancer --net=host et --net=join dans deux processus.
## Par internet : --net=online_host et --net=online_join, avec --relay=ws://…
## Changement d'hôte et arrivée en cours de partie, à trois : --net=wifi_1 à wifi_3,
## et --net=relais_1 à relais_3 par internet.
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
		elif net.begins_with("wifi_") or net.begins_with("relais_"):
			await _test_trio(int(net.right(1)), net.begins_with("relais_"))
		else:
			await _test_net(net.ends_with("host"), net.begins_with("online"))
		print("ECHECS : %d" % failures)
	else:
		for name: String in ["maze", "puzzles", "story", "chalet", "descent", "glide", "sleds", "touch", "pads", "escape", "crash", "aim", "catch", "screen", "controls", "doors", "view", "hotbar", "loot", "fight", "life", "chat", "look", "creative", "portals", "vehicles", "walls", "passers", "clouds"]:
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
	for action: String in ["left", "right", "forward", "back", "run", "crouch", "jump", "interact"]:
		Input.action_release(action)


func _test_maze() -> void:
	var maze := Maze.new()
	for plan in Maze.PLANS:
		check(plan.size() == Maze.PLAN.size() and plan.all(func(row: String) -> bool: return row.length() == Maze.PLAN[0].length()), "étage aux bonnes dimensions")
	for stair in Maze.STAIRS:
		var up: Vector2i = stair[0] + Vector2i(Maze.SHIFT, 0)
		check(Maze.symbol(stair[0]) == "/" and Maze.symbol(stair[0] + stair[1]) == "/" and Maze.symbol(up) == "_" and Maze.symbol(up + stair[1]) == "_" and maze.walkable(Maze.top_of(stair)), "escalier %s sous sa trémie" % stair[0])
	for cell in maze.floors:
		if Maze.cell_of(Maze.world(cell)) != cell:
			check(false, "case %s retrouvée depuis sa position" % cell)
	for one: String in ["P", "X", "S", "g", "c", "k", "l", "o", "1", "2", "3"]:
		check(Maze.find(one).size() == 1, "un seul « %s »" % one)
	var start := Maze.world(Maze.find("P")[0])
	var reachable := 0
	for cell in maze.floors:
		if not maze.path(start, Maze.world(cell)).is_empty():
			reachable += 1
	check(reachable == maze.floors.size(), "toutes les cases sont accessibles (%d/%d)" % [reachable, maze.floors.size()])
	check(Maze.find("i").size() >= 3, "assez d'emplacements d'objets")
	for cell in Maze.find("h"):
		check(maze.beside(cell) != cell, "armoire %s accessible" % cell)
	maze.block(Maze.find("g")[0], true)
	check(not maze.linked(start, Maze.world(Maze.find("c")[0])) or Maze.storey(Maze.find("c")[0]) != 2, "la porte coupe le grenier")
	check(not maze.linked(start, Maze.world(Maze.find("3")[0])), "le grenier est fermé au début")


## Un joueur idéal, qui n'utilise que ce qu'il peut atteindre, doit pouvoir finir.
func _test_puzzles() -> void:
	var places := {}
	for seed_value in 12:
		Net.level_seed = seed_value * 7919
		await _open("chalet")
		var level: Node = main.level
		level.santa.active = false
		var loot: Loot = level.loot
		var maze: Maze = level.maze
		var start: Vector3 = level.spawn().origin
		var near := func(at: Vector3) -> bool: return maze.linked(start, at)
		var spot := func(symbol: String) -> Vector3: return Maze.world(Maze.find(symbol)[0])
		var order: Array[String] = []
		for turn in 12:
			for i in loot.things.size():
				if loot.things[i].holder == Loot.LYING and near.call(loot.things[i].node.global_position):
					Net.request("take", [i])
					order.append(loot.things[i].item)
			if Game.items.has("Clé du grenier") and near.call(spot.call("g") + Vector3.RIGHT * Maze.CELL):
				level._try_open("attic")
			if Game.items.has("Clé du coffre") and near.call(spot.call("c")):
				level._try_open("chest")
			if near.call(spot.call("o")) and near.call(spot.call("l")) and not level.opened.has("levers"):
				for i: int in level.order:
					Net.request("lever", [i])
			if near.call(spot.call("k")) and ["1", "2", "3"].all(func(n: String) -> bool: return near.call(spot.call(n))) and not level.opened.has("safe"):
				for i in 3:
					while level.dials[i] != level.code[i] and not level.opened.has("safe"):
						Net.request("dial", [i])
			await _frames(1)
		check(order.size() == level.LOCKS.size() + 2 and near.call(spot.call("X")), "graine %d : tout s'obtient %s" % [seed_value, order])
		for i in 3:
			level._try_exit()
		check(level.remaining.is_empty(), "graine %d : la sortie s'ouvre" % seed_value)
		places[loot.things[3].home] = true
	check(places.size() > 2, "les clés changent de place (%d)" % places.size())
	# Un mauvais ordre de leviers remonte tout et prévient le Père Noël.
	await _open("chalet")
	var level: Node = main.level
	level.santa.reset_to(Maze.world(Vector2i(Maze.SHIFT + 6, 4)))
	Net.request("lever", [level.order[1]])
	check(level.pulled.is_empty() and level.santa.state == Santa.State.INVESTIGATE, "mauvais levier : remise à zéro et bruit")
	level._try_open("chest")
	check(not level.opened.has("chest"), "sans clé, le coffre reste fermé")
	main._on_shared(1, "x", [])
	Net.request("open", ["n'importe quoi"])
	Net.request("dial", [9])
	Net.request("lever", ["x"])
	check(level.opened.is_empty(), "les demandes absurdes sont ignorées")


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
	var twice := func() -> void:
		player.global_position = main.level.ground(Vector3(0, 0, -265)) + Vector3.UP
		await _frames(3)
	player.global_position = main.level.ground(Vector3(0, 0, -265)) + Vector3.UP
	await _frames(3)
	check(main.level.closed, "les vestiaires ouvrent après deux descentes")
	for i in 4:
		main.level._ride()
		await _frames(2)
		if player.global_position.z < -10.0:
			break
		await twice.call()
	check(main.level.runs == 6 and player.mode == Player.Mode.SKI, "et le télésiège se prend encore, sans limite")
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
	# Une vraie visite, collisions et escaliers compris.
	var key: Node3D = level.loot.things[3].node
	check(await _walk_to(Vector3(key.global_position.x, 0, key.global_position.z)), "accès à pied à la clé du grenier")
	await _frames(12)
	check(Game.items == ["Clé du grenier"], "passer à côté suffit pour la ramasser")
	check(await _walk_to(Maze.world(Maze.find("k")[0])) and Maze.storey_at(player.global_position.y) == 1, "on monte au premier étage (y=%.1f)" % player.global_position.y)
	await _walk_to(Maze.world(Maze.find("g")[0] + Vector2i.RIGHT))
	player.look_at(Vector3(Maze.world(Maze.find("g")[0]).x, player.global_position.y, player.global_position.z))
	Input.action_press("forward")
	check(await _until(func() -> bool: return level.opened.has("attic"), 240), "pousser la porte du grenier l'ouvre avec la clé")
	_release()
	check(Game.items.is_empty(), "la clé est utilisée")
	check(await _walk_to(Maze.world(Maze.find("3")[0])) and Maze.storey_at(player.global_position.y) == 2, "on monte au grenier (y=%.1f)" % player.global_position.y)
	check(level._storeys[2].visible and not level._storeys[0].visible, "seul l'étage visité est affiché")
	check(await _walk_to(level.spawn().origin) and Maze.storey_at(player.global_position.y) == 0, "et on redescend jusqu'en bas")
	# Le Père Noël suit dans les escaliers.
	santa.reset_to(Maze.world(Vector2i(Maze.SHIFT + 12, 9)))
	player.place(Transform3D(Basis.IDENTITY, Maze.world(Vector2i(12, 9)) + Vector3.UP * 0.05))
	await _frames(2)
	check(not santa.touches(player) and not santa.sees(player), "un plancher les sépare")
	santa.active = true
	santa.hear(player.global_position, 90.0)
	check(await _until(func() -> bool: return absf(santa.global_position.y) < 0.2, 60 * 25), "il descend un escalier (y=%.1f)" % santa.global_position.y)
	santa.active = false
	level._wake_all(3)
	for item: String in level.LOCKS:
		level.loot.reveal(Game.ITEMS.find(item))
		Net.request("take", [Game.ITEMS.find(item)])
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
	santa.reset_to(Maze.world(Vector2i(8, 7)))
	santa.rotation.y = PI / 2
	player.place(Transform3D(Basis.IDENTITY, Maze.world(Vector2i(5, 7)) + Vector3.UP * 0.05))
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
	check(Game.items.is_empty() and level.loot.things.slice(0, 3).all(func(thing: Dictionary) -> bool: return thing.holder == Loot.LYING), "les objets tombent là où on est mort")
	await _frames(3)
	check(player.global_position.distance_to(level.spawn().origin) < 1.5, "retour à l'entrée après capture")
	santa.active = false
	for i in 3:
		Net.request("take", [i])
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
	Net.level_seed = 0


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


## Pilote attentif : compare les trajectoires possibles sur deux secondes, avec
## ce qu'un joueur voit (sapins, boules, ligne rouge), et garde la plus dégagée.
func _drive(level: Node) -> void:
	var from: Vector3 = level.pos
	var near: Array = level.trees.filter(func(tree: Vector3) -> bool: return tree.z < from.z + 3.0 and tree.z > from.z - 62.0)
	var best := -INF
	var want := from.x
	for i in 17:
		var goal := (i - 8) * 2.6
		var x := from.x
		var santa: Vector2 = level._santa_at
		var score := 20.0 - absf(goal) * 0.02 - absf(goal - from.x) * 0.03
		for step in 20:
			var time := (step + 1) * 0.1
			x = move_toward(x, goal, 1.5)
			var here := Vector2(x, from.z - level.speed * time)
			var room := 9.0
			for tree: Vector3 in near:
				room = minf(room, here.distance_to(Vector2(tree.x, tree.z)) - 1.35)
			for ball: Dictionary in level.balls:
				var at: Vector3 = ball.node.position + ball.vel * time
				room = minf(room, here.distance_to(Vector2(at.x, at.z)) - ball.radius - 0.7)
			if level.charging:
				santa = Vector2(move_toward(santa.x, x, 0.5) if santa.y - here.y > level.SANTA_COMMIT else santa.x, santa.y - 3.5)
				if absf(santa.y - here.y) < 4.5:
					room = minf(room, absf(santa.x - x) - 1.9)
			if room < 0.0:
				score -= 20.0 - step * 0.8
				break
			score -= maxf(0.0, 1.2 - room) * 0.6
		if score > best:
			best = score
			want = goal
	var delta: float = want - from.x
	Game.joystick = Vector2(clampf(delta, -1.0, 1.0) if absf(delta) > 0.2 else 0.0, -1.0)


## Même idée en vol : piliers, traîneau et rennes, en largeur comme en hauteur.
func _fly(level: Node) -> void:
	var from: Vector3 = level.pos
	var best := -INF
	var want := Vector2.ZERO
	for i in 13:
		for climb: float in [-1.0, 0.0, 1.0]:
			var goal := from.x + (i - 6) * 5.0
			var x := from.x
			var santa := Vector3(level._santa_at.x, level._santa_y, level._santa_at.y)
			var score := 30.0 - absf(goal) * 0.05 - absf(goal - from.x) * 0.02 - absf(climb) * 0.3
			var low: float = from.y - level.height(from.x, from.z - 60.0)
			if low < 60.0:
				score += climb * 2.0
			for draft: Vector3 in level.drafts:
				if draft.z < from.z and draft.z > from.z - 60.0 and low < 120.0:
					score -= absf(goal - draft.x) * 0.1
			for step in 30:
				var time := (step + 1) * 0.1
				x = move_toward(x, goal, 1.7)
				var here := Vector3(x, from.y + (-3.2 + climb * (2.0 if climb > 0.0 else 7.0)) * time, from.z - level.speed * time)
				var room := 9.0
				for pillar: Vector3 in level.pillars:
					room = minf(room, Vector2(x - pillar.x, here.z - pillar.z).length() - 10.5)
				for one: Dictionary in level.deer:
					room = minf(room, (one.node.position + one.vel * time + Vector3.UP * 1.1).distance_to(here + Vector3.UP * 1.4) - 2.6)
				if level.charging:
					var side := 0.6 if santa.z - here.z > level.AIR_COMMIT else 0.0
					santa = Vector3(move_toward(santa.x, x, side), move_toward(santa.y, here.y, side) - 0.32, santa.z - 3.0)
					if absf(santa.z - here.z) < 6.0:
						room = minf(room, Vector2(santa.x - x, santa.y - here.y).length() - 3.0)
				if room < 0.0 or here.y < level.height(x, here.z) + 3.0:
					score -= 30.0 - step * 0.8
					break
				score -= maxf(0.0, 1.0 - room) * 0.4
			if score > best:
				best = score
				want = Vector2(goal, climb)
	var delta := want.x - from.x
	Game.joystick = Vector2(clampf(delta, -1.0, 1.0) if absf(delta) > 0.3 else 0.0, want.y)


## Le vol : fusée, charge du traîneau, rennes.
func _test_glide() -> void:
	await _open("descent")
	var level: Node = main.level
	check(not level._summits.visible, "aucune montagne autour de la motoneige")
	check(level.CLIFF <= -1300.0 and level.trees.size() > 130, "piste plus longue (%d m, %d sapins)" % [-level.CLIFF, level.trees.size()])
	level._start_glide()
	level._deer_in = 999.0
	level._santa_at.y = level.pos.z + 70.0
	await _frames(5)
	check(level._team.visible and main.hud._rocket.visible and level.stamina == 1.0, "des rennes tirent le traîneau, la réserve s'affiche")
	Input.action_press("run")
	var burning := 0
	var top := 0.0
	for i in 60:
		await _frames(1)
		top = maxf(top, level.speed)
		burning += int(level._rig.get_node("Glider/Flames").visible)
	_release()
	check(top > 55.0, "la fusée propulse (%.0f m/s)" % top)
	check(burning > 24 and burning < 32, "réserve vide en 0,45 s, dix fois plus vite qu'à pied (%d images)" % burning)
	var left: float = level.stamina
	level.pos.x = 85.0
	await _frames(60)
	check(absf(level.stamina - left - 0.053) < 0.006, "elle se recharge trois fois moins vite (%.3f par seconde)" % (level.stamina - left))
	# Sans bouger, le traîneau nous rattrape.
	level.pillars.clear()
	level._start_glide()
	level._deer_in = 999.0
	var z: float = level.pos.z
	level.pos.z -= 60.0
	level.pos.x = 80.0
	level._place_santa(40.0)
	level._santa_at.x = 80.0
	level._santa_y = level.pos.y
	check(await _until(func() -> bool: return level.pos.z > z - 10.0, 60 * 8), "le traîneau rattrape qui n'esquive pas")
	level._deer_in = 999.0
	level.pos = Vector3(80, level.pos.y, z - 60.0)
	level._place_santa(22.0)
	level._santa_at.x = 80.0
	level._santa_y = level.pos.y
	Game.joystick = Vector2(-1, 0)
	check(await _until(func() -> bool: return not level.charging, 60 * 6) and level.pos.z < z - 60.0, "s'écarter l'évite")
	Game.joystick = Vector2.ZERO
	# Un renne fait tomber.
	level._add_deer(level.pos + Vector3(0, 0, -12), Vector3(0, 0, 10))
	var high: float = level.pos.y
	await _frames(30)
	check(level._stun > 0.0 and level.deer.is_empty() and level.pos.y < high - 3.0, "un renne percuté fait perdre de l'altitude")
	level._deer_in = 0.0
	await _frames(1)
	check(level.deer.size() == 1 and level.deer[0].node.position.z < level.pos.z - 80.0, "d'autres arrivent de face")
	level._on_shared(1, "deer", [Vector3(NAN, 0, 0), Vector3.ZERO])
	check(level.deer.size() == 1, "un renne truqué est ignoré")


func _test_descent() -> void:
	await _open("descent")
	var level: Node = main.level
	var counts := {"passes": 0, "frames": 0}

	var was := [true]
	var flying := await _until(func() -> bool:
		counts.frames += 1
		_drive(level)
		if was[0] and not level.charging:
			counts.passes += 1
		was[0] = level.charging
		return level.stage == level.Stage.GLIDE, 60 * 240)

	check(flying, "la motoneige atteint la falaise en %d s (%d explosions)" % [counts.frames / 60, level.blasts])
	check(counts.passes >= 1, "le Père Noël double et se fait esquiver (%d fois)" % counts.passes)
	Game.joystick = Vector2.ZERO
	var falls := [0, 0]
	var last := [0.0]
	var landed := await _until(func() -> bool:
		if main.phase == "menu":
			return true
		falls[1] += 1
		falls[0] += int(main.level.pos.z > last[0] + 20.0 and falls[1] > 2)
		last[0] = main.level.pos.z
		_fly(main.level)
		return false, 60 * 240)
	Game.joystick = Vector2.ZERO
	check(landed, "le deltaplane atteint la vallée et la fin en %d s (%d captures ou crashs)" % [falls[1] / 60, falls[0]])


## Chocs, explosions, boules de neige et charge du Père Noël.
func _test_sleds() -> void:
	await _open("descent")
	var level: Node = main.level
	var clear := func() -> void:
		level._start_sled()
		level._safe = 0.0
		level._ball_in = 999.0
		level.stage = level.Stage.SLED
		level.blasts = 0
	Game.joystick = Vector2(0, -1)
	await clear.call()
	var gap: float = level.gap
	await _frames(100)
	check(level.gap < gap - 5.0 and level.speed > 27.0, "à fond, il va encore plus vite que nous (%.0f m puis %.0f m)" % [gap, level.gap])
	var lane: float = level._santa_at.x
	level.pos.x = lane + 20.0
	await _frames(60)
	check(absf(level._santa_at.x - lane) < 6.0, "mais il tourne lentement")
	Game.joystick = Vector2.ZERO
	# Sapin.
	await clear.call()
	var tree: Vector3 = level.trees[3]
	level.pos = Vector3(tree.x, 0, tree.z + 6.0)
	level._place_santa(60.0)
	check(await _until(func() -> bool: return level.stage == level.Stage.WRECK, 60), "un sapin fait exploser la motoneige")
	check(not level._rig.visible and level._flying.size() == 1, "l'engin disparaît, le pilote est projeté")
	var z: float = level.pos.z
	check(await _until(func() -> bool: return level.stage == level.Stage.SLED, 200) and level.pos.z > z and level.pos.z < z + 20.0, "on repart presque au même endroit")
	check(level._safe > 1.0, "avec un court répit")
	# Boule de neige.
	await clear.call()
	level.pos = Vector3(-20, 0, -30)
	level._place_santa(60.0)
	level._add_ball(Vector3(-20, 0, -38), Vector3(0.1, 0, 4), 1.2)
	check(await _until(func() -> bool: return level.stage == level.Stage.WRECK, 60) and level.blasts == 1, "une boule de neige aussi")
	check(level.balls.is_empty(), "elle éclate")
	level._ball_in = 0.0
	level.stage = level.Stage.SLED
	level.pos = Vector3(0, 0, -30)
	level._roll(0.01)
	check(level.balls.size() == 1 and absf(level.balls[0].node.position.x) > level.HALF_WIDTH + 10.0 and level.balls[0].node.position.y > level.snow(0, -60) + 5.0, "elles descendent des pentes")
	# Père Noël : on recommence.
	await clear.call()
	level.pos = Vector3(-20, 0, -40)
	level._santa_at = Vector2(-20, -36)
	check(await _until(func() -> bool: return level.stage == level.Stage.WRECK, 30), "rattrapé, on explose")
	check(await _until(func() -> bool: return level.stage == level.Stage.SLED, 200) and level.pos.z > -5.0, "et la descente recommence")
	# Chocs entre joueurs.
	var rig: Node3D = level._make_rig(Look.DEFAULT)
	level.others[99] = rig
	var rams: Array[Array] = []
	Net.shared.connect(func(_sender: int, what: String, args: Array) -> void:
		if what == "ram":
			rams.append(args))
	await clear.call()
	level.pos = Vector3(-20, level.snow(-20, -30), -30)
	level._on_state(99, [level.pos + Vector3(1, 0, 0), Vector3.ZERO, level.Stage.SLED, Vector3(0, 0, -14)])
	level.speed = 14.0
	level._drift = 0.0
	level._ram(0.016)
	check(level._ram_wait <= 0.0 and level.pos.x < -20.0, "un frôlement repousse seulement")
	level.pos.x = -20.0
	level._drift = 12.0
	level._ram(0.016)
	check(level._ram_wait > 0.0 and level.stage == level.Stage.SLED, "un vrai choc est annoncé, sans dégât pour celui qui frappe")
	level._on_shared(99, "ram", [12345])
	level._on_shared(99, "ram", ["x", 3])
	check(level.stage == level.Stage.SLED, "un message pour un autre est ignoré")
	level._on_shared(99, "ram", [1])
	check(level.stage == level.Stage.WRECK, "la motoneige percutée explose")
	level._on_shared(99, "boom", [rig.position])
	check(not rig.visible and level._flying.size() >= 1, "l'explosion de l'autre se voit")
	var count: int = level.balls.size()
	level._on_shared(99, "ball", [Vector3(NAN, 0, 0), Vector3.ZERO, 1.0])
	check(level.balls.size() == count, "une boule truquée est ignorée")


func _shot(folder: String, name: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	print(name, " : ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " appels, ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " triangles")
	get_viewport().get_texture().get_image().save_png(folder.path_join(name + ".png"))


func _screenshots(folder: String) -> void:
	# La fenêtre ignore le clavier et la souris de la personne devant l'écran.
	get_window().unfocusable = true
	get_window().mouse_passthrough = true
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): # Une seule phase, ou « menu ».
			only = arg.trim_prefix("--only=")
	if only.is_empty() or only == "menu":
		await _menu_shots(folder)
	if only == "chargement":
		# Refait assets/chargement.png, l'écran de démarrage.
		main.hud._root.visible = false
		var title := Label.new()
		title.text = "HORS-PISTE"
		title.add_theme_font_override("font", Fonts.title())
		title.add_theme_font_size_override("font_size", 120)
		title.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.1, 0.9))
		title.add_theme_constant_override("outline_size", 18)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		title.offset_top = 120
		main.hud.add_child(title)
		await _shot(folder, "chargement")
	elif only == "vehicules":
		await _vehicle_shots(folder)
	else:
		await _phase_shots(folder, only)
	Game.joystick = Vector2.ZERO


func _menu_shots(folder: String) -> void:
	await _shot(folder, "0_menu")
	Game.touch = true
	main.hud.show_home()
	await _shot(folder, "0_menu_tactile")
	main.hud._pads.pressed.emit()
	main.hud.editor._choose("jump")
	await _shot(folder, "0_boutons")
	main.hud.go_back()
	Game.touch = false
	Friends.list.assign([{"name": "Lila", "state": "received", "online": false, "room": ""}, {"name": "Craftor", "state": "friend", "online": true, "room": "123456"}, {"name": "Milo", "state": "friend", "online": true, "room": ""}, {"name": "Noa_92", "state": "sent", "online": false, "room": ""}])
	Friends.changed.emit()
	main.hud.show_friends()
	await _shot(folder, "0_amis")
	Friends.list.clear()
	main.hud._controls.pressed.emit()
	await _shot(folder, "0_controles")
	Game.touch = true
	main.hud.show_home()
	main.hud._controls.pressed.emit()
	await _shot(folder, "0_controles_tactile")
	Game.touch = false
	main.hud.show_games()
	main.hud.games.list = [{"kind": "net", "room": "123456", "players": ["Craftor", "Milo"], "phase": "chalet"}, {"kind": "net", "room": "777001", "players": ["Lila", "Noa_92", "", "Zoe"], "phase": ""}, {"kind": "solo", "room": "", "players": ["Max"], "phase": "descent"}]
	main.hud.games._fill("")
	await _shot(folder, "0_parties")
	main.hud.show_join()
	main.hud.show_hosts({"192.168.1.20": {"name": "Craftor", "count": 2, "playing": true}, "192.168.1.31": {"name": "Milo", "count": 1, "playing": false}})
	await _shot(folder, "0_wifi")
	Account.admin = true
	main.hud.show_home()
	await _shot(folder, "0_menu_admin")
	Account.admin = false
	main.hud.show_account()
	await _shot(folder, "0_profil")
	main.hud.show_wardrobe()
	await get_tree().create_timer(1.2).timeout
	await _shot(folder, "0_vestiaire")
	main.hud.show_home()
	for lit: Array in [[main.hud._friends, Vector2(0.4, 0.5)], [main.hud._together, Vector2(0.6, 0.5)]]:
		lit[0].set_process(false)
		lit[0]._seen = 1.0
		lit[0]._hot = 1.0
		lit[0].queue_redraw()
	await _shot(folder, "0_boutons_survol")
	for button: GlowButton in [main.hud._friends, main.hud._together]:
		button.set_process(true)
	main.set_process(false)
	main._camera.transform = main.MENU_VIEW
	main.hero.outline(true)
	for i in 30:
		main.hero.greet(true, 0.05)
	await _shot(folder, "0_survol")
	main.set_process(true)
	main.hud.show_together()
	await _shot(folder, "0_plusieurs")
	main.hud.show_create()
	await _shot(folder, "0_creer")
	main.hud.people.list = [{"name": "Craftor", "kind": "account", "admin": true, "online": true}, {"name": "Lila", "kind": "guest", "admin": false, "online": true}, {"name": "Milo", "kind": "account", "admin": false, "online": false}]
	main.hud._show_only([main.hud.people, main.hud._back])
	main.hud.people._fill("")
	await _shot(folder, "0_joueurs")
	main.hud.show_code()
	await _shot(folder, "0_code")


## Les onze véhicules sur la neige, puis au volant de quelques-uns.
func _vehicle_shots(folder: String) -> void:
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	Net.creative[1] = true
	var garage: Vehicles = level.vehicles
	for i in 11:
		var at := level.ground(Vector3(-22 + (i % 6) * 9.5, 0, -300 - (i / 6) * 12)) as Vector3
		garage.event("parked", [i + 1, i, at + Vector3.UP * 0.1, 0.8])
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(-3, 0, -286)) + Vector3.UP * 5.0))
	player.flying = true
	player._pitch = -0.3
	player.camera.rotation.x = -0.3
	garage.all[1].health = 70.0
	garage.all[3].health = 30.0
	await _shot(folder, "v_garage")
	for kind: String in ["Tank", "Moto", "Avion", "Cheval", "Dauphin", "Sous-marin", "Hélicoptère", "Voiture", "Vélo", "Bateau", "Car"]:
		player.flying = false
		player.set_mode(Player.Mode.SKI)
		garage.event("ridden", [Game.VEHICLES.find(kind) + 1, 1, 0])
		player.rotation.y += 0.7
		player._still_look = -99.0
		await _shot(folder, "v_" + kind.to_lower().replace("é", "e").replace("è", "e"))
		player.get_off()
	var bar: Hotbar = main.hud.hotbar
	Net.creative.clear()
	Game.clear_items()
	for item: String in ["Fusible"] + Game.ARMOR + ["Tank"]:
		Game.add_item(item)
	for i in [1, 2, 4]:
		Game.equip(i)
	Game.swap_slots(5, Game.OFFHAND)
	Input.action_press("players")
	await _shot(folder, "v_equipe")
	Input.action_release("players")
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(0, 0, -270)) + Vector3.UP * 0.1))
	for i in 5:
		var one: Dictionary = level._crowd[i]
		one.node.position = level.ground(Vector3(-2.4 + i * 1.2, 0, -275))
		one.goal = one.node.position
		one.home = one.goal
	level._strike(0, 0, 0.0, level._crowd[0].node.position, Vector3(0, 4, -2))
	level._strike(0, 2, 0.0, level._crowd[2].node.position, Vector3(1, 4, 2))
	await get_tree().create_timer(3.0).timeout
	level._strike(0, 1, 90.0, level._crowd[1].node.position, Vector3(0, 0, 0.1))
	await get_tree().create_timer(0.1).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join("v_passants.png"))
	get_tree().paused = true
	main.hud.show_menu("PAUSE", "La partie continue pour les autres joueurs.", "Reprendre", false)
	await _shot(folder, "v_pause")
	get_tree().paused = false
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	bar.open()
	await _shot(folder, "v_sac")
	bar.close()
	Game.view = 2
	player.set_mode(Player.Mode.WALK)
	player.figure.redden()
	Sfx.set_meta("x", 0)
	await _shot(folder, "v_armure")
	Game.view = 0
	Game.clear_items()
	Net.creative[1] = true
	for item in Game.VEHICLES.slice(0, 5):
		Game.add_item(item)
	Game.add_item(Game.PORTALS)
	bar.open()
	bar.catalog = true
	Game.touch = true
	await _shot(folder, "v_inventaire")
	Game.touch = false
	bar.close()
	await _open("chalet")
	level = main.level
	player = main.player
	level.santa.active = false
	Game.clear_items()
	Game.add_item(Game.PORTALS)
	level.portals.open(1, 0, Maze.world(Vector2i(6, 3)) + Vector3(0, 1.3, -1.25), Vector3.BACK)
	level.portals.open(1, 1, Maze.world(Vector2i(2, 7)) + Vector3(-1.25, 1.3, 0), Vector3.RIGHT)
	player.place(Transform3D(Basis(Vector3.UP, PI / 2 - 0.2), Maze.world(Vector2i(4, 7)) + Vector3.UP * 0.05))
	await _shot(folder, "v_portails")
	Net.creative.clear()


func _phase_shots(folder: String, only: String) -> void:
	for phase: String in ["ski", "locker", "night", "chalet", "descent"]:
		if not only.is_empty() and only != phase and not (only == "rayons" and phase == "ski"):
			continue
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
			for turn: Array in [["8_rayons_face", 38.0 - 180.0, 0.12], ["8_rayons_cote", 38.0 + 90.0, 0.08], ["8_rayons_dos", 38.0, 0.05], ["8_rayons_biais", 75.0, 0.2]]:
				main.player.place(Transform3D(Basis(Vector3.UP, deg_to_rad(turn[1] + 180.0)), main.level.ground(Vector3(0, 0, -120)) + Vector3.UP * 0.3))
				main.player._look(Vector2(0, -turn[2]))
				await _shot(folder, turn[0])
			if only == "rayons":
				return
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
			main.player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(2, 6)) + Vector3.UP * 0.05))
			await _shot(folder, "2_couloir")
			main.player.place(Transform3D(Basis(Vector3.UP, PI / 2), Maze.world(Vector2i(12, 7)) + Vector3.UP * 0.05))
			await _shot(folder, "3_couloir")
			for spot: Array in [["9_escalier", Vector2i(7, 8), -PI / 2 - 0.4], ["9_balcon", Vector2i(Maze.SHIFT + 3, 4), -PI / 2 - 0.6], ["9_balcon_bas", Vector2i(3, 7), -PI / 2 + 0.3], ["9_escalier_haut", Vector2i(Maze.SHIFT + 12, 8), PI / 2 + 0.6], ["9_coffre", Vector2i(8, 2), 0.0], ["9_ordre", Vector2i(12, 3), 0.0], ["9_leviers", Vector2i(Maze.SHIFT + 12, 2), 0.0], ["9_coffre_fort", Vector2i(Maze.SHIFT + 12, 5), 0.0], ["9_grenier_porte", Vector2i(Maze.SHIFT + 11, 1), PI / 2], ["9_grenier", Vector2i(2 * Maze.SHIFT + 2, 5), -PI / 2]]:
				var at := Maze.world(spot[1])
				var symbol := Maze.symbol(spot[1])
				var yaw: float = spot[2]
				if yaw == 0.0:
					# Face au meuble posé contre le mur de cette case ou d'une voisine.
					for one: String in ["c", "o", "l", "k"]:
						var cell: Vector2i = Maze.find(one)[0]
						if Vector2(cell - spot[1]).length() < 3.0 and Maze.storey(cell) == Maze.storey(spot[1]):
							var wall := Maze.wall_side(cell)
							at = Maze.world(cell) - Vector3(wall.x, 0, wall.y) * 1.0
							yaw = atan2(-wall.x, -wall.y)
				main.player.place(Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 0.05))
				main.level.loot.set_physics_process(false)
				main.player._look(Vector2(0, 0.12))
				await _shot(folder, spot[0])
			main.level.loot.set_physics_process(true)
			Game.fast = false
			main.level.santa.active = false
			main.level.santa.visible = false
			main.level.santa.process_mode = Node.PROCESS_MODE_DISABLED
			var here := Maze.world(Vector2i(3, 7)) + Vector3.UP * 0.05
			main.player.place(Transform3D(Basis(Vector3.UP, -PI / 2), here))
			_fake_player(here + Vector3(2.4, 0, 0.3))
			_take_all()
			Net.chat_received.emit("Scorpion", "attention derrière toi !", Color("ffb060"))
			Net.chat_received.emit("", "Les commandes sont réservées aux admins.", Net.SYSTEM)
			for v in 3:
				Game.view = v
				await _shot(folder, "4_vue_%d" % v)
			Game.view = 0
			for i in 8:
				Game.hurt(10.0)
			await get_tree().create_timer(1.0).timeout
			await _shot(folder, "4_danger")
			Game.health = 100.0
			main.hud.hotbar.open()
			await _shot(folder, "5_inventaire")
			Net.creative[1] = true
			main.hud.hotbar.catalog = true
			await _shot(folder, "5_creatif")
			Net.creative.clear()
			main.hud.hotbar.close()
			Game.fast = true
			main.level.death(1, Vector3.UP * 2.0)
			var corpse: Corpse = main.level.corpses.values()[0]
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
			Game.fast = false
			Net.online = true
			main.level.death(1, Vector3.UP * 2.0)
			await get_tree().create_timer(2.0).timeout
			await _shot(folder, "6_a_terre")
			Net.online = false
			Game.fast = true
			main.level._wake_all(3)
			main.level.santa.visible = true
			main.level.santa.process_mode = Node.PROCESS_MODE_INHERIT
		if phase == "descent":
			main.level._place_santa(18.0)
			main.level._add_ball(main.level.pos + Vector3(-9, 0, -20), Vector3(3, 0, -20), 1.5)
			await _shot(folder, "3_charge")
			main.level._santa_at.y = main.level.pos.z - 8.0
			main.level.charging = false
			main.level._safe = 0.0
			main.level.stage = main.level.Stage.SLED
			main.level.explode("En plein dans le sapin !")
			await _shot(folder, "3_explosion")
			main.level._start_glide()
			main.level._place_santa(26.0)
			main.level._santa_at.x = main.level.pos.x + 6.0
			Input.action_press("run")
			await _shot(folder, "2_glide")
			_release()
			main.level._add_deer(main.level.pos + Vector3(-3, 1, -22), Vector3(0, 0, 6))
			main.level._add_deer(main.level.pos + Vector3(5, 0, -26), Vector3(0, 0, 6))
			main.level._santa_at = Vector2(main.level.pos.x + 9.0, main.level.pos.z - 14.0)
			main.level._santa_y = main.level.pos.y + 2.0
			main.level.charging = false
			await _shot(folder, "2_rennes")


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
	var spot: Vector2 = main.hud.pad("pause").center
	await _finger(0, spot, true)
	check(get_tree().paused and main.hud._menu.visible, "le bouton Pause affiche le menu")
	await _finger(0, spot, false)
	check(get_tree().paused and main.hud._menu.visible, "et le menu reste ouvert")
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
	check(main.hud._menu.find_children("*", "Button", true, false).all(func(button: Button) -> bool: return not button.text.contains("écran")), "plus de bouton Plein écran dans le menu")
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



## Il faut viser l'objet, et les murs bloquent.
func _test_aim() -> void:
	await _open("chalet")
	main.level.santa.active = false
	var player: Player = main.player
	main.level.loot.set_physics_process(false) # Sans ramassage automatique.
	var it: Interactable = main.level.loot.things[3].node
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
	var hall := Maze.world(Vector2i(6, 7))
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
	check(Controls.keys.lamp[0] == KEY_G and Controls.keys.interact[0] == KEY_N, "deux actions échangent leur touche")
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
	check(Controls.keys.lamp.is_empty() and Controls.keys.interact == [KEY_N], "un réglage illisible est ignoré, sans voler une touche prise")
	check(Controls.name_of("lamp") == "aucune", "l'absence de touche est affichée")
	var stick := InputEventJoypadButton.new()
	stick.button_index = JOY_BUTTON_A
	check(stick.is_action("interact"), "la manette marche toujours")
	main.hud._panel._wait_for("interact")
	await _press(KEY_ESCAPE)
	check(main.hud._panel.waiting.is_empty(), "Échap annule")
	_test_new_keys()
	# Sensibilité et champ de vision.
	main.hud._panel._sliders.sensitivity.value = 2.0
	main.hud._panel._sliders.fov.value = 90
	check(Game.sensitivity == 2.0 and Game.fov == 90.0, "les réglettes changent la sensibilité et le FOV")
	await _open("night")
	var player: Player = main.player
	await _frames(60)
	check(absf(player.camera.fov - 90.0) < 1.0, "le champ de vision suit (%.0f°)" % player.camera.fov)
	var zoom := InputEventKey.new()
	zoom.physical_keycode = KEY_V
	check(zoom.is_action("zoom"), "V zoome")
	Input.action_press("zoom")
	await _frames(40)
	check(player.camera.fov < 30.0, "le zoom rapproche (%.0f°)" % player.camera.fov)
	Input.action_release("zoom")
	await _frames(60)
	check(absf(player.camera.fov - 90.0) < 3.0, "le relâcher revient")
	var turn := func(finger: float) -> float:
		var from := player.rotation.y
		Game.look_delta = Vector2(finger, 0)
		await _frames(2)
		return absf(angle_difference(from, player.rotation.y))
	var fast: float = await turn.call(40.0)
	Game.sensitivity = 1.0
	Game.fov = 75.0
	check(absf(fast - 2.0 * await turn.call(40.0)) < 0.01, "deux fois plus sensible, on tourne deux fois plus")
	# Stick droit de la manette.
	var yaw := player.rotation.y
	var place := player.global_position
	_stick(JOY_AXIS_RIGHT_X, 1.0)
	await _frames(20)
	_stick(JOY_AXIS_RIGHT_X, 0.0)
	check(angle_difference(yaw, player.rotation.y) < -0.5 and player.global_position.distance_to(place) < 0.3, "le stick droit regarde, sans marcher")
	_stick(JOY_AXIS_RIGHT_Y, -1.0)
	await _frames(20)
	_stick(JOY_AXIS_RIGHT_Y, 0.0)
	check(player.camera.rotation.x > 0.3, "vers le haut aussi")
	yaw = player.rotation.y
	_stick(JOY_AXIS_LEFT_Y, -1.0)
	await _frames(30)
	_stick(JOY_AXIS_LEFT_Y, 0.0)
	check(player.global_position.distance_to(place) > 0.5 and is_equal_approx(yaw, player.rotation.y), "le stick gauche marche, sans tourner")
	Controls.reset()


func _stick(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


## Touches de la version 0.7, et passage depuis les anciennes.
func _test_new_keys() -> void:
	Controls.reset()
	var hit := func(action: String, code: int, location := KEY_LOCATION_UNSPECIFIED) -> bool:
		if code < 0:
			var click := InputEventMouseButton.new()
			click.button_index = -code as MouseButton
			return click.is_action(action)
		var key := InputEventKey.new()
		key.physical_keycode = code as Key
		key.location = location
		return key.is_action(action)
	check(hit.call("run", KEY_X) and hit.call("forward", KEY_W) and hit.call("interact", -MOUSE_BUTTON_RIGHT), "W avance, X court, clic droit agit")
	check(hit.call("crouch", KEY_SHIFT, KEY_LOCATION_LEFT) and hit.call("swap", KEY_Z), "Maj gauche accroupit, Z change de main")
	var slots: Array[int] = [-MOUSE_BUTTON_XBUTTON2, KEY_SECTION, KEY_E, KEY_R, KEY_F, KEY_C, KEY_G, KEY_Q, -MOUSE_BUTTON_XBUTTON1]
	check(range(9).all(func(i: int) -> bool: return hit.call("slot_%d" % (i + 1), slots[i])), "les neuf cases ont leurs touches")
	check(Controls.name_of("slot_1") == "Souris 5" and Controls.name_of("slot_9") == "Souris 4" and Controls.name_of("slot_2") == "<" and Controls.name_of("crouch") == "Maj gauche", "elles sont bien nommées")
	var french := Controls._defaults(true)
	check(french.forward == [KEY_Z, KEY_UP] and french.swap == [KEY_W] and french.view == [KEY_4] and not french.slot_4.has(KEY_4), "clavier français : W avance, Z change de main, ' change la vue")
	for table: Dictionary in [french, Controls._defaults(false)]:
		var all := []
		for list: Array in table.values():
			all.append_array(list)
		check(all.all(func(code: int) -> bool: return all.count(code) == 1), "aucune touche pour deux actions")
	# Un joueur de la 0.6 : ses choix restent, les touches d'origine changent.
	var old := ConfigFile.new()
	for entry: Array in [["forward", [KEY_W, KEY_UP]], ["run", [KEY_SHIFT]], ["interact", [KEY_E]], ["lamp", [KEY_L]], ["slot_3", [KEY_3, KEY_KP_3]], ["chat", [KEY_Y]]]:
		old.set_value("controls", entry[0], entry[1])
	Controls.load_from(old)
	check(Controls.keys.run == [KEY_X] and Controls.keys.interact == [-MOUSE_BUTTON_RIGHT] and Controls.keys.slot_3[0] == KEY_E, "les nouvelles touches remplacent les anciennes")
	old.set_value("controls", "forward", [KEY_Z, KEY_UP])
	old.set_value("controls", "crouch", [KEY_SHIFT, KEY_C])
	Controls.load_from(old)
	check(Controls.keys.forward == [KEY_Z, KEY_UP] and Controls.keys.crouch == [KEY_SHIFT] and Controls.keys.slot_6[0] == KEY_C, "les anciens secours libèrent leur touche")
	check(Controls.keys.lamp == [KEY_L] and Controls.keys.chat == [KEY_Y], "sauf celles que le joueur avait choisies")
	# Depuis la 0.8 : Maj droite devient Maj gauche, sauf si elle sert déjà.
	var last := ConfigFile.new()
	last.set_value("controls", "version", 3)
	last.set_value("controls", "crouch", [KEY_SHIFT | Controls.RIGHT_SIDE])
	Controls.load_from(last)
	check(Controls.keys.crouch == [KEY_SHIFT], "s'accroupir passe à Maj gauche après la mise à jour")
	last.set_value("controls", "run", [KEY_SHIFT])
	Controls.load_from(last)
	check(Controls.keys.run == [KEY_SHIFT] and Controls.keys.crouch == [KEY_SHIFT | Controls.RIGHT_SIDE], "sans prendre une touche déjà choisie")
	last.set_value("controls", "run", [KEY_X])
	last.set_value("controls", "crouch", [KEY_K])
	Controls.load_from(last)
	check(Controls.keys.crouch == [KEY_K], "ni changer un choix du joueur")
	last.set_value("controls", "version", 4)
	last.set_value("controls", "crouch", [KEY_SHIFT | Controls.RIGHT_SIDE])
	Controls.load_from(last)
	check(Controls.keys.crouch == [KEY_SHIFT | Controls.RIGHT_SIDE], "Maj droite choisie depuis la 0.9 est gardée")
	# Clavier français de la 0.10 : Z quitte « avancer » pour échanger les mains.
	var usual: Dictionary = Controls.DEFAULTS
	Controls.DEFAULTS = french
	last.set_value("controls", "version", 5)
	last.set_value("controls", "forward", [KEY_Z, KEY_W, KEY_UP])
	last.set_value("controls", "swap", [KEY_H])
	Controls.load_from(last)
	check(Controls.keys.forward == [KEY_Z, KEY_UP] and Controls.keys.swap == [KEY_W], "après la mise à jour, Z change de main et W avance toujours")
	last.set_value("controls", "forward", [KEY_W, KEY_UP])
	Controls.load_from(last)
	check(Controls.keys.forward == [KEY_W, KEY_UP] and Controls.keys.swap == [KEY_H], "qui a choisi Z pour avancer garde H")
	Controls.DEFAULTS = usual
	var azerty := Controls._defaults(true)
	check(azerty.players == [KEY_7] and KEY_7 not in azerty.slot_7 and azerty.slot_7[0] == KEY_G, "clavier français : « è » montre les joueurs")
	Controls.reset()
	Controls.assign("crouch", KEY_SHIFT | Controls.RIGHT_SIDE)
	Controls.assign("run", KEY_SHIFT)
	var saved := ConfigFile.new()
	Controls.save_to(saved)
	Controls.reset()
	Controls.load_from(saved)
	check(Controls.keys.run[0] == KEY_SHIFT, "un choix fait depuis est gardé, même s'il ressemble à l'ancien")
	check(hit.call("run", KEY_SHIFT, KEY_LOCATION_LEFT) and not hit.call("run", KEY_SHIFT, KEY_LOCATION_RIGHT), "les deux touches Maj ne se mélangent pas")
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
		check(await _room_open(CODE), "l'hôte a ouvert le salon")
		check(Net._open_room(CODE, true), "on demande un code déjà pris")
		check(await _until(func() -> bool: return Net.room != CODE and Net._joining == 0.0 and Net.online, 600), "un autre code est tiré")
		check(Net.join_online(CODE), "connexion avec le code")
	Net.lost.disconnect(note)


## Attend qu'un salon existe, sans y entrer : avec une fausse version, le relais
## répond « version » s'il existe, « none » sinon.
func _room_open(code: String) -> bool:
	for i in 60:
		var probe := RelayPeer.new()
		probe.open(Net.relay_url, code, false, "sonde")
		while probe._status != MultiplayerPeer.CONNECTION_DISCONNECTED:
			probe._poll()
			await get_tree().process_frame
		if probe.refusal == "version":
			return true
		await get_tree().create_timer(0.3).timeout
	return false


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
	if not hosting: # Appareil lent : il charge chaque phase après l'hôte.
		Net.travelling.connect(func(_next: String, _seed: int) -> void: OS.delay_msec(1500))
	var lines: Array[String] = []
	Net.chat_received.connect(func(author: String, text: String, _color: Color) -> void: lines.append(author + "|" + text))
	if online:
		var error := await Account.register("Craftor", "motdepasse") if hosting else await Account.register("Testeur", "motdepasse")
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
	# L'invité conduit une moto ; l'hôte le voit assis dessus, puis en descendre.
	var rider: int = foe if hosting else Net.me()
	Net.creative[rider] = true
	var garage: Vehicles = main.level.vehicles
	if hosting:
		check(await _until(func() -> bool: return garage.all.size() == 1 and garage.all.values()[0].driver() == rider, 1200), "l'hôte voit l'autre monter")
		var bike: Vehicle = garage.all.values()[0]
		var from := bike.global_position
		check(await _until(func() -> bool: return bike.global_position.distance_to(from) > 6.0 and _other().global_position.distance_to(bike.seat_at(0).origin) < 0.2, 900), "et rouler, assis dessus")
		check(await _until(func() -> bool: return bike.empty(), 900), "puis descendre")
	else:
		await get_tree().create_timer(1.0).timeout
		main.player.place(Transform3D(Basis.IDENTITY, main.level.ground(Vector3(24, 0, -60)) + Vector3.UP * 0.1))
		await get_tree().create_timer(0.5).timeout
		Net.request("park", [Game.VEHICLES.find("Moto"), main.level.ground(Vector3(24, 0, -63)) + Vector3.UP * 0.1, 0.0])
		check(await _until(func() -> bool: return garage.all.size() == 1, 600), "l'hôte accepte ma moto")
		Net.request("ride", [garage.all.keys()[0]])
		check(await _until(func() -> bool: return main.player.vehicle != null, 600), "je monte")
		await get_tree().create_timer(0.7).timeout
		Input.action_press("forward")
		await get_tree().create_timer(1.6).timeout
		_release()
		main.player.get_off()
		check(await _until(func() -> bool: return garage.all.values()[0].empty(), 600), "je descends")
	await get_tree().create_timer(1.0).timeout
	Net.creative.clear()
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
	# Les coups de l'hôte mettent l'invité à terre ; l'hôte le réanime.
	check(await _until(func() -> bool: return _other() != null and _other()._known, 60 * 20), "l'autre a fini de charger")
	await get_tree().create_timer(1.0).timeout
	if hosting:
		main.player.look_at(Vector3(_other().global_position.x, main.player.global_position.y, _other().global_position.z))
		var gap: float = main.player.global_position.distance_to(_other().global_position)
		var shared := []
		var spy := func(_sender: int, what: String, _args: Array) -> void: shared.append(what)
		Net.shared.connect(spy)
		main.player.punch()
		check(shared.has("hit"), "le coup de poing touche (%.1f m, %s, mode %d, moi %d)" % [gap, _other().can_fall(), _other().mode, main.player.mode])
		Net.shared.disconnect(spy)
		await get_tree().create_timer(0.6).timeout
		check(not level.downed.has(foe), "un coup ne renverse pas")
		for i in 9:
			await get_tree().create_timer(0.1).timeout
			if i == 7:
				check(not level.downed.has(foe), "huit coups non plus")
			Net.share("hit", [foe, Vector3.ZERO])
	else:
		check(await _until(func() -> bool: return Game.health <= 90.0, 900), "un coup retire 10 %")
	check(await _until(func() -> bool: return level.downed.size() == 1, 1200), "à 0 %%, l'invité est à terre chez les deux (vie %.0f)" % Game.health)
	await get_tree().create_timer(1.0).timeout
	if hosting:
		check(Game.chances == 4, "l'autre est debout : aucune chance perdue")
		var fallen: Corpse = level.downed[foe]
		main.player.place(Transform3D(Basis.IDENTITY, Maze.world(Maze.cell_of(fallen.torso().global_position)) + Vector3.UP * 0.05))
		main.player.reviving = fallen
		Input.action_press("interact")
		check(await _until(func() -> bool: return level.downed.is_empty(), 60 * 6), "garder Agir le réanime")
		Input.action_release("interact")
	else:
		check(main.player.mode == Player.Mode.DEAD and main.player.outer.current, "à terre, je vois mon corps")
		check(await _until(func() -> bool: return main.player.mode == Player.Mode.WALK, 60 * 20), "je suis réanimé")
		check(Game.health == 50.0, "avec la moitié de la vie")
	check(await _until(func() -> bool: return _other().mode != Player.Mode.DEAD and level.downed.is_empty(), 600), "tout le monde est debout")
	await get_tree().create_timer(2.5).timeout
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
		var error := await Account.register(name, "motdepasse")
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
	var mine := func(who: int) -> bool: return level.loot.things.all(func(thing: Dictionary) -> bool: return thing.holder == who)
	var guest: int = foe if hosting else Net.me()
	level.loot.set_physics_process(false)
	if hosting:
		for i in level.loot.things.size():
			level.loot.reveal(i)
	check(await _until(func() -> bool: return mine.call(Loot.LYING), 600), "les cachettes s'ouvrent chez les deux")
	if not hosting:
		_take_all()
	check(await _until(func() -> bool: return mine.call(guest), 600), "les objets disparaissent chez les deux")
	check(Game.items.size() == (0 if hosting else 5), "un objet n'appartient qu'à un joueur")
	# Capture de l'invité, décidée par l'hôte : ses objets tombent.
	await get_tree().create_timer(0.5).timeout
	if hosting:
		level._on_caught(_other())
		level.santa.active = false
	check(await _until(func() -> bool: return level.downed.has(guest), 600), "la capture est partagée")
	check(await _until(func() -> bool: return mine.call(Loot.LYING), 300) and Game.items.is_empty(), "ses objets tombent chez les deux")
	await get_tree().create_timer(1.5).timeout
	var corpse: Corpse = level.downed[guest]
	var lying := corpse.torso().global_position
	if hosting:
		await get_tree().create_timer(0.6).timeout
		# Vers le milieu de la grande salle : loin des murs et des meubles.
		var open_side := (Maze.world(Vector2i(5, 5)) - lying) * Vector3(1, 0, 1)
		for i in 30:
			Net.share("drag", [corpse.id, corpse.torso().global_position + open_side.limit_length(0.8) + Vector3.UP * 0.2], true)
			await get_tree().create_timer(0.05).timeout
	check(await _until(func() -> bool: return corpse.torso().global_position.distance_to(lying) > 0.6, 600), "le corps traîné bouge chez les deux")
	await get_tree().create_timer(0.7).timeout
	# Plus personne debout : une chance de moins, et tout le monde repart.
	if hosting:
		main.player.hurt(Vector3.ZERO)
		Game.health = 10.0
		main.player.hurt(Vector3.ZERO)
	check(await _until(func() -> bool: return Game.chances == 3, 900), "tous à terre : une chance de moins")
	check(await _until(func() -> bool: return main.player.mode == Player.Mode.WALK and Game.health == 100.0, 300), "chacun repart de l'entrée")
	await get_tree().create_timer(0.7).timeout
	if hosting:
		level.santa.active = false
	else:
		_take_all()
		await _until(func() -> bool: return Game.items.size() == 5, 600)
		for i in 3:
			level._try_exit()
			await get_tree().create_timer(0.3).timeout
	check(await _until(func() -> bool: return level.remaining.is_empty(), 900), "les serrures s'ouvrent chez les deux")
	if not hosting:
		level._try_exit()
	check(await _in_phase("descent"), "évasion à deux")
	check(await _until(func() -> bool: return main.level.others.size() == 1 and main.level.others.values()[0].visible, 600), "chacun voit la motoneige de l'autre")
	# L'hôte percute l'invité : seul l'invité explose, et les deux le voient.
	if hosting:
		main.level._safe = 999.0
		await get_tree().create_timer(0.3).timeout
		Net.share("ram", [foe])
		check(await _until(func() -> bool: return main.level._flying.size() > 0, 900), "je vois l'autre exploser")
		check(main.level.blasts == 0, "pas moi")
	else:
		main.level._safe = 0.0
		check(await _until(func() -> bool: return main.level.blasts > 0, 900), "percuté, j'explose")
	await get_tree().create_timer(0.5).timeout
	var reasons: Array[String] = []
	Net.lost.connect(func(reason: String) -> void: reasons.append(reason))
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
	if online and hosting:
		await get_tree().create_timer(0.5).timeout
		Net.kick(foe)
	elif online:
		check(await _until(func() -> bool: return reasons.size() == 1, 900) and reasons[0].contains("retiré"), "expulsé avec une explication %s" % [reasons])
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
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(4, 9)) + Vector3.UP * 0.05))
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
	player.place(Transform3D(Basis.IDENTITY, Maze.world(Vector2i(4, 9)) + Vector3(0, 0.05, 0.9)))
	await _frames(5)
	check(not main.level._is_wall(Maze.cell_of(player.outer.global_position)), "la caméra reste dans le couloir")
	# De dos, on ramasse ce qui est au centre de l'écran.
	main.level.loot.set_physics_process(false)
	var it: Interactable = main.level.loot.things[3].node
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


func _take_all() -> void:
	for i in main.level.loot.things.size():
		main.level.loot.reveal(i)
		Net.request("take", [i])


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
	_take_all()
	await _frames(2)
	check(Game.slots[0] == "Pied-de-biche" and Game.slots[2] == "Clé du garage", "les objets remplissent la barre")
	Input.action_press("players")
	await _frames(3)
	check(main.hud.who.visible and main.hud.who.rows().size() == 1 and main.hud.who.rows()[0][1].contains("toi"), "une touche montre les joueurs")
	Input.action_release("players")
	await _frames(3)
	check(not main.hud.who.visible, "tant qu'on la garde")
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
	_click(bar.cell(6).get_center(), false)
	check(Game.slots[6] == "Pied-de-biche" and Game.slots[0].is_empty(), "glisser un objet")
	for down: bool in [true, false]:
		_click(bar.cell(6).get_center(), down)
	for down: bool in [true, false]:
		_click(bar.cell(12).get_center(), down)
	check(Game.slots[12] == "Pied-de-biche", "cliquer puis cliquer, jusque dans le sac")
	_click(bar.cell(1).get_center(), true)
	_click(bar.cell(2).get_center(), false)
	check(Game.slots[1] == "Clé du garage" and Game.slots[2] == "Fusible", "deux objets échangent leur place")
	await _press(KEY_ESCAPE)
	check(not bar.opened and main.phase == "chalet" and not main.hud.menu_open(), "Échap ferme l'inventaire, sans mettre en pause")
	# Navigateur : le même Échap relâche aussi la souris, un peu après.
	bar.open()
	main.hud._closed_at = -9999
	await _press(KEY_ESCAPE)
	Game.on_web = true
	main._held_mouse = true
	main._watch_mouse()
	check(not bar.opened and not main.hud.menu_open(), "dans un navigateur non plus")
	main.hud._closed_at = -9999
	main._held_mouse = true
	main._watch_mouse()
	Game.on_web = false
	check(main.hud.menu_open(), "hors inventaire, la souris relâchée met en pause")
	main.hud.go_back()
	Controls.assign("pause", KEY_P)
	bar.open()
	await _press(KEY_P)
	check(not bar.opened and not main.hud.menu_open(), "la touche de pause choisie ferme aussi l'inventaire")
	Controls.reset()
	bar.open()
	main._notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not bar.opened and not main.hud.menu_open(), "le bouton Retour d'Android aussi")
	check(Game.items.size() == 5 and Game.use_item("Pied-de-biche") and Game.items.size() == 4, "un objet rangé dans le sac reste utilisable")
	var player: Player = main.player
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(3, 7)) + Vector3.UP * 0.05))
	Input.action_press("forward")
	Input.action_press("run")
	await _frames(60)
	_release()
	check(player.stamina < 0.95 and bar.player == player, "la barre de sprint se vide en courant")
	# Jeter un objet : le lâcher hors du cadre de l'inventaire.
	var loot: Loot = main.level.loot
	var away := Vector2(30, bar.size.y / 2)
	bar.open()
	check(Game.slots.slice(Game.GEAR).all(func(item: String) -> bool: return item.is_empty()), "rien de porté au départ")
	_click(bar.cell(3).get_center(), true)
	_click(bar.cell(Game.GEAR).get_center(), false)
	check(Game.slots[3] == "Clé du grenier" and Game.slots[Game.GEAR].is_empty(), "une clé ne va pas dans l'armure")
	_click(bar.cell(3).get_center(), true)
	_click(bar.cell(Game.OFFHAND).get_center(), false)
	check(Game.slots[Game.OFFHAND] == "Clé du grenier" and bar.cell(Game.OFFHAND).end.x < bar.cell(0).position.x and bar.cell(Game.GEAR).position.x > 0.0, "mais dans la seconde main, à gauche de la barre")
	Game.swap_slots(Game.OFFHAND, 3)
	# Fermé, l'armure portée se serre vers la seconde main ; deux écarts égaux.
	var kept := Game.slots.duplicate()
	bar.opened = false
	Game.slots[Game.GEAR] = "Casque"
	Game.slots[Game.GEAR + 2] = "Pantalon"
	var hand := bar.cell(Game.OFFHAND)
	var last := bar.cell(Game.GEAR + 2)
	check(is_equal_approx(hand.position.x - last.end.x, bar.cell(0).position.x - hand.end.x) and hand.position.x - last.end.x > 12.0, "même écart de chaque côté de la seconde main")
	check(is_equal_approx(last.position.x - bar.cell(Game.GEAR).end.x, Hotbar.GAP), "les pièces portées se touchent, sans trou")
	Game.slots[Game.GEAR + 2] = ""
	check(bar.cell(Game.GEAR) == last, "une seule pièce prend la place la plus à droite")
	Game.slots.assign(kept)
	bar.opened = true
	check(bar.outside(away) and not bar.outside(bar.cell(12).get_center()) and not bar.outside(bar.cell(3).get_center()), "le dehors est bien dehors")
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(3, 7)) + Vector3.UP * 0.05))
	_click(bar.cell(2).get_center(), true)
	_click(away, false)
	await _frames(2)
	check(loot.things[1].item == "Fusible" and loot.things[1].holder == Loot.LYING and Game.slots[2].is_empty(), "glissé dehors, l'objet est jeté")
	bar.close()
	await _frames(80)
	var gap: Vector3 = loot.things[1].node.global_position - player.global_position
	check(Vector2(gap.x, gap.z).length() > 1.4 and gap.x > 1.0 and absf(gap.y) < 0.4 and loot.things[1].holder == Loot.LYING, "il tombe devant soi, au sol, et y reste (%.1f m)" % gap.length())
	bar.open()
	for spot: Vector2 in [bar.cell(1).get_center(), away]:
		for down: bool in [true, false]:
			_click(spot, down)
	bar.close()
	await _frames(2)
	check(loot.things[2].holder == Loot.LYING, "cliquer l'objet puis cliquer dehors le jette aussi")
	player.place(Transform3D(Basis(Vector3.UP, PI / 2), player.global_position - Vector3(1.5, 0, 0)))
	await _frames(20)
	player.place(Transform3D(Basis.IDENTITY, loot.things[1].node.global_position + Vector3(0.4, 0, 0)))
	check(await _until(func() -> bool: return loot.things[1].holder == 1 and loot.things[2].holder == 1, 90), "revenir dessus le ramasse")
	# Contre un mur, il ne passe pas à travers.
	player.place(Transform3D(Basis.IDENTITY, Maze.world(Vector2i(3, 7)) + Vector3.UP * 0.05))
	var spot := player.throw_point()
	check(main.level.maze.walkable(Maze.cell_of(spot)), "jamais dans un mur")
	Net.event("thrown", [1, spot, player.eye()])
	await _frames(60)
	check(loot.things[1].holder == Loot.LYING, "tombé à ses pieds, il n'est pas repris aussitôt")
	Game.item_thrown.emit(20)
	check(loot.things.size() == 5, "une case vide ne jette rien")


func _fake_player(at: Vector3) -> Avatar:
	var other := Avatar.create(99, main.level.skiing)
	other.add_to_group("avatars")
	main.add_child(other)
	other._apply(99, [at, 0.0, 0.0, Player.Mode.SKI if main.level.skiing else Player.Mode.WALK, false, false, 0.0, false])
	return other


## Échap : retour, reprise, pause du premier coup.
func _test_escape() -> void:
	main._title()
	var hud: Hud = main.hud
	for screen: Callable in [hud.show_account, hud.show_wardrobe, hud.show_friends, func() -> void: hud._controls.pressed.emit(), hud.show_together, func() -> void: hud._people.pressed.emit()]:
		screen.call()
		check(not hud.at_home(), "un sous-menu est ouvert")
		await _press(KEY_ESCAPE)
		check(hud.at_home(), "Échap revient à l'accueil")
	await _press(KEY_ESCAPE)
	check(hud.at_home(), "à l'accueil, Échap ne fait rien")
	check(hud._together.visible and hud._together.text == "Jouer" and not hud._play.visible and not hud._subtitle.visible, "à l'accueil, un seul bouton Jouer et pas de sous-titre")
	check(is_equal_approx(main._camera.fov, 30.0), "champ de vision de cinéma au menu")
	hud.show_together()
	check(hud._create.visible and hud._with_code.visible and hud._join.visible and not hud._online.visible, "Jouer : créer, rejoindre ou chercher")
	hud._create.pressed.emit()
	check(hud._public.visible and hud._online.visible and not hud.wants_public(), "une partie est privée, sauf si on change l'interrupteur")
	await _frames(2)
	var spot := hud._menu.get_global_rect()
	check(spot.position.x < 80.0 and spot.end.x < hud._root.size.x * 0.6 and absf(spot.get_center().y - hud._root.size.y / 2.0) < 2.0, "le menu est à gauche, centré en hauteur")
	check(not hud._title.visible and hud._profile.text == "Profil", "ni nom du jeu, ni pseudo dans le menu")
	# Sans internet, « Créer la partie » joue hors ligne, sans rien demander.
	var relay: String = Net.relay_url
	Net.relay_url = ""
	hud._online.pressed.emit()
	check(await _until(func() -> bool: return Net.online or main.phase == "ski", 120) and Net.room.is_empty(), "sans internet, la partie se crée hors ligne")
	Net.leave()
	Net.relay_url = relay
	Account.remove_meta("skip")
	await _open("ski")
	main._title()
	hud.show_create()
	for screen: Callable in [hud.show_code, hud.show_join, hud.show_create, func() -> void: hud.show_lobby("salon", true)]:
		screen.call()
		await _press(KEY_ESCAPE)
		check(hud._create.visible and not hud._roster.visible, "Échap revient à « Jouer »")
	hud._controls.pressed.emit()
	hud._panel._wait_for("lamp")
	await _press(KEY_ESCAPE)
	check(hud._panel.visible and hud._panel.waiting.is_empty(), "pendant le choix d'une touche, Échap annule seulement")
	await _open("ski")
	hud.hide_menu()
	await _press(KEY_ESCAPE)
	check(hud.menu_open() and get_tree().paused, "un seul Échap met en pause")
	hud._controls.pressed.emit()
	await _press(KEY_ESCAPE)
	check(hud._play.visible and get_tree().paused, "Échap revient au menu pause")
	await _press(KEY_ESCAPE)
	check(not hud.menu_open() and not get_tree().paused, "Échap reprend la partie")
	# Dans un navigateur, Échap libère la souris sans prévenir le jeu.
	Game.on_web = true
	main._resumed_at = -9999
	main._held_mouse = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main._watch_mouse()
	check(hud.menu_open(), "navigateur : souris libérée, partie en pause")
	await _press(KEY_ESCAPE)
	check(hud.menu_open(), "le même Échap ne referme pas la pause")
	hud._deaf_until = 0
	await _press(KEY_ESCAPE)
	check(not hud.menu_open(), "Échap reprend")
	main._held_mouse = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main._watch_mouse()
	check(not hud.menu_open(), "sans remettre en pause aussitôt")
	main._resumed_at = -9999
	main._held_mouse = true
	main._watch_mouse()
	check(hud.menu_open(), "ensuite, la pause marche de nouveau")
	hud._deaf_until = 0
	Game.on_web = false
	await _press(KEY_ESCAPE)
	check(not get_tree().paused, "et Échap reprend")
	# Appuyer pendant le fondu d'arrivée ne doit pas obliger à recommencer.
	Game.fast = false
	main.go("night")
	main._pause()
	check(main.busy and not hud.menu_open(), "pendant un fondu, le menu attend")
	await _until(func() -> bool: return not main.busy, 60 * 25)
	Game.fast = true
	check(main.phase == "night" and hud.menu_open() and get_tree().paused, "la pause s'ouvre à la fin du fondu")
	await _press(KEY_ESCAPE)
	check(not hud.menu_open() and not get_tree().paused, "puis Échap reprend")
	await _open("win")
	await _press(KEY_ESCAPE)
	check(hud.at_home(), "depuis l'écran de fin, retour à l'accueil")


## Déplacer et agrandir les commandes tactiles.
func _test_pads() -> void:
	main._title()
	var hud: Hud = main.hud
	Game.touch = true
	Game.pads.clear()
	hud.show_home()
	hud._controls.pressed.emit()
	check(hud._panel._sliders.fov.is_visible_in_tree() and not hud._panel._grid.visible, "au doigt, les contrôles règlent la sensibilité et le FOV, sans touches")
	main._title()
	check(hud._pads.visible, "le réglage est proposé au doigt")
	hud._pads.pressed.emit()
	await _frames(3)
	check(hud.editor.opened and hud._touch.visible and not hud._menu.visible, "l'écran de réglage s'ouvre")
	var from: Vector2 = hud.pad("jump").center
	await _finger(0, from, true)
	check(not Input.is_action_pressed("jump"), "toucher un bouton ne l'actionne pas")
	await _slide(0, from, Vector2(-200, -60))
	await _finger(0, from + Vector2(-200, -60), false)
	check(hud.pad("jump").center.distance_to(from + Vector2(-200, -60)) < 2.0, "un bouton se déplace")
	for i in 5:
		hud.editor.resize(0.1)
	check(is_equal_approx(hud.pad("jump").scale, 1.5), "et s'agrandit")
	var stick: Vector2 = hud.pad("joystick").center
	var screen := get_viewport().get_visible_rect().size
	await _finger(0, stick, true)
	await _slide(0, stick, Vector2(screen.x * 0.6 - stick.x, -260))
	await _finger(0, stick, false)
	check(hud.pad("joystick").center.x > screen.x / 2, "le joystick aussi")
	await _press(KEY_ESCAPE)
	check(not hud.editor.opened and hud.at_home(), "Échap valide et revient au menu")
	var copy := ConfigFile.new()
	copy.set_value("tactile", "boutons", Game.pads)
	var read := ConfigFile.new()
	read.parse(copy.encode_to_text())
	check(TouchEditor.clean(read.get_value("tactile", "boutons")) == Game.pads, "le réglage survit à l'enregistrement")
	check(TouchEditor.clean({"jump": [9, -4, 99], "x": "y", 3: []}) == {"jump": [1.0, 0.0, 2.0]}, "un réglage aberrant est corrigé")
	await _open("chalet")
	main.level.santa.active = false
	hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(3)
	var there: Vector2 = hud.pad("jump").center
	await _finger(0, there, true)
	check(Input.is_action_pressed("jump"), "en jeu, il marche à sa nouvelle place")
	await _finger(0, there, false)
	check(not Input.is_action_pressed("jump"), "et se relâche")
	stick = hud.pad("joystick").center
	await _finger(1, stick, true)
	await _slide(1, stick, Vector2(0, -90))
	check(Game.joystick.y < -0.9, "joystick à droite : il répond")
	await _finger(1, stick, false)
	hud.editor.reset()
	check(Game.pads.is_empty() and hud.pad("jump").center.distance_to(from) < 1.0, "retour aux places par défaut")
	Game.touch = false


## Objets lâchés, ramassés en passant, jamais dupliqués.
func _test_loot() -> void:
	await _open("chalet")
	var level: Node = main.level
	var player: Player = main.player
	var loot: Loot = level.loot
	level.santa.active = false
	_take_all()
	check(Game.items.size() == 5 and loot.carried(1).size() == 5, "tout est porté")
	var here := Maze.world(Vector2i(Maze.SHIFT + 12, 4))
	player.place(Transform3D(Basis.IDENTITY, here + Vector3.UP * 0.05))
	await _frames(5)
	level.death(1, Vector3.UP)
	check(Game.items.is_empty() and loot.things.all(func(thing: Dictionary) -> bool: return thing.holder == Loot.LYING), "à la mort, tout tombe")
	check(loot.things.all(func(thing: Dictionary) -> bool: return Vector2(thing.node.position.x - here.x, thing.node.position.z - here.z).length() < 0.6 and absf(thing.node.position.y - here.y) < 0.4), "là où on est mort, à l'étage")
	await _frames(20)
	check(Game.items.is_empty() and player.mode == Player.Mode.WALK, "réveillé à l'entrée, sans objets")
	player.place(Transform3D(Basis.IDENTITY, here + Vector3(0, 0.05, 0.6)))
	check(await _until(func() -> bool: return Game.items.size() == 5, 60), "passer à côté les récupère")
	check(loot.things.size() == 5, "aucun objet dupliqué")
	Net.event("dropped", [1, here + Vector3(0, 0, -2.0 * Maze.CELL)])
	await _frames(40)
	check(Game.items.is_empty(), "trop loin, ou derrière un mur : rien")
	Game.slots.fill("x")
	player.place(Transform3D(Basis.IDENTITY, loot.things[0].node.position + Vector3(0, 0.05, 0.3)))
	await _frames(30)
	check(loot.things[0].holder == Loot.LYING, "sac plein : l'objet reste au sol")
	Game.clear_items()


## Barre de vie, effets, mort, réanimation.
func _test_life() -> void:
	await _open("chalet")
	var level: Node = main.level
	var player: Player = main.player
	var hud: Hud = main.hud
	level.santa.active = false
	hud.hide_menu()
	var here := Maze.world(Vector2i(3, 7)) + Vector3.UP * 0.05
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), here))
	var other := _fake_player(here + Vector3(1.2, 0, 0))
	await _frames(3)
	check(Game.health == 100.0 and hud._health.visible and hud._health.box().position.x < 40 and hud._health.box().position.y < 40, "barre de vie pleine, en haut à gauche")
	Net.creative[1] = true
	await _frames(2)
	check(not hud._health.visible, "cachée en créatif")
	Net.creative.clear()
	await _frames(2)
	var shade := func(part: float) -> Color: return HealthBar.color_at(part)
	check(shade.call(1.0).g > shade.call(1.0).r and shade.call(0.66).r > 0.9 and shade.call(0.66).g > 0.75 and shade.call(0.33).g > 0.4 and shade.call(0.33).g < 0.7 and shade.call(0.0).g < 0.3, "verte, puis jaune, orange et rouge")
	Game.last_rumble = 0.0
	main._on_shared(99, "hit", [1, Vector3(1, 1, 0)])
	check(Game.last_rumble == 0.6, "un coup fait vibrer")
	var tinted := func(figure: Figure) -> bool: return (figure._parts[0] as MeshInstance3D).material_overlay != null
	main._on_shared(99, "hit", [99, Vector3(1, 1, 0)])
	check(tinted.call(player.figure) and tinted.call(other._figure) and hud._danger._blow.color.a == 0.5, "celui qui est frappé devient rouge")
	await _frames(45)
	check(not tinted.call(player.figure) and not tinted.call(other._figure) and hud._danger._blow.color.a == 0.0, "une demi-seconde seulement")
	Game.health = 90.0
	for i in 5:
		main._on_shared(99, "hit", [1, Vector3(1, 1, 0)])
	check(Game.health == 40.0 and player.mode == Player.Mode.WALK, "six coups : 40 %, toujours debout")
	await _frames(5)
	check(not hud._danger._veil.visible and hud._quake == 0.0, "au-dessus de 30 %, aucun effet")
	main._on_shared(99, "hit", [1, Vector3(1, 1, 0)])
	check(hud._quake > 0.9, "à 30 %, l'interface tremble au coup")
	await _frames(30)
	check(hud._danger.strength > 0.4 and hud._danger._veil.visible, "bords rouges et air qui tremble")
	check(hud._danger._next > 0.0 and Sfx._pool.any(func(voice: AudioStreamPlayer) -> bool: return voice.stream == Sfx.streams["heart"]), "le cœur bat")
	check(await _until(func() -> bool: return hud._quake == 0.0 and hud.offset == Vector2.ZERO, 120), "l'interface se calme")
	for i in 2:
		main._on_shared(99, "hit", [1, Vector3(1, 1, 0)])
	check(player.mode == Player.Mode.WALK, "à 10 %, encore debout")
	Net.online = true # Un second joueur est debout : pas de défaite.
	Game.fast = false
	main._on_shared(99, "hit", [1, Vector3(1, 1, 0)])
	check(Game.health == 0.0 and player.mode == Player.Mode.DEAD and level.downed.has(1), "à 0 %, ragdoll")
	check(Game.last_rumble == 1.0, "mourir fait vibrer plus fort")
	await _frames(5)
	check(player.outer.current and hud._down.visible, "troisième personne sur son propre corps")
	await _frames(60)
	check(player.mode == Player.Mode.DEAD, "on reste à terre")
	main._on_shared(99, "revive", [5])
	check(player.mode == Player.Mode.DEAD, "réanimer un inconnu ne fait rien")
	other._goal = level.downed[1].torso().global_position
	other.global_position = other._goal
	main._on_shared(99, "revive", [1])
	check(player.mode == Player.Mode.WALK and Game.health == 50.0 and level.downed.is_empty(), "réanimé, avec la moitié de sa vie")
	check(level._stains.size() == 1 and level.corpses.is_empty(), "il ne reste que le sang")
	Net.online = false
	Game.fast = true
	Game._hurt_at = -20000
	await _frames(60)
	check(Game.health > 52.0, "au calme, la vie revient")
	# Je réanime l'autre en gardant Agir ; une pression courte le traîne.
	other._goal = here + Vector3(1.2, 0, 0)
	other.global_position = other._goal
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), here))
	player._grace = 0.0
	level.death(99, Vector3.ZERO)
	other.mode = Player.Mode.DEAD
	await _frames(60)
	_aim_at(player, level.downed[99].torso().global_position)
	await _frames(3)
	check(player.target == level.downed[99].handle and player.target.prompt.begins_with("Réanimer"), "on peut viser le joueur à terre")
	Input.action_press("interact")
	player.interact()
	await _frames(5)
	_release()
	await _frames(3)
	check(player.dragging == level.downed[99], "pression courte : on le traîne")
	player.interact()
	await _frames(3)
	Input.action_press("interact")
	player.interact()
	check(await _until(func() -> bool: return level.downed.is_empty(), 240), "pression longue : on le réanime")
	_release()
	# Personne ne vient : retour à l'entrée au bout d'une minute, contre une chance.
	Game.chances = 2
	other.mode = Player.Mode.WALK
	level.death(99, Vector3.ZERO)
	level._down_for[99] = level.RESPAWN - 0.5
	await _frames(5)
	check(level.downed.has(99) and Game.chances == 2, "avant une minute, rien")
	check(await _until(func() -> bool: return level.downed.is_empty(), 60) and Game.chances == 1, "au bout d'une minute, il revient contre une chance")
	other.mode = Player.Mode.WALK
	level.death(99, Vector3.ZERO)
	level._down_for[99] = level.RESPAWN - 0.1
	await _frames(20)
	check(level.downed.has(99) and Game.chances == 1, "la dernière chance ne se dépense pas seule")
	Game.fast = false
	level.death(1, Vector3.ZERO)
	await _frames(5)
	level._respawn(1, 1)
	Game.fast = true
	check(player.mode == Player.Mode.WALK and player.global_position.distance_to(level.spawn().origin) < 2.0, "on revient à l'entrée")
	other.free()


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
	main._on_shared(99, "bump", [1, Vector3(0, 4, 5)])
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
	var hall := Maze.world(Vector2i(3, 7)) + Vector3.UP * 0.05
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), hall))
	other = _fake_player(hall + Vector3(1.2, 0, 0))
	await _frames(3)
	var hits: Array[int] = []
	var note := func(_sender: int, what: String, args: Array) -> void:
		if what == "hit":
			hits.append(args[0])
	Net.shared.connect(note)
	player.punch()
	check(hits == [99] and not other.fallen(), "un coup de poing touche sans renverser")
	player.rotation.y = PI / 2
	await _frames(40)
	player.punch()
	check(hits.size() == 1, "frapper dans le vide ne touche personne")
	Net.shared.disconnect(note)
	other.free()
	# Mort : le corps reste, la flaque grandit, la traîner l'étale.
	Game.chances = 9
	level.death(1, Vector3.UP)
	var corpse: Corpse = level.corpses.values()[0]
	check(Game.chances == 8 and player.mode == Player.Mode.WALK and player.global_position.distance_to(level.spawn().origin) < 1.5, "seul et à terre : une chance de moins, retour au départ")
	check(await _until(func() -> bool: return corpse.pool_radius() > 0.05, 600), "du sang apparaît")
	var small := corpse.pool_radius()
	await _frames(240)
	check(corpse.pool_radius() > small * 1.5, "la flaque s'étend (%.2f m puis %.2f m)" % [small, corpse.pool_radius()])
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
	# Marcher dessus le pousse, sans rien tenir.
	body = corpse.torso().global_position
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Maze.cell_of(body)) + Vector3(-1.8, 0.05, body.z - Maze.world(Maze.cell_of(body)).z)))
	Input.action_press("forward")
	await _frames(90)
	_release()
	check(corpse.torso().global_position.x > body.x + 0.4 and player.dragging == null, "marcher dessus pousse le corps (%.1f m)" % (corpse.torso().global_position.x - body.x))
	Game.chances = 20
	for i in Level.MAX_CORPSES + 2:
		level.death(1, Vector3.UP)
	check(level.corpses.size() == Level.MAX_CORPSES, "le nombre de cadavres est limité")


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
	# Tab propose les pseudos des joueurs connectés, l'un après l'autre.
	var mine := Account.title
	Account.title = "Craftor"
	chat.entry.text = "/tp cr"
	chat.entry.caret_column = 6
	await _press(KEY_TAB)
	check(chat.entry.text == "/tp Craftor" and chat._hint.text == "[Craftor]", "Tab complète le pseudo (%s)" % chat.entry.text)
	check(chat.entry.has_focus(), "sans quitter le chat")
	chat._names.assign(["Craftor", "Lila"])
	await _press(KEY_TAB)
	check(chat.entry.text == "/tp Lila", "Tab encore : le joueur suivant")
	await _press(KEY_TAB)
	check(chat.entry.text == "/tp Craftor", "puis on revient au premier")
	chat.entry.text = "xyz"
	chat._forget_names()
	chat.entry.caret_column = 3
	await _press(KEY_TAB)
	check(chat.entry.text == "xyz", "aucun joueur : le texte ne change pas")
	Account.title = mine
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
	for code: Key in [KEY_KP_DIVIDE, KEY_SLASH]:
		var press := InputEventKey.new()
		press.keycode = code
		press.pressed = true
		Input.parse_input_event(press)
		await _frames(3)
		check(chat.opened and chat.entry.text == "/", "aussi avec %s" % OS.get_keycode_string(code))
		await _press(KEY_ESCAPE)
	var refusal := "|Les commandes sont réservées aux admins."
	var commands := Commands.new(main)
	for name in commands.list:
		if Commands.for_host("/" + name) or name == "code":
			continue # Permise à celui qui a créé la partie.
		lines.clear()
		await _type("/%s moi" % name)
		check(lines == [refusal], "/%s refusée sans être admin" % name)
	lines.clear()
	Net.room = "123456"
	await _type("/code")
	Net.room = ""
	await _type("/code")
	check(lines.size() == 2 and lines[0].contains("123 456") and lines[1].contains("pas de code"), "/code, pour tout le monde %s" % [lines])
	Account.admin = true
	var guest := _fake_player(main.player.global_position + Vector3(2, 0, 0))
	Net._names[99] = "Lila"
	var moved := []
	var watch := func(what: String, args: Array) -> void:
		if what == "tp":
			moved.append(args[0])
	Net.effected.connect(watch)
	Net.effect("tp", [1, main.player.global_position])
	await _type("/tpall")
	check(moved == [1], "/tpall ne déplace pas celui qui la tape")
	await _type("/tphere")
	check(lines[-1].contains("Utilisation"), "/tphere explique son usage")
	Net.effected.disconnect(watch)
	Net._names.erase(99)
	guest.free()
	lines.clear()
	await _type("/aide")
	check(lines.size() == 1 and lines[0].contains("/kick"), "/aide pour un admin")
	await _type("/chances 6")
	check(Game.chances == 6, "/chances")
	await _type("/vitesse 2 moi")
	check(main.player.speed_factor == 2.0, "/vitesse")
	await _type("/donner tout")
	check(Game.items.size() == 5, "/donner")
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
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(3, 7)) + Vector3.UP * 0.05))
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
	check(player.global_position.y > 8.0, "Espace monte, à travers le plafond (%.2f m)" % player.global_position.y)
	var height := player.global_position.y
	await _frames(60)
	check(absf(player.global_position.y - height) < 1.0, "on reste en l'air sans rien toucher")
	# À travers un mur, puis impossible de se poser dedans.
	player.place(Transform3D(Basis(Vector3.UP, PI / 2), Maze.world(Vector2i(1, 7)) + Vector3.UP * 0.3))
	Input.action_press("forward")
	await _until(func() -> bool: return player.global_position.x < 0.3, 90)
	_release()
	check(player.global_position.x < 0.3, "en vol, on traverse les murs")
	await _double_jump()
	check(player.flying, "on ne se pose pas dans un mur")
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(3, 7)) + Vector3.UP * 0.8))
	await _frames(2)
	await _double_jump()
	check(not player.flying, "deux sauts encore : on retombe")
	await _until(func() -> bool: return player.is_on_floor(), 90)
	await _double_jump()
	await _frames(20)
	Input.action_press("crouch")
	await _until(func() -> bool: return not player.flying, 120)
	_release()
	await _frames(4)
	check(not player.flying and player.is_on_floor(), "s'accroupir fait descendre et se poser")
	level.santa.global_position = player.global_position + Vector3(0.5, 0, 0)
	check(not level.santa.touches(player) and not level.santa.sees(player), "le Père Noël ignore un joueur créatif")
	bar.open()
	_click(bar.creative_button().get_center(), true)
	check(bar.catalog_open() and Game.ITEMS.slice(0, 3) == level.LOCKS.keys(), "la page créative montre tous les objets")
	for i in Game.ITEMS.size():
		for down: bool in [true, false]:
			_click(bar.catalog_box(i).get_center(), down)
	await _frames(2)
	check(Game.items == Game.ITEMS, "toucher un objet le donne %s" % [Game.items])
	bar.close()
	check(not level.loot.things.slice(0, 5).any(func(thing: Dictionary) -> bool: return thing.item == Game.CAPE), "la cape n'est pas posée sur la carte")
	check(level.loot.things.slice(0, 5).all(func(thing: Dictionary) -> bool: return thing.holder in [Loot.LYING, Loot.HIDDEN]), "ceux du chalet restent à leur place")
	check(Game.slots.size() == 32, "neuf cases, le sac, l'armure et la seconde main")
	await _type("/gm 0")
	check(not Net.is_creative(1) and not player.flying, "/gm 0 revient en survie")
	check(level.santa.touches(player), "le Père Noël redevient dangereux")
	# Cape d'invisibilité : clic droit pour l'enfiler, à la place du plastron.
	var use := InputEventMouseButton.new()
	use.button_index = MOUSE_BUTTON_RIGHT
	use.pressed = true
	player.target = null
	player._unhandled_input(use)
	check(not player.invisible, "sans la cape en main, le clic droit ne cache pas")
	var chest := Game.GEAR + 1
	bar.select(0)
	Game.swap_slots(0, Game.slots.find("Plastron"))
	player._unhandled_input(use)
	check(Game.slots[chest] == "Plastron" and Game.slots[0].is_empty() and Game.worn() == 2, "clic droit : le plastron est enfilé")
	Game.swap_slots(0, Game.slots.find(Game.CAPE))
	await _frames(2)
	check(not player.invisible, "la cape en main ne suffit pas")
	player.target = null
	player._unhandled_input(use)
	await _frames(2)
	check(Game.slots[chest] == Game.CAPE and Game.slots[0] == "Plastron", "la cape et le plastron échangent leur place")
	check(player.invisible and not level.santa.touches(player) and not level.santa.sees(player), "clic droit : invisible, même pour le Père Noël")
	Game.view = 1
	await _frames(3)
	check(player.outer.current and not player.figure.visible, "on ne se voit plus soi-même")
	Game.view = 0
	player.target = null
	player._unhandled_input(use)
	await _frames(2)
	check(not player.invisible and level.santa.touches(player), "remettre le plastron rend visible")
	var before := Game.health
	player._grace = 0.0
	player.hurt(Vector3.ZERO)
	check(is_equal_approx(before - Game.health, 9.0), "le plastron arrête un dixième du coup")
	Game.health = 100.0
	# Seconde main : une touche échange, et son objet sert si la droite n'en a pas l'usage.
	bar.select(Game.slots.find(Game.PORTALS))
	await _press(KEY_Z)
	check(Game.slots[Game.OFFHAND] == Game.PORTALS and player.holds_gun(), "le pistolet passe dans la seconde main, et sert encore")
	await _frames(2)
	check(player._hands[1] != null and player._hands[1].visible and player._hands[1].position.x < 0.0, "on le voit à gauche")
	await _press(KEY_Z)
	check(Game.slots[Game.OFFHAND].is_empty() and player.holds_gun(), "et revient à droite")
	bar.select(0)
	player.target = null
	player._unhandled_input(use)
	Game.equip(Game.slots.find(Game.CAPE))
	await _frames(2)
	var other := _fake_player(player.global_position + Vector3(1, 0, 0))
	await _frames(2)
	check(other.visible, "un autre joueur se voit")
	other._apply(99, [other._goal, 0.0, 0.0, Player.Mode.WALK, false, true, 0.0, true])
	await _frames(2)
	check(not other.visible and not other.can_fall() and not level.santa.touches(other), "invisible, il disparaît, avec sa lampe et son nom")
	other._apply(99, [other._goal, 0.0, 0.0, Player.Mode.WALK, false, true, 0.0, 15 << 1])
	await _frames(2)
	check(other.visible and other._figure._armor.size() == 6, "son armure se voit")
	other.free()
	Game.item_thrown.emit(Game.slots.find(Game.CAPE))
	await _frames(3)
	check(not player.invisible and not Game.slots.has(Game.CAPE), "jeter la cape rend visible")
	await _frames(3)
	bar.open()
	_click(bar.creative_button().get_center(), true)
	check(not bar.catalog_open(), "le bouton a disparu")
	bar.close()
	for i in 3:
		level._try_exit()
		await _frames(2)
	check(level.remaining.is_empty() and Game.items.has("Clé du grenier") and not Game.items.has("Pied-de-biche") and not Game.items.has("Clé du garage"), "les objets reçus ouvrent la sortie")
	# Sans clé, en créatif seulement ; réanimation immédiate.
	Game.clear_items()
	level._try_open("attic")
	check(not level.opened.has("attic"), "en survie, la porte du grenier reste fermée sans clé")
	for i in 2:
		var both := [KEY_F3, KEY_F4]
		for code: Key in both:
			var press := InputEventKey.new()
			press.keycode = code
			press.physical_keycode = code
			press.pressed = true
			Input.parse_input_event(press)
			await _frames(2)
		for code: Key in both:
			var up := InputEventKey.new()
			up.keycode = code
			up.physical_keycode = code
			Input.parse_input_event(up)
		await _frames(3)
		check(Net.is_creative(1) == (i == 0), "F3 et F4 ensemble : %s" % ["créatif", "survie"][i])
	await _type("/gm 1")
	level._try_open("attic")
	check(level.opened.has("attic"), "en créatif, elle s'ouvre")
	other = _fake_player(player.global_position + Vector3(1.0, 0, 0))
	await _frames(3)
	level.death(99, Vector3.ZERO)
	await _frames(30)
	check(level.downed.has(99) and level.downed[99].figure._shell.size() > 0 and level.downed[99].figure._shell[0].visible, "un corps à terre a un contour")
	player.target = level.downed[99].handle
	other._goal = level.downed[99].torso().global_position
	player.global_position = level.downed[99].torso().global_position + Vector3(0.8, 0, 0)
	player.interact()
	check(level.downed.is_empty(), "en créatif, réanimer est immédiat")
	other.free()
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


## Pistolet à portails : poser, traverser, ressortir de l'autre côté.
func _test_portals() -> void:
	await _open("chalet")
	var level: Node = main.level
	var player: Player = main.player
	level.santa.active = false
	Net.creative[1] = true
	Game.add_item(Game.PORTALS)
	Game.selected = 0
	var click := InputEventMouseButton.new()
	click.pressed = true
	Game.touch = true # Sans capture de la souris, comme sur un écran tactile.
	# Orange sur le mur ouest, bleu sur le mur est.
	player.place(Transform3D(Basis(Vector3.UP, PI / 2), Maze.world(Vector2i(2, 7)) + Vector3.UP * 0.05))
	await _frames(3)
	click.button_index = MOUSE_BUTTON_LEFT
	player._unhandled_input(click)
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(11, 7)) + Vector3.UP * 0.05))
	await _frames(20)
	player.target = null
	click.button_index = MOUSE_BUTTON_RIGHT
	player._unhandled_input(click)
	Game.touch = false
	var pair: Array = level.portals.all.get(1, [null, null])
	check(pair[0] != null and pair[1] != null and pair[0].global_position.x < 1.6 and pair[1].global_position.x > 33.0, "clic gauche : orange, clic droit : bleu")
	Input.action_press("forward")
	var jumped := await _until(func() -> bool: return player.global_position.x < 10.0, 180)
	_release()
	check(jumped and player.global_position.x > 1.3, "entré dans le bleu, on ressort de l'orange (x=%.1f)" % player.global_position.x)
	check((-player.global_basis.z).x > 0.9, "en regardant vers l'extérieur du mur")
	await _frames(40)
	check(player.global_position.x > 1.3 and player.global_position.x < 12.0, "sans être renvoyé aussitôt")
	var copy: Array = level.portals.snapshot()
	check(copy.size() == 2 and copy[0][2].distance_to(pair[0].global_position) < 0.05, "un nouvel arrivant reçoit les portails")
	# Au sol : on tombe dedans.
	level.portals.open(1, 0, Maze.world(Vector2i(3, 6)), Vector3.UP)
	player.place(Transform3D(Basis.IDENTITY, Maze.world(Vector2i(3, 6)) + Vector3.UP * 0.5))
	check(await _until(func() -> bool: return player.global_position.x > 25.0, 60), "au sol aussi")
	Net.creative.clear()
	main._on_shared(1, "portal", [0, Vector3.ZERO, Vector3.UP])
	check(level.portals.all[1][0].global_position.distance_to(Vector3.ZERO) > 1.0, "refusé en survie")


## Poser, monter, conduire, descendre, ranger : chacun des dix véhicules.
func _test_vehicles() -> void:
	check(Game.VEHICLES.size() == 11 and Game.VEHICLES.all(func(kind: String) -> bool: return Vehicle.KINDS.has(kind) and Game.ITEMS.has(kind)), "onze véhicules, tous dans la page créative")
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	var garage: Vehicles = level.vehicles
	Net.creative[1] = true
	for kind in Game.VEHICLES:
		Game.clear_items()
		Game.add_item(kind)
		Game.selected = 0
		player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(0, 0, -300)) + Vector3.UP * 0.1))
		for figure: Dictionary in level._crowd:
			figure.node.position.x = -200.0
		player._look(Vector2(0, 0.5))
		await _frames(12)
		player.target = null
		player.interact()
		await _frames(30)
		if garage.all.size() != 1:
			check(false, "%s : posé" % kind)
			continue
		var v: Vehicle = garage.all.values()[0]
		check(v.kind == kind and absf(v.global_position.y - level.ground(v.global_position).y) < 0.8 and Game.items == [kind], "%s : posé au sol, l'objet reste dans le sac" % kind)
		_aim_at(player, v.handle.global_position)
		await _frames(3)
		check(player.target == v.handle and player.target.prompt == "Monter : " + kind, "%s : on peut le viser" % kind)
		player.interact()
		await _frames(3)
		check(player.mode == Player.Mode.RIDE and v.driver() == 1 and player.outer.current, "%s : clic droit pour monter" % kind)
		var from := v.global_position
		Input.action_press("forward")
		await _frames(90)
		check(Vector2(v.global_position.x - from.x, v.global_position.z - from.z).length() > 5.0 and v.speed > 4.0, "%s : il avance (%.0f m, %.0f m/s)" % [kind, v.global_position.distance_to(from), v.speed])
		var yaw := v.rotation.y
		Input.action_press("right")
		await _frames(30)
		_release()
		check(angle_difference(yaw, v.rotation.y) < -0.2, "%s : il tourne à droite" % kind)
		if v.flies():
			var low := v.global_position.y
			Input.action_press("forward")
			Input.action_press("jump")
			await _frames(90)
			Input.action_release("jump")
			var high := v.global_position.y
			check(high > low + 4.0, "%s : il monte (%.0f m)" % [kind, high - low])
			Input.action_press("run")
			await _frames(40)
			_release()
			check(v.global_position.y < high - 0.8, "%s : il descend" % kind)
		player.get_off()
		await _frames(3)
		check(player.vehicle == null and player.mode == Player.Mode.SKI and v.empty() and player.global_position.distance_to(v.global_position) < 9.0, "%s : on en descend" % kind)
		player.flying = false
		# Le casser à coups de poing : dix coups, puis son objet tombe au sol.
		check(v._bar == null or not v._bar.visible, "%s : pas de barre de vie quand il est neuf" % kind)
		var dropped: int = level.loot.things.size()
		for i in 10:
			garage._struck.clear()
			garage.request(1, "strike", [v.id])
			if i == 0:
				player.global_position = v.global_position + Vector3(1.5, 0, 0)
				check(v.health == 90.0 and v._bar.visible, "%s : un coup enlève 10 %%, sa barre apparaît" % kind)
		await _frames(2)
		check(garage.all.is_empty() and level.loot.things.size() == dropped + 1 and level.loot.things[-1].item == kind, "%s : détruit, il laisse son objet" % kind)
		check(level.loot.things[-1].holder in [Loot.LYING, 1], "%s : l'objet peut être ramassé" % kind)
	await _test_tank(level, player, garage)
	Net.creative[1] = true
	# S'accroupir descend ; un autre joueur prend place derrière.
	Net.event("parked", [50, Game.VEHICLES.find("Voiture"), level.ground(Vector3(5, 0, -300)) + Vector3.UP * 0.1, 0.0])
	var car: Vehicle = garage.all[50]
	player.set_mode(Player.Mode.WALK)
	player.place(Transform3D(Basis.IDENTITY, car.global_position + Vector3(2.5, 0.2, 0)))
	Net.request("ride", [50])
	var other := _fake_player(car.global_position + Vector3(-2.0, 0, 0))
	garage.request(99, "ride", [50])
	other._apply(99, [other._goal, 0.0, 0.0, Player.Mode.RIDE, false, false, 0.0, false])
	await _frames(5)
	check(car.riders.slice(0, 2) == [1, 99] and other.global_position.distance_to(car.seat_at(1).origin) < 0.1, "deux dans la voiture, chacun sur son siège")
	garage.request(99, "park", [0, car.global_position, 0.0])
	garage.request(1, "park", ["x", car.global_position, 0.0])
	check(garage.all.size() == 1, "pas de véhicule en survie, ni de demande absurde")
	var crouch := InputEventAction.new()
	crouch.action = "crouch"
	crouch.pressed = true
	player._unhandled_input(crouch)
	await _frames(2)
	check(player.mode == Player.Mode.WALK and car.riders.slice(0, 2) == [0, 99], "s'accroupir fait descendre")
	var copy: Array = garage.snapshot()
	garage.restore([])
	check(garage.all.is_empty(), "un véhicule rangé ailleurs disparaît")
	garage.restore(copy)
	check(garage.all.size() == 1 and garage.all[50].riders[1] == 99, "un nouvel arrivant reçoit les véhicules et leurs passagers")
	# Le conducteur est un autre joueur : on suit sa position.
	garage.event("left", [50, 99])
	garage.event("ridden", [50, 99, 0])
	var goal := level.ground(Vector3(9, 0, -304)) as Vector3
	for i in 60:
		garage._on_state(99, [goal, 0.0, 0.0, 6, false, false, 0.0, false, [50, goal, Vector3(0, 1, 0), 3.0]])
		await _frames(1)
	check(garage.all[50].global_position.distance_to(goal) < 0.2 and absf(garage.all[50].rotation.y - 1.0) < 0.05, "la voiture d'un autre joueur suit ses messages")
	other.free()
	Net.creative.clear()
	Net.request("park", [0, player.global_position, 0.0])
	check(garage.all.size() == 1, "en survie, l'hôte refuse d'en poser")
	# Téléphone incliné.
	check(Game.roll(Vector3(0, -7, -7)) == 0.0 and Game.roll(Vector3(0.3, -7, -7)) == 0.0, "téléphone à plat : tout droit")
	var right := Vector3(4, -6, -6)
	check(Game.roll(right) > 0.5 and Game.roll(-right) == Game.roll(right) and Game.roll(right * Vector3(-1, 1, 1)) == -Game.roll(right), "l'incliner à droite tourne à droite, quel que soit le téléphone")
	Game.touch = true
	Game.sensor = right
	Game.joystick = Vector2(-1, 0)
	check(Game.steer() > 0.5, "l'inclinaison remplace le joystick")
	Game.sensor = Vector3.ZERO
	check(Game.steer() < -0.9, "sans capteur, le joystick tourne")
	Game.joystick = Vector2.ZERO
	Game.touch = false


func _test_tank(level: Node, player: Player, garage: Vehicles) -> void:
	Net.creative.clear()
	player.set_mode(Player.Mode.WALK)
	player.flying = false
	var spot := func(x: float, z: float) -> Vector3: return level.ground(Vector3(x, 0, z)) + Vector3.UP * 0.1
	# D'abord à la main, en visant vraiment.
	Net.event("parked", [70, Game.VEHICLES.find("Voiture"), spot.call(0, -300), 0.0])
	var car: Vehicle = garage.all[70]
	await _frames(20)
	player.place(Transform3D(Basis(Vector3.UP, PI / 2), car.global_position + Vector3(2.4, 0.2, 0)))
	_aim_at(player, car.global_position + Vector3.UP * 0.7)
	await _frames(3)
	garage._struck.clear()
	player._punch_wait = 0.0
	player.punch()
	check(car.health == 90.0, "taper devant soi abîme le véhicule, même en survie")
	player.place(Transform3D(Basis.IDENTITY, car.global_position + Vector3(8, 0.2, 0)))
	garage._struck.clear()
	_aim_at(player, car.global_position + Vector3.UP * 0.7)
	await _frames(3)
	player._punch_wait = 0.0
	player.punch()
	check(car.health == 90.0, "de loin, on tape dans le vide")
	# Puis au tank.
	Net.event("parked", [71, Game.VEHICLES.find("Tank"), spot.call(0, -285), 0.0])
	var tank: Vehicle = garage.all[71]
	await _frames(20)
	Net.request("ride", [70])
	garage.request(1, "fire", [car.global_position, car.global_position + Vector3.FORWARD * 9.0])
	check(garage._fired.is_empty(), "une voiture ne tire pas")
	player.get_off()
	player.place(Transform3D(Basis.IDENTITY, tank.global_position + Vector3(2.6, 0.2, 0)))
	Net.request("ride", [71])
	await _frames(3)
	check(player.vehicle == tank and tank.armed(), "on monte dans le tank")
	player._still_look = -99.0
	for i in 40:
		var to := car.global_position + Vector3.UP * 0.7 - player.outer.global_position
		player.rotation.y = atan2(-to.x, -to.z)
		player._pitch = atan2(to.y, Vector2(to.x, to.z).length())
		player.camera.rotation.x = player._pitch
		await _frames(1)
	var aimed := tank.muzzle() - tank._barrel.global_position
	check(aimed.normalized().dot((car.global_position - tank.global_position).normalized()) > 0.95, "la tourelle suit le regard")
	var things: int = level.loot.things.size()
	player._reload = 0.0
	player._fire()
	player._reload = 0.0
	player._fire()
	check(garage._fired.size() == 1, "un obus part, pas deux d'affilée")
	check(await _until(func() -> bool: return not garage.all.has(70), 60), "de plein fouet, il détruit la voiture")
	check(level.loot.things.size() == things + 1 and level.loot.things[-1].item == "Voiture" and tank.health == 100.0, "qui laisse son objet ; le tank n'a rien")
	Game.health = 100.0
	garage._explode(player.global_position)
	check(Game.health == 100.0, "à l'abri dans le tank")
	player.get_off()
	player._grace = 0.0
	garage._explode(player.global_position + Vector3(0.5, 0, 0))
	check(is_equal_approx(Game.health, 20.0) and player.mode == Player.Mode.DOWN, "dehors, l'explosion blesse et renverse")
	await _until(func() -> bool: return player.mode == Player.Mode.WALK, 60 * 9)
	# Détruit avec ses passagers : tout le monde se retrouve à pied.
	player.place(Transform3D(Basis.IDENTITY, tank.global_position + Vector3(2.6, 0.2, 0)))
	Net.request("ride", [71])
	garage.harm(tank, 100.0)
	await _frames(3)
	check(garage.all.is_empty() and player.mode == Player.Mode.WALK and player.vehicle == null, "un véhicule détruit laisse son conducteur à pied")
	Game.health = 100.0
	Game.clear_items()


## Les passants ont une vie, comme un joueur : coups, mort, sang, réanimation.
func _test_passers() -> void:
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	player.set_mode(Player.Mode.WALK)
	var here: Vector3 = level.ground(Vector3(0, 0, -250))
	for kind in 3:
		for who: Dictionary in level._list(kind):
			who.speed = 0.0
			who.home = Vector3(-200, 0, 0)
			who.goal = who.home
			who.node.position = who.home
			if kind == level.SKIER:
				who.lane = -200.0
	for kind in 3:
		var who: Dictionary = level._list(kind)[0]
		var name: String = ["promeneur", "skieur", "vidéaste"][kind]
		player.place(Transform3D(Basis.IDENTITY, here + Vector3.UP * 0.05))
		var at: Vector3 = level.ground(here + Vector3(0, 0, -1.4))
		who.home = at
		who.goal = at
		if kind == level.SKIER:
			who.sway = 0.0
		level._bring(kind, who, at)
		await _frames(2)
		var from: float = who.node.position.z
		player._punch_wait = 0.0
		level._punched.clear()
		player.punch()
		check(level._life.get(Vector2i(kind, 0)) == 90.0, "%s : un coup retire 10 %% de sa vie" % name)
		check((who.node._parts[0] as MeshInstance3D).material_overlay != null, "%s : il devient rouge" % name)
		await _frames(40)
		check(who.node.position.z < from - 0.5, "%s : il recule" % name)
		who.goal = who.node.position
		for i in 9:
			level._punched.clear()
			Net.request("npc_hit", [kind, 0, who.node.position, Vector3(0, 2.8, -4.5)])
		var id := "npc:%d:0" % kind
		check(level.corpses.has(id) and who.node == null, "%s : au dixième coup, il tombe pour de bon" % name)
		var corpse: Corpse = level.corpses[id]
		check(await _until(func() -> bool: return corpse.stains() > 0, 600), "%s : il saigne" % name)
		check(corpse.waiting() and level.downed.is_empty(), "%s : on peut le réanimer" % name)
		if kind == level.WALKER:
			var now: Dictionary = level.snapshot()
			check(now.npcs.size() == 1 and now.bodies.is_empty(), "un joueur qui arrive saura qu'il est à terre")
			level.restore(1, "", [now])
			check(level.corpses[id] == corpse, "sans le tuer deux fois")
		player.place(Transform3D(Basis.IDENTITY, corpse.torso().global_position + Vector3(0, 0.1, 1.0)))
		corpse.ask_revive()
		check(who.node != null and not level.corpses.has(id) and level._life[Vector2i(kind, 0)] == 50.0, "%s : réanimé, avec la moitié de sa vie" % name)
		who.home = Vector3(-200, 0, 0)
		who.goal = who.home
		level._bring(kind, who, who.home)
	# Trop loin, ou triché : refusé.
	level._punched.clear()
	Net.request("npc_hit", [0, 1, Vector3(-200, 0, 0), Vector3.ZERO])
	Net.request("npc_hit", [7, 1, player.global_position, Vector3.ZERO])
	Net.request("npc_blast", [[[0, 1, player.global_position]]])
	check(not level._life.has(Vector2i(0, 1)), "ni de loin, ni sans obus")
	# Un obus de tank tue tous ceux qui sont dans l'explosion.
	var spot: Vector3 = level.ground(here + Vector3(0, 0, -15))
	for i in 3:
		level._crowd[i + 1].goal = spot + Vector3(i - 1, 0, 0)
		level._crowd[i + 1].home = level._crowd[i + 1].goal
		level._crowd[i + 1].node.position = level.ground(level._crowd[i + 1].goal)
	level.vehicles.bursts[1] = [spot, Time.get_ticks_msec()]
	level.vehicles.event("burst", [spot, 1])
	check(range(1, 4).all(func(i: int) -> bool: return level.corpses.has("npc:0:%d" % i)), "un obus tue les passants touchés")
	check(not level.corpses.has("npc:0:5"), "pas les autres")


## Recul après un coup, et saut contre les murs.
func _test_walls() -> void:
	await _open("chalet")
	main.level.santa.active = false
	var player: Player = main.player
	var here := Maze.world(Vector2i(3, 7)) + Vector3.UP * 0.05
	player.place(Transform3D(Basis.IDENTITY, here))
	await _frames(10)
	player.hurt(Vector3(4.5, 2.8, 0))
	await _frames(40)
	var pushed := player.global_position.x - here.x
	check(pushed > 0.7 and pushed < 2.0, "un coup fait reculer (%.1f m)" % pushed)
	var ray := PhysicsRayQueryParameters3D.create(here + Vector3.UP, here + Vector3(0, 1, -20), 1)
	var wall: Vector3 = player.get_world_3d().direct_space_state.intersect_ray(ray).position
	player.place(Transform3D(Basis.IDENTITY, Vector3(here.x, 0.05, wall.z + 0.4)))
	await _frames(5)
	player.jump()
	await _frames(14)
	var before := player.global_position
	check(not player.is_on_floor(), "en l'air")
	player.jump()
	check(player.velocity.y > 5.0 and player.velocity.z > 4.0, "contre un mur, on saute de nouveau")
	await _frames(10)
	check(player.global_position.y > before.y + 0.4 and player.global_position.z > before.z + 0.3, "vers le haut et à l'opposé du mur")
	player.global_position = Vector3(here.x, player.global_position.y, wall.z + 0.4)
	player.velocity = Vector3.ZERO
	player.jump()
	check(player.velocity == Vector3.ZERO, "pas deux fois de suite sur le même mur")
	await _until(func() -> bool: return player.is_on_floor(), 120)
	await _frames(2)
	player.place(Transform3D(Basis.IDENTITY, here + Vector3.UP * 0.8))
	await _frames(2)
	player.jump()
	check(player.velocity.y < 0.0, "loin des murs, pas de second saut")


func _test_clouds() -> void:
	await _open("ski")
	var sky: BlockCloud
	for child in main.level.get_children():
		if child is BlockCloud:
			sky = child
	check(sky != null and sky._clouds.size() >= 8, "le ciel a des nuages")
	for i in BlockCloud.MESHES.size():
		var mesh: ArrayMesh = load("res://assets/clouds/%s.res" % BlockCloud.MESHES[i])
		var box := mesh.get_aabb().size
		check(mesh.surface_get_array_len(0) > 4000 and minf(box.x, box.z) > 2.5 * box.y, "forme large et basse %d (%d faces)" % [i, mesh.surface_get_array_len(0) / 4])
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
	check(sky.shafts != null and sky.shafts._map.get_shader_parameter("spots").size() == BlockCloud.MAX_SHADOWS, "les rayons suivent les nuages")
	await _open("night")
	check(main.level.get_children().all(func(child: Node) -> bool: return not child is BlockCloud or child.shafts == null), "pas de rayons la nuit")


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
	check(await Account.guest(name.to_upper()) == "", "il n'est pas réservé : un autre invité peut le prendre")
	Account.token = guest
	check(await Account.guest(name + "b") == "", "un invité change de pseudo")
	check(await Account.guest(name) == "", "et reprend l'ancien")
	check(await Account.register(name, "court") == "password", "mot de passe trop court refusé")
	check(await Account.register(name, "motdepasse") == "" and Account.kind == "account" and not Account.admin, "l'invité garde son pseudo en créant un compte")
	var token := Account.token
	Account.token = ""
	check(await Account.guest(name.to_lower()) == "taken", "le pseudo d'un compte, lui, est réservé")
	check(await Account.login(name, "mauvais-mdp") == "login", "mauvais mot de passe refusé")
	check(await Account.login("Inconnu%d" % randi_range(0, 99999), "motdepasse") == "login", "même réponse pour un compte inconnu")
	check(await Account.login(name.to_lower(), "motdepasse") == "" and Account.title == name and Account.token != token, "connexion depuis un autre appareil")
	var proof := await Account.ticket()
	check((await Account.ask({"op": "redeem", "ticket": proof})).get("name") == name, "un billet prouve l'identité")
	check((await Account.ask({"op": "redeem", "ticket": proof})).has("error"), "il ne sert qu'une fois")
	Account.token = ""
	check(await Account.guest("Scorpion") == "reserved", "un invité ne peut pas s'appeler Scorpion")
	check(await Account.register("Scorpion", "motdepasse") == "" and Account.admin, "le compte Scorpion est admin, sans code secret")
	var first := Account.token
	Account.token = ""
	check(await Account.register("scorpion", "autre-mot-de-passe") == "taken", "une fois créé, personne d'autre ne peut le prendre")
	Account.token = first
	Account.admin = false
	await Account.refresh()
	check(Account.admin, "les droits sont revérifiés au lancement")
	# Lancement pendant une coupure, puis le serveur revient.
	var address := Net.relay_url
	Net.relay_url = "ws://127.0.0.1:9"
	Account.admin = false
	Account.confirmed = false
	Account.confirm(0.3)
	await get_tree().create_timer(1.0).timeout
	check(not Account.admin and Account.title == "Scorpion", "serveur injoignable : pas encore admin")
	Net.relay_url = address
	check(await _until(func() -> bool: return Account.admin, 900), "les droits reviennent tout seuls avec le serveur")
	Account.set_admin(false)
	await _until(func() -> bool: return not Friends._busy, 600)
	await Friends.refresh()
	check(Account.admin, "et sont revus avec la liste d'amis")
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
	check(lines[-1].contains("invité") or lines[-1].contains("Aucun"), "un invité doit d'abord créer un compte (%s)" % lines[-1])
	await _credentials(name, chief, order, lines)
	await _friendship(name, visitor)
	await _games(visitor)
	var session := Account.token
	await Account.ask({"op": "logout", "token": session})
	await Account.refresh()
	check(Account.title.is_empty() and Account.token.is_empty() and not Account.admin, "une session fermée est oubliée")


## Changer de pseudo et de mot de passe ; ce que les admins peuvent y faire.
func _credentials(name: String, chief: String, order: Callable, lines: Array[String]) -> void:
	var secret := "Perso%d" % (randi() % 1000000)
	Account.token = ""
	check(await Account.register(secret, "motdepasse") == "", "un compte de plus")
	var mine := Account.token
	check(await Account.change_password("faux-mot-de-passe", "nouveau-mdp") != "", "changer de mot de passe demande l'ancien")
	check(await Account.change_password("motdepasse", "nouveau-mdp") == "", "mot de passe changé")
	mine = Account.token
	check(await Account.rename(name) != "", "le pseudo d'un autre compte est refusé")
	check(await Account.rename(secret + "x") == "" and Account.title == secret + "x", "pseudo changé")
	var as_chief := func(text: String) -> void:
		Account.token = chief
		await Account.refresh()
		await order.call(text)
	await as_chief.call("/pseudo block " + secret + "x")
	Account.token = mine
	await Account.refresh()
	check(await Account.rename(secret + "y") != "", "/pseudo block : il ne peut plus changer (%s)" % lines[-1])
	await as_chief.call("/pseudo %sx_%sz" % [secret, secret])
	Account.token = mine
	await Account.refresh()
	check(Account.title == secret + "z", "/pseudo ancien_nouveau le renomme (%s)" % lines[-1])
	await as_chief.call("/reset %sz" % secret)
	check(lines[-1].length() > 20, "/reset donne un mot de passe provisoire (%s)" % lines[-1])
	Account.token = ""
	check(await Account.login(secret + "z", "nouveau-mdp") != "", "l'ancien ne marche plus")
	Account.token = chief
	await Account.refresh()


## Parties en cours : pour les admins seulement. Le joueur courant est Scorpion.
func _games(visitor: String) -> void:
	var chief := Account.token
	main.hud.show_home()
	check(Account.admin and main.hud._games.visible, "un admin a le bouton Parties en cours")
	Account.admin = false
	Account.changed.emit()
	check(not main.hud._games.visible, "un joueur normal ne l'a pas")
	Account.admin = true
	Account.changed.emit()
	var code := "%06d" % randi_range(0, 999999)
	check(Net._open_room(code, true), "une partie s'ouvre")
	await _until(func() -> bool: return Net._joining == 0.0, 600)
	Net.phase = "chalet"
	Net._tell_relay()
	await get_tree().create_timer(0.8).timeout
	var seen := func() -> Dictionary:
		for game: Dictionary in (await Account.ask({"op": "rooms", "token": chief})).get("list", []):
			if game.room == code:
				return game
		return {}
	var game: Dictionary = await seen.call()
	check(game.get("players") == ["Scorpion"] and game.get("phase") == "chalet", "elle est dans la liste %s" % [game])
	await main.hud.games.refresh()
	var texts: Array = main.hud.games._rows.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	check(texts.any(func(text: String) -> bool: return text.contains(Hud.spaced(code)) and text.contains("dans le chalet")), "l'écran la montre")
	# Parties publiques : celle-ci est privée, la suivante non.
	var shown := func() -> bool:
		return (await Account.ask({"op": "public", "token": Account.token})).get("list", []).any(func(one: Dictionary) -> bool: return one.room == code)
	check(not await shown.call(), "une partie privée n'est pas dans la recherche")
	Net.listed = true
	check(Net._open_room(code, true), "la même, publique")
	await _until(func() -> bool: return Net._joining == 0.0, 600)
	await get_tree().create_timer(0.8).timeout
	check(await shown.call(), "une partie publique y est")
	Net.set_whitelist(true)
	await get_tree().create_timer(0.8).timeout
	check(not await shown.call(), "réservée aux invités, elle n'y est plus")
	Net.listed = false
	check(main.hud._people.get_parent() == main.hud._games.get_parent(), "un admin a aussi le bouton Joueurs")
	await main.hud.people.refresh()
	var chiefs: Array = main.hud.people.list.filter(func(who: Dictionary) -> bool: return who.name == "Scorpion")
	check(chiefs.size() == 1 and chiefs[0].online == true and chiefs[0].admin == true, "la liste des joueurs dit qui est en ligne %s" % [chiefs])
	Net.leave()
	await get_tree().create_timer(0.8).timeout
	check((await seen.call()).is_empty(), "terminée, elle disparaît")
	await Account.ask({"op": "friends", "token": chief, "room": "", "doing": "solo:ski"})
	var list: Array = (await Account.ask({"op": "rooms", "token": chief})).get("list", [])
	check(list.any(func(one: Dictionary) -> bool: return one.kind == "solo" and one.players == ["Scorpion"] and one.phase == "ski"), "une partie en solo y est aussi")
	await Account.ask({"op": "friends", "token": chief, "room": "", "doing": ""})
	Account.token = ""
	var error := await Account.guest(visitor + "z")
	check(error.is_empty() and (await Account.ask({"op": "rooms", "token": Account.token})).get("error") == "admin", "le serveur la refuse à un joueur normal " + error)
	check((await Account.ask({"op": "rooms", "token": "faux"})).get("error") == "session", "et à un inconnu")
	check((await Account.ask({"op": "players", "token": Account.token})).get("error") == "admin" and (await Account.ask({"op": "public", "token": Account.token})).has("ok"), "la liste des joueurs aussi ; les parties publiques sont pour tous")
	Account.token = chief
	await Account.refresh()


## Trois joueurs : le 3 arrive en cours de partie, l'hôte part, puis revient, et
## le nouvel hôte part à son tour.
func _test_trio(who: int, online: bool) -> void:
	print("== trio ", who, " internet" if online else " Wi-Fi")
	var peer := RelayPeer.new()
	for id in [5, 6]:
		peer._add(id)
		peer._incoming.append({"from": id, "mode": 0, "channel": 0, "data": PackedByteArray([1])})
	peer._control('{"t":"leave","id":5}')
	check(peer._get_available_packet_count() == 1 and peer._get_packet_peer() == 6, "rien n'arrive d'un joueur déjà parti")
	const CODE := "434343"
	const TRIO_PORT := 24598
	Game.look[Look.COAT] = who
	var enter := func() -> bool:
		if online:
			return Net.join_online(CODE)
		return Net.join("127.0.0.1", TRIO_PORT)
	var reasons: Array[String] = []
	Net.lost.connect(func(reason: String) -> void: reasons.append(reason))
	Net.lost.connect(func(reason: String) -> void: print("  perdu : ", reason, " à ", Time.get_ticks_msec()))
	var others := func() -> Array: return get_tree().get_nodes_in_group("avatars").filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())
	var together := func(count: int) -> bool: return Net.peers().size() == count and others.call().size() == count - 1 and others.call().all(func(node: Avatar) -> bool: return node._known)
	var wait := func(seconds: float) -> void: await get_tree().create_timer(seconds).timeout
	if who == 1:
		check(Net._open_room(CODE, true) if online else Net.host(TRIO_PORT), "la partie est ouverte")
	elif who == 2:
		if online:
			check(await _room_open(CODE), "l'hôte a ouvert le salon")
		else:
			await wait.call(1.5)
		check(enter.call(), "le 2 se connecte")
	if who < 3:
		check(await _until(func() -> bool: return Net.peers().size() == 2 and Net._greeted, 60 * 20), "deux joueurs au salon")
		await wait.call(0.5)
		if who == 1:
			Net.travel("chalet")
		check(await _in_phase("chalet"), "la partie commence à deux")
		main.level.loot.set_physics_process(false)
		if who == 1:
			main.level.santa.active = false
			await wait.call(0.5)
			Net.event("opened", ["levers"])
			Net.event("dials", [[4, 2, 7]])
			Net.event("dropped", [1, Vector3.ZERO])
		else:
			await _until(func() -> bool: return main.level.loot.things[0].holder == Loot.LYING, 600)
			Net.request("take", [0])
		check(await _until(func() -> bool: return main.level.loot.things[0].holder > 1, 600), "le 2 porte un objet")
	else:
		# Il arrive bien après le début.
		await wait.call(9.0)
		if not online:
			Net.search()
			for i in 6:
				if Net.hosts.is_empty():
					Net._udp.set_dest_address("127.0.0.1", Net.PROBE_PORT)
					Net._udp.put_packet((Net.VERSION + "?").to_utf8_buffer())
					await wait.call(0.5)
			check(not Net.hosts.is_empty() and Net.hosts.values()[0].count >= 1, "la recherche Wi-Fi trouve une partie %s" % [Net.hosts])
		check(enter.call(), "le 3 se connecte en pleine partie")
		check(await _in_phase("chalet"), "il arrive directement dans le chalet")
		main.level.loot.set_physics_process(false)
	var level: Node = main.level
	check(await _until(func() -> bool: return together.call(3), 60 * 25), "les trois se voient")
	check(level.opened.has("levers") and level.dials == [4, 2, 7], "le chalet est dans le même état pour tous")
	var second: int = level.loot.things[0].holder
	check(second > 1 and (second == Net.me()) == (who == 2) and Game.items.size() == (1 if who == 2 else 0), "l'objet du 2 est toujours à lui")
	check(Net.host_id == 1 and Game.chances == 4, "l'hôte et les chances sont connus")
	var mine := Net.me()
	await wait.call(1.5)
	# L'hôte s'en va.
	if who == 1:
		Net.request("take", [3])
		await wait.call(0.8)
		check(Game.items.size() == 1, "l'hôte porte un objet")
		await wait.call(0.8)
		main._on_quit()
	else:
		check(await _until(func() -> bool: return level.loot.things[3].holder == 1, 600), "l'objet de l'hôte est à lui")
		check(await _until(func() -> bool: return Net.host_id == second, 60 * 20), "le plus ancien devient l'hôte")
		check(Net.is_host() == (who == 2) and Net.me() == mine, "un seul hôte, chacun garde son numéro")
		check(await _until(func() -> bool: return together.call(2), 60 * 20), "l'autre joueur est toujours là")
		check(main.phase == "chalet" and main.level == level and reasons.is_empty(), "la partie continue")
		check(level.santa.puppet == (who == 3), "le Père Noël obéit au nouvel hôte")
		check(await _until(func() -> bool: return level.loot.things[3].holder == Loot.LYING, 600), "l'objet de l'ancien hôte est revenu")
		await wait.call(0.5)
		if who == 3:
			Net.request("take", [3])
		check(await _until(func() -> bool: return level.loot.things[3].holder not in [Loot.LYING, second], 600), "les demandes arrivent au nouvel hôte")
		if who == 2:
			level.santa.active = false
			level.santa.reset_to(Maze.world(Vector2i(3, 5)))
		check(await _until(func() -> bool: return level.santa.global_position.distance_to(Maze.world(Vector2i(3, 5))) < 0.5, 600), "ses décisions sont suivies")
	# L'ancien hôte revient avec le même code, comme simple joueur.
	if who == 1:
		await wait.call(9.0)
		check(enter.call(), "l'ancien hôte revient")
		check(await _in_phase("chalet"), "dans la partie en cours")
		main.level.loot.set_physics_process(false)
		level = main.level
	check(await _until(func() -> bool: return together.call(3), 60 * 25), "de nouveau trois")
	check(Net.is_host() == (who == 2) and level.loot.things[0].holder == Net.host_id, "le 2 reste l'hôte, avec son objet")
	await wait.call(1.5)
	# Le deuxième hôte emmène tout le monde, puis part : reste le 3 comme hôte.
	if who == 2:
		Net.travel("descent")
	check(await _in_phase("descent"), "le nouvel hôte change la phase")
	check(await _until(func() -> bool: return main.level.others.size() == 2, 600), "trois motoneiges")
	await wait.call(1.5)
	if who == 2:
		main._on_quit()
		check(not Net.online and Net.is_host() and Net.me() == 1, "parti, on redevient son propre hôte")
	else:
		check(await _until(func() -> bool: return Net.peers().size() == 2 and Net.host_id != second and Net.is_host() == (who == 3) and main.level.others.size() == 1, 60 * 20), "deuxième changement d'hôte")
		check(main.phase == "descent" and reasons.is_empty(), "sans quitter la descente")
		await wait.call(1.0)
		main.level.stage = main.level.Stage.DONE
		Net.ready_for("win")
		check(await _until(func() -> bool: return main.phase == "menu", 900), "fin commune")
		await wait.call(1.0)
	Net.leave()


## Amis : le joueur courant (Scorpion) et un compte, puis un invité qui change de nom.
func _friendship(account_name: String, visitor: String) -> void:
	var chief := Account.token
	var as_player := func(token: String) -> void:
		Account.token = token
		await Friends.refresh()
	var state := func(pseudo: String) -> Dictionary:
		for friend in Friends.list:
			if friend.name == pseudo:
				return friend
		return {}
	Friends.set_process(false)
	await _until(func() -> bool: return not Friends._busy, 600)
	check(await Friends.add("scorpion") == Friends.ERRORS.self, "on ne s'ajoute pas soi-même")
	check(await Friends.add("Fantome%d" % randi_range(0, 9999)) == Friends.ERRORS.unknown, "pseudo inconnu refusé")
	check(await Friends.add(account_name.to_lower()) == "" and state.call(account_name).get("state") == "sent", "demande envoyée")
	check(await Friends.add(account_name) == Friends.ERRORS.asked, "pas deux fois")
	check(not state.call(account_name).online, "une demande ne dit pas si l'autre est là")
	var answer := await Account.ask({"op": "login", "name": account_name, "password": "motdepasse"})
	await as_player.call(answer.token)
	check(state.call("Scorpion").get("state") == "received" and Friends.waiting() == 1, "l'autre la reçoit")
	check(main.hud._friends.text.contains("1 demande"), "le menu l'annonce")
	check(await Friends.add("Scorpion") == "" and state.call("Scorpion").state == "friend" and state.call("Scorpion").online, "acceptée : amis, et en ligne")
	# Un salon ouvert se voit chez les amis.
	await Account.ask({"op": "friends", "token": chief, "room": "123456"})
	await as_player.call(answer.token)
	check(state.call("Scorpion").room == "123456", "on voit son salon")
	main.hud.show_friends()
	await _frames(2)
	var texts := []
	for button in main.hud.friends._rows.find_children("*", "Button", true, false):
		texts.append(button.text)
	check(texts == ["Rejoindre", "Retirer"], "l'écran propose de rejoindre %s" % [texts])
	check(await Friends.remove("Scorpion") == "" and Friends.list.is_empty(), "un ami se retire")
	await as_player.call(chief)
	check(Friends.list.is_empty(), "des deux côtés")
	# Un invité change de pseudo : ses amis le suivent.
	await Friends.add(visitor)
	Account.token = ""
	var free := "Libre%d" % (randi() % 1000000)
	await Account.guest(free)
	await Friends.add("Scorpion")
	await Account.guest(free + "b")
	Account.token = chief
	await _until(func() -> bool: return not Friends._busy, 600)
	await Friends.refresh()
	check(state.call(free + "b").get("state") == "received" and state.call(free).is_empty(), "un ami renommé reste dans la liste")
	Account.token = "faux"
	check(await Friends.add(visitor) == Account.ERRORS.session, "sans session, refusé")
	Account.token = chief
	await Account.refresh()
	Friends.set_process(true)
