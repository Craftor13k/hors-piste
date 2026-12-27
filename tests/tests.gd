extends Node
## godot --headless --path . res://tests/tests.tscn -- --suite=maze (toutes les suites sont citées dans _ready)
## Sans --suite, tout est lancé. Code de sortie 1 en cas d'échec.
## Multijoueur : lancer --net=host et --net=join dans deux processus.
## Par internet : --net=online_host et --net=online_join, avec --relay=ws://…
## Changement d'hôte et arrivée en cours de partie, à trois : --net=wifi_1 à wifi_3,
## et --net=relais_1 à relais_3 par internet.
## Comptes : --net=accounts, avec le même relais.
## Deux parties différentes, et une coupure : --net=far_1 et --net=far_2.
## Avec --shots=<dossier> (sans --headless), enregistre une image par phase.

const MainScene := preload("res://scenes/main.tscn")
const IN_CHALET := 20 ## Objets posés ou enfermés dans le chalet.

var failures := 0
var main: Node
var _gun := Game.SNIPER ## Celui que montrent les images.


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
		if arg == "--web":
			Daylight.frugal = true ## Matières allégées des navigateurs.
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
		elif net.begins_with("far_"):
			await _test_far(net == "far_1")
		elif net.begins_with("wifi_") or net.begins_with("relais_"):
			await _test_trio(int(net.right(1)), net.begins_with("relais_"))
		else:
			await _test_net(net.ends_with("host"), net.begins_with("online"))
		print("ECHECS : %d" % failures)
	else:
		for name: String in ["maze", "puzzles", "story", "chalet", "descent", "prison", "cell", "glide", "swaps", "sleds", "touch", "pads", "escape", "crash", "aim", "catch", "screen", "controls", "doors", "view", "hotbar", "bags", "music", "steady", "loot", "fight", "life", "chat", "voice", "details", "menus", "look", "creative", "portals", "vehicles", "walls", "passers", "clouds", "hours", "lift", "map", "route", "strides", "seats", "halves", "volumes", "skis", "zoom", "gates", "slide", "shake", "vanish", "gravity", "survival", "sniper", "nature", "jar", "matter", "petals", "punch", "letters", "falls", "blood", "ranks", "hero", "planet", "screamer", "crowd", "hops", "peek", "back", "locker", "dark", "ball", "noel", "cars", "moves", "pod", "beams", "folk", "atelier", "wing", "villa", "den", "tour"]:
			if suite == "all" or suite == name:
				print("== ", name)
				await call("_test_" + name)
		print("ECHECS : %d" % failures)
	# Un son en cours à la sortie serait compté comme une fuite de mémoire.
	for voice: AudioStreamPlayer in [main.jukebox._now, main.jukebox._before, main.jukebox._click, main.jukebox._tap]:
		voice.stop()
		voice.stream = null
	main.jukebox.set_process(false)
	for i in 10:
		OS.delay_msec(20)
		await get_tree().process_frame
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


func _open(phase: String, equipped := true) -> void:
	main.busy = false
	Game.clear_items() # Le jeu, lui, ne vide jamais rien.
	if main.level and main.level.loot:
		main.level.loot.things.clear()
	main.go(phase)
	await _frames(3)
	if equipped and phase in ["ski", "locker", "descent"]: # Ce qu'un joueur aurait déjà pris.
		Net.event("helped", [Game.GLIDER if phase == "descent" else Game.SKIS, 1])
		if phase == "ski":
			main.player.set_mode(Player.Mode.SKI)
		elif phase == "locker":
			main.level._skis_off = false
			main.level.removed = 0
	if phase == "ski": # Le jetski du village encombrerait les tests ; _test_beams vérifie qu'il y est.
		main.level.vehicles.restore([])


func _release() -> void:
	for action: String in ["left", "right", "forward", "back", "run", "crouch", "dash", "jump", "interact"]:
		Input.action_release(action)


func _test_maze() -> void:
	var maze := Maze.new()
	for plan in Maze.plans:
		check(plan.size() == Maze.plans[0].size() and plan.all(func(row: String) -> bool: return row.length() == Maze.plans[0][0].length()), "étage aux bonnes dimensions")
	for stair in Maze.stairs:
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


## Un joueur idéal, qui n'utilise que ce qu'il peut atteindre, doit pouvoir finir, et
## par chacune des deux sorties.
func _test_puzzles() -> void:
	var places := {}
	var hidden := {}
	for seed_value in 8:
		Net.level_seed = seed_value * 7919
		await _open("chalet")
		var level: Node = main.level
		level.santa.active = false
		var loot: Loot = level.loot
		loot.set_physics_process(false)
		var maze: Maze = level.maze
		var start: Vector3 = level.spawn().origin
		var near := func(at: Vector3) -> bool: return maze.linked(start, at) or maze.linked(start, Maze.world(maze.beside(Maze.cell_of(at))))
		var spot := func(symbol: String) -> Vector3: return Maze.world(Maze.find(symbol)[0])
		var trips := 0
		for turn in 14:
			var before: int = Game.items.size() + level.opened.size()
			for i in loot.things.size():
				if loot.things[i].holder == Loot.LYING and near.call(loot.things[i].node.global_position):
					Net.request("take", [i])
			for what: String in level.NEEDS:
				var home: Vector3 = spot.call("g") + Vector3.RIGHT * Maze.CELL if what == "attic" else spot.call(level.HIDEAWAYS[what][0])
				if near.call(home) and not level.opened.has(what):
					level._try_open(what)
			if near.call(spot.call("o")) and near.call(spot.call("l")) and not level.opened.has("levers"):
				for i: int in level.order:
					Net.request("lever", [i])
			if near.call(spot.call("L")) and near.call(spot.call("q")):
				while not level.opened.has("clock"):
					Net.request("wind", [])
			if near.call(spot.call("k")) and ["1", "2", "3"].all(func(n: String) -> bool: return near.call(spot.call(n))) and not level.opened.has("safe"):
				for i in 3:
					while level.dials[i] != level.code[i] and not level.opened.has("safe"):
						Net.request("dial", [i])
			await _frames(1)
			if Game.items.size() + level.opened.size() != before:
				trips += 1
		var lost: Array = loot.things.filter(func(thing: Dictionary) -> bool: return thing.holder in [Loot.LYING, Loot.HIDDEN]).map(func(thing: Dictionary) -> String: return thing.item)
		check(lost.is_empty() and level.opened.size() == 12 and trips >= 3, "graine %d : tout s'obtient, en %d tours %s" % [seed_value, trips, lost])
		for i in 8:
			level._try_exit()
		check(level.remaining.is_empty(), "graine %d : le garage et la voiture sont prêts" % seed_value)
		for i in 5:
			level._try_front()
		check(level.barred.is_empty(), "graine %d : la porte d'entrée est libre" % seed_value)
		if seed_value % 2 == 0:
			level._try_front()
		else:
			level._try_exit()
		check(await _in_phase("route"), "graine %d : on sort par %s" % [seed_value, "la porte" if seed_value % 2 == 0 else "le garage"])
		places[loot.things[3].home] = true
		hidden[level.inside.safe] = true
	check(places.size() > 2 and hidden.size() > 2, "les objets changent de place (%d, %d)" % [places.size(), hidden.size()])
	# Un mauvais ordre de leviers remonte tout et prévient le Père Noël.
	await _open("chalet")
	var level: Node = main.level
	level.santa.reset_to(Maze.world(Vector2i(Maze.SHIFT + 6, 4)))
	Net.request("lever", [level.order[1]])
	check(level.pulled.is_empty() and level.santa.state == Santa.State.INVESTIGATE, "mauvais levier : remise à zéro et bruit")
	level._try_open("chest")
	check(not level.opened.has("chest"), "sans clé, le coffre reste fermé")
	Net.event("packed", ["Engrenage", 1])
	level._try_open("machine")
	check(not level.opened.has("machine"), "un seul engrenage ne suffit pas")
	level.santa.reset_to(Maze.world(Vector2i(Maze.SHIFT + 6, 4)))
	Net.event("thrown", [level.loot.held(1, "Engrenage"), level.santa.global_position + Vector3(3, 0, 0), Vector3.ZERO])
	check(level.santa.state == Santa.State.INVESTIGATE, "un objet jeté l'attire")
	Net.request("unlock", ["n'importe où"])
	main._on_shared(1, "x", [])
	Net.request("open", ["n'importe quoi"])
	Net.request("dial", [9])
	Net.request("lever", ["x"])
	check(level.opened.is_empty(), "les demandes absurdes sont ignorées")


## Ce qu'un joueur peut ramasser ou ouvrir, prison comprise, sans jamais tricher sur les portes.
func _sweep_prison(level: Prison) -> void:
	var loot := level.loot
	var reach := func(at: Vector3) -> bool:
		var way := Prison._behind(Maze.cell_of(at))
		return way.is_empty() or level.opened.has(way)
	for i in loot.things.size():
		if loot.things[i].holder == Loot.LYING and reach.call(loot.things[i].node.global_position) and (level.opened.has("toilet") or level.in_cell(loot.things[i].node.global_position)):
			Net.request("take", [i])
	if not level.opened.has("brick"):
		for i in 3:
			Net.request("work", ["brick"])
		return
	if not level.opened.has("toilet"):
		for i in 4:
			Net.request("work", ["toilet"])
		return
	for what: String in Prison.NEEDS:
		if not level.opened.has(what) and (not Prison.HIDEAWAYS.has(what) or reach.call(Maze.world(Maze.find(Prison.HIDEAWAYS[what][0])[0]))):
			level._try_open(what)
	for i in 3:
		Net.request("work", ["bin"])
	if level.opened.has("office"):
		Net.request("work", ["drawer"])
	for i in 2:
		Net.request("work", ["mop"])
	Net.request("wash", [])
	level._spin = minf(level._spin, 0.02)
	Net.request("locker", [level.mine])
	for i in Prison.SWITCHES:
		if (level.bits ^ level.wanted) >> i & 1:
			Net.request("switch", [i])
	for i in 3:
		for turn in 10:
			if level.dials[i] != level.code[i]:
				Net.request("dial", [i])


func _test_prison() -> void:
	var places := {}
	for seed_value in 6:
		Net.level_seed = seed_value * 7919 + 5
		await _open("prison")
		var level: Prison = main.level
		level.santa.active = false
		level.loot.set_physics_process(false)
		var before := -1
		var trips := 0
		while before != Game.items.size() + level.opened.size() and trips < 20:
			before = Game.items.size() + level.opened.size()
			_sweep_prison(level)
			await _frames(4)
			trips += 1
		var lost: Array = level.loot.things.filter(func(thing: Dictionary) -> bool: return thing.holder in [Loot.LYING, Loot.HIDDEN]).map(func(thing: Dictionary) -> String: return thing.item)
		check(lost.is_empty() and trips > 4, "graine %d : tout s'obtient, en %d tours %s" % [seed_value, trips, lost])
		places[level.loot.things[5].home] = true
		level._stuff()
		check(level.dummy() and not Game.items.has("Linge"), "graine %d : le mannequin est complet" % seed_value)
		main.player.place(Transform3D(Basis.IDENTITY, Maze.world(Maze.find("R")[0])))
		await _frames(2)
		level._try_roof()
		check(level.roofed.size() > 0, "sans le Père Noël ni aile, le toit attend")
		level.saint.global_position = main.player.global_position
		level._steal()
		await _frames(2)
		for i in 5:
			if level.is_inside_tree():
				level._try_roof()
		check(Game.items.has(Game.GLIDER) and await _in_phase("villa"), "graine %d : on s'évade par le toit, une aile sur le dos" % seed_value)
	check(places.size() > 2, "les objets changent de place")


func _test_cell() -> void:
	Net.level_seed = 4
	await _open("prison")
	var level: Prison = main.level
	level.santa.active = false
	level.loot.set_physics_process(false)
	check(level.in_cell(main.player.feet()) and level.missing().is_empty(), "on se réveille en cellule")
	check(not level.maze.linked(level.spawn().origin, Maze.world(Maze.find("S")[0])), "la cellule est fermée au gardien")
	level._unscrew()
	Net.request("work", ["toilet"])
	check(not level.opened.has("toilet") and level.done.is_empty(), "sans cuillère, les toilettes ne bougent pas")
	for asked: Array in [["work", ["x"]], ["work", []], ["open", ["x"]], ["open", ["cell"]], ["switch", [9]], ["locker", ["x"]], ["dial", [7]], ["unlock", ["x"]], ["unlock", ["gate"]], ["cover", [true]], ["cover", []], ["stuff", []], ["wash", []]]:
		Net.request(asked[0], asked[1])
	check(level.opened.is_empty() and level.bits == 0 and level.stuffed.is_empty(), "les demandes absurdes sont ignorées")
	for i in 3:
		Net.request("work", ["brick"])
	Net.request("take", [0])
	check(Game.items.has("Cuillère"), "la brique cachait la cuillère")
	for i in 4:
		level._unscrew()
	check(level.opened.has("toilet"), "quatre boulons, et les toilettes glissent")
	level._unscrew()
	await _frames(20)
	check(Maze.storey_at(main.player.global_position.y) == 0 and main.player.crouching, "on rampe dans le conduit")
	Input.action_press("jump")
	await _frames(12)
	Input.action_release("jump")
	check(main.player.global_position.y < 0.3, "sans pouvoir s'y redresser")
	# Jusqu'à la laverie, pour de vrai.
	var goal := Maze.world(Vector2i(3, 8))
	for tick in 1600:
		var way := level.maze.path(main.player.global_position, goal)
		var at: Vector3 = main.player.global_position
		if Vector2(at.x - goal.x, at.z - goal.z).length() < 0.6:
			break
		var next: Vector3 = way[0] if not way.is_empty() else goal
		main.player.rotation.y = atan2(at.x - next.x, at.z - next.z)
		Game.joystick = Vector2(0, -1)
		await _frames(2)
	Game.joystick = Vector2.ZERO
	check(main.player.global_position.distance_to(goal) < 1.0, "le conduit mène sous la laverie %s" % main.player.global_position)
	check(level.missing() == [Net.me()], "à l'appel, on nous cherchera")
	level._crawl(Vector2i(Maze.SHIFT + 3, 8))
	await _frames(20)
	check(Maze.storey_at(main.player.global_position.y) == 1 and not main.player.crouching, "on sort par la grille, debout")
	# L'appel.
	level.santa.active = true
	level.santa.reset_to(Maze.world(Vector2i(Maze.SHIFT + 21, 4)))
	var call_roll := func() -> void:
		level.roll = 0.02
		await _frames(4)
		check(level.round >= 0.0 and level._cops.all(func(cop: Folk) -> bool: return cop.visible), "trois gardiens partent faire l'appel")
		level.round = level._beat_time() + 1.0
		await _frames(2)
		check(level._cops.all(func(cop: Folk) -> bool: return level.in_cell(cop.position)), "ils entrent tous dans la cellule")
		level.round = level._beat_time() + Prison.LOOK * 0.6
		await _frames(3)
		level.round = level._beat_time() * 2.0 + Prison.LOOK + 1.99
		await _frames(4)
		check(level.round < 0.0 and not level._cops[0].visible, "puis ils repartent")
	level._cover(true)
	await call_roll.call()
	check(level.alarm > 25.0 and level.santa.state != Santa.State.PATROL, "absent à l'appel : alerte")
	check(level._beacons.all(func(light: Light3D) -> bool: return light.visible) and level.santa.haste > 1.0, "les lumières rouges clignotent, le gardien presse le pas")
	level.santa.reset_to(Maze.world(Vector2i(Maze.SHIFT + 21, 4)))
	level.alarm = 0.0
	level._crawl(Vector2i(Maze.SHIFT + 2, 2))
	await call_roll.call()
	check(level.alarm == 0.0 and level.roll > 100.0, "présent à l'appel, toilettes en place : rien")
	check(not level._beacons[0].visible, "les lumières rouges s'éteignent")
	level._crawl(Vector2i(Maze.SHIFT + 3, 8))
	for item in Prison.DUMMY:
		Net.event("packed", [item, 1])
	level._stuff()
	await call_roll.call()
	check(level.dummy() and level.alarm == 0.0 and level.roll > 100.0, "le mannequin répond à notre place")
	Net.request("cover", [false])
	check(not level.covered and level.gates.cover.enabled, "on écarte les toilettes")
	await call_roll.call()
	check(level.alarm > 25.0 and not level.opened.has("toilet"), "trou découvert : alerte, et ils revissent tout")
	level.alarm = 0.0
	for i in 4:
		Net.request("work", ["toilet"])
	check(level.opened.has("toilet"), "il faut dévisser à nouveau")
	# Les caméras.
	level.santa.active = true
	level.santa.reset_to(Maze.world(Vector2i(2 * Maze.SHIFT + 20, 9)))
	level.santa.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.place(Transform3D(Basis.IDENTITY, Maze.world(Vector2i(Maze.SHIFT + 8, 5)) + Vector3.UP * 0.05))
	Net.event("packed", [Game.COP, 1])
	Game.equip(Game.slots.find(Game.COP))
	await _frames(700)
	check(main.player.disguised and level.alarm == 0.0, "en policier, les caméras ne disent rien")
	check(level.santa._ignored(main.player), "le gardien non plus")
	Game.use_item(Game.COP)
	await _frames(2)
	check(not main.player.disguised, "sans la tenue, on redevient soi-même")
	check(await _until(func() -> bool: return level.alarm > 0.0, 700), "une caméra nous filme : alerte")
	level.alarm = 0.0
	for i in Prison.SWITCHES:
		if level.wanted >> i & 1:
			Net.request("switch", [i])
	check(level.opened.has("panel"), "les bons interrupteurs coupent les caméras")
	await _frames(500)
	check(level.alarm == 0.0, "elles ne filment plus")
	Net.request("locker", [(level.mine + 1) % 6])
	check(not level.opened.has("lockers"), "le casier d'un autre reste vide")
	# Celui qui arrive en cours de route.
	Net.request("dial", [1])
	var now := level.snapshot()
	await _open("prison")
	level = main.level
	level.santa.active = false
	level.restore(1, "state", [now])
	check(level.opened.has("toilet") and level.opened.has("panel") and level.dummy() and level.dials[1] == 1, "un nouveau venu retrouve la prison telle quelle")
	# Le gardien.
	level._crawl(Vector2i(Maze.SHIFT + 12, 5))
	level.santa.active = true
	level.santa.reset_to(Maze.world(Vector2i(Maze.SHIFT + 14, 5)))
	level.santa.rotation.y = PI / 2 # Face au joueur : sinon sa ronde l'emmène parfois ailleurs.
	check(await _until(func() -> bool: return level.downed.has(Net.me()) or level.in_cell(main.player.feet()), 300), "le gardien nous attrape")
	check(await _until(func() -> bool: return level.in_cell(main.player.feet()), 900), "et nous ramène en cellule")
	check(level.tune().is_empty(), "sans musique : personne n'en a demandé")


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
	_top()
	await _frames(2)
	var twice := func() -> void:
		player.global_position = main.level.ground(Vector3(0, 0, -265)) + Vector3.UP
		await _frames(3)
	player.global_position = main.level.ground(Vector3(0, 0, -265)) + Vector3.UP
	await _frames(3)
	check(main.level.closed, "les vestiaires ouvrent après deux descentes")
	for i in 4:
		_top()
		await _frames(2)
		await twice.call()
	check(main.level.runs == 6 and player.mode == Player.Mode.SKI, "et la piste se redescend encore, sans limite")
	main.level._enter_lodge()
	await _frames(3)
	check(main.phase == "locker", "entrée au vestiaire")
	main.level._leave()
	await _frames(2)
	check(main.phase == "locker", "sortie refusée avec l'équipement")
	await _until(func() -> bool: return main.level.loot.held(1, Game.SKIS) >= 0, 120)
	main.level._rack()
	main.level._rack()
	await _frames(5)
	for node in get_tree().get_nodes_in_group("interactable"):
		if node != main.level._exit:
			node.use()
	main.level._leave()
	await _frames(3)
	check(main.phase == "night" and main.level.night, "il fait nuit à la sortie")
	check(main.level._crowd.is_empty() and main.level._skiers.is_empty(), "la station est déserte")
	player = main.player
	check(player.mode == Player.Mode.WALK, "on est à pied")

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
	for i in 3:
		level.loot.reveal(i)
		Net.request("take", [i])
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
	check(not Game.items.is_empty() and level.loot.things.slice(0, 3).all(func(thing: Dictionary) -> bool: return thing.holder == 1), "attrapé, on garde ce qu'on portait")
	await _frames(3)
	check(player.global_position.distance_to(level.spawn().origin) < 1.5, "retour à l'entrée après capture")
	santa.active = false
	_take_all()
	check(await _walk_to(Maze.world(Maze.find("X")[0])), "la porte du garage est accessible")
	for i in 9:
		level._try_exit()
	await _frames(3)
	check(main.phase == "route", "l'évasion mène au village, de nuit")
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
## ce qu'un joueur voit (sapins, rochers, boules, ligne rouge), et garde la plus dégagée.
func _drive(level: Node) -> void:
	var from: Vector3 = level.pos
	var near: Array = []
	for list: Array in [level.trees, level.rocks]:
		for spot: Vector3 in list:
			if spot.z < from.z + 3.0 and spot.z > from.z - 85.0:
				near.append([Vector2(spot.x, spot.z), 1.35 if list == level.trees else 2.3])
	var best := -INF
	var want := from.x
	for i in 19:
		var goal := (i - 9) * 2.6
		var x := from.x
		var santa: Vector2 = level._santa_at
		var score := 20.0 - absf(goal) * 0.02 - absf(goal - from.x) * 0.03
		for step in 20:
			var time := (step + 1) * 0.1
			x = move_toward(x, goal, 1.8)
			var here := Vector2(x, from.z - level.speed * time)
			var room := 9.0
			for spot: Array in near:
				room = minf(room, here.distance_to(spot[0]) - spot[1])
			for ball: Dictionary in level.balls:
				var at: Vector3 = ball.node.position + ball.vel * time
				room = minf(room, here.distance_to(Vector2(at.x, at.z)) - ball.radius - 0.7)
			if level.charging and level.gap < level.LANE:
				santa = Vector2(move_toward(santa.x, x, 0.6) if santa.y - here.y > level.SANTA_COMMIT else santa.x, santa.y - 4.8)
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
	Game.joystick = Vector2(clampf(delta, -1.0, 1.0) if absf(delta) > 0.2 else 0.0, 0.0)


## Même idée en vol : aiguilles, traîneau, rennes et oiseaux, en largeur comme en hauteur.
## Au bout, vise une motoneige garée et lâche l'aile au bon moment.
func _fly(level: Node) -> void:
	var from: Vector3 = level.pos
	var end: float = Slope.ZONES[level.zone][2]
	if from.z < end + 150.0:
		var there: Vector3 = level.landing()
		var seat := _nearest_seat(level, there)
		var side := seat.x - from.x
		Game.joystick = Vector2(clampf(side, -1.0, 1.0) if absf(side) > 0.3 else 0.0, 1.0 if from.y - Slope.height(from.x, from.z) < 16.0 else 0.0)
		if there.z < seat.z + 1.5 and absf(side) < 2.5:
			level._let_go()
			Game.joystick = Vector2.ZERO
		return
	var best := -INF
	var want := Vector2.ZERO
	for i in 13:
		for climb: float in [-1.0, 0.0, 1.0]:
			var goal := clampf(from.x + (i - 6) * 5.0, -50.0, 50.0)
			var x := from.x
			var over := from.y - Slope.line(from.z) # Hauteur au-dessus de la ligne de vol.
			var chase := Vector3(level._santa_at.x, level._santa_y - Slope.line(level._santa_at.y), level._santa_at.y)
			var score := 30.0 - absf(goal) * 0.05 - absf(goal - from.x) * 0.02 - absf(climb) * 0.3
			score -= absf(over + climb * 6.0 - 16.0) * 0.12
			for step in 26:
				var time := (step + 1) * 0.1
				x = move_toward(x, goal, 2.1)
				over += (-level.SINK + climb * (6.0 if climb > 0.0 else 11.0)) * 0.1
				var here := Vector3(x, 0, from.z - level.speed * time)
				here.y = Slope.line(here.z) + over
				var room := 9.0
				for needle: Array in level.needles:
					if here.y < needle[2] + 1.0:
						room = minf(room, Vector2(x - needle[0].x, here.z - needle[0].z).length() - needle[1] - 2.6)
				for one: Dictionary in level.deer:
					room = minf(room, (one.node.position + one.vel * time + Vector3.UP * 1.1).distance_to(here + Vector3.UP * 1.4) - 2.8)
				for flock: Dictionary in level.flocks:
					for k in [0, 3, 4, 7, 8]:
						room = minf(room, (level._bird(flock, k) + flock.vel * time).distance_to(here + Vector3.UP * 1.8) - 2.6)
				if not level.herding and level.gap < level.LANE:
					var side := 0.7 if chase.z - here.z > level.AIR_COMMIT else 0.0
					chase = Vector3(move_toward(chase.x, x, side), move_toward(chase.y, over, side), chase.z - maxf(level.AIR_SPEED, level.speed + 8.0) * 0.1)
					if absf(chase.z - here.z) < 6.0:
						room = minf(room, Vector2(chase.x - x, chase.y - over).length() - 3.2)
				if room < 0.0 or here.y < Slope.height(x, here.z) + 3.0:
					score -= 30.0 - step * 0.8
					break
				score -= maxf(0.0, 1.0 - room) * 0.4
			if score > best:
				best = score
				want = Vector2(goal, climb)
	var delta := want.x - from.x
	Game.joystick = Vector2(clampf(delta, -1.0, 1.0) if absf(delta) > 0.3 else 0.0, want.y)


## La motoneige garée la plus facile à viser : le repère de chute ne l'a pas encore passée.
func _nearest_seat(level: Node, there: Vector3) -> Vector3:
	var best := level.parked[-1] as Vector3
	var least := INF
	for seat: Vector3 in level.parked:
		var ahead := there.z - seat.z
		var cost := absf(seat.x - level.pos.x) + ahead * 0.2
		if ahead > -1.0 and ahead < 330.0 and cost < least:
			least = cost
			best = seat
	return best


## Fait toute la descente comme un joueur : sauts, ailes, voile à changer.
func _pilot(level: Node) -> void:
	# Un appui ne compte pas dans l'image où l'on relâche.
	var free := not Input.is_action_pressed("jump")
	Input.action_release("jump")
	var end: float = Slope.ZONES[level.zone][2]
	match level.stage:
		level.Stage.SLED:
			_drive(level)
			if end > Slope.BOTTOM and level.pos.z < end + 45.0 and free:
				Input.action_press("jump")
		level.Stage.GLIDE:
			_fly(level)
		level.Stage.LEAP:
			if not Slope.ZONES[level.zone][0] and not level._torn and free:
				Input.action_press("jump")


## Le vol : fusée, charge du traîneau, rennes, oiseaux, nuages.
func _test_glide() -> void:
	await _open("descent")
	var level: Node = main.level
	check(Slope.BOTTOM <= -3900.0 and level.trees.size() > 140 and level.rocks.size() > 25, "une longue montagne (%d m, %d sapins, %d rochers)" % [-Slope.BOTTOM, level.trees.size(), level.rocks.size()])
	check(Slope.line(-1000.0) / -1000.0 >= 0.45, "une pente bien plus raide")
	var kinds := Slope.ZONES.map(func(zone: Array) -> bool: return zone[0])
	check(kinds == [false, true, false, true, false, true, false], "motoneige et deltaplane s'enchaînent")
	var quiet := func() -> void:
		level.pos.x = 0.0
		level._start_zone(3)
		level.needles.clear()
		level._safe = 0.0
		level.herding = false
		level._flock_in = 999.0
		level._santa_at.y = level.pos.z + 200.0
	await quiet.call()
	await _frames(5)
	check(level._sleigh.herd.size() == 2 and main.hud._rocket.visible and level.stamina == 1.0, "des rennes tirent le traîneau, la réserve s'affiche")
	Input.action_press("run")
	var burning := 0
	var top := 0.0
	for i in 60:
		await _frames(1)
		top = maxf(top, level.speed)
		burning += int(level._rig.get_node("Glider/Flames").visible)
	_release()
	check(top > 42.0, "la fusée propulse (%.0f m/s)" % top)
	check(burning > 24 and burning < 32, "réserve vide en 0,45 s, dix fois plus vite qu'à pied (%d images)" % burning)
	var wind: Array = level._rig.get_meta("wind")
	check(wind.size() == 4 and wind.all(func(ribbon: Ribbon) -> bool: return ribbon.is_visible_in_tree() and ribbon.length() > 20), "le vent laisse des traînées derrière l'aile")
	# La fusée fait monter ; c'est l'aile qui choisit entre la hauteur et la vitesse.
	var flights := {}
	for wing: Array in [["cabré", "back"], ["à plat", ""], ["en piqué", "forward"]]:
		await quiet.call()
		var start: float = level.pos.y - Slope.line(level.pos.z)
		flights[wing[0]] = [0.0, 0.0]
		if wing[1]:
			Input.action_press(wing[1])
		Input.action_press("run")
		for i in 90:
			await _frames(1)
			flights[wing[0]][0] = maxf(flights[wing[0]][0], level.pos.y - Slope.line(level.pos.z) - start)
			flights[wing[0]][1] = maxf(flights[wing[0]][1], level.speed)
		_release()
	check(flights["cabré"][0] > 15.0 and flights["cabré"][1] < 37.0, "cabré, elle fait gagner %.0f m sans prendre de vitesse (%.0f m/s)" % flights["cabré"])
	check(flights["à plat"][0] > 5.0 and flights["à plat"][0] < flights["cabré"][0] and flights["à plat"][1] < 50.0, "à plat, un peu des deux (%.0f m, %.0f m/s)" % flights["à plat"])
	check(flights["en piqué"][0] < 5.0 and flights["en piqué"][1] > 60.0, "en piqué, elle fonce (%.0f m, %.0f m/s)" % flights["en piqué"])
	await quiet.call()
	level.stamina = 0.0
	await _frames(60)
	check(absf(level.stamina - 0.053) < 0.006, "elle se recharge trois fois moins vite (%.3f par seconde)" % level.stamina)
	# La charge commence pile derrière nous, même si l'on s'est décalé entre-temps.
	await quiet.call()
	level._place_santa(50.0)
	Game.joystick = Vector2(1, 0)
	check(await _until(func() -> bool: return level._lane[0].visible or level._lane[1].visible, 200) and Vector2(level._santa_at.x - level.pos.x, 0).length() < 1.5 and level.gap > 24.0, "la ligne rouge apparaît pile derrière nous (%.1f m d'écart)" % absf(level._santa_at.x - level.pos.x))
	Game.joystick = Vector2(-1, 0)
	check(await _until(func() -> bool: return level.herding, 400) and level.stage == level.Stage.GLIDE, "s'écarter l'évite")
	Game.joystick = Vector2.ZERO
	# Puis c'est aux rennes, sans lui.
	var both := false
	var charges := 0
	for i in 200:
		await _frames(1)
		level._safe = 1.0
		level.pos.z = maxf(level.pos.z, Slope.ZONES[3][2] + 230.0)
		charges = maxi(charges, level.deer.size())
		both = both or (level._santa.visible and not level.deer.is_empty())
	check(charges >= 2 and not both, "les rennes chargent à leur tour, jamais en même temps que lui (%d à la fois)" % charges)
	await quiet.call()
	level._place_santa(29.0)
	level._warned = true
	check(await _until(func() -> bool: return level.stage == level.Stage.WRECK, 300), "le traîneau rattrape qui n'esquive pas")
	check(await _until(func() -> bool: return level.stage == level.Stage.GLIDE, 200) and level.pos.z > Slope.ZONES[3][1] - 40.0, "et le vol recommence")
	# Un renne déchire la voile. Après une chute, on repart de là.
	await quiet.call()
	level.pos.z -= 120.0
	level.pos.y = Slope.line(level.pos.z) + 15.0
	level._santa_at.y = level.pos.z + 200.0
	level._add_deer(level.pos + Vector3(0, -5, -14), Vector3(0, 5, 10))
	var far: float = level.pos.z
	var booms: int = level.blasts
	var whole: float = level.sail
	check(await _until(func() -> bool: return level.sail < whole - 0.1, 40) and level.stage == level.Stage.GLIDE and level.blasts == booms, "percuter un renne déchire la voile, sans tuer (%.2f)" % level.sail)
	check(main.hud._sail.visible and absf(main.hud._sail.value - level.sail) < 0.02 and level._rig.get_meta("frays").any(func(strip: Node3D) -> bool: return strip.visible), "la barre de vie de la voile descend, des lambeaux pendent")
	level.explode("test", level._fly_again)
	check(level.blasts == booms + 1 and not level._rig.visible and level._flying.size() >= 1, "une chute : l'aile disparaît, le pilote est projeté")
	check(await _until(func() -> bool: return level.stage == level.Stage.GLIDE, 150) and level._rig.visible, "puis on repart en vol")
	check(absf(level.pos.z - far) < 40.0 and level.pos.y > Slope.height(level.pos.x, level.pos.z) + 20.0 and level.gap > 40.0, "au même endroit, bien au-dessus du sol, le traîneau loin derrière")
	# Une bande d'oiseaux fait perdre le contrôle.
	await quiet.call()
	level._send_flock()
	check(level.flocks.size() == 1 and level.flocks[0].at.z < level.pos.z - 80.0, "des oiseaux arrivent en bande")
	level.flocks[0].at = level.pos + Vector3(0, 0, -20)
	level.flocks[0].vel = Vector3(0, -11, 10)
	check(await _until(func() -> bool: return level._stun > 0.0, 60) and level.stage == level.Stage.GLIDE, "les heurter fait perdre le contrôle un instant")
	# À travers un nuage, on traîne de la brume.
	await quiet.call()
	var cloud: Vector3 = level._clouds[1]._clouds[1].at
	level.pos = cloud + Vector3(0, 8, 0)
	level._santa_at.y = level.pos.z + 200.0
	await _frames(2)
	check(level._soak() > 0.5, "on passe à travers les nuages (%.2f)" % level._soak())
	level.pos = cloud + Vector3(60, 0, -60)
	level.pos.y = Slope.line(level.pos.z) + 15.0
	level._santa_at.y = level.pos.z + 200.0
	await _frames(12)
	var mist: Array = level._rig.get_meta("mist")
	check(mist[0].strength > 0.5 and mist[0].length() > 3 and level._rig.get_meta("puffs").emitting, "on en sort avec des traînées de nuage")
	await _frames(130)
	check(mist[0].strength == 0.0, "qui s'effacent")
	check(level.tune() == "chasse", "la musique de poursuite joue")


## Les passages d'un engin à l'autre, et la voile à changer soi-même.
func _test_swaps() -> void:
	await _open("descent")
	var level: Node = main.level
	var body := Game.GEAR + 1
	check(Game.slots[body] == Game.GLIDER and main.hud.hotbar.visible, "le deltaplane est porté à la place du plastron, l'inventaire est là")
	var end: float = Slope.ZONES[0][2]
	var ride := func(before: float) -> void:
		level.zone = 0
		level.trees.clear()
		level.rocks.clear()
		level.pos = Vector3(0, 0, end + before)
		level._ride(32.0)
		level._ball_in = 999.0
		level._safe = 99.0
		level._santa_at.y = level.pos.z + 200.0
	var tap := func(action: String) -> void:
		Input.action_press(action)
		await _frames(2)
		Input.action_release(action)
		await _frames(2)
	await ride.call(300.0)
	await tap.call("jump")
	check(level.stage == level.Stage.SLED, "loin des rochers, on reste sur la motoneige")
	await ride.call(20.0)
	check(await _until(func() -> bool: return level.stage == level.Stage.WRECK, 90), "sans sauter, on se fracasse sur les rochers")
	check(await _until(func() -> bool: return level.stage == level.Stage.SLED, 200) and level.pos.z > end + 150.0, "et l'on repart avec de l'élan")
	await ride.call(45.0)
	await tap.call("jump")
	check(level.stage == level.Stage.LEAP and level._empty.size() == 1, "sauter quitte la motoneige, qui continue seule")
	check(await _until(func() -> bool: return level._empty.is_empty(), 120) and level.stage == level.Stage.LEAP and level.pos.y > Slope.height(level.pos.x, level.pos.z) + 3.0, "elle explose sur les rochers, pas nous")
	await tap.call("jump")
	check(level.stage == level.Stage.GLIDE and level.zone == 1, "un second saut ouvre le deltaplane")
	await ride.call(45.0)
	Game.fill(body, "", 0)
	await tap.call("jump")
	await tap.call("jump")
	check(level.stage == level.Stage.LEAP, "sans deltaplane sur le dos, rien ne s'ouvre")
	check(await _until(func() -> bool: return level.stage == level.Stage.WRECK, 400), "et l'on s'écrase")
	# Le renne, au bout du premier vol : la voile garde son accroc.
	Net.event("helped", [Game.GLIDER, 1])
	level.sail = 1.0
	level._start_zone(1)
	level.needles.clear()
	level.pos = Vector3(0, Slope.line(-1080.0) + 12.0, -1080.0)
	level._santa_at.y = level.pos.z + 200.0
	var bag: Array = Game.slots.duplicate()
	Game.joystick = Vector2(0.4, -0.9) # Même en piquant à fond pour lui échapper.
	check(await _until(func() -> bool: return level._ripped, 300), "un renne qu'on ne peut pas éviter déchire la voile")
	Game.joystick = Vector2.ZERO
	check(level.stage == level.Stage.GLIDE and level.sail < 0.85 and level.sail > 0.6 and Game.slots == bag, "elle tient encore, et personne ne touche à l'inventaire (%.2f)" % level.sail)
	# Elle s'use en volant, bien plus au-dessus de la neige.
	var worn := {}
	for part: int in [3, 4]:
		level._start_zone(3)
		level.needles.clear()
		level.sail = 1.0
		level.zone = part
		level.pos = Vector3(0, Slope.line(Slope.ZONES[part][1] - 200.0) + 20.0, Slope.ZONES[part][1] - 200.0)
		level._santa_at.y = level.pos.z + 200.0
		level._flock_in = 999.0
		var from: float = level.pos.z
		await _frames(60)
		worn[part] = (1.0 - level.sail) / (from - level.pos.z)
	check(worn[3] > 0.0 and worn[4] > worn[3] * 3.0, "elle s'use en volant, et %.1f fois plus vite au-dessus de la neige" % (worn[4] / worn[3]))
	var rock := 0.0
	var snow := 0.0
	for span in Slope.ZONES.slice(1):
		if span[0]:
			rock += span[1] - span[2]
		else:
			snow += span[1] - span[2]
	var spare: float = 1.0 - rock * level.WEAR - level.RIP
	check(spare > 2.0 * level.GORE and spare < snow * level.WEAR * level.ROUGH, "de la marge pour deux accrocs de plus (%.2f), pas pour tout descendre en volant" % spare)
	# En lambeaux, elle lâche ; on reprend au décollage avec juste de quoi finir.
	level.sail = 0.1
	level._start_zone(3)
	level.needles.clear()
	level.sail = 0.001
	check(await _until(func() -> bool: return level._torn, 60) and level._rig.get_node("Torn").visible, "usée jusqu'au bout, elle lâche")
	check(await _until(func() -> bool: return level.stage == level.Stage.GLIDE, 500) and level.zone == 3 and level.sail > 0.4 and level.sail < 0.6 and Game.slots == bag, "on reprend au décollage, avec de quoi finir (%.2f)" % level.sail)
	level.sail = 1.0
	# Sans deltaplane, on en trouve un dans la neige.
	while level.loot.held(1, Game.GLIDER) >= 0:
		Net.event("spent", [level.loot.held(1, Game.GLIDER)])
	level._start_zone(2)
	level.trees.clear()
	level.rocks.clear()
	level._ball_in = 999.0
	level._safe = 99.0
	level.pos = level._planted[1].position + Vector3(0, 0, 30)
	check(not Game.items.has(Game.GLIDER) and await _until(func() -> bool: return Game.slots[body] == Game.GLIDER, 120), "sans deltaplane, on en ramasse un planté dans la neige")
	# Lâcher l'aile au-dessus d'une motoneige.
	level._start_zone(3)
	level.needles.clear()
	var seat: Vector3 = level.parked[Slope.PARKED.size() + 2]
	level.pos = Vector3(seat.x, Slope.line(seat.z + 90.0) + 12.0, seat.z + 90.0)
	level._santa_at.y = level.pos.z + 200.0
	await _frames(2)
	check(level._target.visible, "un repère montre où l'on tomberait")
	check(await _until(func() -> bool: return level.landing().z < seat.z + 1.5, 300), "le repère arrive sur la motoneige")
	Input.action_press("crouch")
	await _frames(1)
	Input.action_release("crouch")
	await _frames(1)
	check(level.stage == level.Stage.GLIDE, "un seul appui ne lâche rien")
	Input.action_press("crouch")
	await _frames(1)
	Input.action_release("crouch")
	await _frames(1)
	check(level.stage == level.Stage.LEAP, "deux appuis lâchent l'aile")
	check(await _until(func() -> bool: return level.stage == level.Stage.SLED, 240) and level.zone == 4, "on tombe sur la motoneige")
	level._start_zone(3)
	level.pos = Vector3(4, Slope.line(seat.z + 60.0) + 30.0, seat.z + 60.0)
	level._let_go()
	check(await _until(func() -> bool: return level.stage == level.Stage.WRECK, 300), "tomber à côté fait mal")
	check(await _until(func() -> bool: return level.stage == level.Stage.GLIDE, 200) and level.pos.z > Slope.ZONES[3][2] + 200.0, "on reprend le vol avec de quoi viser")
	level.pos.z = Slope.ZONES[3][2] - 108.0
	level.pos.y = Slope.line(level.pos.z) + 25.0
	check(await _until(func() -> bool: return level.zone == 4, 60) and level.stage == level.Stage.GLIDE, "on peut continuer au-dessus de la neige, au prix de la voile")
	level.zone = 6
	level.pos.z = Slope.ZONES[6][1] - 108.0
	level.pos.y = Slope.line(level.pos.z) + 25.0
	check(await _until(func() -> bool: return level.stage == level.Stage.WRECK, 60), "mais la vallée se gagne en motoneige")
	level._wreck = 99.0


## Toute la montagne d'une traite, jusqu'à la police.
func _test_descent() -> void:
	await _open("descent")
	var level: Node = main.level
	# La caméra se tourne, en motoneige comme en deltaplane, et reste où on la met.
	for part: int in [0, 1]:
		level._turn = Vector2.ZERO
		level._start_zone(part)
		var kind := "en motoneige" if part == 0 else "en deltaplane"
		await _frames(2)
		check(level._camera.position.z > level.pos.z + 3.0, "caméra derrière, " + kind)
		level._look(Vector2(PI, 0.0))
		await _frames(2)
		check(level._camera.position.z < level.pos.z - 3.0, "on peut regarder derrière soi, " + kind)
		Game.look_delta = Vector2(100, 0)
		var before: float = level._turn.x
		await _frames(1)
		check(absf(angle_difference(before, level._turn.x)) > 0.3 and Game.look_delta == Vector2.ZERO, "au doigt aussi, " + kind)
		var held: Vector2 = level._turn
		await _frames(260)
		check(level._turn.is_equal_approx(held), "et elle reste où on l'a mise, " + kind)
	level._start_zone(0)
	level.blasts = 0
	var counts := {"frames": 0, "last": -1}
	var seen: Array[int] = []
	var down := await _until(func() -> bool:
		counts.frames += 1
		if level.zone not in seen:
			seen.append(level.zone)
		_pilot(level)
		return level.stage == level.Stage.ARREST, 60 * 600)
	Game.joystick = Vector2.ZERO
	_release()
	check(down, "la vallée est atteinte en %d s (%d chutes)" % [counts.frames / 60, level.blasts])
	check(seen == [0, 1, 2, 3, 4, 5, 6], "par toutes les zones %s" % [seen])
	check(level.arrest.at_line == 0 and level.arrest._us.size() == 1, "la police attend")
	await _frames(3)
	check(Game.sail < 0.0, "la barre de la voile s'efface pendant la scène")
	check(await _until(func() -> bool: return level.arrest.at_line == 2, 60 * 12) and level.arrest._cuffed == [level.arrest._santa], "elle menotte d'abord le Père Noël")
	check(await _until(func() -> bool: return level.arrest.at_line == 5, 60 * 20) and level.arrest._cuffed == level.arrest._us, "puis nous, à sa place")
	check(await _until(func() -> bool: return main.phase == "prison", 60 * 20), "et l'on finit en prison")


## Chocs, explosions, boules de neige et charge du Père Noël.
func _test_sleds() -> void:
	await _open("descent")
	var level: Node = main.level
	var clear := func() -> void:
		level._start_zone(0)
		level._safe = 0.0
		level._ball_in = 999.0
		level.blasts = 0
	Game.joystick = Vector2(0, -1)
	await clear.call()
	var gap: float = level.gap
	await _frames(100)
	check(level.gap < gap - 5.0 and level.speed > 38.0, "à fond, il va encore plus vite que nous (%.0f m puis %.0f m)" % [gap, level.gap])
	# Il se place exactement derrière nous avant de charger, même si l'on bouge.
	await clear.call()
	level.trees.clear()
	level.rocks.clear()
	level.pos.x = -15.0
	level._place_santa(46.0)
	Game.joystick = Vector2(1, 0)
	check(await _until(func() -> bool: return level.gap < level.LANE, 200) and absf(level._santa_at.x - level.pos.x) < 1.0, "la ligne rouge apparaît sous nos pieds, même en mouvement (%.1f m)" % absf(level._santa_at.x - level.pos.x))
	Game.joystick = Vector2(0, -1)
	var lane: float = level._santa_at.x
	level.pos.x = lane - 20.0
	await _frames(40)
	check(absf(level._santa_at.x - lane) < 6.0, "lancé, il tourne lentement")
	Game.joystick = Vector2.ZERO
	# Sapin et rochers.
	for kind: String in ["trees", "rocks"]:
		await clear.call()
		var spot := Vector3(3.0, 0, -90.0)
		level.get(kind).append(spot)
		level.pos = spot + Vector3(0, 0, 8.0)
		level._place_santa(60.0)
		check(await _until(func() -> bool: return level.stage == level.Stage.WRECK, 60), "%s : la motoneige explose" % ("un sapin" if kind == "trees" else "un rocher"))
	check(not level._rig.visible and level._flying.size() >= 1, "l'engin disparaît, le pilote est projeté")
	var z: float = level.pos.z
	check(await _until(func() -> bool: return level.stage == level.Stage.SLED, 200) and level.pos.z > z and level.pos.z < z + 20.0, "on repart presque au même endroit")
	check(level._safe > 1.0, "avec un court répit")
	level.trees.clear()
	level.rocks.clear()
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
	level.speed = 32.0
	level._roll(0.01)
	check(level.balls.size() == 1 and absf(level.balls[0].node.position.x) > level.HALF_WIDTH + 10.0 and level.balls[0].node.position.y > Slope.snow(0, level.balls[0].node.position.z) + 5.0, "elles descendent des pentes")
	# Père Noël : on recommence.
	await clear.call()
	level.pos = Vector3(-20, 0, -140)
	level._santa_at = Vector2(-20, -136)
	check(await _until(func() -> bool: return level.stage == level.Stage.WRECK, 30), "rattrapé, on explose")
	check(await _until(func() -> bool: return level.stage == level.Stage.SLED, 200) and level.pos.z > -5.0, "et le champ de neige recommence")
	# Chocs entre joueurs.
	var rig: Node3D = level._make_rig(Look.DEFAULT)
	level.others[99] = rig
	var rams: Array[Array] = []
	Net.shared.connect(func(_sender: int, what: String, args: Array) -> void:
		if what == "ram":
			rams.append(args))
	await clear.call()
	level.pos = Vector3(-20, Slope.snow(-20, -30), -30)
	level._on_state(99, [level.pos + Vector3(1, 0, 0), Vector3.ZERO, level.Stage.SLED, Vector3(0, 0, -14), false, true, 1.0])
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
	level._on_state(99, [level.pos, Vector3.ZERO, level.Stage.GLIDE, Vector3.ZERO, true, false, 0.5])
	check(rig.get_node("Glider").visible and not rig.get_node("Sled").visible, "on voit l'autre en deltaplane")
	var count: int = level.balls.size()
	level._on_shared(99, "ball", [Vector3(NAN, 0, 0), Vector3.ZERO, 1.0])
	check(level.balls.size() == count, "une boule truquée est ignorée")


func _shot(folder: String, name: String, wait := 0.5) -> void:
	await get_tree().create_timer(wait).timeout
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
		await _shot(folder, "aventure") # Celle de la carte, dans le menu des aventures.
		var title := Label.new()
		title.text = "HORS-PISTE"
		title.add_theme_font_override("font", Fonts.title())
		title.add_theme_font_size_override("font_size", 120)
		Fonts.glow(title)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		title.offset_top = 120
		main.hud.add_child(title)
		var number := title.duplicate() as Label
		number.text = "VERSION %s" % ProjectSettings.get_setting("application/config/version")
		number.add_theme_font_size_override("font_size", 64)
		number.offset_top = 262
		main.hud.add_child(number)
		await _shot(folder, "chargement")
	elif only == "fouille":
		await _on_foot()
		for item: String in ["Fusible", Game.ORB, Game.LIT_JAR, "Tank"]:
			Game.add_item(item)
		Net.peek._start("Lila")
		Net.peek.theirs.resize(Game.slots.size())
		Net.peek.theirs.fill("")
		for spec: Array in [[0, Game.SNIPER], [1, Game.JAR], [12, "Clé du garage"], [Game.GEAR, "Casque"], [Game.GEAR + 3, Game.SKIS], [Game.OFFHAND, Game.EMPTY_ORB]]:
			Net.peek.theirs[spec[0]] = spec[1]
		Net.peek.changed.emit()
		await _shot(folder, "u_fouille", 0.8)
		Net.peek.stop()
		Account.token = "essai"
		Account.admin = true
		await _frames(2)
		main._pause()
		await _shot(folder, "u_pause", 0.8)
		main.hud.hide_menu()
		get_tree().paused = false
	elif only == "arrestation":
		await _arrest_shots(folder)
	elif only == "noel":
		await _noel_shots(folder)
	elif only == "prison":
		await _prison_shots(folder)
	elif only == "enigmes":
		await _open("chalet")
		main.level.santa.visible = false
		main.level.santa.process_mode = Node.PROCESS_MODE_DISABLED
		main.level.loot.set_physics_process(false)
		for done: bool in [false, true]:
			for spot: Array in [["V", "e_grille"], ["n", "e_caisse"], ["w", "e_puits"], ["m", "e_machine"], ["r", "e_renne"], ["u", "e_armoire"], ["a", "e_sapin"], ["q", "e_horloge"], ["L", "e_lettre"]]:
				var cell: Vector2i = Maze.find(spot[0])[0]
				var side := Maze.wall_side(cell)
				var from := Maze.world(main.level.maze.beside(cell)) if spot[0] == "a" else Maze.world(cell) - Vector3(side.x, 0, side.y) * 1.3
				if spot[0] == "a":
					side = Vector2i(cell - main.level.maze.beside(cell))
					from -= Vector3(side.x, 0, side.y) * 0.8
				main.player.place(Transform3D(Basis(Vector3.UP, atan2(-side.x, -side.y)), from + Vector3.UP * 0.05))
				main.player._pitch = -0.12
				await _shot(folder, spot[1] + ("_ouvert" if done else ""))
			if not done:
				for what: String in main.level.HIDEAWAYS:
					Net.event("opened", [what])
				await _frames(4)
		main.player.place(Transform3D(Basis(Vector3.UP, PI), main.level.spawn().origin + Vector3(0, 0.05, -1.6)))
		await _shot(folder, "e_entree")
		main.player.place(Transform3D(Basis(Vector3.UP, -PI / 2 - 0.35), Maze.world(Vector2i(16, 5)) + Vector3(0, 0.05, 0.4)))
		await _shot(folder, "e_garage")
		for i in 3:
			var spot: Vector3 = [Vector3(-3.4, 0, -2.4), Vector3(3.0, 0, 2.3), Vector3(0.2, 0, -2.6)][i]
			main.player.place(Transform3D(Basis(Vector3.UP, atan2(spot.x, spot.z)), main.level._car.position + spot + Vector3.UP * 0.05))
			await _shot(folder, "e_voiture%d" % i)
		main.level._drive_off()
		await get_tree().create_timer(1.0).timeout
		await _shot(folder, "e_depart")
	elif only == "voix":
		await _open("ski")
		Net.voice.set_process(false) # Sinon il se tait aussitôt : personne ne parle.
		Net.voice.talking = true
		Net.voice.level = 0.7
		main.hud._voices.names.assign(["Lila", "Noa_92"])
		main.hud._voices.mine = true
		await _shot(folder, "voix_jeu")
		Net.voice.talking = false
		Net.voice.set_process(true)
		main._title()
		main.hud._controls.pressed.emit()
		await _shot(folder, "voix_reglages")
		Game.touch = true
		await _open("ski")
		Net.online = true
		await _shot(folder, "voix_doigt")
		Net.online = false
	elif only == "menus":
		main._title()
		main.hud._controls.pressed.emit()
		await _shot(folder, "menus_haut")
		main.hud._sheet.scroll_vertical = 9999
		await _shot(folder, "menus_bas")
		Account.admin = true
		await _open("ski")
		main._pause()
		await _shot(folder, "menus_pause")
		main.hud._mute.button_pressed = true
		main.hud.go_back()
		Net.online = true
		Net.playing = true
		await _shot(folder, "menus_muet")
		Net.playing = false
		Net.online = false
		Account.admin = false
	elif only == "pod":
		await _pod_shots(folder)
	elif only == "atelier":
		await _paint_shots(folder)
	elif only == "details":
		var speed := func(name: String) -> void:
			await get_tree().create_timer(1.0).timeout
			var from := Engine.get_frames_drawn()
			await get_tree().create_timer(2.0).timeout
			print("VITESSE ", name, " ", (Engine.get_frames_drawn() - from) / 2.0)
			await _shot(folder, name, 0.1)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		await _open("ski")
		main.player.place(Transform3D(Basis.IDENTITY, main.level.ground(Vector3(0, 0, -262)) + Vector3.UP * 0.3))
		await speed.call("village")
		await _open("night")
		await speed.call("nuit")
		await _open("chalet")
		main.level.santa.active = false
		main.player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(2, 6)) + Vector3.UP * 0.05))
		await speed.call("couloir")
		main.player.place(Transform3D(Basis(Vector3.UP, PI / 2), Maze.world(Vector2i(12, 7)) + Vector3.UP * 0.05))
		await speed.call("salon")
		await _open("prison")
		await speed.call("prison")
		await _open("descent")
		await speed.call("descente")
		await _open("villa")
		await speed.call("villa")
		await _open("tour")
		Net.event("stage", [main.level.Stage.TOUR, main.level._sleigh.position])
		main.level.clock = 30.0
		await speed.call("tour")
	elif only == "sacs":
		await _open("ski")
		for spec: Array in [["Pile", 7], ["Marteau", 1], [Game.JAR, 3], ["Clé du garage", 1], ["Casque", 1]]:
			for i in spec[1]:
				Net.event("packed", [spec[0], 1])
		Account.pouch._put(4, "Bougie", 12)
		Account.pouch._put(20, "Tank", 1)
		main.hud.hotbar.open()
		await _shot(folder, "x_survie")
		main.hud.hotbar.turn_page()
		await _shot(folder, "x_conversion")
		Net.creative[1] = true
		main.hud.hotbar.turn_page()
		main.hud.hotbar.catalog = true
		await _shot(folder, "x_creatif")
		Net.creative.clear()
	elif only == "orbe":
		await _ball_shots(folder)
	elif only == "parquet":
		await _floor_shots(folder)
	elif only == "vehicules":
		await _vehicle_shots(folder)
	elif only == "gravite":
		await _gravity_shots(folder)
	elif only == "autos":
		await _car_shots(folder)
	elif only == "heros":
		await _hero_shots(folder)
	elif only in ["sniper", "lotus"]:
		_gun = Game.LOTUS if only == "lotus" else Game.SNIPER
		await _sniper_shots(folder)
	elif only == "sang":
		await _blood_shots(folder)
	elif only == "planete":
		await _planet_shots(folder)
	elif only == "poussiere":
		await _dust_shots(folder)
	elif only == "coups":
		await _punch_shots(folder)
	elif only.begins_with("nature"):
		await _nature_shots(folder, only == "nature_nuit")
	elif only == "villa":
		await _villa_shots(folder)
	elif only == "den":
		await _den_shots(folder)
	elif only == "tour":
		await _tour_shots(folder)
	elif only == "route":
		await _route_shots(folder)
	elif only == "carte":
		await _open("ski")
		await _map_shots(folder)
	elif only == "ciel":
		await _sky_shots(folder)
	elif only == "personnages":
		await _people_shots(folder)
	elif only == "petales":
		await _petal_shots(folder)
	elif only == "screamer":
		await _screamer_shots(folder)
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
	var was := Account.admin
	Account.admin = true
	main.hud.wardrobe._refresh()
	main.hud.wardrobe.choose(Look.SKIN, 1)
	main.hud.wardrobe.choose(Look.LUNETTES, 1)
	main.hud.wardrobe.choose(Look.BRINDILLE, 1)
	main.hud.wardrobe.choose(Look.DOUDOUNE, 0)
	await _shot(folder, "0_vestiaire_admin")
	Game.look = Look.DEFAULT.duplicate()
	Account.admin = was
	main.hud.wardrobe._refresh()
	main._dress_hero()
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


## Les voitures : de dehors, du siège, à deux, et par terre.
func _car_shots(folder: String) -> void:
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	player.set_mode(Player.Mode.WALK)
	Net.creative[Net.me()] = true
	_clear_people(level)
	main.hud._root.visible = false
	var here: Vector3 = level.ground(Vector3(4, 0, -262))
	player.place(Transform3D(Basis.IDENTITY, here + Vector3.UP * 0.05))
	var names: Array = CarBody.FILES.keys()
	for i in names.size():
		var car := CarBody.create(names[i])
		level.add_child(car)
		car.position = level.ground(here + Vector3((i - 2) * 3.4, 0, -8.5))
		car.rotation.y = PI + 0.5
		car.roll(1.0, 1.0 if i % 2 == 0 else -1.0, 1.0)
		car.add_to_group("montrées")
	await _shot(folder, "nez")
	for car: Node3D in get_tree().get_nodes_in_group("montrées"):
		car.rotation.y = 0.5
	await _shot(folder, "dos")
	get_tree().call_group("montrées", "queue_free")
	Net._looks[99] = [1, 0, 0, 0, 0, 0, 0]
	Net._names[99] = "Lila"
	var other := Avatar.create(99)
	level.add_child(other)
	for i in names.size():
		var spot: Vector3 = level.ground(here + Vector3(0, 0, -12.0)) + Vector3.UP * 0.1
		level.vehicles.event("parked", [i + 1, Game.VEHICLES.find(names[i]), spot, 0.0])
		await _frames(10)
		var car: Vehicle = level.vehicles.all[i + 1]
		player.place(Transform3D(Basis.IDENTITY, spot + Vector3(-2.4, 0, 0)))
		level.vehicles.event("ridden", [i + 1, Net.me(), 0])
		car.set_rider(1, 99)
		other.mode = Player.Mode.RIDE
		Input.action_press("right")
		await _frames(30)
		player._close = true
		await _shot(folder, "siege%d" % i)
		player._close = false
		await _frames(3)
		player.set_process(false)
		player.set_physics_process(false)
		other.global_transform = car.seat_at(1)
		other.aboard(car, 1)
		other.visible = true
		other._figure.pose(1.2, 1.1)
		var eye := Camera3D.new()
		level.add_child(eye)
		eye.fov = 50.0
		eye.global_position = car.to_global(Vector3(-2.6, 2.0, -3.6))
		eye.look_at(car.to_global(Vector3(0, 0.95, 0.1)))
		eye.make_current()
		player.figure.visible = true
		await _shot(folder, "dehors%d" % i)
		eye.global_position = car.to_global(Vector3(2.6, 2.0, 5.2))
		eye.look_at(car.to_global(Vector3(0, 0.8, 1.0)))
		await _shot(folder, "derriere%d" % i)
		eye.queue_free()
		player.set_process(true)
		player.set_physics_process(true)
		Input.action_release("right")
		car.set_rider(1, 0)
		player.set_mode(Player.Mode.WALK)
		level.vehicles.event("scrapped", [i + 1])
		await _frames(5)


## Le modèle du joueur : ses tenues, puis chacun de ses mouvements.
func _hero_shots(folder: String) -> void:
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _open("ski")
	var level: Node = main.level
	var here: Vector3 = level.ground(Vector3(4, 0, -262))
	main.player.set_mode(Player.Mode.WALK)
	main.player.place(Transform3D(Basis.IDENTITY, here + Vector3.UP * 0.05))
	_clear_people(level)
	main.hud._root.visible = false
	var row: Array[Hero] = []
	var stands: Array[Node3D] = []
	var line := func(looks: Array, wide: float, away: float, turn: float) -> void:
		for one in stands:
			one.queue_free()
		stands.clear()
		row.clear()
		for i in looks.size():
			var stand := Node3D.new()
			level.add_child(stand)
			stands.append(stand)
			row.append(Figure.dressed(Look.clean(looks[i])) as Hero)
			stand.add_child(row[i])
			stand.position = level.ground(here + Vector3((i - (looks.size() - 1) / 2.0) * wide, 0, -away))
			stand.rotation.y = PI + turn
	line.call([[0, 1, 1, 1, 0, 0, 1], [1, 1, 1, 1, 0, 0, 1], [0, 0, 0, 0, 0, 0, 0], [1, 0, 0, 0, 1, 1, 0], [0, 1, 0, 1, 1, 1, 1]], 1.15, 3.4, 0.0)
	await _shot(folder, "tenues")
	line.call([[0, 1, 1, 1, 1, 1, 1], [1, 0, 0, 0, 0, 0, 0]], 0.9, 1.9, 0.2)
	await _shot(folder, "visages")
	var plain := [0, 1, 1, 1, 0, 0, 1]
	var bare := [1, 0, 0, 0, 0, 0, 0]
	line.call([plain, bare, plain, bare, plain, bare], 1.1, 4.2, -PI / 2 + 0.4)
	for i in 40:
		row[0].walk(0.02, 0.0)
		row[1].walk(0.02, 4.3)
		row[2].walk(0.02, 5.6)
		for low in [3, 4]:
			row[low].lie(0.02, false, true)
			row[low].walk(0.02, 0.0 if low == 3 else 1.3)
		if i == 10:
			row[5].hop()
		row[5].walk(0.02, 0.0)
		await get_tree().process_frame
	await _shot(folder, "marche")
	line.call([plain, bare, plain, bare, plain, bare], 1.1, 4.2, -PI / 2 + 0.4)
	for i in 40:
		row[0].tumble(Dash.ROLL, 0.35)
		row[1].tumble(Dash.DASH, 0.5)
		row[2].lie(0.02, true, true)
		row[3].sit()
		row[4].pose(1.2, 1.1)
		row[5].pose(0.0, -0.5)
		await get_tree().process_frame
	await _shot(folder, "poses")
	line.call([plain, bare, plain, bare, plain, bare], 1.1, 4.2, 0.4)
	var gear := [[Game.SNIPER, ""], [Game.LIT_JAR, "Fusible"], [Game.GRAVITY, ""], ["Fusible", ""], ["", ""], ["", ""]]
	row[1].wear(15)
	for i in 40:
		for one in 6:
			row[one].carry(gear[one][0], gear[one][1])
			row[one].walk(0.02, 0.0 if one < 4 else 4.0)
		if i % 12 == 0:
			row[4].punch()
		row[5].greet(true, 0.02)
		row[3].dangle()
		await get_tree().process_frame
	await _shot(folder, "mains")
	line.call([plain, bare, plain], 1.5, 3.6, 0.3)
	row[1].wear(15)
	await _frames(3)
	row[0].outline(true)
	row[0].cuff()
	row[1].knock(Vector3(1, 3, -1))
	row[2].knock(Vector3(1, 3, -1), true)
	row[2].split()
	await get_tree().create_timer(2.5).timeout
	main.player.camera.rotation.x = -0.3
	main.player._pitch = -0.3
	await _shot(folder, "corps")


## Les personnages de près, assis, en roulade, coupés en deux, et l'inventaire.
func _people_shots(folder: String) -> void:
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	var here: Vector3 = level.ground(Vector3(4, 0, -262))
	player.set_mode(Player.Mode.WALK)
	player.place(Transform3D(Basis.IDENTITY, here + Vector3.UP * 0.05))
	_clear_people(level)
	main.hud._root.visible = false
	var row: Array[Figure] = [Figure.dressed(Look.clean([0, 1, 1, 1, 0, 0, 1])), Figure.dressed(Look.clean([1, 0, 0, 0, 1, 1, 0])), Figure.climber(Color("e8452e")), Figure.skier(Color("2d7fd1"), Color("2d3a4f"), Color("f0b62e")), Noel.new()]
	for i in row.size(): # Un support : certaines poses déplacent la figure.
		var stand := Node3D.new()
		level.add_child(stand)
		stand.add_child(row[i])
		stand.position = level.ground(here + Vector3(-2.3 + i * 1.15, 0, -3.6))
		stand.rotation.y = PI + 0.25 * (2 - i)
	row[2].wear(15)
	row[1].walk(0.2, 4.3)
	await _shot(folder, "p_groupe")
	player.place(Transform3D(Basis.IDENTITY, here + Vector3(-1.75, 0.05, -2.0)))
	await _shot(folder, "p_visage")
	row[0].sit()
	row[1].tumble(Dash.ROLL, 0.35)
	row[3].tumble(Dash.DASH, 0.5)
	player.place(Transform3D(Basis.IDENTITY, here))
	await _shot(folder, "p_poses")
	for figure in row:
		figure.queue_free()
	Corpse.always_cut = true
	level._strike(0, 0, 0.0, level.ground(here + Vector3(0.3, 0, -3.0)), Vector3(3, 3, -1))
	level._strike(1, 0, 0.0, level.ground(here + Vector3(-1.5, 0, -3.4)), Vector3(-2, 3, -1))
	await get_tree().create_timer(3.0).timeout
	player._pitch = -0.35
	player.camera.rotation.x = -0.35
	await _shot(folder, "p_coupe")
	Corpse.always_cut = false
	main.hud._root.visible = true
	var bench: Seat = level.get_children().filter(func(node: Node) -> bool: return node is Seat)[0]
	player.sit(bench, bench.places()[0])
	Game.view = 2
	await _shot(folder, "p_banc")
	Game.view = 0
	player.stand()
	for item: String in ["Fusible"] + Game.ARMOR + ["Tank", Game.SNIPER, "Clé du garage"]:
		Game.add_item(item)
	for i in [1, 2, 3, 4]:
		Game.equip(i)
	main.hud.hotbar.open()
	await _shot(folder, "p_sac")
	Account.admin = true
	Account.tier = 2
	Net.creative[1] = true
	main.hud.hotbar.catalog = true
	await _shot(folder, "p_sac_creatif")
	main.hud.hotbar.catalog = false
	await _shot(folder, "p_sac_admin")
	main.hud.hotbar.close()
	Account.admin = false
	Account.tier = Tiers.LOWEST
	Net.creative.clear()
	Game.touch = true
	main.hud.hide_menu()
	await _shot(folder, "p_tactile")
	Game.touch = false
	main.hud.show_menu("Pause", "", "Reprendre", false)
	await _shot(folder, "p_pause")
	main.hud.show_wardrobe()
	await _shot(folder, "p_vestiaire")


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
	for kind: String in ["Tank", "Moto", "Avion", "Cheval", "Dauphin", "Sous-marin", "Hélicoptère", "Ferrari F40", "Vélo", "Bateau", "Car"]:
		player.flying = false
		player.set_mode(Player.Mode.SKI)
		garage.event("ridden", [Game.VEHICLES.find(kind) + 1, 1, 0])
		player.rotation.y += 0.7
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
	main.hud.show_menu("", "", "Reprendre", false)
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


## Le gravity gun, dans les deux couleurs, puis tenu par un autre joueur ; la
## glissade, et la cape vue de dos.
func _gravity_shots(folder: String) -> void:
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	Net.creative[1] = true
	Net.creative[99] = true
	Game.clear_items()
	Game.add_item(Game.GRAVITY)
	var here: Vector3 = level.ground(Vector3(0.3, 0, -290)) + Vector3.UP * 0.1
	player.place(Transform3D(Basis.IDENTITY, here))
	level.vehicles.event("parked", [1, Game.VEHICLES.find("Ferrari F40"), level.ground(Vector3(1, 0, -301)) + Vector3.UP * 0.1, 0.8])
	await _frames(20)
	_aim_at(player, level.vehicles.all[1].global_position + Vector3.UP * 0.6)
	await _shot(folder, "g_arme")
	Input.action_press("interact")
	level.gravity.start(0)
	await _frames(20)
	player._look(Vector2(0.0, -0.3))
	await _shot(folder, "g_bleu")
	_release()
	await _frames(40)
	var who: Dictionary = level._crowd[0]
	who.node.position = level.ground(Vector3(-0.6, 0, -296))
	who.goal = who.node.position
	who.home = who.goal
	await _frames(3)
	_aim_at(player, who.node.position + Vector3.UP * 1.0)
	level.gravity.toggle()
	await _frames(20)
	player._look(Vector2(0.0, -0.25))
	await _shot(folder, "g_orange")
	for v in [1, 2]:
		Game.view = v
		await _shot(folder, "g_vue_%d" % v)
	Game.view = 0
	level.gravity.stop()
	await _frames(200)
	# Un autre joueur en tient un troisième… moi-même vois son rayon.
	var other := _fake_player(level.ground(Vector3(-3.4, 0, -296)) + Vector3.UP * 0.05)
	other._apply(99, [other._goal, -PI / 2, 0.25, Player.Mode.WALK, false, 0.0, 0, Game.ITEMS.find(Game.GRAVITY) + 1])
	var victim: Dictionary = level._crowd[1]
	victim.node.position = level.ground(Vector3(2.6, 0, -296.4)) + Vector3.UP * 2.0
	player.rotation.y = 0.0
	player._look(Vector2.ZERO)
	for i in 60:
		level.gravity.hear(99, "hold", [0, GravityGun.NPC, Vector2i(0, 1), level.ground(Vector3(2.6, 0, -296.4)) + Vector3.UP * 2.6])
		await _frames(1)
	await _shot(folder, "g_autre")
	level.gravity.hear(99, "release", [])
	# Glissade, de dos puis chez les autres.
	Game.clear_items()
	await _frames(5)
	Game.view = 1
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(3, 0, -100)) + Vector3.UP * 0.1))
	await _frames(10)
	player.skid.start(Vector3.FORWARD, Player.RUN_SPEED)
	await _frames(70)
	await _shot(folder, "g_glissade")
	player.skid.stop()
	other._apply(99, [player.global_position + Vector3(-1.5, 0, -2.5), 0.0, 0.0, Player.Mode.WALK, false, 5.0, 32, 0])
	player.place(Transform3D(Basis.IDENTITY, player.global_position))
	Game.view = 0
	for i in 40:
		other._apply(99, [level.ground(other._goal + Vector3(0, 0, -0.02)), 0.0, 0.0, Player.Mode.WALK, false, 5.0, 32, 0])
		await _frames(1)
	await _shot(folder, "g_glissade_autre")
	other.free()
	Game.add_item(Game.CAPE)
	Game.equip(Game.slots.find(Game.CAPE))
	Game.add_item(Game.PORTALS)
	Game.view = 1
	await _shot(folder, "g_cape")
	Game.view = 0
	await _shot(folder, "g_cape_mains")
	await _open("chalet")
	level = main.level
	player = main.player
	Game.clear_items()
	Game.add_item(Game.GRAVITY)
	level.santa.global_position = player.global_position + Vector3(3.6, 0, 0)
	player.rotation.y = -PI / 2
	await _frames(5)
	_aim_at(player, level.santa.global_position + Vector3.UP * 1.2)
	level.gravity.toggle()
	await _frames(20)
	player._look(Vector2(0.0, -0.1))
	await _shot(folder, "g_noel")
	Net.creative.clear()


## Le sang de près, de loin, traîné, puis dans le chalet ; un ragdoll soulevé.
func _blood_shots(folder: String) -> void:
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	Net.creative[1] = true
	Game.clear_items()
	var here: Vector3 = level.ground(Vector3(0.3, 0, -290)) + Vector3.UP * 0.1
	player.place(Transform3D(Basis.IDENTITY, here))
	level.on_event(1, "npc", [0, 0, 0.0, level.ground(here + Vector3(0.4, 0, -3.2)), Vector3(0, 1, 0), false])
	var corpse: Corpse = level.corpses["npc:0:0"]
	await get_tree().create_timer(9.0).timeout
	var pool := corpse._pool_at
	_aim_at(player, pool + Vector3(0, 0.1, 0))
	await _shot(folder, "b_flaque")
	player.place(Transform3D(Basis.IDENTITY, level.ground(pool + Vector3(0.6, 0, 1.5)) + Vector3.UP * 0.05))
	player.crouching = true
	Input.action_press("crouch")
	_aim_at(player, pool + Vector3(0, 0.0, 0.3))
	await _shot(folder, "b_pres", 1.0)
	_release()
	for i in 110:
		corpse.pull(pool + Vector3(-3.4 * sin(i / 110.0 * 2.4), 0.35, -i * 0.012), 5.0)
		await _frames(1)
	player.place(Transform3D(Basis.IDENTITY, level.ground(pool + Vector3(-1.0, 0, 2.6)) + Vector3.UP * 0.05))
	_aim_at(player, pool + Vector3(-1.2, 0.1, -0.4))
	await _shot(folder, "b_trainee", 1.0)
	# Le même corps au bout du gravity gun.
	Game.add_item(Game.GRAVITY)
	await _frames(3)
	_aim_at(player, corpse.torso().global_position)
	await _frames(3)
	level.gravity.toggle()
	await _frames(5)
	player._look(Vector2(0, -0.45))
	await _shot(folder, "b_ragdoll", 1.0)
	level.gravity.stop()
	Game.clear_items()
	# Le corps parti, on voit toute la nappe, et ce qui s'y reflète.
	level.on_event(1, "npc_up", [0, 0])
	var walker := _bring_walker(level, 1, level.ground(pool + Vector3(0.2, 0, -1.6)))
	walker.set_process(false)
	player.place(Transform3D(Basis.IDENTITY, level.ground(pool + Vector3(0.1, 0, 1.7)) + Vector3.UP * 0.05))
	Input.action_press("crouch")
	_aim_at(player, pool + Vector3(0, 0.15, 0))
	await _shot(folder, "b_miroir", 1.0)
	_release()
	Net.creative.clear()


## La planète à chaque moment du jeu, puis le personnage du menu pause.
func _planet_shots(folder: String) -> void:
	Account.token = "essai"
	Account.admin = true
	main.hud._ranks.pressed.emit()
	main.hud.ranking._moves += 1
	var names := ["Scorpion", "Craftor", "Lila", "Milo", "Noa_92", "Zoe", "Max", "Tom_le_skieur", "Jade", "Hugo", "Ines", "Sacha", "Luna", "Nino", "Alba", "Theo", "Mia", "Eliott"]
	main.hud.ranking.list = range(40).map(func(i: int) -> Dictionary: return {"id": str(i), "name": names[i % 18] + ("" if i < 18 else str(i)), "tier": [0, 1, 2, 2, 3, 5, 6, 7, 8][i] if i < 9 else 9, "admin": i < 2, "me": i == 1})
	main.hud.ranking.fill()
	await _shot(folder, "o_classement", 0.4)
	main.hud.show_home()
	await _shot(folder, "o_accueil", 0.8)
	Account.token = ""
	Account.admin = false
	await _shot(folder, "o_menu", 1.0)
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for phase: String in ["ski", "night", "descent"]:
		await _open(phase)
		if main.player:
			main.player.rotation.y = 0.45
			main.player._look(Vector2(0, -0.3))
		await _shot(folder, "o_" + phase, 0.8)
		if phase == "night":
			main.player.place(Transform3D(Basis(Vector3.UP, 0.58), main.level.ground(Vector3(0, 0, -300)) + Vector3.UP * 0.3))
			main.player._look(Vector2(0, -0.25))
			_fake_player(main.player.global_position + Vector3(-1.0, 0, -3.5))
			Net._names[99] = "Craftor"
			Net._admins[99] = true
			Net._tiers[99] = 0
			Net.roster_changed.emit()
			main.hud.chat.add_line("Craftor", "regarde le ciel !", Color("7fd0ff"), true, 0)
			main.hud.chat.add_line("Lila", "elle nous tombe dessus", Color("ffb060"), false, 9)
			await _shot(folder, "o_nuit_tete", 0.8)
			main.hud.who.visible = true
			await _shot(folder, "o_nuit_liste", 0.2)
			main.hud.who.visible = false
			Net._names.erase(99)
			Net._admins.clear()
			Net._tiers.clear()
		if main.player:
			main.player.rotation.y = 0.0
			main.player._look(Vector2(0, 0.3))
			await _shot(folder, "o_%s_droit" % phase, 0.3)
		if phase == "ski":
			main._pause()
			await _shot(folder, "o_pause", 0.6)
			main.hud.mirror.spin(90.0)
			main.hud.show_wardrobe()
			await _shot(folder, "o_pause_vestiaire", 0.4)
			main.hud.hide_menu()
			get_tree().paused = false


## La poussière d'une course, d'un saut et d'une glissade ; puis le chalet sans lampe.
func _dust_shots(folder: String) -> void:
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Net.creative[1] = true
	await _on_foot()
	var player: Player = main.player
	var level: Node = main.level
	Game.view = 2
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(4.3, 0, -300)) + Vector3.UP * 0.05))
	main.hud._message_left = 0.0
	main.hud.hotbar.modulate.a = 0.0
	player._look(Vector2(0.5, 0.25))
	Input.action_press("forward")
	Input.action_press("run")
	# De côté : de dos, il cache sa traînée.
	var side := Camera3D.new()
	side.fov = 50
	var film := SubViewport.new()
	film.size = Vector2i(1280, 720)
	film.world_3d = player.get_world_3d()
	film.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(film)
	film.add_child(side)
	var follow := func() -> void:
		if is_instance_valid(player):
			side.global_transform = player.global_transform * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(5.5, 1.5, 1.4))
	get_tree().process_frame.connect(follow)
	var screen := TextureRect.new()
	screen.texture = film.get_texture()
	var above := CanvasLayer.new()
	above.layer = 90
	above.add_child(screen)
	add_child(above)
	await _shot(folder, "d_course", 1.6)
	player.jump()
	await _shot(folder, "d_saut", 0.22)
	await _until(func() -> bool: return player.is_on_floor(), 100)
	player.skid.start(-player.basis.z, Player.RUN_SPEED)
	await _shot(folder, "d_glisse", 0.6)
	_release()
	get_tree().process_frame.disconnect(follow)
	above.free()
	film.free()
	Game.view = 0
	await _open("chalet")
	level = main.level
	player = main.player
	level.santa.active = false
	Game.clear_items()
	await _shot(folder, "c_entree", 1.0)
	var hall := Maze.world(Vector2i(3, 7)) + Vector3.UP * 0.05
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), hall))
	await _shot(folder, "c_salle", 0.6)
	level.death(1, Vector3.UP)
	var corpse: Corpse = level.corpses.values()[0]
	await get_tree().create_timer(6.0).timeout
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), corpse._pool_at + Vector3(-1.9, 0.05, 0.0)))
	_aim_at(player, corpse._pool_at)
	await _shot(folder, "c_flaque", 0.8)
	Net.creative.clear()


## La souris dessine une grande boucle : au menu, en pause et dans l'inventaire.
func _petal_shots(folder: String) -> void:
	for place: String in ["menu", "pause", "sac"]:
		if place == "pause":
			await _open("ski")
			await get_tree().create_timer(1.0).timeout
			main._pause()
		elif place == "sac":
			main.hud.go_back()
			await _frames(5)
			main.hud.hotbar.open()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		await get_tree().create_timer(0.6).timeout
		for i in 100:
			var turn := i * 0.075
			var motion := InputEventMouseMotion.new()
			motion.position = Vector2(640.0 + sin(turn) * 420.0, 330.0 - sin(turn * 2.0) * 170.0)
			main.hud.petals._input(motion)
			await get_tree().process_frame
			if i in [55, 99]:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(folder.path_join("p_%s_%d.png" % [place, i]))
		await _shot(folder, "p_%s_chute" % place)


## Un portrait en hauteur, une image à trous, puis le fichier donné par --fichier.
func _screamer_shots(folder: String) -> void:
	await _open("ski")
	await get_tree().create_timer(1.5).timeout
	var tall := Image.create(600, 900, false, Image.FORMAT_RGBA8)
	var face := Image.create(600, 900, false, Image.FORMAT_RGBA8)
	for x in 600:
		for y in 900:
			var at := Vector2(x - 300, y - 430)
			var skull := (at * Vector2(1.0, 0.72)).length() < 270.0
			var eye := minf((at - Vector2(-100, -60)).length(), (at - Vector2(100, -60)).length())
			var mouth := absf(at.x) < 130.0 and absf(at.y - 190.0) < 46.0 and int(absf(at.x) / 26.0) % 2 == 0
			var color := Color("d9d2c0").darkened(at.length() / 700.0)
			if eye < 62.0 or mouth:
				color = Color("ff2a1a") if eye < 14.0 else Color("120808")
			face.set_pixel(x, y, color if skull else Color(0, 0, 0, 0))
			tall.set_pixel(x, y, color if skull else Color("7a1010").darkened(y / 1100.0))
	for part: Array in [["s_portrait", tall], ["s_trous", face]]:
		main.screamer.play(Reel.from_bytes((part[1] as Image).save_png_to_buffer()))
		main.screamer._began -= 60
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join(part[0] + "_surgit.png"))
		await _shot(folder, part[0])
	main.screamer.stop()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fichier="):
			main.screamer.play(await main.screamer.prepare(arg.trim_prefix("--fichier=")))
			await _shot(folder, "s_film")


## La brise, les oiseaux et les papillons le jour ; les lucioles et le bocal la nuit.
func _nature_shots(folder: String, night: bool) -> void:
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _open("night" if night else "ski")
	var level: Node = main.level
	var player: Player = main.player
	var name := "n_nuit_" if night else "n_jour_"
	player.set_mode(Player.Mode.WALK)
	Game.clear_items()
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(0.3, 0, -290)) + Vector3.UP * 0.1))
	for i in 400:
		if Breeze.gust_at(0.3, -290.0, i * 0.1) > 0.95:
			level.breeze._now = i * 0.1 - 1.0
			break
	await _frames(130)
	_aim_at(player, player.global_position + Vector3(0.5, 2.6, -10))
	await _frames(2)
	for wisp in level.breeze._wisps: # Tous les filets de vent en même temps.
		wisp.life = 0.0
		wisp.wait = 0.0
	await _frames(80)
	await _shot(folder, name + "brise")
	# Le même sapin et les mêmes herbes, sans vent puis dans la rafale.
	var close := Camera3D.new()
	main.add_child(close)
	close.fov = 40.0
	close.global_position = level.ground(Vector3(33.0, 0, -372)) + Vector3.UP * 2.0
	close.look_at(level.ground(Vector3(44.0, 0, -392)) + Vector3.UP * 4.0)
	close.make_current()
	main.hud.visible = false
	level.breeze.set_process(false)
	for calm: bool in [true, false]:
		for i in 400:
			var force := Breeze.gust_at(44.0, -392.0, i * 0.1)
			if force < 0.01 if calm else force > 0.98:
				for kind in Breeze.SOFT:
					Breeze.skin(kind).set_shader_parameter("now", i * 0.1)
				break
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join(name + ("calme.png" if calm else "rafale.png")))
	level.breeze.set_process(true)
	main.hud.visible = true
	player.camera.make_current()
	close.free()
	var birds: Birds = level.get_children().filter(func(node: Node) -> bool: return node is Birds)[0]
	_aim_at(player, birds.flocks[-1].multi.get_instance_transform(0).origin)
	await _shot(folder, name + "ciel")
	# De tout près, avec une caméra à part.
	var eye := Camera3D.new()
	main.add_child(eye)
	for flock in birds.flocks:
		main.hud.visible = false
		eye.make_current()
		for i in 3:
			await get_tree().process_frame
			var bird: Transform3D = flock.multi.get_instance_transform(0)
			eye.global_position = bird.origin + Vector3(1.5, 1.4, -2.2).rotated(Vector3.UP, bird.basis.get_euler().y) * flock.size
			eye.look_at(bird.origin)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join("%s%s.png" % [name, flock.kind]))
	if not night:
		var flies: Butterflies = level.get_children().filter(func(node: Node) -> bool: return node is Butterflies)[0]
		for i in 2:
			player.camera.make_current()
			await _frames(3)
			var near: Dictionary = flies.flies[i]
			for k in 3:
				await get_tree().process_frame
				eye.global_position = near.pos + Vector3(0.5, 0.45, 0.6)
				eye.look_at(near.pos)
			eye.make_current()
			flies.set_process(false)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(folder.path_join("%spapillon%d.png" % [name, i]))
			flies.set_process(true)
		main.hud.visible = true
		player.camera.make_current()
		eye.free()
		await _frames(30)
		_aim_at(player, player.global_position + Vector3(0.5, 0.4, -7))
		await _shot(folder, name + "papillons")
		return
	main.hud.visible = true
	player.camera.make_current()
	eye.free()
	var swarm: Vector3 = level.fireflies.swarms[0].at
	player.place(Transform3D(Basis.IDENTITY, level.ground(swarm + Vector3(3.5, 0, 9.0)) + Vector3.UP * 0.1))
	await _frames(60)
	_aim_at(player, swarm)
	await _shot(folder, name + "lucioles")
	Game.add_item(Game.JAR)
	level.loot.add(Game.JAR, Vector3.ZERO, 1)
	player.place(Transform3D(Basis.IDENTITY, level.ground(swarm + Vector3(0.8, 0, 3.2)) + Vector3.UP * 0.1))
	await _frames(40)
	_aim_at(player, swarm)
	await _shot(folder, name + "bocal")
	player._fill_jar()
	await _frames(60)
	await _shot(folder, name + "bocal_plein")
	var other := _fake_player(player.global_position + Vector3(-0.8, 0, -3.0))
	var held := Game.ITEMS.find(Game.LIT_JAR) + 1
	other._apply(99, [other._goal, PI * 0.8, 0.0, Player.Mode.WALK, false, 0.0, 0, held])
	Game.clear_items()
	await _frames(40)
	_aim_at(player, other.global_position + Vector3(0.3, 1.1, 0))
	await _shot(folder, name + "autre")
	other.free()
	await _open("chalet")
	main.level.santa.active = false
	Game.clear_items()
	Game.slots[Game.OFFHAND] = Game.LIT_JAR
	Game.inventory_changed.emit()
	await _frames(30)
	await _shot(folder, "n_chalet")


func _punch_shots(folder: String) -> void:
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _open("ski")
	var player: Player = main.player
	player.set_mode(Player.Mode.WALK)
	Game.clear_items()
	var here: Vector3 = main.level.ground(Vector3(6, 0, -262))
	player.place(Transform3D(Basis.IDENTITY, here + Vector3.UP * 0.05))
	var other := _fake_player(main.level.ground(here + Vector3(0.2, 0, -2.6)))
	await _shot(folder, "c_a_portee")
	player.punch()
	await _frames(14)
	await _shot(folder, "c_charge", 0.01)
	Fx.critical(main.level, other.global_position + Vector3.UP * 1.1)
	for i in 3:
		await _shot(folder, "c_critique_%d" % i, 0.1)


func _sniper_shots(folder: String) -> void:
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for phase: String in ["ski", "night"]:
		await _open(phase)
		var level: Node = main.level
		var player: Player = main.player
		player.set_mode(Player.Mode.WALK)
		Game.clear_items()
		await _frames(2)
		var gun: Node3D = _lay_rifle(level.ground(Vector3(-20.4, 0, -360.2)) + Vector3.UP * 0.16)
		player.place(Transform3D(Basis.IDENTITY, level.ground(gun.position + Vector3(1.5, 0, 1.6)) + Vector3.UP * 0.1))
		await _frames(10)
		_aim_at(player, gun.global_position)
		await _shot(folder, "s_%s_sol" % phase)
		player.place(Transform3D(Basis.IDENTITY, level.ground(gun.position + Vector3(9.0, 0, 9.0)) + Vector3.UP * 0.1))
		await _frames(5)
		_aim_at(player, gun.global_position)
		await _shot(folder, "s_%s_loin" % phase)
		Game.add_item(_gun)
		player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(0.3, 0, -290)) + Vector3.UP * 0.1))
		await _frames(20)
		_aim_at(player, player.global_position + Vector3(0.5, 1.4, -10))
		await _shot(folder, "s_%s_main" % phase)
		player._peer_in(true)
		await _frames(40)
		await _shot(folder, "s_%s_lunette" % phase)
		player._peer_in(true)
		await _frames(30)
		player._snipe()
		await _frames(4)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join("s_%s_tir.png" % phase))
		await _frames(26)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join("s_%s_culasse.png" % phase))
		var other := _fake_player(level.ground(Vector3(-1.2, 0, -293.4)) + Vector3.UP * 0.05)
		other._apply(99, _state(other._goal, Player.Mode.WALK, 0, Game.ITEMS.find(_gun) + 1))
		other.rotation.y = -PI / 2
		await _frames(5)
		other._apply(99, [other._goal, -PI / 2, 0.0, Player.Mode.WALK, false, 0.0, 0, Game.ITEMS.find(_gun) + 1])
		await _frames(60)
		_aim_at(player, other.global_position + Vector3(0.5, 1.2, 0))
		await _shot(folder, "s_%s_autre" % phase)
		Game.view = 1
		await _shot(folder, "s_%s_dos" % phase)
		Game.view = 0
		other.free()
	await _open("chalet")
	main.level.santa.active = false
	Game.clear_items()
	var spot: Vector3 = _lay_rifle(Maze.world(Maze.find("i")[2]) + Vector3.UP * 0.82).position
	main.player.place(Transform3D(Basis.IDENTITY, Maze.world(main.level.maze.beside(Maze.cell_of(spot))) + Vector3.UP * 0.05))
	await _frames(8)
	_aim_at(main.player, spot)
	await _shot(folder, "s_chalet")
	Game.add_item(_gun)
	main.level.santa.global_position = main.player.global_position - main.player.global_basis.z * 2.2
	main.level.santa.active = true
	main.level.santa.daze()
	await _frames(50)
	_aim_at(main.player, main.level.santa.global_position + Vector3.UP * 1.1)
	await _shot(folder, "s_noel")


func _prison_shots(folder: String) -> void:
	Net.level_seed = 4
	await _open("prison")
	var level: Prison = main.level
	level.santa.active = false
	level.loot.set_physics_process(false)
	await _frames(20)
	await _shot(folder, "1_cellule")
	var look := func(name: String, at: Vector3, to: Vector3) -> void:
		main.player.place(Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.05))
		level._show_storeys()
		await _frames(25)
		_aim_at(main.player, to)
		await _shot(folder, name)
	var face := func(name: String, symbol: String, high := 1.3) -> void:
		var cell: Vector2i = Maze.find(symbol)[0]
		var side := Maze.wall_side(cell)
		var wall := Vector3(side.x, 0, side.y)
		await look.call(name, Maze.world(cell) - wall * 1.4, Maze.world(cell) + wall * 1.2 + Vector3.UP * high)
	await look.call("1_toilettes", Maze.world(Vector2i(101, 2)), Maze.world(Vector2i(101, 1)))
	await face.call("1_brique", "r")
	for i in 3:
		Net.request("work", ["brick"])
	Net.request("take", [0])
	for i in 4:
		level._unscrew()
	for item in Prison.DUMMY:
		Net.event("packed", [item, 1])
	level._stuff()
	await look.call("1_trou", Maze.world(Vector2i(101, 2)) + Vector3(0.4, 0, 0.4), Maze.world(Vector2i(101, 1)))
	await look.call("1_mannequin", Maze.world(Vector2i(102, 2)), Maze.world(Vector2i(103, 1)) + Vector3.UP * 0.7)
	await look.call("2_conduit", Maze.world(Vector2i(5, 5)), Maze.world(Vector2i(9, 5)) + Vector3.UP * 0.8)
	await look.call("2_vapeur", Maze.world(Vector2i(14, 5)) + Vector3.LEFT, Maze.world(Vector2i(16, 5)) + Vector3.UP * 0.8)
	await look.call("2_grille", Maze.world(Vector2i(3, 9)), Maze.world(Vector2i(3, 8)) + Vector3.UP * 1.3)
	await look.call("3_couloir", Maze.world(Vector2i(103, 4)), Maze.world(Vector2i(112, 5)) + Vector3.UP * 1.3)
	level.santa.global_position = Maze.world(Vector2i(109, 4))
	level.santa.rotation.y = PI / 2
	level.alarm = 1000.0
	await look.call("3_alerte", Maze.world(Vector2i(105, 5)), Maze.world(Vector2i(112, 4)) + Vector3.UP * 1.3)
	level.alarm = 0.0
	await face.call("4_laverie", "w", 0.8)
	await face.call("4_casiers", "y")
	await face.call("4_registre", "q", 1.6)
	await face.call("4_telephone", "p")
	await face.call("4_tableau", "e")
	await face.call("4_poubelle", "f", 0.6)
	await look.call("4_refectoire", Maze.world(Vector2i(110, 9)), Maze.world(Vector2i(106, 7)) + Vector3.UP * 0.6)
	await face.call("4_outils", "m", 0.4)
	await face.call("5_affiche", "o", 1.5)
	await face.call("5_grille", "X")
	await face.call("4_serpilliere", "j", 0.7)
	await look.call("6_cachot", Maze.world(Vector2i(106, 4)), Maze.world(Vector2i(106, 2)) + Vector3.UP * 1.5)
	await face.call("6_saisies", "G", 1.2)
	level._open("jail")
	level.saint.global_position = Maze.world(Vector2i(109, 4))
	await look.call("6_libre", Maze.world(Vector2i(106, 4)), Maze.world(Vector2i(109, 4)) + Vector3.UP * 1.3)
	level.round = level._beat_time() + 1.5
	level._judged = true
	main.player.place(Transform3D(Basis.IDENTITY, Maze.world(Vector2i(101, 2))))
	await look.call("6_appel", Maze.world(Vector2i(101, 1)) + Vector3(-0.6, 0, 0.6), Maze.world(Vector2i(103, 2)) + Vector3(0, 1.5, 0.4))
	level.round = -1.0
	Game.view = 2
	Net.event("packed", [Game.COP, 1])
	Game.equip(Game.slots.find(Game.COP))
	await look.call("6_deguise", Maze.world(Vector2i(108, 4)), Maze.world(Vector2i(112, 4)) + Vector3.UP * 1.4)
	Game.view = 0
	await look.call("5_toit", Maze.world(Vector2i(220, 3)) + Vector3(0.4, 0, 0.6), Maze.world(Vector2i(220, 2)) + Vector3.UP * 1.9)
	await look.call("5_etage", Maze.world(Vector2i(202, 6)), Maze.world(Vector2i(212, 5)) + Vector3.UP * 1.2)
	await look.call("5_bureau_porte", Maze.world(Vector2i(208, 6)), Maze.world(Vector2i(208, 4)) + Vector3.UP * 1.4)
	level._open("office")
	await face.call("5_bureau", "d", 0.8)
	await look.call("5_escalier", Maze.world(Vector2i(109, 9)), Maze.world(Vector2i(106, 10)) + Vector3.UP * 1.5)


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
			Net.chat_received.emit("Scorpion", "attention derrière toi !", Color("ffb060"), true, 0)
			Net.chat_received.emit("Lila", "je suis dans la cuisine", Color("7fd0ff"), false, 9)
			Net.chat_received.emit("", "Les commandes sont réservées aux admins.", Net.SYSTEM, false, Tiers.LOWEST)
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
			await _descent_shots(folder)


func _descent_shots(folder: String) -> void:
	var level: Node = main.level
	for side: Array in [["cote", Vector2(PI / 2, 0.1)], ["arriere", Vector2(PI, 0.0)], ["haut", Vector2(0.6, 0.8)]]:
		level._start_zone(0)
		level._safe = 0.0
		level.pos.z = -330.0
		level._place_santa(26.0)
		level._look(Vector2(-side[1].x, side[1].y))
		await _shot(folder, "4_moto_" + side[0], 0.4)
		level._start_zone(1)
		level.pos = Vector3(level.pos.x, Slope.line(-960.0) + 15.0, -960.0)
		level._place_santa(29.0)
		level._look(Vector2(-side[1].x, side[1].y))
		await _shot(folder, "4_vol_" + side[0], 0.4)
	var hold := func(z: float, over: float) -> void:
		level.pos = Vector3(level.pos.x, Slope.line(z) + over, z)
		level._eye = level.pos + Vector3(0, 6, 9)
	level._start_zone(0)
	level._safe = 0.0
	level.pos.z = -330.0
	level._place_santa(21.0)
	level._warned = true
	level._add_ball(level.pos + Vector3(-9, 0, -24), Vector3(3, 0, -20), 1.5)
	await _shot(folder, "3_charge", 0.4)
	level._start_zone(0)
	level.pos.z = -640.0
	level._santa_at.y = level.pos.z + 200.0
	level.speed = 32.0
	await _shot(folder, "3_rochers", 0.8)
	level._jump_off()
	await _shot(folder, "3_saut", 1.1)
	level._take_off()
	await _shot(folder, "3_vol", 0.7)
	level._start_zone(1)
	hold.call(-960.0, 15.0)
	level._place_santa(29.0)
	level._santa_at.x += 5.0
	await _shot(folder, "3_traineau", 0.7)
	level._start_zone(1)
	hold.call(-960.0, 15.0)
	level.herding = true
	level._herd_left = 9.0
	level._flock_in = 99.0
	for i in 3:
		level._add_deer(level.pos + Vector3(-7 + i * 6, 0, -48 - i * 5), Vector3(0, 0, 4))
	await _shot(folder, "3_rennes", 0.5)
	level._start_zone(3)
	hold.call(-2130.0, 15.0)
	level._santa_at.y = level.pos.z + 200.0
	level._flock_in = 99.0
	level._send_flock()
	level.flocks[0].at = level.pos + Vector3(-3, 1, -42)
	level.flocks[0].vel = Vector3(3, -8, 6)
	await _shot(folder, "3_oiseaux", 0.5)
	for part: Array in [["3_nuage", 60.0, 1.0], ["3_sortie", 60.0, 2.6]]:
		level._start_zone(3)
		var cloud: Vector3 = level._clouds[1]._clouds[0].at
		level.pos = cloud + Vector3(0, 32, part[1] - 15.0)
		level.pos.y = Slope.line(level.pos.z) + 8.0
		level._santa_at.y = level.pos.z + 200.0
		level._flock_in = 99.0
		await _shot(folder, part[0], part[2])
	level._start_zone(1)
	hold.call(-1080.0, 12.0)
	level._santa_at.y = level.pos.z + 200.0
	await _until(func() -> bool: return level._ripped, 400)
	await _shot(folder, "3_dechire", 0.9)
	level.sail = 0.0
	await _shot(folder, "3_lambeaux", 1.2)
	level.sail = 1.0
	level._start_zone(3)
	hold.call(-2330.0, 14.0)
	level._santa_at.y = level.pos.z + 200.0
	await _shot(folder, "3_viser", 0.5)
	level._start_zone(6)
	level.pos.z = -3850.0
	level._santa_at.y = level.pos.z + 200.0
	await _shot(folder, "3_bas", 0.8)
	level.pos.z = Slope.BOTTOM
	level._arrive()
	for i in 7:
		await _shot(folder, "4_scene_%d" % i, 2.9)
		Input.action_press("jump")
		await _frames(2)
		Input.action_release("jump")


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
	check(main.hud._touch.get_children().all(func(child: Node) -> bool: return child.get_meta("title", "") != "Lampe") and not InputMap.has_action("lamp") and main.find_children("*", "SpotLight3D", true, false).is_empty(), "plus aucune lampe torche")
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
	var tall: float = victim.head().global_position.y - victim.global_position.y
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
	check(absf(victim.head().global_position.y - victim.global_position.y - tall) < 0.1, "il est de nouveau debout")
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
	check(main.hud._menu.find_children("*", "Button", true, false).all(func(button: Button) -> bool: return not button.text.contains("écran") or not button.visible), "pas de bouton Plein écran dans le menu, sur PC")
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
	# Dans le vrai jeu, l'interface est créée avant que la police ne soit chargée.
	ThemeDB.get_default_theme().default_font = Fonts._plain
	ThemeDB.fallback_font = Fonts._plain
	var early := Label.new()
	Fonts.apply()
	Fonts.glow(early, true)
	check(early.label_settings.font == Fonts.body() and Fonts.body() != Fonts._plain, "un texte créé avant la police du jeu la prend quand même")
	early.free()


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
	# Après avoir attrapé quelqu'un, il repart à pied de là où il est.
	Game.chances = 3
	santa.active = false
	santa.reset_to(hall)
	santa.rotation.y = PI / 2
	player.place(Transform3D(Basis.IDENTITY, hall + Vector3(-0.8, 0.05, 0)))
	await _frames(1)
	santa.active = true
	var leap := 0.0
	var last := santa.global_position
	for i in 240:
		await _frames(1)
		leap = maxf(leap, santa.global_position.distance_to(last))
		last = santa.global_position
	check(Game.chances == 2 and leap < 0.3, "après une capture, il ne se téléporte pas (%.2f m)" % leap)
	check(last.distance_to(hall) > 2.0, "il s'éloigne à pied")
	# Celui qui se réveille à côté de lui a le temps de partir.
	santa.active = false
	Game.chances = 3
	var near := level.spawn().origin as Vector3
	santa.reset_to(near)
	player.place(Transform3D(Basis.IDENTITY, near))
	level.death(1, Vector3.ZERO)
	await _until(func() -> bool: return Game.chances == 2, 60)
	santa.active = true
	await _frames(120)
	check(Game.chances == 2, "au réveil, il ne nous attrape pas aussitôt")
	# Lâché dans un mur par un gravity gun, il en ressort en marchant.
	santa.active = false
	player.set_mode(Player.Mode.HIDDEN)
	santa.reset_to(Maze.world(Vector2i(0, 7)))
	santa.active = true
	santa._airborne = true
	leap = 0.0
	last = santa.global_position
	for i in 240:
		await _frames(1)
		leap = maxf(leap, santa.global_position.distance_to(last))
		last = santa.global_position
	check(leap < 0.3 and level.maze.walkable(Maze.cell_of(last)), "lâché dans un mur, il en sort à pied (%.2f m)" % leap)
	player.set_mode(Player.Mode.WALK)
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
	Controls.assign("zoom", KEY_G)
	check(Controls.keys.zoom[0] == KEY_G and Controls.keys.interact[0] == KEY_V, "deux actions échangent leur touche")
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
	check(Controls.keys.zoom[0] == KEY_G and Controls.keys.run[0] == -MOUSE_BUTTON_RIGHT, "les touches sont enregistrées")
	saved.set_value("controls", "zoom", "n'importe quoi")
	Controls.reset()
	Controls.load_from(saved)
	check(Controls.keys.zoom.is_empty() and Controls.keys.interact == [KEY_V], "un réglage illisible est ignoré, sans voler une touche prise")
	check(Controls.name_of("zoom") == "aucune", "l'absence de touche est affichée")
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
		for action: String in table:
			if action not in Controls.INSIDE:
				all.append_array(table[action])
		check(all.all(func(code: int) -> bool: return all.count(code) == 1), "aucune touche pour deux actions")
	# Un joueur de la 0.6 : ses choix restent, les touches d'origine changent.
	var old := ConfigFile.new()
	for entry: Array in [["forward", [KEY_W, KEY_UP]], ["run", [KEY_SHIFT]], ["interact", [KEY_E]], ["zoom", [KEY_L]], ["slot_3", [KEY_3, KEY_KP_3]], ["chat", [KEY_Y]]]:
		old.set_value("controls", entry[0], entry[1])
	Controls.load_from(old)
	check(Controls.keys.run == [KEY_X] and Controls.keys.interact == [-MOUSE_BUTTON_RIGHT] and Controls.keys.slot_3[0] == KEY_E, "les nouvelles touches remplacent les anciennes")
	old.set_value("controls", "forward", [KEY_Z, KEY_UP])
	old.set_value("controls", "crouch", [KEY_SHIFT, KEY_C])
	Controls.load_from(old)
	check(Controls.keys.forward == [KEY_Z, KEY_UP] and Controls.keys.crouch == [KEY_SHIFT] and Controls.keys.slot_6[0] == KEY_C, "les anciens secours libèrent leur touche")
	check(Controls.keys.zoom == [KEY_L] and Controls.keys.chat == [KEY_Y], "sauf celles que le joueur avait choisies")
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
	# La 23 : K coupe le micro, plus de touche pour parler, et le micro s'ouvre tout seul.
	var before := ConfigFile.new()
	before.set_value("controls", "version", 6)
	before.set_value("son", "micro", Voice.Mode.HOLD)
	for old_mute: Key in [KEY_M, KEY_SEMICOLON]:
		before.set_value("controls", "talk", [KEY_H])
		before.set_value("controls", "mute", [old_mute])
		Controls.load_from(before)
		check(Controls.keys.mute == [KEY_K] and Controls.keys.talk.is_empty() and Voice.chosen(before) == Voice.Mode.OPEN, "après la mise à jour : K, et micro ouvert dès qu'on parle")
	before.set_value("controls", "talk", [KEY_N])
	Controls.load_from(before)
	check(Controls.keys.talk == [KEY_N] and Voice.chosen(before) == Voice.Mode.HOLD, "qui avait choisi sa touche pour parler la garde")
	before.set_value("son", "micro", Voice.Mode.OFF)
	check(Voice.chosen(before) == Voice.Mode.OFF and Voice.chosen(ConfigFile.new()) == Voice.Mode.OPEN, "un micro coupé le reste, un nouveau joueur l'a ouvert")
	before.set_value("son", "micro", Voice.Mode.HOLD)
	before.set_value("controls", "version", Controls.VERSION)
	before.set_value("controls", "talk", [])
	Controls.load_from(before)
	check(Voice.chosen(before) == Voice.Mode.HOLD, "« maintenir » choisi depuis est gardé")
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
	check(await _walk_into(Vector3(gate.x - 1.8, 0.05, gate.z), gate, 150, func() -> bool: return main.phase == "route"), "garage : on sort en marchant")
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
	Game.look[Look.SKIN] = 0 if hosting else 1
	if not hosting: # Appareil lent : il charge chaque phase après l'hôte.
		Net.travelling.connect(func(_next: String, _seed: int) -> void: OS.delay_msec(1500))
	var lines: Array[String] = []
	Net.chat_received.connect(func(author: String, text: String, _color: Color, _admin: bool, _tier: int) -> void: lines.append(author + "|" + text))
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
	check(await _until(func() -> bool: return Net.look(foe)[Look.SKIN] == (1 if hosting else 0), 600), "chacun voit la tenue de l'autre")
	await get_tree().create_timer(0.5).timeout
	if hosting:
		main._on_play()
	check(await _in_phase("ski"), "la partie démarre chez les deux")
	check(await _until(func() -> bool: return _other() != null and _other().visible, 600), "chacun voit l'autre joueur")
	main.level.vehicles.restore([]) # Sans le jetski du village, chez les deux.
	# Chat de proximité : lu de près, jamais de loin.
	var heard: Array[String] = []
	Net.near_received.connect(func(_author: String, text: String, _color: Color, _admin: bool, _tier: int) -> void: heard.append(text))
	var home: Transform3D = main.player.global_transform
	if hosting:
		check(await _until(func() -> bool: return heard.has("tout près"), 1200), "un message de proximité arrive de près")
		check(await _until(func() -> bool: return lines.any(func(line: String) -> bool: return line.ends_with("|fini")), 1200) and not heard.has("de loin"), "mais pas de loin")
	else:
		await get_tree().create_timer(1.0).timeout
		Net.near_chat("tout près")
		await get_tree().create_timer(0.5).timeout
		main.player.place(Transform3D(Basis.IDENTITY, main.level.ground(Vector3(24, 0, home.origin.z - 40)) + Vector3.UP * 0.1))
		await _frames(3)
		Net.near_chat("de loin")
		await get_tree().create_timer(0.5).timeout
		Net.chat("fini")
		main.player.place(home)
		await get_tree().create_timer(0.5).timeout
	# La voix : entendue de près, jamais de loin.
	if hosting:
		check(await _until(func() -> bool: return Net.voice.speaking() == [foe], 1200), "la voix de l'autre arrive de près")
		check(await _until(func() -> bool: return lines.any(func(line: String) -> bool: return line.ends_with("|loin")), 1200), "il s'éloigne")
		await get_tree().create_timer(0.6).timeout
		var count: int = Net.voice.heard
		check(await _until(func() -> bool: return lines.any(func(line: String) -> bool: return line.ends_with("|tu")), 1200), "il a fini de parler")
		check(Net.voice.heard == count, "de loin, aucun paquet n'arrive (%d, puis %d)" % [count, Net.voice.heard])
	else:
		var beside := Transform3D(Basis.IDENTITY, Net.where(foe) + Vector3(4, 0.1, 0))
		await _say(12, beside)
		var away := Transform3D(Basis.IDENTITY, main.level.ground(Vector3(24, 0, beside.origin.z - 80)) + Vector3.UP * 0.1)
		main.player.place(away)
		await _frames(10)
		Net.chat("loin")
		await get_tree().create_timer(1.0).timeout
		await _say(12, away)
		await get_tree().create_timer(1.1).timeout
		Net.chat("tu")
		main.player.place(home)
		await get_tree().create_timer(0.5).timeout
	lines.clear()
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
		# Un admin change aussi le mode d'un autre joueur.
		if not hosting:
			Net.chat("/gm 1 " + Net.title(foe))
		check(await _until(func() -> bool: return Net.is_creative(Net.me() if hosting else foe), 900) and not Net.is_creative(foe if hosting else Net.me()), "/gm 1 et un pseudo passent l'autre en créatif, lui seul")
		if not hosting:
			await get_tree().create_timer(0.5).timeout
			Net.chat("/gm 0 " + Net.title(foe))
		check(await _until(func() -> bool: return not Net.is_creative(Net.me() if hosting else foe), 900), "/gm 0 le ramène en survie")
		if hosting:
			await get_tree().create_timer(1.2).timeout
			Net.chat("/deop Testeur")
		check(await _until(func() -> bool: return not Net.is_admin(foe if hosting else Net.me()), 900), "/deop agit tout de suite")
	await _screamer_for_two(hosting, foe, lines)
	await _vanish_for_two(hosting, foe, lines)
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
	check(Game.items.size() == (0 if hosting else IN_CHALET), "un objet n'appartient qu'à un joueur")
	# Capture de l'invité, décidée par l'hôte : il garde ses objets.
	await get_tree().create_timer(0.5).timeout
	if hosting:
		level._on_caught(_other())
		level.santa.active = false
	check(await _until(func() -> bool: return level.downed.has(guest), 600), "la capture est partagée")
	check(mine.call(guest), "ses objets restent à lui chez les deux")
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
		await _until(func() -> bool: return Game.items.size() == IN_CHALET, 600)
		for i in 8:
			level._try_exit()
			await get_tree().create_timer(0.2).timeout
	check(await _until(func() -> bool: return level.remaining.is_empty(), 900), "les serrures s'ouvrent chez les deux")
	if not hosting:
		level._try_exit()
	check(await _in_phase("route"), "évasion à deux")
	check(await _until(func() -> bool: return main.level.vehicles.all.size() == main.level.FLEET + 1, 900), "la voiture et les jetskis attendent chez les deux")
	await get_tree().create_timer(1.0).timeout
	Net.ready_for("descent")
	check(await _in_phase("descent"), "le col se passe ensemble")
	# Sans pilote, une motoneige finit dans un sapin : on les retient au départ, le
	# temps que le plus lent ait chargé.
	var slope: Node = main.level
	var start: Vector3 = slope.pos
	var hold := func() -> void:
		slope._safe = 999.0
		slope.pos = start
		slope.speed = 0.0
	check(await _until(func() -> bool:
		hold.call()
		return slope.others.size() == 1 and slope.others.values()[0].visible, 1800), "chacun voit la motoneige de l'autre")
	for i in 90 if hosting else 20:
		hold.call()
		await get_tree().physics_frame
	# L'hôte percute l'invité : seul l'invité explose, et les deux le voient.
	if hosting:
		check(await _until(func() -> bool:
			hold.call()
			if Engine.get_physics_frames() % 30 == 0: # Redit tant que l'autre n'est pas prêt.
				Net.share("ram", [foe])
			return slope._flying.size() > 0, 900), "je vois l'autre exploser")
		check(slope.blasts == 0, "pas moi")
	else:
		hold.call()
		slope._safe = 0.0
		check(await _until(func() -> bool: return main.level.blasts > 0, 900), "percuté, j'explose")
	await get_tree().create_timer(0.5).timeout
	var reasons: Array[String] = []
	Net.lost.connect(func(reason: String) -> void: reasons.append(reason))
	if hosting:
		main.level.stage = main.level.Stage.DONE
		Net.ready_for("prison")
		await get_tree().create_timer(0.6).timeout
		check(main.phase == "descent", "la prison attend le dernier joueur")
	else:
		await get_tree().create_timer(1.6).timeout
		main.level.stage = main.level.Stage.DONE
		Net.ready_for("prison")
	check(await _in_phase("prison"), "en prison ensemble")
	var jail: Prison = main.level
	if hosting:
		jail.santa.active = false
	check(await _until(func() -> bool: return get_tree().get_nodes_in_group("avatars").size() == 1, 900), "dans la même cellule")
	await get_tree().create_timer(1.0).timeout
	if hosting:
		check(await _until(func() -> bool: return jail.missing().is_empty(), 60), "personne ne manque à l'appel")
	else:
		await get_tree().create_timer(2.5).timeout
		for i in 3:
			Net.request("work", ["brick"])
	check(await _until(func() -> bool: return jail.opened.has("brick") and jail.loot.things[0].holder != Loot.HIDDEN, 900), "la brique tombe chez les deux")
	if hosting:
		check(await _until(func() -> bool: return jail.missing() == [foe], 900), "l'autre a quitté la cellule")
		jail.santa.active = true
		jail.roll = 0.05
		check(await _until(func() -> bool: return jail.round >= 0.0, 300), "les gardiens partent faire l'appel")
		jail.round = jail._beat_time() # Déjà devant la cellule.
	else:
		await get_tree().create_timer(0.5).timeout
		jail._crawl(Vector2i(1, 5))
	check(await _until(func() -> bool: return jail.alarm > 0.0, 900), "l'alerte sonne chez les deux")
	await get_tree().create_timer(0.5).timeout
	if hosting:
		jail.santa.active = false
		Net.travel("tour")
	check(await _in_phase("tour") or await _until(func() -> bool: return main.phase == "tour", 900), "dans le même traîneau")
	var tour: Node = main.level
	check(await _until(func() -> bool: return get_tree().get_nodes_in_group("avatars").any(func(other: Avatar) -> bool: return other.mode == Player.Mode.SIT), 900), "l'autre y est assis")
	var other: Avatar = get_tree().get_first_node_in_group("avatars")
	await get_tree().create_timer(1.0).timeout
	check(other.global_position.distance_to(main.player.global_position) < 6.0 and other.global_position.distance_to(main.player.global_position) > 0.4, "chacun à sa place : %s, %s, %s" % [other.global_position, main.player.global_position, [Net.slot(other.peer), Net.slot(Net.me()), other.mode, main.player.mode, get_tree().get_nodes_in_group("avatars").size()]])
	if hosting:
		Net.event("stage", [tour.Stage.TOUR, tour._sleigh.position])
		tour.clock = tour.LEAVE + 2.0
	check(await _until(func() -> bool: return tour.stage == tour.Stage.TOUR, 900), "vers la ville ensemble")
	await get_tree().create_timer(0.5).timeout
	Net.request("gift")
	check(await _until(func() -> bool: return tour.taken == 2 and Game.items.count(Game.GIFT) == 1, 900), "un cadeau chacun, et la hotte se vide pour tous")
	if not hosting:
		main.player.set_mode(Player.Mode.WALK)
		tour._go_up(1)
		check(await _until(func() -> bool: return main.player.mode == Player.Mode.RIDE, 300), "la cheminée me recrache, l'aile ouverte")
	else:
		check(await _until(func() -> bool: return other.mode == Player.Mode.RIDE and (other.shape() as Hero).wing().visible, 900), "je vois l'autre voler : %s" % [[is_instance_valid(other), tour.vehicles.all.size(), other.mode if is_instance_valid(other) else -1]])
	await get_tree().create_timer(1.5).timeout
	if hosting:
		Net.travel("win")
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


## L'hôte, admin, montre une grande image à l'invité, qui ne peut pas en faire autant.
func _screamer_for_two(hosting: bool, foe: int, lines: Array[String]) -> void:
	var screamer: Screamer = main.screamer
	await get_tree().create_timer(0.5).timeout
	if hosting:
		var noise := Image.create(1200, 900, false, Image.FORMAT_RGB8)
		for i in 60000:
			noise.set_pixel(randi() % 1200, randi() % 900, Color(randf(), randf(), randf()))
		var made := Reel.from_bytes(noise.save_png_to_buffer())
		check(made.weight() > Parcels.PIECE * 8, "une image lourde, en plusieurs morceaux (%d Ko)" % (made.weight() / 1024))
		screamer.chooser = func(_title: String) -> Variant: return made
		Net.chat("/screamer " + Net.title(foe))
		check(await _until(func() -> bool: return lines.any(func(line: String) -> bool: return line.contains("le voit en ce moment")), 900), "/screamer : l'admin sait que c'est arrivé")
		check(screamer.reel == null, "rien ne s'affiche chez lui")
		# L'invité, qui n'est pas admin, envoie un fichier sans y être autorisé.
		var got := []
		var spy := func(sender: int, _bytes: PackedByteArray) -> void: got.append(sender)
		Net.parcels.arrived.connect(spy)
		await get_tree().create_timer(5.0).timeout
		check(got.is_empty() and Net.parcels._coming.is_empty(), "un envoi non annoncé est ignoré")
		Net.parcels.arrived.disconnect(spy)
	else:
		check(await _until(func() -> bool: return screamer.reel != null, 900), "/screamer : l'image arrive")
		check(screamer._root.visible and screamer._front.texture.get_size() == Vector2(1200, 900), "elle s'affiche en grand")
		check(await _until(func() -> bool: return screamer.reel == null, 600) and not screamer._root.visible, "puis disparaît")
		Net.parcels.send(var_to_bytes(range(4000)), Callable(), foe)
		await get_tree().create_timer(1.5).timeout
		Net.parcels.forget()
	await get_tree().create_timer(0.5).timeout


## L'hôte, admin, se cache puis revient : l'invité ne le voit plus, et rien ne le dit.
func _vanish_for_two(hosting: bool, foe: int, lines: Array[String]) -> void:
	var admin: int = Net.me() if hosting else foe
	await get_tree().create_timer(0.7).timeout
	var before := lines.size()
	if hosting:
		Net.vanish(true)
	else:
		Net.vanish(true) # Pas admin : sans effet.
	check(await _until(func() -> bool: return Net.is_vanished(admin), 900), "l'admin se cache chez les deux")
	await get_tree().create_timer(0.7).timeout
	if hosting:
		check(_other().visible and Net.seen().size() == 2 and not Net.is_vanished(foe), "lui voit encore l'invité, qui n'a pas pu se cacher")
		await get_tree().create_timer(1.5).timeout
		Net.vanish(false)
	else:
		check(not _other().visible and Net.seen() == [Net.me()] and main.hud.who.rows().size() == 1, "l'invité ne le voit plus, ni devant lui ni dans la liste")
		check(lines.size() == before, "aucun message ne l'annonce")
	check(await _until(func() -> bool: return not Net.is_vanished(admin) and _other().visible, 1200), "il réapparaît chez les deux")
	await get_tree().create_timer(0.7).timeout


## Des points compressés comme dans un GIF. lazy : le dictionnaire plein n'est pas vidé.
func _squeeze(points: PackedByteArray, least: int, lazy := false) -> PackedByteArray:
	var clear := 1 << least
	var width := least + 1
	var next := clear + 2
	var words := {}
	var codes: Array[Vector2i] = [Vector2i(clear, width)]
	var current := -1
	for point in points:
		if current < 0:
			current = point
			continue
		var key := current << 8 | point
		if words.has(key):
			current = words[key]
			continue
		codes.append(Vector2i(current, width))
		if next < 4096:
			words[key] = next
			next += 1
			if next > 1 << width and width < 12:
				width += 1
		elif not lazy:
			codes.append(Vector2i(clear, width))
			words.clear()
			width = least + 1
			next = clear + 2
		current = point
	codes.append(Vector2i(current, width))
	codes.append(Vector2i(clear + 1, width))
	var out := PackedByteArray()
	var bits := 0
	var have := 0
	for code in codes:
		bits |= code.x << have
		have += code.y
		while have >= 8:
			out.append(bits & 255)
			bits >>= 8
			have -= 8
	out.append(bits & 255)
	return out


const PAINTS: Array[Color] = [Color.BLACK, Color.RED, Color.GREEN, Color.BLUE, Color.WHITE, Color.YELLOW, Color.CYAN, Color.MAGENTA]


## Un GIF de huit couleurs. shots : {at: Rect2i, points, cents, after, hidden, woven}
func _gif(size: Vector2i, shots: Array) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	out.put_data("GIF89a".to_ascii_buffer())
	out.put_u16(size.x)
	out.put_u16(size.y)
	out.put_data(PackedByteArray([0x82, 0, 0]))
	for color in PAINTS:
		out.put_data(PackedByteArray([color.r8, color.g8, color.b8]))
	for shot: Dictionary in shots:
		var hidden: int = shot.get("hidden", -1)
		out.put_data(PackedByteArray([0x21, 0xF9, 4, (shot.get("after", 1) as int) << 2 | int(hidden >= 0)]))
		out.put_u16(shot.get("cents", 20))
		out.put_data(PackedByteArray([maxi(0, hidden), 0, 0x2C]))
		var at: Rect2i = shot.at
		for side: int in [at.position.x, at.position.y, at.size.x, at.size.y]:
			out.put_u16(side)
		out.put_data(PackedByteArray([0x40 if shot.get("woven", false) else 0, 3]))
		var data := _squeeze(shot.points, 3)
		for from in range(0, data.size(), 255):
			var block := data.slice(from, from + 255)
			out.put_u8(block.size())
			out.put_data(block)
		out.put_u8(0)
	out.put_u8(0x3B)
	return out.data_array


## Un WebP animé. shots : [image, place, millisecondes, 1 pour l'effacer ensuite]
func _webp(size: Vector2i, shots: Array) -> PackedByteArray:
	var three := func(value: int) -> PackedByteArray: return PackedByteArray([value & 255, value >> 8 & 255, value >> 16 & 255])
	var block := func(name: String, data: PackedByteArray) -> PackedByteArray:
		var length := PackedByteArray([0, 0, 0, 0])
		length.encode_u32(0, data.size())
		return name.to_ascii_buffer() + length + data + (PackedByteArray([0]) if data.size() % 2 else PackedByteArray())
	var all: PackedByteArray = block.call("VP8X", PackedByteArray([0x12, 0, 0, 0]) + three.call(size.x - 1) + three.call(size.y - 1))
	all += block.call("ANIM", PackedByteArray([0, 0, 0, 0, 0, 0]))
	for shot: Array in shots:
		var image: Image = shot[0]
		var place: Vector2i = shot[1] / 2
		all += block.call("ANMF", three.call(place.x) + three.call(place.y) + three.call(image.get_width() - 1) + three.call(image.get_height() - 1) + three.call(shot[2]) + PackedByteArray([shot[3]]) + image.save_webp_to_buffer().slice(12))
	return block.call("RIFF", "WEBP".to_ascii_buffer() + all)


func _full(size: Vector2i, paint: int) -> PackedByteArray:
	var points := PackedByteArray()
	points.resize(size.x * size.y)
	points.fill(paint)
	return points


## Un son pur, en WAV 16 bits.
func _tone(seconds: float) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	var count := int(seconds * 22050)
	out.put_data("RIFF".to_ascii_buffer())
	out.put_u32(36 + count * 2)
	out.put_data("WAVEfmt ".to_ascii_buffer())
	out.put_u32(16)
	out.put_u16(1)
	out.put_u16(1)
	out.put_u32(22050)
	out.put_u32(44100)
	out.put_u16(2)
	out.put_u16(16)
	out.put_data("data".to_ascii_buffer())
	out.put_u32(count * 2)
	for i in count:
		out.put_16(int(9000 * sin(i * 0.1)))
	return out.data_array


func _test_screamer() -> void:
	# La compression des GIF, avec un dictionnaire qui se remplit puis se vide.
	var noise := PackedByteArray()
	seed(4)
	for i in 160 * 120:
		noise.append(randi() % 8)
	check(Gif.unpack(_squeeze(noise, 3), 3, noise.size()) == noise, "GIF : points retrouvés à l'identique")
	check(Gif.unpack(_squeeze(noise, 3, true), 3, noise.size()) == noise, "même avec un dictionnaire plein")
	var plain := _full(Vector2i(300, 200), 5)
	check(Gif.unpack(_squeeze(plain, 3), 3, plain.size()) == plain, "et une image unie")
	# Images qui se superposent, s'effacent, reviennent à la précédente.
	var size := Vector2i(12, 12)
	var patch := Rect2i(4, 4, 4, 4)
	var stripes := PackedByteArray()
	for y in 12:
		for x in 12:
			stripes.append([0, 8, 4, 9, 2, 5, 10, 1, 3, 6, 7, 11].find(y) % 8)
	var gif := Gif.read(_gif(size, [
		{"at": Rect2i(Vector2i.ZERO, size), "points": _full(size, 1), "cents": 30},
		{"at": patch, "points": _full(patch.size, 2), "after": 3},
		{"at": patch, "points": PackedByteArray([3, 7, 3, 7, 3, 7, 3, 7, 3, 7, 3, 7, 3, 7, 3, 7]), "hidden": 7, "after": 2},
		{"at": Rect2i(0, 0, 1, 1), "points": _full(Vector2i.ONE, 4)},
		{"at": Rect2i(0, 0, 12, 12), "points": stripes, "woven": true},
	]), 10.0, 640)
	var paint := func(image: int, x: int, y: int) -> Color: return gif.frames[image].get_pixel(x, y)
	check(gif.frames.size() == 5 and is_equal_approx(gif.ends[0], 0.3) and is_equal_approx(gif.ends[4], 1.1), "GIF : cinq images, chacune sa durée %s" % [gif.ends])
	check(paint.call(1, 5, 5) == Color.GREEN and paint.call(1, 0, 0) == Color.RED, "un morceau se dessine par-dessus")
	check(paint.call(2, 4, 4) == Color.BLUE and paint.call(2, 5, 4) == Color.RED, "l'image précédente revient, vue à travers les trous")
	check(paint.call(3, 4, 4).a == 0.0 and paint.call(3, 9, 9) == Color.RED and paint.call(3, 0, 0) == Color.WHITE, "un morceau effacé laisse un trou")
	var rows := true
	for y in 12:
		rows = rows and paint.call(4, 6, y) == PAINTS[stripes[[0, 8, 4, 2, 6, 10, 1, 3, 5, 7, 9, 11].find(y) * 12]]
	check(rows, "image entrelacée : chaque ligne à sa place")
	var big := Vector2i(1000, 500)
	var wide := Gif.read(_gif(big, [{"at": Rect2i(Vector2i.ZERO, big), "points": _full(big, 6)}]), 10.0, 640)
	check(wide.frames[0].get_size() == Vector2i(640, 320) and wide.frames[0].get_pixel(639, 319) == Color.CYAN, "une grande image est réduite")
	var whole := _gif(size, [{"at": Rect2i(Vector2i.ZERO, size), "points": _full(size, 1)}, {"at": Rect2i(Vector2i.ZERO, size), "points": stripes}])
	for length in range(0, whole.size(), 3):
		Gif.read(whole.slice(0, length), 10.0, 640)
	check(Gif.read(whole.slice(0, whole.size() - 30), 10.0, 640).frames.size() == 2, "un fichier coupé donne ce qu'il peut")
	var fast := []
	for i in 60:
		fast.append({"at": Rect2i(Vector2i.ZERO, size), "points": _full(size, i % 8), "cents": 2})
	var quick := Gif.read(_gif(size, fast), 10.0, 640)
	check(quick.frames.size() == 15 and is_equal_approx(quick.ends[-1], 1.2), "trop rapide : une image sur quatre, sans ralentir (%d)" % quick.frames.size())

	# Un WebP animé : un fond rouge, un carré à trous posé dessus, puis effacé.
	var red := Image.create(40, 30, false, Image.FORMAT_RGBA8)
	red.fill(Color.RED)
	var ring := Image.create(10, 10, false, Image.FORMAT_RGBA8)
	ring.fill(Color.GREEN)
	ring.fill_rect(Rect2i(3, 3, 4, 4), Color(0, 0, 0, 0))
	var moving := _webp(Vector2i(40, 30), [[red, Vector2i.ZERO, 200, 0], [ring, Vector2i(20, 10), 300, 1], [ring, Vector2i(0, 0), 100, 0]])
	var webp := Gif.read_webp(moving, 10.0)
	check(webp != null and webp.frames.size() == 3 and is_equal_approx(webp.ends[2], 0.6), "WebP animé : trois images, chacune sa durée")
	check(webp.frames[1].get_pixel(21, 11).g > 0.9 and webp.frames[1].get_pixel(25, 15).r > 0.9 and webp.frames[2].get_pixel(25, 15).a < 0.1 and webp.frames[2].get_pixel(35, 25).r > 0.9, "morceaux posés, puis effacés")
	check(Reel.from_bytes(moving).frames.size() == 3 and Reel.from_bytes(red.save_webp_to_buffer()).frames.size() == 1, "et un WebP ordinaire reste une image fixe")
	if not OS.get_environment("HORS_PISTE_WEBP").is_empty():
		FileAccess.open(OS.get_environment("HORS_PISTE_WEBP"), FileAccess.WRITE).store_buffer(moving)

	# La bobine, quel que soit le fichier.
	var cloud := Image.create(300, 200, false, Image.FORMAT_RGBA8)
	cloud.fill_rect(Rect2i(100, 50, 100, 100), Color.RED)
	var ghost := Reel.from_bytes(cloud.save_png_to_buffer())
	check(ghost.clear and ghost.frames.size() == 1 and ghost.seconds() == Reel.STILL and ghost.picture(0).get_pixel(5, 5).a < 0.1, "une image à trous laisse voir le jeu")
	cloud.convert(Image.FORMAT_RGB8)
	var photo := cloud.save_jpg_to_buffer(0.9)
	check(Reel.from_bytes(photo).picture(0).get_size() == Vector2i(300, 200) and not Reel.from_bytes(photo).clear, "une photo droite le reste")
	var note := PackedByteArray([0xFF, 0xE1, 0, 34]) + "Exif".to_ascii_buffer() + PackedByteArray([0, 0]) + "II".to_ascii_buffer() + PackedByteArray([42, 0, 8, 0, 0, 0, 1, 0, 0x12, 1, 3, 0, 1, 0, 0, 0, 6, 0, 0, 0, 0, 0, 0, 0])
	var turned := Reel.from_bytes(photo.slice(0, 2) + note + photo.slice(2)).picture(0)
	check(turned.get_size() == Vector2i(200, 300), "une photo prise debout est redressée %s" % turned.get_size())
	var short := Reel.from_bytes(_gif(size, [{"at": Rect2i(Vector2i.ZERO, size), "points": _full(size, 1), "cents": 50}, {"at": Rect2i(Vector2i.ZERO, size), "points": _full(size, 2), "cents": 50}]))
	check(short.seconds() == 3.0 and short.at(0.2) == 0 and short.at(0.7) == 1 and short.at(2.2) == 0, "un GIF court recommence")
	var tone := Reel.from_bytes(_tone(2.0))
	check(absf(tone.seconds() - 2.0) < 0.1 and tone.frames.is_empty() and tone.sound.size() < 120000, "un son seul (%.2f s, %d Ko)" % [tone.seconds(), tone.sound.size() / 1024])
	var long := Reel.from_bytes(_tone(25.0))
	check(long.seconds() == Reel.LONGEST and long.voice().get_length() < 10.2, "coupé à dix secondes")
	var film := Reel.from_film([photo, photo, photo], 1.0, _tone(2.0))
	check(film.frames.size() == 3 and film.seconds() == 3.0 and film.voice() != null, "une vidéo : des images et un son")
	check(Reel.from_bytes("Ceci n'est ni une image ni un son.".to_utf8_buffer()) == null and Reel.from_film([], 15.0, PackedByteArray()) == null, "le reste est refusé")
	var back := Reel.unpack(film.pack())
	check(back.frames == film.frames and back.ends == film.ends and back.sound == film.sound and back.pitch == film.pitch, "rien ne se perd en route")
	check([[], [1, 2], [[], PackedFloat32Array(), true, PackedByteArray(), 1, true], [[photo], PackedFloat32Array([-1.0]), true, PackedByteArray(), 1, true]].all(func(wrong: Array) -> bool: return Reel.unpack(var_to_bytes(wrong)) == null), "un envoi mal formé est refusé")
	var heavy := Reel.new()
	for i in 40:
		var frame := PackedByteArray()
		frame.resize(300000)
		heavy.frames.append(frame)
		heavy.ends.append(i + 1.0)
	check(heavy._lighten() and heavy.weight() < Parcels.MOST and heavy.ends[-1] == 40.0, "trop lourd : moins d'images, même durée (%d)" % heavy.frames.size())

	# L'écran. Le lecteur de son n'existe que pendant ce temps.
	await _open("ski")
	var voices := func() -> int: return get_tree().root.find_children("*", "AudioStreamPlayer", true, false).size() + get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false).size()
	var screamer: Screamer = main.screamer
	var music: int = voices.call() # Les musiques et les bruitages, voir Jukebox.
	check(main.screamer.find_children("*", "AudioStreamPlayer", true, false).is_empty(), "aucun lecteur de son hors de l'écran")
	screamer.play(film)
	await get_tree().process_frame
	check(screamer._root.visible and screamer._front.texture != null and screamer._night.visible and voices.call() == music + 1, "la vidéo s'affiche, avec son son")
	screamer._began -= 1500
	await get_tree().process_frame
	check(screamer._index == 1, "les images défilent")
	screamer._began -= 1600
	await _until(func() -> bool: return voices.call() == music, 60)
	check(screamer.reel == null and not screamer._root.visible and voices.call() == music, "puis tout disparaît")
	screamer.play(ghost)
	check(not screamer._night.visible, "derrière une image à trous, on voit le jeu")
	screamer.play(tone)
	check(not screamer._root.visible and screamer._voice.playing, "un son seul ne cache rien")
	screamer.stop()

	# La commande.
	var lines: Array[String] = []
	var listen := func(_author: String, text: String, _color: Color, _admin: bool, _tier: int) -> void: lines.append(text)
	Net.chat_received.connect(listen)
	var asked := []
	screamer.chooser = func(title: String) -> Variant:
		asked.append(title)
		return ghost
	Account.admin = false
	Net.chat("/screamer moi")
	await _frames(3)
	check(asked.is_empty() and lines.has(Commands.REFUSED), "/screamer est réservé aux admins")
	Account.admin = true
	Net.chat("/screamer")
	Net.chat("/screamer personne")
	await _frames(3)
	check(asked.is_empty() and lines.any(func(line: String) -> bool: return line.contains("/screamer <joueur>")) and lines.any(func(line: String) -> bool: return line.begins_with("Joueur introuvable")), "il lui faut un joueur")
	Net.chat("/screamer moi")
	await _frames(3)
	check(asked.size() == 1 and screamer.reel != null and screamer.reel.clear, "le jeu demande un fichier, et le montre")
	screamer.stop()
	screamer.chooser = func(_title: String) -> Variant: return null
	Net.chat("/screamer moi")
	await _frames(3)
	check(screamer.reel == null and lines[-1].begins_with("Fichier illisible"), "un fichier illisible est expliqué")
	screamer.chooser = func(_title: String) -> Variant: return false
	var count := lines.size()
	Net.chat("/screamer moi")
	await _frames(3)
	check(lines.size() == count and not screamer._sending, "changer d'avis ne dit rien")
	screamer.chooser = screamer._choose
	Net.chat_received.disconnect(listen)
	Account.admin = false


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


func _click(at: Vector2, pressed: bool, shift := false, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.shift_pressed = shift
	event.position = at
	main.hud.hotbar._gui_input(event)


func _test_hotbar() -> void:
	await _open("chalet")
	main.level.santa.active = false
	var bar: Hotbar = main.hud.hotbar
	check(bar.visible and bar.cell(0).position.x > 0 and absf(bar.cell(0).position.x + bar.cell(8).end.x - bar.size.x) < 1.0, "neuf cases centrées en bas")
	for i in 6:
		main.level.loot.reveal(i)
		Net.request("take", [i])
	for i in range(6, IN_CHALET): # Le reste ne doit pas être ramassé en passant.
		main.level.loot.things[i].holder = Loot.USED
		main.level.loot._refresh(i)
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
	check(Game.items.size() == 6 and Game.use_item("Pied-de-biche") and Game.items.size() == 5, "un objet rangé dans le sac reste utilisable")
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
	check(Game.slots[Game.OFFHAND] == "Clé du grenier" and bar.cell(Game.OFFHAND).position.x > bar.cell(8).end.x and bar.cell(Game.GEAR).end.x < bar.cell(0).position.x and not bar.outside(bar.cell(Game.GEAR).position), "mais dans la seconde main, à droite de la barre, en face de l'armure")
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
	# Dans le cadre, mais à côté des cases.
	var beside := bar.frame().position + Vector2(bar.frame().size.x / 2.0, 30)
	check(bar.frame().has_point(beside) and bar.cell_at(beside) < 0, "un point du cadre sans case")
	bar.open()
	for drag: bool in [true, false]:
		Game.fill(12, "Bougie", 1)
		var thrown := [0]
		var count := func(_slot: int) -> void: thrown[0] += 1
		Game.item_thrown.connect(count)
		_click(bar.cell(12).get_center(), true)
		if not drag:
			_click(bar.cell(12).get_center(), false)
			_click(beside, true)
		_click(beside, false)
		Game.item_thrown.disconnect(count)
		check(thrown[0] == 1, "%s à côté des cases, dans le cadre, le jette" % ("glisser" if drag else "cliquer"))
		Game.fill(12, "", 0)
		Game.fill(Game.CURSOR, "", 0)
	bar.close()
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
	check(loot.things.size() == IN_CHALET, "une case vide ne jette rien")


## Les gestes de l'inventaire : piles, Maj + clic, balayage, touches, sac de conversion.
func _test_bags() -> void:
	await _open("ski")
	var level: Level = main.level
	var bar: Hotbar = main.hud.hotbar
	await _until(func() -> bool: return level.loot.held(1, Game.SKIS) >= 0, 60)
	for i in 5:
		Net.event("packed", [Game.JAR, 1])
	Net.event("packed", ["Casque", 1])
	Net.event("packed", ["Fusible", 1])
	check(Game.slots[0] == Game.JAR and Game.count_in(0) == 5 and Game.slots[1] == "Casque", "cinq bocaux tiennent dans une case")
	bar.open()
	_click(bar.cell(0).get_center(), true, false, MOUSE_BUTTON_RIGHT)
	check(Game.count_in(0) == 2 and Game.count_in(Game.CURSOR) == 3, "clic droit : la pile est coupée en deux")
	_click(bar.cell(10).get_center(), true, false, MOUSE_BUTTON_RIGHT)
	check(Game.count_in(10) == 1 and Game.count_in(Game.CURSOR) == 2, "puis un seul à la fois")
	for down: bool in [true, false]:
		_click(bar.cell(0).get_center(), down)
	check(Game.count_in(0) == 4 and bar.held().is_empty(), "les piles se rejoignent")
	Game.use_item(Game.JAR)
	Game.turn_into(Game.JAR, Game.LIT_JAR)
	check(Game.items.count(Game.JAR) == 3 and Game.items.count(Game.LIT_JAR) == 1, "un seul de la pile se remplit")
	_click(bar.cell(1).get_center(), true, true)
	_click(bar.cell(1).get_center(), false)
	check(Game.slots[Game.GEAR] == "Casque" and Game.slots[1].is_empty(), "Maj + clic enfile le casque")
	Game.swap_slots(2, 30)
	_click(bar.cell(30).get_center(), true, true)
	_click(bar.cell(30).get_center(), false)
	check(Game.slots.slice(0, 9).has("Fusible") and Game.slots[30].is_empty(), "ou l'envoie dans la barre")
	for i in 9:
		if Game.slots[i].is_empty():
			Game.fill(i, "Pile", 16)
	Game.fill(31, "Marteau", 1)
	_click(bar.cell(31).get_center(), true, true)
	_click(bar.cell(31).get_center(), false)
	check(Game.slots[9] == "Marteau", "barre pleine : la case la plus en haut à gauche du sac (%s)" % Game.slots[9])
	bar.send_to(3, bar.cell(9).get_center())
	check(Game.slots[3] == "Marteau" and not Game.slots[9].is_empty(), "une touche de case échange la case visée et celle de la barre")
	await _aim_keys(bar)
	# Balayer avec Maj : comme un Maj + clic sur chaque case.
	Game.clear_items()
	for i in 4:
		Game.fill(20 + i, ["Marteau", "Pile", "Bougie", "Tournevis"][i], 1)
	_click(bar.cell(20).get_center(), true, true)
	for i in [21, 22, 23]:
		var move := InputEventMouseMotion.new()
		move.position = bar.cell(i).get_center()
		move.shift_pressed = true
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		bar._gui_input(move)
	_click(bar.cell(23).get_center(), false)
	check(Game.slots.slice(0, 4) == ["Marteau", "Pile", "Bougie", "Tournevis"], "balayer avec Maj range tout %s" % [Game.slots.slice(0, 5)])
	# Le sac de conversion garde son contenu d'une partie à l'autre.
	Game.clear_items()
	for index in level.loot.carried(1):
		level.loot.things[index].holder = Loot.USED
	for i in 3:
		Net.event("packed", ["Pile", 1])
	var pouch: Pouch = Account.pouch
	await _press(KEY_TAB)
	check(bar.pouch_open(), "Tab ouvre le sac de conversion")
	_click(bar.cell(0).get_center(), true, true)
	_click(bar.cell(0).get_center(), false)
	check(pouch.slots[0] == "Pile" and pouch.count_in(0) == 3 and Game.items.is_empty() and level.loot.held(1, "Pile") < 0, "les objets quittent la partie")
	await _press(KEY_TAB)
	check(bar.opened and not bar.pouch_open(), "Tab le referme, sans fermer l'inventaire")
	await _open("chalet")
	main.level.santa.active = false
	check(pouch.count_in(0) == 3 and Game.items.is_empty(), "le sac est encore plein dans une autre partie")
	bar.open()
	bar.turn_page()
	_click(bar.pouch_box(0).get_center(), true, false, MOUSE_BUTTON_RIGHT)
	check(pouch.count_in(0) == 1 and Game.count_in(Game.CURSOR) == 2, "on en sort la moitié")
	bar.close()
	check(Game.items == ["Pile", "Pile"] and main.level.loot.carried(1).size() == 2, "fermer range ce que tenait la souris, et l'hôte est au courant")
	bar.open()
	bar.turn_page()
	_click(bar.pouch_box(0).get_center(), true, true)
	check(Game.items.count("Pile") == 3 and pouch.empty(), "Maj + clic le vide")
	bar.close()


## Une touche de case, en visant une case vide, y envoie ce qu'il y a dans la barre ; même
## quand cette touche est un bouton de la souris. Le double-clic réunit les piles.
func _aim_keys(bar: Hotbar) -> void:
	Game.clear_items()
	Game.fill(0, "Pile", 5)
	Game.fill(2, "Marteau", 1)
	bar.send_to(2, bar.cell(20).get_center()) # Sans fenêtre, Godot ne sait pas où est la souris.
	check(Game.slots[20] == "Marteau" and Game.slots[2].is_empty(), "une touche de case, en visant une case vide, y envoie l'objet de la barre")
	Game.fill(8, "Bougie", 2)
	for spec: Array in [["slot_1", 21, "Pile"], ["slot_9", 22, "Bougie"]]: # Des boutons de la souris.
		var at := bar.get_global_transform_with_canvas() * bar.cell(spec[1]).get_center()
		for down: bool in [true, false]:
			var event: InputEventMouseButton = InputMap.action_get_events(spec[0])[0].duplicate()
			event.pressed = down
			event.position = at
			event.global_position = at
			get_viewport().push_input(event, true)
		check(Game.slots[spec[1]] == spec[2], "« %s » aussi (%s)" % [Controls.name_of(spec[0]), Game.slots[spec[1]]])
	check(Game.slots[0].is_empty() and Game.slots[8].is_empty(), "les cases de la barre sont vides à leur tour")
	Game.clear_items()
	for spec: Array in [[0, 5], [12, 7], [30, 14], [Game.OFFHAND, 3]]:
		Game.fill(spec[0], "Pile", spec[1])
	Game.fill(13, "Bougie", 2)
	var twice := InputEventMouseButton.new()
	twice.button_index = MOUSE_BUTTON_LEFT
	twice.position = bar.cell(12).get_center()
	for i in 4:
		twice.pressed = i % 2 == 0
		twice.double_click = i == 2
		bar._gui_input(twice)
	check(bar.held() == "Pile" and Game.count_in(Game.CURSOR) == Game.STACK, "un double-clic réunit les piles du même objet, sans dépasser %d (%d)" % [Game.STACK, Game.count_in(Game.CURSOR)])
	check(Game.items.count("Pile") == 29 and Game.count_in(13) == 2, "rien ne se perd, et les autres objets ne bougent pas (%d)" % Game.items.count("Pile"))
	_click(bar.cell(12).get_center(), true)
	_click(bar.cell(12).get_center(), false)


func _test_music() -> void:
	var box: Jukebox = main.jukebox
	await _frames(3)
	check(box.mood == "calme" and box.track in Jukebox.CALM and box._now.playing, "une musique calme au menu")
	var heard: Array[String] = [box.track]
	for i in 5:
		box._now.finished.emit()
		heard.append(box.track)
	heard.sort()
	check(heard == Jukebox.CALM, "les six s'enchaînent sans se répéter %s" % [heard])
	await _open("chalet")
	await _frames(3)
	var santa: Santa = main.level.santa
	santa.active = false
	check(box.track == "horreur" and box._now.stream.loop, "l'horreur dans la maison du Père Noël, en boucle")
	santa.state = Santa.State.CHASE
	await _frames(3)
	check(box.track == "chasse", "la poursuite a sa musique")
	santa.state = Santa.State.PATROL
	await _frames(3)
	check(box.track == "chasse", "qui dure un peu quand il nous perd")
	box._chased_at = -9999
	await _frames(3)
	check(box.track == "horreur", "puis s'arrête")
	# Dans un navigateur, Godot décoderait chaque musique d'un bloc : le jeu gelait.
	Game.on_web = true
	box._play("chasse")
	check(box._now.stream != box._streams["chasse"] and box._asked == ["chasse", true], "dans un navigateur, c'est lui qui joue la musique, pas Godot")
	Game.on_web = false
	var before := [box.clicks, box.taps]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	await _frames(2)
	check(box.clicks == before[0] + 1, "un clic s'entend")
	await _press(KEY_K)
	check(box.taps == before[1], "une touche du jeu, non")
	main.hud.chat.open("")
	await _frames(2)
	await _write(KEY_K, "k")
	check(box.taps == before[1] + 1, "un caractère écrit dans le chat, oui")
	main.hud.chat.close()


## La souris ne fait pas sauter la vue dans un navigateur.
func _test_steady() -> void:
	await _open("ski")
	var player: Player = main.player
	Game.on_web = true
	var turned := func(by: float) -> float:
		var from := player.rotation.y
		player._glance(Vector2(by, 0))
		return absf(angle_difference(from, player.rotation.y))
	player._stepped = Time.get_ticks_msec()
	check(turned.call(80.0) > 0.1, "un geste vif tourne la vue")
	check(turned.call(900.0) == 0.0, "un à-coup du navigateur est ignoré")
	player._stepped = Time.get_ticks_msec() - 800
	check(turned.call(200.0) == 0.0, "après un gel, le mouvement accumulé aussi")
	await _frames(2)
	check(turned.call(80.0) > 0.1, "puis la souris répond de nouveau")
	Game.on_web = false
	check(turned.call(900.0) > 1.0, "sur PC, rien n'est filtré")


## Une touche qui écrit ce caractère.
func _write(key: Key, letter: String) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.unicode = letter.unicode_at(0)
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(2)


func _fake_player(at: Vector3) -> Avatar:
	var other := Avatar.create(99)
	other.add_to_group("avatars")
	main.add_child(other)
	other._apply(99, _state(at, Player.Mode.SKI if main.level.snowy else Player.Mode.WALK))
	return other


## Ce qu'envoie un joueur : flags suit Player._physics_process, held suit _carried().
func _state(at: Vector3, mode := Player.Mode.WALK, flags := 0, held := 0) -> Array:
	return [at, 0.0, 0.0, mode, false, 0.0, flags, held]


## Les rangs et le badge : au-dessus des têtes, dans le chat, la liste et le classement.
func _test_ranks() -> void:
	check(Tiers.NAMES == ["HT1", "LT1", "HT2", "LT2", "HT3", "LT3", "HT4", "LT4", "HT5", "LT5"], "dix rangs")
	check(Tiers.clean(null) == 9 and Tiers.clean("0") == 9 and Tiers.clean(NAN) == 9 and Tiers.clean(3.0) == 3 and Tiers.clean(-4) == 0 and Tiers.clean(50) == 9, "sans rang connu, LT5")
	var reds: Array[Color] = [Tiers.red(0.0), Tiers.red(0.5), Tiers.red(1.0)]
	check(reds[0].to_html(false) == "ff0000" and reds[2].to_html(false) == "7f0000" and reds[1].r < 0.76 and reds[1].r > 0.74, "le badge va du rouge ff0000 au 7f0000")
	await _open("ski")
	var hud: Hud = main.hud
	var other := _fake_player(main.player.global_position + Vector3(2, 0, -3))
	Net._names[99] = "Lila"
	Net.roster_changed.emit()
	check(other.tag.text() == "Lila LT5", "le rang suit le pseudo au-dessus de la tête : " + other.tag.text())
	Net._admins[99] = true
	Net._tiers[99] = 2
	Net.roster_changed.emit()
	check(other.tag.text() == "ADMIN Lila HT2" and other.tag.get_child_count() == 7, "le badge devant, lettre par lettre")
	var low := _state(other._goal)
	low[4] = true
	other._apply(other.peer, low)
	await _frames(2)
	check(not other.tag.visible, "accroupi, son pseudo est caché")
	low[4] = false
	other._apply(other.peer, low)
	await _frames(2)
	check(other.tag.visible, "debout, on le revoit")
	var spots := other.tag.get_children().map(func(label: Label3D) -> float: return label.offset.x)
	var sorted := spots.duplicate()
	sorted.sort()
	check(spots == sorted and spots[0] < 0.0, "les morceaux se suivent")
	# La tenue change en pleine partie.
	Net._looks[99] = Look.clean([1, 0, 1, 0, 0, 1, 1])
	Net.roster_changed.emit()
	check((other.shape() as Hero).look == Net.look(99) and other.shape().get_parent() == other, "sa nouvelle tenue se voit")
	var row: Array = hud.who.rows().filter(func(one: Array) -> bool: return one[0] == "Lila")[0] if Net.seen().has(99) else ["Lila", "", Color.WHITE, Net.is_admin(99), Net.tier(99)]
	check(row[3] == true and row[4] == 2, "la liste des joueurs le sait")
	hud.chat.clear()
	hud.chat.add_line("Lila", "salut", Color.WHITE, true, 2)
	check(hud.chat._log.get_parsed_text().strip_edges() == "ADMIN Lila HT2 : salut", "dans le chat aussi : " + hud.chat._log.get_parsed_text())
	hud.chat.add_line("", "message du jeu", Net.SYSTEM)
	check(hud.chat._log.get_parsed_text().strip_edges().ends_with("\nmessage du jeu"), "pas pour les messages du jeu")
	Net._names.erase(99)
	Net._admins.clear()
	Net._tiers.clear()
	Net._looks.erase(99)
	other.free()
	# Le classement.
	main._title()
	var order := hud._menu.get_children().filter(func(node: Control) -> bool: return node.visible and node is Button)
	check(order[-1] == hud._pod and order[-2] == hud._ranks and hud._ranks.text == "Classement", "en bas du menu principal, juste avant le retour au POD")
	var told: Array = [0]
	var count := func() -> void: told[0] += 1
	Fonts.title().changed.connect(count)
	Fonts.title()
	check(told[0] == 0, "demander une police ne la modifie pas")
	Fonts.title().changed.disconnect(count)
	var ranking := hud.ranking
	hud._ranks.pressed.emit()
	check(ranking.is_visible_in_tree() and hud._back.visible and not hud.at_home(), "il ouvre le classement")
	ranking.list = [{"id": "a", "name": "Lila", "tier": 9.0}, {"id": "b", "name": "Milo", "tier": 9.0}, {"id": "c", "name": "Craftor", "tier": 0.0, "admin": true}]
	ranking.fill()
	var on := func(tier: int) -> Array: return ranking.rows[tier].chips.get_children().filter(func(one: Node) -> bool: return not one.is_queued_for_deletion()).map(func(one: Ranking.Chip) -> String: return one.who.name)
	check(on.call(9) == ["Lila", "Milo"] and on.call(0) == ["Craftor"] and on.call(4).is_empty(), "chacun est à son étage")
	var chip: Ranking.Chip = ranking.rows[9].chips.get_child(0)
	check(not chip.held() and chip._get_drag_data(Vector2.ZERO) == null and not ranking.rows[0]._can_drop_data(Vector2.ZERO, {"ranked": "a"}), "un joueur ne peut déplacer personne")
	Account.admin = true
	ranking.fill()
	await _frames(1)
	# Un vrai glisser-déposer, à la souris. Sans serveur, le joueur revient à sa place.
	var address := Net.relay_url
	Net.relay_url = ""
	var moved: Array = []
	ranking.rows[2].dropped.connect(func(id: String, tier: int) -> void: moved.append([id, tier]))
	chip = ranking.rows[9].chips.get_child(0)
	var from := chip.get_global_rect().get_center()
	var to := ranking.rows[2].get_global_rect().get_center()
	await _drag(from, to)
	check(moved == [["a", 2]], "un admin glisse un joueur dans un autre rang %s" % [moved])
	check(on.call(2).is_empty() and on.call(9) == ["Lila", "Milo"], "refusé, il revient")
	Net.relay_url = address
	Account.admin = false
	main._title()


func _drag(from: Vector2, to: Vector2) -> void:
	var view := get_viewport()
	var scale := view.get_screen_transform()
	for i in 14:
		var at := from.lerp(to, clampf((i - 1) / 10.0, 0.0, 1.0))
		var event: InputEventMouse
		if i in [1, 13]:
			event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = i == 1
		else:
			event = InputEventMouseMotion.new()
			event.relative = scale.basis_xform(to - from) / 10.0
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if i in range(1, 13) else 0
		event.position = scale * at
		event.global_position = event.position
		view.push_input(event)
		await _frames(1)


## Mon personnage : on le tourne au vestiaire et au menu pause, où il se change.
func _test_hero() -> void:
	main._title()
	var hud: Hud = main.hud
	hud.show_wardrobe()
	await _frames(3)
	var facing: float = main.hero.rotation.y
	await _drag(Vector2(900, 400), Vector2(1100, 400))
	check(absf(angle_difference(facing, main.hero.rotation.y)) > 0.5, "glisser fait tourner le personnage au vestiaire")
	check(not hud.mirror.visible, "au menu principal, celui du décor suffit")
	await _open("ski")
	var player: Player = main.player
	main._pause()
	await _frames(3)
	var mirror := hud.mirror
	var box := mirror.get_global_rect()
	var screen := get_viewport().get_visible_rect().size
	check(mirror.is_visible_in_tree() and box.get_center().x > screen.x * 0.6 and absf(box.get_center().y - screen.y / 2.0) < screen.y * 0.06, "en pause, il est à droite, centré en hauteur")
	await _drag(box.get_center(), box.get_center() + Vector2(150, 0))
	check(absf(mirror.turn) > 0.5 and not hud.wardrobe.is_visible_in_tree(), "glisser le tourne")
	await _drag(box.get_center(), box.get_center())
	check(hud.wardrobe.is_visible_in_tree() and mirror.is_visible_in_tree(), "cliquer dessus ouvre le vestiaire")
	var look := Game.look.duplicate()
	Game.look[0] = 1 - Game.look[0]
	hud.wardrobe.look_changed.emit()
	check((player.figure as Hero).look[0] == Game.look[0] and Game.look[0] != look[0], "la nouvelle tenue se porte aussitôt en jeu")
	await _press(KEY_ESCAPE)
	check(hud._play.visible and mirror.visible, "Échap revient à la pause")
	hud.hide_menu()
	check(not mirror.visible, "en jeu, il n'est plus là")
	get_tree().paused = false
	Game.look.assign(look)
	# Le bouton plein écran : au téléphone, sur le site seulement.
	var was := [Game.on_web, Game.touch, Game.can_fullscreen]
	for one: Array in [[true, true, true, true], [false, true, true, false], [true, false, true, false], [true, true, false, false]]:
		Game.on_web = one[0]
		Game.touch = one[1]
		Game.can_fullscreen = one[2]
		check((hud._full in hud._home_buttons()) == one[3] and (hud._full in hud._pause_buttons()) == one[3], "plein écran : site %s, tactile %s, possible %s" % one.slice(0, 3))
	Game.on_web = was[0]
	Game.touch = was[1]
	Game.can_fullscreen = was[2]


## La planète est dans tous les ciels du dehors, derrière tout le reste.
func _test_planet() -> void:
	main._title()
	check(get_tree().get_nodes_in_group("planets").size() == 1, "elle est au menu")
	for phase: String in ["ski", "night", "descent"]:
		await _open(phase)
		var all := get_tree().get_nodes_in_group("planets").filter(func(one: Node) -> bool: return not one.is_queued_for_deletion())
		check(all.size() == 1, "une planète : " + phase)
		var planet: Planet = all[0]
		check(planet.position.length() < get_viewport().get_camera_3d().far and planet.position.y > 0.0, "visible, au-dessus de l'horizon")
		check((planet.material_override as ShaderMaterial).render_priority < Ink.PRIORITY, "dessinée avant l'encrage et les nuages")
	var steel := (load("res://assets/planete.png") as Texture2D).get_image()
	if steel.is_compressed():
		steel.decompress()
	var gap := 0.0
	for y in range(8, steel.get_height(), 16):
		gap = maxf(gap, absf(steel.get_pixel(0, y).r - steel.get_pixel(steel.get_width() - 1, y).r))
	check(gap < 0.35, "le motif se referme sans couture (%.2f)" % gap)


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
	var lever := hud._public as GlowButton
	check(lever != null and lever.kind == GlowButton.Kind.SWITCH, "l'interrupteur a le style des boutons")
	await _frames(2)
	lever.button_pressed = true
	check(lever._shake == 1.0 and hud.wants_public(), "il tremble quand on l'active")
	await _frames(40)
	check(lever._shake == 0.0 and lever._base == Vector2.ZERO and lever._on == 1.0, "puis s'arrête, le curseur à droite")
	lever.button_pressed = false
	check(lever._shake == 1.0, "il tremble aussi quand on le désactive")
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
	hud._panel._wait_for("zoom")
	await _press(KEY_ESCAPE)
	check(hud._panel.visible and hud._panel.waiting.is_empty(), "pendant le choix d'une touche, Échap annule seulement")
	await _open("ski")
	hud.hide_menu()
	await _press(KEY_ESCAPE)
	check(hud.menu_open() and get_tree().paused, "un seul Échap met en pause")
	Net.online = true
	Net.room = "123456"
	await _press(KEY_ESCAPE)
	await _press(KEY_ESCAPE)
	var words := " ".join(hud._menu.find_children("*", "Label", true, false).filter(func(label: Label) -> bool: return label.is_visible_in_tree()).map(func(label: Label) -> String: return label.text))
	check(hud.menu_open() and words.strip_edges().is_empty(), "ni « PAUSE », ni explication, ni code dans le menu pause (%s)" % words)
	Net.online = false
	Net.room = ""
	get_tree().paused = true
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
	check(Game.items.size() == IN_CHALET and loot.carried(1).size() == IN_CHALET, "tout est porté")
	var here := Maze.world(Vector2i(Maze.SHIFT + 12, 4))
	player.place(Transform3D(Basis.IDENTITY, here + Vector3.UP * 0.05))
	await _frames(5)
	level.death(1, Vector3.UP)
	check(Game.items.size() == IN_CHALET and loot.carried(1).size() == IN_CHALET, "à la mort, on garde tout")
	await _frames(20)
	check(Game.items.size() == IN_CHALET and player.mode == Player.Mode.WALK, "réveillé à l'entrée, avec ses objets")
	# Posés autour d'un endroit, on les reprend en passant à côté.
	var lay := func(at: Vector3) -> void:
		for i in loot.things.size():
			loot._lay(i, at + Vector3(cos(i) * 0.45, 0.16, sin(i) * 0.45), 1)
	lay.call(here)
	player.place(Transform3D(Basis.IDENTITY, here + Vector3(0, 0.05, 0.6)))
	check(await _until(func() -> bool: return Game.items.size() == IN_CHALET, 60), "passer à côté les récupère")
	check(loot.things.size() == IN_CHALET, "aucun objet dupliqué")
	lay.call(here + Vector3(0, 0, -2.0 * Maze.CELL))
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
	var tinted := func(figure: Figure) -> bool: return figure.pieces()[0].material_overlay != null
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
	# Mort, passer en créatif relève aussitôt, là où l'on est tombé.
	Net.online = true
	Game.fast = false
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), here))
	level.death(1, Vector3.ZERO)
	await _frames(3)
	check(player.mode == Player.Mode.DEAD, "mort")
	main._on_effect("gm", [1, true])
	check(player.mode == Player.Mode.WALK and level.downed.is_empty() and Game.health == Game.MAX_HEALTH and Vector2(player.global_position.x - here.x, player.global_position.z - here.z).length() < 1.0, "le mode créatif réanime sur place")
	main._on_effect("gm", [1, false])
	Net.online = false
	Game.fast = true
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
	var left: Corpse = level.downed[99]
	check(not left.cut, "à terre, son corps est entier")
	level._down_for[99] = level.RESPAWN - 0.1
	await _frames(20)
	check(level.downed.is_empty() and Game.chances == 1, "la dernière chance ne se dépense pas seule, mais il revient")
	check(left.cut and left.figure.lower() != null and not left.waiting() and level.corpses.has(left.id), "son corps reste là, coupé en deux, avec l'os")
	await _frames(60)
	check(left.torso().global_position.distance_to(left.figure.lower().global_position) > 0.3, "les deux moitiés se séparent (%.2f m)" % left.torso().global_position.distance_to(left.figure.lower().global_position))
	other.mode = Player.Mode.WALK
	level.death(99, Vector3.ZERO)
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
	await _until(func() -> bool: return corpse.torso().global_position.x > body.x + 0.4, 150)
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
	Net.chat_received.connect(func(author: String, text: String, _color: Color, _admin: bool, _tier: int) -> void: lines.append(author + "|" + text))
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
	# Chat de proximité.
	var close_lines: Array[String] = []
	Net.near_received.connect(func(author: String, text: String, _color: Color, _admin: bool, _tier: int) -> void: close_lines.append(author + "|" + text))
	await _press(KEY_Y)
	check(chat.opened and chat.near and chat.entry.placeholder_text.contains("proches"), "Y ouvre le chat de proximité")
	lines.clear()
	Net._chat_times.clear()
	chat.entry.text_submitted.emit("psst")
	check(close_lines == ["Joueur 1|psst"] and lines == ["|Personne n'est assez près pour te lire."], "personne à portée : on nous le dit %s" % [lines])
	var by := _fake_player(main.player.global_position + Vector3(6, 0, 0))
	Net._names[99] = "Lila"
	check(is_equal_approx(Net.distance_to(99), 6.0) or absf(Net.distance_to(99) - 6.0) < 0.5, "la distance d'un autre joueur est connue")
	by.global_position = main.player.global_position + Vector3(Net.NEAR + 5.0, 0, 0)
	check(Net.distance_to(99) > Net.NEAR and Net.distance_to(98) == INF, "trop loin, ou inconnu : hors de portée")
	by.free()
	await _press(KEY_T)
	check(not chat.near, "T revient au chat de tous")
	await _press(KEY_ESCAPE)
	lines.clear()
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


## Les trois modes de détails changent l'image, jamais le jeu.
func _test_details() -> void:
	check(Game.quality == Quality.Mode.MEDIUM and not Game.low_quality, "Moyen par défaut")
	await _open("ski")
	var level: Node = main.level
	var ink: Node3D = level.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node is Ink)[0]
	var shafts: SunShafts = level.hours.clouds.shafts
	var sun: DirectionalLight3D = get_tree().get_nodes_in_group(Quality.SUN)[-1]
	var people: int = level._crowd.size()
	check(ink.visible and shafts.visible and sun.shadow_enabled and get_window().scaling_3d_scale == 1.0, "Moyen : encrage, rayons et ombres")
	Game.quality = Quality.Mode.LOW
	check(Game.low_quality and not ink.visible and not shafts.visible and not sun.shadow_enabled, "Minimum : ils disparaissent aussitôt")
	check(shafts._view.render_target_update_mode == SubViewport.UPDATE_DISABLED and get_window().scaling_3d_scale < 1.0, "Minimum : l'image est plus petite")
	check(not LowPoly._lit.code.contains(LowPoly.PENCIL), "Minimum : sans crayon")
	check(level._crowd.size() == people and level._crowd.all(func(one: Dictionary) -> bool: return one.node.visible), "les gens sont toujours là")
	await _open("chalet")
	level = main.level
	check(level.santa.visible and level.loot.things.size() > 0, "ennemi et objets aussi")
	check(level.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node is Ink and node.visible).is_empty(), "l'étape suivante garde le mode")
	var lamps := get_tree().get_nodes_in_group(Quality.LAMP)
	check(lamps.size() > 3 and not lamps[0].shadow_enabled, "les lampes n'y font pas d'ombre")
	Game.quality = Quality.Mode.ULTRA
	check(not Game.low_quality and lamps.all(func(lamp: OmniLight3D) -> bool: return lamp.shadow_enabled), "Ultra : toutes les lampes font des ombres")
	check(get_window().msaa_3d == Viewport.MSAA_4X and get_window().scaling_3d_scale > 1.0, "Ultra : des traits lisses")
	check(LowPoly._lit.code == LowPoly.LIT, "Ultra : le crayon revient")
	Game.quality = Quality.Mode.MEDIUM
	check(not lamps[0].shadow_enabled and get_window().scaling_3d_scale == 1.0, "Moyen : comme au départ")
	main._title()
	main.hud._controls.pressed.emit()
	var panel: ControlsPanel = main.hud._panel
	check(panel._details.text.ends_with("Moyen") and not panel._again.visible, "le réglage est dans les contrôles")
	panel._details.pressed.emit()
	check(Game.quality == Quality.Mode.ULTRA and panel._details.text.ends_with("Ultra"), "un clic passe au mode suivant")
	panel._details.pressed.emit()
	check(Game.quality == Quality.Mode.LOW, "puis revient au premier")
	Game.quality = Quality.Mode.MEDIUM
	main._title()


## Les menus trop longs défilent, le micro se coupe, la souris revient sans clic.
func _test_menus() -> void:
	main._title()
	var hud: Hud = main.hud
	await _frames(3)
	check(hud._sheet.mouse_filter == Control.MOUSE_FILTER_IGNORE and hud._sheet.get_v_scroll_bar().max_value <= hud._sheet.size.y, "un menu qui tient à l'écran ne défile pas")
	var size := get_window().size
	get_window().content_scale_size = Vector2i(1280, 420) # Un petit écran.
	get_window().size = Vector2i(1280, 420)
	hud._controls.pressed.emit()
	await _frames(4)
	var before: float = hud._menu.global_position.y
	check(hud._menu.size.y > hud._sheet.size.y and before >= 8.0, "Contrôles est plus haut que l'écran, et commence en haut")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.factor = 1.0
	wheel.position = hud._panel._sliders.values()[0].global_position + Vector2(20, 5)
	wheel.global_position = wheel.position
	var sound: float = hud._panel._sliders.values()[0].value
	hud.get_viewport().push_input(wheel, true)
	await _frames(3)
	check(hud._menu.global_position.y < before, "la molette le fait défiler")
	check(hud._panel._sliders.values()[0].value == sound, "sans toucher à la réglette sous la souris")
	hud._sheet.scroll_vertical = 99999
	await _frames(3)
	check(hud._back.get_global_rect().end.y <= hud._sheet.size.y, "on atteint le bouton Retour")
	check(hud._panel._mic.mouse_filter == Control.MOUSE_FILTER_PASS, "un doigt posé sur un bouton fait aussi défiler")
	hud.go_back()
	await _frames(3)
	check(hud._sheet.scroll_vertical == 0, "l'écran suivant commence en haut")
	get_window().content_scale_size = Vector2i(1280, 720)
	get_window().size = size
	# Le micro.
	await _open("ski")
	hud = main.hud
	var key: Key = Controls.keys.mute[0]
	Game.mic = Voice.Mode.HOLD # Ouvert, il chercherait un micro, et il n'y en a pas ici.
	check(not Game.muted and Controls._defaults(true).mute == [KEY_K] and Controls._defaults(false).mute == [KEY_K] and Controls.DEFAULTS.talk.is_empty(), "K coupe le micro sur tous les claviers, et aucune touche pour parler")
	Net.online = true
	Net.playing = true
	check(Net.voice._may_talk(), "le micro peut s'ouvrir")
	await _press(key)
	check(Game.muted and not Net.voice._may_talk(), "la touche le coupe")
	await _frames(2)
	check(hud._voices.cut, "et l'écran le montre")
	main._pause()
	await _frames(3)
	check(hud._mute.is_visible_in_tree() and hud._mute.button_pressed, "l'interrupteur est dans la pause, déjà activé")
	check(hud._mute.get_global_rect().end.y <= hud._play.global_position.y, "au-dessus de Reprendre")
	Account.admin = true
	await _frames(2)
	check(hud._vanish.visible and hud._vanish.get_global_rect().end.y <= hud._mute.global_position.y, "et sous Vanish")
	Account.admin = false
	hud._mute.button_pressed = false
	check(not Game.muted and Net.voice._may_talk() == not get_tree().paused, "un clic le rétablit")
	await _press(key)
	check(Game.muted, "la touche marche aussi dans la pause")
	hud._mute.button_pressed = false
	Game.mic = Voice.Mode.OFF
	await _frames(2)
	check(hud._mute.button_pressed, "un micro réglé sur coupé est muet")
	hud._mute.button_pressed = false
	check(Game.mic == Voice.Mode.OPEN, "le rétablir le remet sur « ouvert dès que je parle »")
	hud._controls.pressed.emit()
	check(not hud._mute.is_visible_in_tree(), "les autres écrans ne l'ont pas")
	hud.go_back()
	main._on_play()
	hud.chat.open("")
	await _press(key)
	check(not Game.muted, "écrire un K dans le chat ne coupe rien")
	hud.chat.close()
	Net.online = false
	Net.playing = false
	# La souris, dans un navigateur qui ne l'a pas encore rendue.
	Game.on_web = true
	hud.escaped_at = -9999
	main._hold_mouse(false)
	check(Game.mouse_free and Game.aiming(), "reprise refusée : la souris tourne quand même la vue")
	var player: Player = main.player
	player._stepped = Time.get_ticks_msec()
	var facing := player.rotation.y
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(60, 0)
	player._unhandled_input(motion)
	check(player.rotation.y != facing, "sans avoir cliqué")
	main._grab_at = 0
	main._hold_mouse(false)
	check(main._grab_at > Time.get_ticks_msec(), "et le jeu la redemande")
	hud.escaped_at = Time.get_ticks_msec()
	main._grab_at = 0
	main._hold_mouse(false)
	check(main._grab_at == 0, "mais pas pendant l'appui sur Échap")
	main._pause()
	main._hold_mouse(false)
	check(not Game.mouse_free, "dans un menu, elle redevient un curseur")
	Game.on_web = false
	hud._deaf_until = 0
	main._on_play()


## Une voix de synthèse : des voyelles qui montent et descendent. part : de 0 à 1.
func _hum(seconds: float, rate: float, part: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in int(seconds * rate):
		var t := i / rate
		var value := 0.6 * sin(TAU * 160.0 * t) + 0.3 * sin(TAU * 480.0 * t) + 0.1 * sin(TAU * 1300.0 * t)
		out.append(Vector2.ONE * value * part * (0.7 + 0.3 * sin(TAU * 3.0 * t)))
	return out


## Fait parler ce joueur sans ouvrir de micro, tenu à cet endroit : la pente l'emporterait.
func _say(packets: int, at: Transform3D) -> void:
	var voice: Voice = Net.voice
	for i in packets:
		main.player.place(at)
		voice._wanted = true
		voice.take(_hum(0.06, 16000.0, 0.5), 16000.0)
		await get_tree().create_timer(0.06).timeout


## Voix de proximité. Aucun micro n'est ouvert : on donne les échantillons soi-même.
func _test_voice() -> void:
	var voice: Voice = Net.voice
	# Compression.
	var clean := PackedFloat32Array()
	for pair in _hum(0.06 * 3, Voice.RATE, 0.5):
		clean.append(pair.x)
	var state := [0, 0]
	var error := 0.0
	var power := 0.0
	for k in 3:
		var piece := clean.slice(k * Voice.FRAME, (k + 1) * Voice.FRAME)
		var data := Voice.encode(piece, state)
		check(data.size() == Voice.PACKET, "un paquet fait %d octets" % data.size())
		var back := Voice.decode(data) # Chacun se lit seul, même si le précédent s'est perdu.
		for i in Voice.FRAME:
			if k > 0: # Le tout premier s'adapte encore.
				error += (back[i].x - piece[i]) ** 2
				power += piece[i] ** 2
	check(error < power / 100.0, "la voix reste nette (bruit : %.2f %%)" % (100.0 * error / power))
	# Ce paquet vient de la page web, où il se lit en 960 valeurs de même somme.
	var sum := 0
	for pair in Voice.decode(Marshalls.base64_to_raw("uzE+AK8iEYCZmgkxRTMjkM3Mu6sJECGA683Lu5oQQkMiAKq8mkBFRSMjAoiqmiBFRCMCqdy8upoIIRGo3rytmwoQMyQCqMusiVJFNEMhgJiZCUJUMzOBys27q4kgIoHrzcy6mgkhQxKAysurGEVFMzMSiJqKIEY1MxOQvL6rmggiIqjezKyrmgAyIwK5zquLQFQ0JBMBiZoIUjU1MhGpvL2qiSEyAtrOzKurCRAjIqD7y7oJUkQkMxGAmZkwVUQzIwC6vayKGDIjke3My7uaCCEiAcrNy5oYY0MkIgGJmghSRUMzEoi7vaoJMTQiud+8vKuKECESqOzLu4owRTQkEYCZmSBVNEQSAZirrJkgQzMB6828u6uIESKB282sq4gyNjQiAZiqCWJFUzISganLmggyRRKQ6728q4oIEgKozrysmhhSQzMSiKqaKFZENCISiLqrijFGIwPI3Lysm4kBEoDavb26mSE0NSIBqbqKUkZEIyOBmKuqKHNDMoHazKy7mQgREbjdzLuriDI1JAKQuqsZZURDMxKAqaqJQkVDEpDry6yqiQESgNrNy7uaADM1IoG5vKoxVzQ0IwKYqZogZEMzArjNvKyZCBERqN28zJqJECMkEajLu4ljRTQzIwCZqglTRQ==")):
		sum = (sum * 31 + roundi(pair.x * 32767.0) + 40000) % 1000003
	check(sum == 451405, "un paquet du navigateur se lit pareil sur PC et téléphone")
	check(Voice.decode(PackedByteArray([1, 2, 3])).is_empty(), "un paquet abîmé est ignoré")
	check(Voice.loudness(1.0) == 1.0 and Voice.loudness(Voice.REACH) == 0.0 and Voice.loudness(8.0) > Voice.loudness(15.0) and Voice.loudness(15.0) > 0.05, "plus on est loin, moins on entend")
	# Parler.
	await _open("chalet")
	main.level.santa.active = false
	var player: Player = main.player
	Game.mic = Voice.Mode.HOLD
	voice.sent = 0
	voice._wanted = false
	voice.take(_hum(0.3, 48000.0, 0.5), 48000.0)
	check(voice.sent == 0 and not voice.talking, "sans appuyer, rien ne part")
	for rate: float in [48000.0, 44100.0, 16000.0]:
		voice.sent = 0
		voice._samples.clear()
		voice._raw.clear()
		voice._at = 0.0
		voice._wanted = true
		for i in 10:
			voice.take(_hum(0.06, rate, 0.5), rate)
		check(voice.sent in [9, 10] and voice.talking, "micro à %d Hz : dix paquets en 0,6 s (%d)" % [rate, voice.sent])
	Game.mic = Voice.Mode.OPEN
	voice.talking = false
	voice._left = 0.0
	voice.sent = 0
	voice.take(_hum(0.3, 16000.0, 0.004), 16000.0)
	check(voice.sent == 0, "micro ouvert : le silence ne part pas")
	voice.take(_hum(0.3, 16000.0, 0.4), 16000.0)
	check(voice.sent > 0, "mais la voix, si")
	voice._wanted = false
	await _frames(2)
	check(not voice.talking, "seul dans sa partie, on ne parle à personne")
	# Écouter.
	var packet := Voice.encode(clean.slice(Voice.FRAME, 2 * Voice.FRAME), [0, 30])
	var other := _fake_player(player.global_position + Vector3(4, 0, 0))
	Net._names[99] = "Lila"
	other.set_physics_process(false)
	other.set_process(false)
	other.global_position = player.global_position + Vector3(4, 0, 0)
	voice.hear(99, packet)
	var bar: VoiceBar = main.hud._voices
	check(voice.speaking() == [99] and bar.names == ["Lila"], "de près, on l'entend et son nom s'affiche %s" % [bar.names])
	var near_volume: float = voice._speakers[99].mouth.volume_linear
	other.global_position = player.global_position + Vector3(15, 0, 0)
	voice.hear(99, packet)
	check(voice._speakers[99].mouth.volume_linear < near_volume * 0.5, "de plus loin, moins fort")
	check(await _until(func() -> bool: return bar.names.is_empty(), 90), "son nom s'efface quand il se tait")
	other.global_position = player.global_position + Vector3(Voice.REACH + 2.0, 0, 0)
	voice.hear(99, packet)
	check(voice.speaking().is_empty(), "trop loin, on n'entend rien")
	other.global_position = player.global_position + Vector3(4, 0, 0)
	Game.voices = 0.0
	voice.hear(99, packet)
	check(voice.speaking().is_empty(), "volume des voix à zéro : rien non plus")
	Game.voices = 1.0
	voice._forget(99)
	check(voice._speakers.is_empty(), "un joueur parti est oublié")
	other.free()
	# Android demande la permission : une seule question, et le micro reste ouvert dès qu'on parle.
	Game.mic = Voice.Mode.OPEN
	voice._asking = true
	voice._allowed("android.permission.RECORD_AUDIO", true)
	check(not voice._asking and Game.mic == Voice.Mode.OPEN, "permission accordée : le micro peut s'ouvrir")
	voice._asking = true
	voice._allowed("android.permission.RECORD_AUDIO", false)
	check(not voice._asking and Game.mic == Voice.Mode.OFF, "refusée : il est coupé, et la question ne revient pas")
	# Réglage.
	main._title()
	main.hud._controls.pressed.emit()
	Game.mic = Voice.Mode.HOLD
	main.hud._panel._wait_for("")
	check(main.hud._panel._mic.text.contains("maintenir"), "le micro peut attendre qu'on appuie")
	check(main.hud._panel._mic.text.contains("choisis sa touche"), "et le menu dit qu'il faut choisir la touche")
	main.hud._panel._mic.pressed.emit()
	main.hud._panel._mic.pressed.emit()
	check(Game.mic == Voice.Mode.OFF and main.hud._panel._mic.text.contains("coupé"), "et il peut être coupé")
	Net.online = true
	Net.playing = true
	check(not voice._may_talk(), "coupé, il ne s'ouvre jamais")
	Net.online = false
	Net.playing = false
	Game.mic = Voice.Mode.HOLD
	main._title()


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
	check(absf(top[0] - ground - 1.25) < 0.06 and player.is_on_floor(), "Espace fait sauter (%.2f m)" % (top[0] - ground))
	await _double_jump()
	check(not player.flying, "en survie, un double saut ne fait pas voler")
	await _type("/gm 1")
	check(not Net.is_creative(1), "/gm est réservée aux admins")
	bar.open()
	_click(bar.creative_button().get_center(), true)
	check(not bar.catalog_open() and bar.pouch_open(), "en survie, pas de page créative, mais le sac de conversion")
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
	check(bar.catalog_open(), "la page créative montre tous les objets")
	for down: bool in [true, false]:
		_click(bar.catalog_box(3).get_center(), down)
	check(bar.held() == Game.ITEMS[3] and Game.slots.slice(0, Game.BAG_SIZE).all(func(item: String) -> bool: return item.is_empty()), "cliquer un objet le met au bout de la souris, pas dans la barre")
	for down: bool in [true, false]:
		_click(bar.cell(4).get_center(), down)
	check(bar.held().is_empty() and Game.slots[4] == Game.ITEMS[3] and level.loot.held(1, Game.ITEMS[3]) >= 0, "un second clic le pose dans la case choisie")
	_click(bar.cell(4).get_center(), true, true)
	_click(bar.cell(4).get_center(), false)
	check(Game.items.is_empty() and level.loot.held(1, Game.ITEMS[3]) < 0, "Maj + clic, page créative ouverte : supprimé")
	# Comme dans son sac : Maj + clic l'envoie dans la barre, une touche de case l'y met.
	var spot := bar.catalog_box(3).get_center()
	for down: bool in [true, false]:
		_click(spot, down, true)
	check(Game.slots[0] == Game.ITEMS[3] and bar.held().is_empty() and level.loot.held(1, Game.ITEMS[3]) >= 0, "Maj + clic sur un objet créatif l'envoie dans la barre")
	bar.send_to(0, bar.catalog_box(1).get_center())
	bar.send_to(6, spot)
	check(Game.slots[0] == Game.ITEMS[1] and Game.slots[6] == Game.ITEMS[3] and Game.items.size() == 2 and level.loot.held(1, Game.ITEMS[1]) >= 0, "une touche de case remplace ce qu'elle contient par l'objet visé")
	for slot: int in [0, 6]:
		_click(bar.cell(slot).get_center(), true, true)
		_click(bar.cell(slot).get_center(), false)
	for i in 27:
		for down: bool in [true, false]:
			_click(bar.catalog_box(i).get_center(), down)
		Game.pour(Game.CURSOR, i)
	check(Game.items == Game.ITEMS.slice(0, 27), "tous se prennent %s" % [Game.items])
	check(bar.catalog_box(Game.ITEMS.size() - 1).end.y < bar.size.y, "le dernier tient à l'écran")
	check(range(Game.ITEMS.size()).all(func(i: int) -> bool: return not bar.catalog_box(i).intersects(bar.creative_button())), "aucun objet ne recouvre le bouton du sac")
	bar.close()
	check(not level.loot.things.slice(0, 5).any(func(thing: Dictionary) -> bool: return thing.item == Game.CAPE), "la cape n'est pas posée sur la carte")
	check(level.loot.things.slice(0, 5).all(func(thing: Dictionary) -> bool: return thing.holder in [Loot.LYING, Loot.HIDDEN]), "ceux du chalet restent à leur place")
	check(Game.slots.size() == 42 and Game.BAG_SIZE == 36, "neuf cases, vingt-sept de sac, l'armure, la seconde main et la souris")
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
	check(player.outer.current and player.figure.visible and player.figure.pieces()[0].material_override == Figure.mist() and is_equal_approx(Figure.mist().albedo_color.a, 0.5), "on se voit encore, à moitié transparent")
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
	check(Game.slots[Game.OFFHAND] == Game.PORTALS and player.holding() == Game.PORTALS, "le pistolet passe dans la seconde main, et sert encore")
	await _frames(2)
	check(player._hands[1] != null and player._hands[1].visible and player._hands[1].position.x < 0.0, "on le voit à gauche")
	await _press(KEY_Z)
	check(Game.slots[Game.OFFHAND].is_empty() and player.holding() == Game.PORTALS, "et revient à droite")
	bar.select(0)
	player.target = null
	player._unhandled_input(use)
	Game.equip(Game.slots.find(Game.CAPE))
	await _frames(2)
	var other := _fake_player(player.global_position + Vector3(1, 0, 0))
	await _frames(2)
	check(other.visible, "un autre joueur se voit")
	other._apply(99, _state(other._goal, Player.Mode.WALK, 1))
	await _frames(2)
	check(not other.visible and not other.can_fall() and not level.santa.touches(other), "invisible, il disparaît, avec sa lampe et son nom")
	other._apply(99, _state(other._goal, Player.Mode.WALK, 15 << 1))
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
	check(level.remaining.size() == 5 and Game.items.has("Clé du grenier") and Game.items.has("Pied-de-biche") and not Game.items.has("Clé du garage"), "les objets reçus ouvrent la sortie")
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
	# Revenu au départ, son ancien corps ne brille plus ; le nouveau, si.
	level.death(99, Vector3.ZERO)
	await _frames(30)
	var old_body: Corpse = level.downed[99]
	level._respawn(99, 3)
	other.mode = Player.Mode.WALK
	level.death(99, Vector3.ZERO)
	await _frames(30)
	var lit := func(corpse: Corpse) -> bool: return corpse.figure._shell.any(func(shell: Node3D) -> bool: return shell.visible)
	check(level.downed[99] != old_body and lit.call(level.downed[99]) and not lit.call(old_body), "seul le corps actuel d'un joueur brille à travers les murs")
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
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(11, 6)) + Vector3.UP * 0.05))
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
	check(level.portals.all[1][0].global_position.distance_to(Vector3.ZERO) > 1.0, "refusé en survie sans le pistolet")


## Poser, monter, conduire, descendre, ranger : chacun des dix véhicules.
## Le joueur se sert des animations de son modèle, chez lui et chez les autres.
func _test_moves() -> void:
	await _open("chalet")
	var player: Player = main.player
	var other := _fake_player(player.global_position + Vector3(0, 0, -2.0))
	var hero := func() -> Hero: return other._figure as Hero
	var spot := other.global_position
	# state : ce que l'autre joueur envoie, pendant assez d'images pour qu'on le voie bouger.
	var act := func(speed: float, crouching: bool, bits: int) -> void:
		for i in 14:
			spot += Vector3(speed / 20.0, 0, 0)
			var state := _state(spot, Player.Mode.WALK, bits)
			state[4] = crouching
			state[5] = speed
			other._apply(99, state)
			await _frames(3)
	await act.call(0.0, false, 0)
	check(hero.call()._clip == "attente", "immobile, il attend : " + hero.call()._clip)
	var foot := func() -> Quaternion: return hero.call()._bones.get_bone_pose_rotation(hero.call()._bones.find_bone("Cuisse.L"))
	await act.call(Stride.WALK_SPEED, false, 0)
	check(hero.call()._clip == "marche", "quand il marche, l'animation de marche : " + hero.call()._clip)
	var before: Quaternion = foot.call()
	await _frames(8)
	check(before.angle_to(foot.call()) > 0.05, "ses jambes bougent")
	await act.call(Stride.RUN_SPEED, false, 0)
	check(hero.call()._clip == "course", "quand il court, celle de course : " + hero.call()._clip)
	await act.call(0.0, true, 0)
	check(hero.call()._clip == "accroupi", "accroupi, il se baisse : " + hero.call()._clip)
	hero.call().hop()
	await _frames(2)
	check(hero.call()._clip.begins_with("saut"), "il saute")
	var free := Figure.dressed(Look.DEFAULT) as Hero
	main.level.add_child(free)
	free.global_position = spot + Vector3(0, 0, 0.8)
	free.tumble(Dash.ROLL, 0.4)
	await _frames(2)
	check(free._clip == "roulade", "il roule")
	free.lie(0.05, true, true)
	await _frames(2)
	check(free._clip == "glissade", "il glisse")
	free.greet(true, 0.05)
	await _frames(2)
	check(free._clip == "coucou", "il salue")
	free.queue_free()
	# Rien n'est ajouté au modèle : seulement ses morceaux, chacun pour un accessoire.
	var names: Array = hero.call()._skins.map(func(part: Node) -> String: return str(part.name))
	names.sort()
	check(names == ["Bonnet", "Bottes", "Brindille", "Buste", "Capuche", "Corps", "Doudoune", "Gants", "Lunettes", "Machoire", "Mains", "Moufles", "Pieds", "Sweat", "Verres"], "son modèle, et rien d'autre : %s" % [names])
	var body: MeshInstance3D = hero.call()._skins.filter(func(part: Node) -> bool: return part.name == &"Corps")[0]
	check((body.get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("cloth") == load(Hero.SKINS[0]), "le skin normal")
	Net._looks[99] = Look.clean([1, 0, 1, 1, 0, 0, 1])
	Net.roster_changed.emit()
	await _frames(2)
	body = hero.call()._skins.filter(func(part: Node) -> bool: return part.name == &"Corps")[0]
	check((body.get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("cloth") == load(Hero.SKINS[1]), "le skin en jean")
	var hat: Node3D = hero.call()._skins.filter(func(part: Node) -> bool: return part.name == &"Bonnet")[0]
	check(not hat.visible, "sans bonnet")
	Net._looks.erase(99)
	other.queue_free()
	# Moi aussi, vu de derrière.
	Game.view = 1
	Input.action_press("forward")
	await _frames(20)
	check((player.figure as Hero)._clip == "marche", "je marche : " + (player.figure as Hero)._clip)
	Input.action_press("run")
	await _frames(20)
	check((player.figure as Hero)._clip == "course", "je cours : " + (player.figure as Hero)._clip)
	_release()
	Game.view = 0


## Les cinq voitures : deux places, des roues qui roulent et pivotent, les mains au volant.
func _test_cars() -> void:
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	var garage: Vehicles = level.vehicles
	Net.creative[1] = true
	player.set_mode(Player.Mode.WALK)
	var other := _fake_player(level.ground(Vector3(30, 0, -300)))
	for kind: String in CarBody.FILES:
		if kind not in Game.VEHICLES: # Celle du garage et celle de la police ne se conduisent pas.
			continue
		_clear_people(level)
		var at: Vector3 = level.ground(Vector3(0.3, 0, -300)) + Vector3.UP * 0.1
		player.place(Transform3D(Basis.IDENTITY, at + Vector3(-2.6, 0, 0)))
		Net.event("parked", [900, Game.VEHICLES.find(kind), at, 0.0])
		await _frames(5)
		var v: Vehicle = garage.all[900]
		var car := v._car
		var wheels: Array[Node3D] = []
		for name: String in ["Roue_AV_G", "Roue_AV_D", "Roue_AR_G", "Roue_AR_D"]:
			wheels.append(car.find_child(name + "*", true, false))
		var yaw := func(wheel: Node3D) -> float: return -atan2(wheel.basis.x.z, wheel.basis.x.x)
		check(wheels.all(func(wheel: Node3D) -> bool: return is_zero_approx(yaw.call(wheel))), "%s : à l'arrêt, les roues sont droites" % kind)
		Net.request("ride", [900])
		await _frames(3)
		check(player.vehicle == v and v.riders == [1, 0], "%s : on s'assoit au volant" % kind)
		other._goal = v.global_position + Vector3(2.4, 0, 0)
		other.global_position = other._goal
		garage.request(99, "ride", [900])
		check(v.riders == [1, 99], "%s : un deuxième joueur monte à côté" % kind)
		check(not v.riders.has(0) and v.handle.prompt.begins_with("Complet"), "%s : deux places, pas une de plus" % kind)
		var spun := wheels[2].basis
		var hoop: Basis = car._hoop.basis
		Input.action_press("forward")
		await _frames(40)
		var rolled := wheels[2].basis
		Input.action_press("right")
		await _frames(30)
		check(not rolled.is_equal_approx(spun), "%s : les roues roulent" % kind)
		check(yaw.call(wheels[0]) < -0.3 and yaw.call(wheels[1]) < -0.3 and is_zero_approx(yaw.call(wheels[2])) and is_zero_approx(yaw.call(wheels[3])), "%s : celles de devant pivotent à droite, pas celles de derrière (%s)" % [kind, wheels.map(yaw)])
		check(car._hoop.basis.y.is_equal_approx(hoop.y) and hoop.x.angle_to(car._hoop.basis.x) > 1.2, "%s : en même temps que le volant" % kind)
		var hero := player.figure as Hero
		var gap := 0.0
		for i in 2:
			var hand := hero._shins[2 + i].global_transform * (Vector3.DOWN * Hero.PALM * hero._stretch[i])
			gap = maxf(gap, hand.distance_to(car.to_global(car.rim(-1.0 if i == 0 else 1.0))))
		check(gap < 0.08, "%s : ses mains tiennent le volant (%.2f m)" % [kind, gap])
		player._close = true
		await _frames(3)
		check(player.camera.current and hero.visible and car._inside[0].visible and v.to_local(player.camera.global_position).y < v.spec.size.y - 0.1, "%s : vue du siège, sous le toit" % kind)
		check(hero._bones.get_bone_pose_scale(hero._ids[Figure.HEAD]).x < 0.01, "%s : sans voir sa propre tête" % kind)
		player._close = false
		_release()
		player.get_off()
		await _frames(3)
		check(hero.scale.is_equal_approx(Vector3.ONE) and hero._bones.get_bone_pose_scale(hero._ids[Figure.HEAD]).x > 0.99 and not car._inside[0].visible, "%s : descendu, il retrouve sa taille" % kind)
		# Un autre conduit : je vois ses roues tourner.
		garage._drop(99)
		v.set_rider(0, 99)
		garage._on_state(99, [0, 0, 0, 0, 0, 0, 0, 0, [900, v.global_position + Vector3.FORWARD, Vector3.ZERO, 8.0, Vector2(-1, 0)]])
		check(await _until(func() -> bool: return yaw.call(wheels[0]) > 0.3, 120), "%s : on voit les roues d'un autre conducteur pivoter" % kind)
		Net.event("scrapped", [900])
		await _frames(3)
	other.queue_free()


func _test_vehicles() -> void:
	check(Game.VEHICLES.size() == 21 and "Voiture" not in Game.ITEMS and Game.VEHICLES.all(func(kind: String) -> bool: return Vehicle.KINDS.has(kind) and Game.ITEMS.has(kind)), "vingt et un véhicules, tous dans la page créative")
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	var garage: Vehicles = level.vehicles
	Net.creative[1] = true
	for kind in Game.VEHICLES:
		Game.clear_items()
		Game.pick_up(Game.SKIS)
		Game.add_item(kind)
		Game.selected = 0
		# Pas à x = 0 : un rayon qui suit exactement l'arête du terrain la traverse.
		player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(0.3, 0, -300)) + Vector3.UP * 0.1))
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
		check(v.kind == kind and absf(v.global_position.y - level.ground(v.global_position).y) < 0.8 and Game.items == [kind, Game.SKIS], "%s : posé au sol, l'objet reste dans le sac" % kind)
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
	Net.event("parked", [50, Game.VEHICLES.find("Ferrari F40"), level.ground(Vector3(5, 0, -300)) + Vector3.UP * 0.1, 0.0])
	var car: Vehicle = garage.all[50]
	player.set_mode(Player.Mode.WALK)
	player.place(Transform3D(Basis.IDENTITY, car.global_position + Vector3(2.5, 0.2, 0)))
	Net.request("ride", [50])
	var other := _fake_player(car.global_position + Vector3(-2.0, 0, 0))
	garage.request(99, "ride", [50])
	other._apply(99, _state(other._goal, Player.Mode.RIDE))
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
		garage._on_state(99, _state(goal, Player.Mode.RIDE) + [[50, goal, Vector3(0, 1, 0), 3.0]])
		await _frames(1)
	check(garage.all[50].global_position.distance_to(goal) < 0.2 and absf(garage.all[50].rotation.y - 1.0) < 0.05, "la voiture d'un autre joueur suit ses messages")
	other.free()
	Net.creative.clear()
	Net.request("park", [0, player.global_position, 0.0])
	check(garage.all.size() == 1, "en survie, l'hôte refuse d'en poser sans l'avoir")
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
	Game.clear_items() # À pied, sans skis.
	player.set_mode(Player.Mode.WALK)
	player.flying = false
	var spot := func(x: float, z: float) -> Vector3: return level.ground(Vector3(x, 0, z)) + Vector3.UP * 0.1
	# D'abord à la main, en visant vraiment.
	Net.event("parked", [70, Game.VEHICLES.find("Ferrari F40"), spot.call(0, -300), 0.0])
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
	check(level.loot.things.size() == things + 1 and level.loot.things[-1].item == "Ferrari F40" and tank.health == 100.0, "qui laisse son objet ; le tank n'a rien")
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
	Game.clear_items() # À pied, sans skis.
	player.set_mode(Player.Mode.WALK)
	var here: Vector3 = level.ground(Vector3(0, 0, -250))
	_clear_people(level)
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
		check(who.node.pieces()[0].material_overlay != null, "%s : il devient rouge" % name)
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
	# Un véhicule ne se traverse pas : garé, on le contourne ; lent, il pousse ; lancé, il
	# renverse, même du coin.
	Net.event("parked", [901, Game.VEHICLES.find("Porsche 911"), level.ground(Vector3(0, 0, -200)), 0.0])
	var car: Vehicle = level.vehicles.all[901]
	await _frames(20)
	var skier: Dictionary = level._skiers[0]
	skier.lane = car.position.x + 0.4
	skier.z = car.position.z + 12.0
	skier.sway = 0.0
	skier.speed = 8.0
	level._bring(level.SKIER, skier, level.ground(Vector3(skier.lane, 0, skier.z)))
	var inside := false
	for i in 300:
		await get_tree().physics_frame
		inside = inside or car.push_out(skier.node.position, 0.0) != Vector3.ZERO
		if skier.node.position.z < car.position.z - 6.0:
			break
	check(not inside and skier.node.position.z < car.position.z - 5.0, "un skieur contourne une voiture garée (%s %s %s)" % [inside, skier.node.position - car.position, skier.speed])
	var stroller: Dictionary = level._crowd[0]
	level._bring(level.WALKER, stroller, level.ground(car.position + Vector3(4.0, 0, 0)))
	stroller.home = car.position + Vector3(-4.0, 0, 0)
	stroller.goal = stroller.home
	inside = false
	for i in 300:
		await get_tree().physics_frame
		inside = inside or car.push_out(stroller.node.position, 0.0) != Vector3.ZERO
	check(not inside, "un promeneur ne la traverse pas")
	stroller.home = Vector3(-200, 0, 0)
	stroller.goal = stroller.home
	level._bring(level.WALKER, stroller, level.ground(car.position + car.global_basis * Vector3(1.1, 0, -2.6)))
	car.speed = 12.0
	level.run_down(car, Vector3(0, 4, -9))
	check(stroller.node.down, "le coin d'une voiture lancée le renverse")
	level.vehicles.event("scrapped", [901])
	level._bring(level.WALKER, stroller, stroller.home)
	level._bring(level.SKIER, skier, level.ground(Vector3(-200, 0, 0)))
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
	var hop := here.y
	player.hurt(Punch.push(Vector3.RIGHT, false))
	for i in 40:
		await _frames(1)
		hop = maxf(hop, player.global_position.y)
	var pushed := player.global_position.x - here.x
	check(pushed > 1.2 and pushed < 2.6 and hop > here.y + 0.6, "un coup fait reculer et décoller, comme dans Minecraft (%.1f m)" % pushed)
	var ray := PhysicsRayQueryParameters3D.create(here + Vector3.UP, here + Vector3(0, 1, -20), 1)
	var wall: Vector3 = player.get_world_3d().direct_space_state.intersect_ray(ray).position
	player.place(Transform3D(Basis.IDENTITY, Vector3(here.x, 0.05, wall.z + 0.4)))
	await _frames(5)
	player.jump()
	await _frames(6)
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
	await _frames(4)
	player.jump()
	check(player.velocity.y < 0.0, "loin des murs, pas de second saut")


func _test_clouds() -> void:
	await _open("ski")
	var sky: Cumulus
	for child in main.level.get_children():
		if child is Cumulus:
			sky = child
	check(sky != null and sky._clouds.size() >= 8, "le ciel a des nuages")
	for i in Cumulus.SHAPES:
		var mesh: ArrayMesh = load("res://assets/clouds/cumulus_%d.res" % i)
		var box := mesh.get_aabb()
		check(mesh.get_meta("puffs").size() > 40 and box.size.x > 1.6 * box.size.y and box.position.y > -box.size.y * 0.2, "un tas de boules à base plate %d (%d triangles)" % [i, mesh.surface_get_array_index_len(0) / 3])
	var cloud: Dictionary = sky._clouds[0]
	var before: Vector3 = cloud.at
	var size: Vector3 = cloud.node.scale
	sky._process(20.0)
	check(cloud.at.x != before.x and cloud.node.scale != size, "ils dérivent et respirent")
	# Un vrai volume : dehors rien, dans une boule la brume, qui suit l'œil.
	var heart: Vector4 = cloud.puffs[0]
	var middle: Vector3 = cloud.node.transform * Vector3(heart.x, heart.y, heart.z)
	check(sky.inside(middle) == 1.0 and sky.inside(middle + Vector3.UP * 300.0) == 0.0, "on peut entrer dans un nuage")
	var edge: Vector3 = middle + Vector3.UP * heart.w * cloud.node.scale.y
	while sky.inside(edge) == 1.0:
		edge += Vector3.UP
	check(sky.inside(edge) > 0.0, "sa brume s'épaissit peu à peu")
	var eye := Camera3D.new()
	main.level.add_child(eye)
	eye.global_position = middle
	eye.make_current()
	sky._process(0.0)
	check(sky.mist.visible and sky.mist.thick == 1.0, "dedans, on ne voit que la brume")
	eye.global_position = middle + Vector3.UP * 300.0
	sky._process(0.0)
	check(not sky.mist.visible, "dehors, elle ne coûte rien")
	eye.free()
	cloud.at = Vector3(Cumulus.REACH - 0.1, 100, 0)
	sky._process(0.01)
	check(not cloud.node.visible, "au bord du ciel, un nuage a fondu")
	sky._process(1.0)
	check(cloud.at.x < 0.0, "il revient de l'autre côté")
	check(sky.shafts != null and sky.shafts._marks.size() == sky._clouds.size() and sky.shafts._marks[0].multimesh.instance_count == cloud.puffs.size(), "les rayons passent entre leurs boules")
	await _open("night")
	check(main.level.get_children().all(func(child: Node) -> bool: return not child is Cumulus or child.shafts == null) and main.level.hours == null, "pas de rayons la nuit")


## Marche, course, saut, recul, roulade et dash : les nombres de Minecraft.
func _test_strides() -> void:
	await _on_foot()
	var player: Player = main.player
	var level: Node = main.level
	var start := Transform3D(Basis.IDENTITY, level.ground(Vector3(8, 0, -285)) + Vector3.UP * 0.05)
	var paces := []
	for how: String in ["", "run", "crouch"]:
		player.place(start)
		player.stamina = 1.0
		await _frames(5)
		Input.action_press("forward")
		if how:
			Input.action_press(how)
		await _frames(60)
		var from := player.global_position
		await _frames(60)
		paces.append(Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length())
		_release()
	check(absf(paces[0] - 4.317) < 0.06 and absf(paces[1] - 5.612) < 0.08 and absf(paces[2] - 1.295) < 0.03, "marche %.2f, course %.2f, accroupi %.2f m/s" % paces)
	# Au sol une roulade, en l'air un dash, une fois par saut.
	player.place(start)
	await _frames(35)
	var travel := func(from: Vector3) -> float:
		await _until(func() -> bool: return player.dash.kind == Dash.NONE, 60)
		return Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length()
	var here := player.global_position
	await _press(KEY_TAB)
	check(player.dash.kind == Dash.ROLL, "Tab, au sol : une roulade")
	var rolled: float = await travel.call(here)
	player.tumble()
	check(player.dash.kind == Dash.NONE, "il faut souffler entre deux roulades")
	player.place(start)
	await _frames(40)
	player.jump()
	await _frames(12)
	here = player.global_position
	await _press(KEY_TAB)
	check(player.dash.kind == Dash.DASH, "Tab, en l'air : un dash")
	var dashed: float = await travel.call(here)
	check(dashed > 11.5 and dashed < 14.5 and rolled > 3.5 and rolled < 5.5 and Dash.ROLL_SPEED > Dash.DASH_SPEED, "le dash va cinq fois plus loin, la roulade est plus vive et plus courte (%.1f m contre %.1f)" % [rolled, dashed])
	check(Vector2(player.velocity.x, player.velocity.z).length() < 6.0, "il ne garde pas cet élan")
	player.tumble()
	check(player.dash.kind == Dash.NONE, "un seul dash par saut")
	await _until(func() -> bool: return player.is_on_floor(), 90)
	# Reculer quand on est tapé, à pied comme à ski, et davantage par un coup en courant.
	var pushed := []
	var foe := _fake_player(start.origin + Vector3(-1.5, 0, 0))
	for how: Array in [[Player.Mode.WALK, false], [Player.Mode.WALK, true], [Player.Mode.SKI, false]]:
		if how[0] == Player.Mode.SKI:
			Game.pick_up(Game.SKIS)
		player.set_mode(how[0])
		player.place(start)
		player.ski_speed = 0.0
		await _frames(30)
		player._grace = 0.0
		player._knocked_at = -9999
		var from := player.global_position
		Game.health = 100.0
		main._on_shared(99, "hit", [1, Punch.push(Vector3.RIGHT, how[1]), 2.0, false])
		var first := player.velocity
		main._on_shared(99, "hit", [1, Punch.push(Vector3.RIGHT, how[1]), 2.0, false])
		check(player.velocity == first, "deux coups collés ne s'ajoutent pas")
		await _frames(40)
		pushed.append(player.global_position.x - from.x)
	check(pushed[0] > 1.0 and pushed[1] > pushed[0] * 1.5 and pushed[2] > 0.5, "recul : %.1f m, %.1f en courant, %.1f à ski" % pushed)
	foe.free()
	# Celui qui tape en courant est freiné, et sa cible recule.
	Game.clear_items()
	player.set_mode(Player.Mode.WALK)
	player.place(start)
	await _frames(10)
	var walker := _bring_walker(level, 0, start.origin + Vector3(0, 0, -1.8))
	_aim_at(player, walker.global_position + Vector3.UP * 1.2)
	await _frames(3)
	var before := walker.position
	player._sprinting = true
	player._punch_wait = 0.0
	player.velocity = Vector3(0, 0, -5.6)
	player.punch()
	check(player.velocity.z > -4.0 and not player._sprinting, "un coup donné en courant freine")
	await _frames(25)
	check(walker.position.z < before.z - 1.0, "et repousse le passant (%.1f m)" % (before.z - walker.position.z))


## En haut de la piste, comme si l'on descendait du télésiège.
func _top() -> void:
	main.player.place(Transform3D(Basis.IDENTITY, main.level.ground(Vector3(0, 0, -4)) + Vector3.UP * 0.3))
	main.player.set_mode(main.player.standing())


## Le télésiège : on s'y assoit pour de vrai, il monte trois fois plus vite, et l'on en saute.
func _test_lift() -> void:
	await _open("ski")
	var player: Player = main.player
	var level: Node = main.level
	var lift: Chairlift = level.lift
	check(not level.get_children().any(func(node: Node) -> bool: return node is Interactable and (node as Interactable).prompt.contains("télésiège")), "la cabane bleue ne téléporte plus")
	# En gare, au ras de la neige ; sur la ligne, bien au-dessus.
	var lowest := INF
	var highest := 0.0
	var fastest := 0.0
	var last := lift.place(0.0).origin
	for i in int(Chairlift.lap() * 10.0):
		var at := lift.place(i * 0.1).origin
		var over: float = at.y - level.ground(at).y
		lowest = minf(lowest, over)
		highest = maxf(highest, over)
		if i > 0:
			fastest = maxf(fastest, Vector2(at.x - last.x, at.z - last.z).length() / 0.1)
		last = at
	check(lowest > 0.4 and lowest < 0.6 and highest > 6.0, "les sièges descendent jusqu'au sol (%.2f m, puis %.1f m)" % [lowest, highest])
	check(absf(fastest - 9.0) < 0.3, "ils vont trois fois plus vite (%.1f m/s)" % fastest)
	# On attend un siège en gare, à skis, et l'on s'y assoit.
	var chair: Seat
	lift.clock = 0.0
	lift.move(Chairlift.lap() - 0.0)
	for seat in lift.seats:
		if seat.global_position.z < Chairlift.LOW + 6.0 and seat.global_position.x < lift._x and (chair == null or seat.global_position.z < chair.global_position.z):
			chair = seat
	check(chair != null, "il y a un siège en gare")
	var beside: Vector3 = level.ground(chair.global_position + Vector3(-1.4, 0, 2.0))
	player.place(Transform3D(Basis.IDENTITY, beside + Vector3.UP * 0.1))
	player.set_mode(Player.Mode.SKI)
	_aim_at(player, chair.global_position)
	await _frames(3)
	_aim_at(player, chair.global_position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_RIGHT)
	await _frames(2)
	check(player.mode == Player.Mode.SIT and player.bench == chair, "clic droit : assis sur le siège")
	var other := _fake_player(chair.feet_at(chair.places()[0]))
	other._apply(99, _state(chair.feet_at(chair.places()[0]), Player.Mode.SIT))
	await _frames(5)
	check(other.global_position.distance_to(chair.feet_at(other._bench_spot)) < 0.4, "un autre joueur reste sur son siège")
	other.free()
	Engine.time_scale = 4.0
	var top := await _until(func() -> bool: return player.global_position.z > -20.0, 60 * 40)
	Engine.time_scale = 1.0
	check(top and player.mode == Player.Mode.SIT, "il nous mène en haut")
	await _until(func() -> bool: return player.global_position.z > -15.0, 300)
	player.jump()
	await _until(func() -> bool: return player.is_on_floor(), 120)
	check(player.mode == Player.Mode.SKI and player.global_position.z > -30.0 and Game.health >= 99.0, "on en saute, à ski, sans se faire mal")
	check(level._on_slope, "et la descente recommence")


## S'asseoir : clic droit sur un banc, on y reste, les autres le voient.
func _test_seats() -> void:
	await _on_foot()
	var player: Player = main.player
	var level: Node = main.level
	var seats: Array = level.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node is Seat)
	check(seats.size() >= 10, "des bancs, des tables et le télésiège (%d)" % seats.size())
	var bench: Seat = level.get_children().filter(func(node: Node) -> bool: return node is Seat)[0]
	player.place(Transform3D(bench.global_basis, bench.front(Vector3.ZERO) + bench.global_basis * Vector3(0, 0, -0.8) + Vector3.UP * 0.1))
	await _frames(20)
	_aim_at(player, bench.global_position)
	await _frames(3)
	_mouse(MOUSE_BUTTON_RIGHT)
	await _frames(2)
	check(player.mode == Player.Mode.SIT and player.global_position.distance_to(bench.feet_at(player._spot)) < 0.05, "clic droit : assis")
	var other := _fake_player(bench.feet_at(player._spot))
	other._apply(99, _state(bench.feet_at(bench.places()[0]), Player.Mode.SIT))
	await _frames(30)
	check(other.mode == Player.Mode.SIT and other._figure._parts[Figure.LEG_L].rotation.x > 1.0, "un autre joueur assis se voit assis")
	player.jump()
	await _frames(20)
	check(player.mode == Player.Mode.WALK and player.global_position.distance_to(bench.global_position) < 2.0, "sauter relève")
	Game.touch = true
	_aim_at(player, bench.global_position)
	await _frames(3)
	var touch := InputEventAction.new() # Ce qu'envoie un bouton tactile.
	touch.action = "interact"
	touch.pressed = true
	player._unhandled_input(touch)
	await _frames(2)
	Game.touch = false
	check(player.mode == Player.Mode.SIT, "le bouton Agir assoit aussi, sur la place libre")
	other.free()
	Input.action_press("forward")
	await _frames(5)
	_release()
	check(player.mode == Player.Mode.WALK, "avancer relève")


## Un mort sur dix est coupé en deux : deux ragdolls, un os sur les jambes.
func _test_halves() -> void:
	Game.fast = false
	var cuts := range(4000).filter(func(i: int) -> bool: return Corpse.halved("1:%d" % i)).size()
	check(cuts > 320 and cuts < 480, "environ un sur dix (%d sur 4000)" % cuts)
	check(range(50).all(func(i: int) -> bool: return Corpse.halved("2:%d" % i) == Corpse.halved("2:%d" % i)), "le même chez tout le monde")
	Game.fast = true
	await _on_foot()
	var level: Node = main.level
	Corpse.always_cut = true
	var here: Vector3 = level.ground(Vector3(6, 0, -290))
	level._strike(0, 0, 0.0, here, Vector3(3, 3, 0))
	Corpse.always_cut = false
	var corpse: Corpse = level.corpses["npc:0:0"]
	var body := corpse.figure
	check(corpse.cut and body.lower() != null and body._bodies.size() == 7, "un bassin séparé du torse")
	var halves := func(from: Node) -> Array:
		var linked := [from]
		for i in 4:
			for joint: ConeTwistJoint3D in body._joints:
				var a := joint.get_node(joint.node_a)
				var b := joint.get_node(joint.node_b)
				if (a in linked) != (b in linked):
					linked.append(b if a in linked else a)
		return linked
	var high: Array = halves.call(body.body())
	var low: Array = halves.call(body.lower())
	check(high.size() == 4 and low.size() == 3 and high.all(func(part: Node) -> bool: return part not in low), "deux ragdolls : tête et bras d'un côté, jambes de l'autre")
	await _frames(150)
	check(body.lower().global_position.distance_to(body.body().global_position) > 0.6, "les deux moitiés se séparent (%.1f m)" % body.lower().global_position.distance_to(body.body().global_position))
	level._strike(0, 1, 0.0, here + Vector3(5, 0, 0), Vector3(3, 3, 0))
	check(level.corpses["npc:0:1"].figure.lower() == null, "les autres restent entiers")


## Les volumes : musique et bruitages, chacun sur sa piste, gardés d'une fois à l'autre.
func _test_volumes() -> void:
	var old := [Game.music, Game.sfx]
	Game.music = 0.5
	Game.sfx = 0.0
	var music := AudioServer.get_bus_index(Game.MUSIC)
	var sfx := AudioServer.get_bus_index(Game.SFX)
	check(music > 0 and sfx > 0 and music != sfx, "deux pistes séparées")
	check(absf(db_to_linear(AudioServer.get_bus_volume_db(music)) - 0.5 * 0.3) < 0.01 and AudioServer.is_bus_mute(sfx), "chacune à son volume, la musique à 30 % de sa force au plus")
	Game.sfx = 0.25
	check(absf(db_to_linear(AudioServer.get_bus_volume_db(sfx)) - 0.25) < 0.01 and not AudioServer.is_bus_mute(sfx) and Game.music == 0.5, "régler l'une ne change pas l'autre")
	Game.music = old[0]
	Game.sfx = old[1]


## L'heure avance : doré le matin, bleu à midi, rose le soir.
func _test_hours() -> void:
	await _open("ski")
	var hours: Hours = main.level.hours
	check(hours.hour < Hours.DAWN + 0.5, "la descente commence le matin")
	var start := hours.hour
	hours._process(30.0)
	check(is_equal_approx(hours.hour, start + 1.0) and is_equal_approx(Hours.PACE * 24.0, 12.0 * 60.0), "vingt-quatre heures durent douze minutes")
	var dawn := Hours.palette(7.0)
	var noon := Hours.palette(12.0)
	var dusk := Hours.palette(19.0)
	check(dawn.glow.r > 0.95 and dawn.glow.b < 0.6 and dawn.glow.g > 0.7, "doré le matin")
	check(noon.soft.b > noon.soft.r + 0.25 and noon.glow.b > 0.9, "blanc et bleu la journée")
	check(dusk.glow.r > 0.95 and dusk.glow.b > dusk.glow.g, "rose le soir")
	check([dawn, noon, dusk].all(func(now: Dictionary) -> bool: return now.lit.get_luminance() > 0.88 and now.deep.b > now.deep.r + 0.15), "mais jamais tout entiers : sommets clairs, ombres bleutées")
	check(Hours.way(7.0).y < Hours.way(13.0).y - 0.2 and Hours.way(19.0).y < Hours.way(13.0).y - 0.2, "le soleil monte puis descend")
	hours.set_hour(12.0)
	check(hours._light.basis.z.is_equal_approx(Hours.way(12.0)) and hours.clouds._sun.is_equal_approx(Hours.way(12.0)), "la lumière et les nuages suivent le même soleil")
	# Un joueur qui arrive reçoit l'heure de l'hôte.
	var now: Dictionary = main.level.snapshot()
	hours.set_hour(8.0)
	main.level.restore(1, "", [now])
	check(is_equal_approx(hours.hour, 12.0), "celui qui arrive a la même heure")
	hours.set_hour(NAN)
	check(hours.hour == Hours.DAWN, "une heure illisible est ignorée")
	hours.set_hour(Hours.DUSK)
	hours._process(Hours.PACE * 4.0)
	check(is_equal_approx(hours.hour, 23.0) and hours._night.visible and Hours.gloom(23.0) == 1.0 and Hours.palette(23.0).top.get_luminance() < 0.1, "après le soir vient la nuit, avec ses étoiles")
	hours._process(Hours.PACE * 9.0)
	check(is_equal_approx(hours.hour, 8.0) and not hours._night.visible and Hours.palette(31.0).top.is_equal_approx(dawn.top), "puis le matin suivant")


## Le ciel et la neige à trois heures, dans un nuage, puis de nuit.
func _sky_shots(folder: String) -> void:
	main.hud.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _open("ski")
	main.hud._root.visible = false
	var player: Player = main.player
	player.set_mode(Player.Mode.WALK)
	for i in 5:
		main.level.hours.set_hour([7.1, 12.0, 18.6, 19.9, 23.0][i])
		var sun := Hours.way(main.level.hours.hour)
		for look: String in ["face", "dos"]:
			var yaw := atan2(-sun.x, -sun.z) + (0.3 if look == "face" else PI)
			player.place(Transform3D(Basis(Vector3.UP, yaw), main.level.ground(Vector3(0, 0, -120)) + Vector3.UP * 0.1))
			player.set_mode(Player.Mode.WALK)
			player._pitch = 0.2
			player.camera.rotation.x = 0.2
			await _shot(folder, "c_%d_%s" % [i, look])
	main.level.hours.set_hour(9.0)
	player.set_mode(Player.Mode.WALK)
	var lift: Chairlift = main.level.lift
	for view: Array in [["c_gare", Vector3(28, 2.4, -268), Vector3(36, 1.5, -280)], ["c_ligne", Vector3(28, 3.0, -255), Vector3(36, 9, -225)], ["c_haut", Vector3(28, 2.4, -24), Vector3(36, 1.5, -10)]]:
		player.place(Transform3D(Basis.IDENTITY, main.level.ground(view[1])))
		player.look_at(Vector3(view[2].x, player.global_position.y, view[2].z))
		player._pitch = 0.05
		player.camera.rotation.x = 0.05
		await _shot(folder, view[0])
	player._pitch = -0.4
	player.camera.rotation.x = -0.4
	await _shot(folder, "c_neige")
	var eye := Camera3D.new()
	eye.far = 1500
	main.level.add_child(eye)
	var cloud: Dictionary = main.level.hours.clouds._clouds[3]
	var middle: Vector3 = cloud.node.position
	eye.make_current()
	for k in 3:
		eye.look_at_from_position(middle + Vector3([170.0, 20.0, 230.0][k], [30.0, 25.0, 140.0][k], 20), middle + Vector3.UP * 20.0)
		await _shot(folder, "c_vol_%d" % k)
	await _open("chalet")
	main.level.santa.active = false
	main.player._pitch = -0.15
	main.player.camera.rotation.x = -0.15
	await get_tree().create_timer(6.0).timeout
	await _shot(folder, "c_poussiere")
	await _open("night")
	main.player._pitch = 0.2
	main.player.camera.rotation.x = 0.2
	await _shot(folder, "c_nuit")
	main.hud._root.visible = true


func _test_look() -> void:
	check(Look.clean([1, 0, 99, "x", -1, 1, 0]) == [1, 0, 1, 1, 0, 1, 0] + Look.DEFAULT.slice(7), "une tenue reçue est vérifiée")
	check(Look.clean("n'importe quoi") == Look.DEFAULT, "une tenue illisible est ignorée")
	main._title()
	await _frames(3)
	var spot: Vector2 = main._camera.unproject_position(main._hero_home.origin + Vector3.UP)
	check(main.hud.at_home() and main._hero_at(spot) and not main._hero_at(Vector2(200, 300)), "le personnage est repérable à la souris")
	main.hero.outline(true)
	for i in 30:
		main.hero.greet(true, 0.05)
	check(main.hero._shell.size() == main.hero.pieces().size() and main.hero._shell[0].visible and main.hero._clip == "coucou", "il salue, avec un contour")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = spot
	main._unhandled_input(click)
	check(main.hud.wardrobe.is_visible_in_tree(), "cliquer dessus ouvre le vestiaire")
	var admin := Account.admin
	Account.admin = false
	var before := Game.look.duplicate()
	main.hud.wardrobe.choose(Look.LUNETTES, 1)
	main.hud.wardrobe.choose(Look.BRINDILLE, 1)
	check(Game.look == before, "sans être admin, ni lunettes ni brindille")
	Game.look[Look.LUNETTES] = 1
	check(Net.look(Net.me())[Look.LUNETTES] == 0, "même en trichant avec ses réglages")
	Account.admin = true
	main.hud.wardrobe._refresh()
	main.hud.wardrobe.choose(Look.BRINDILLE, 1)
	main.hud.wardrobe.choose(Look.SKIN, 1)
	main.hud.wardrobe.choose(Look.BONNET, 0)
	check(Game.look.slice(0, 7) == [1, 0, 1, 1, 1, 1, 1] and (main.hero as Hero).look == Game.look, "la tenue change tout de suite")
	var shown := func(name: String) -> bool: return main.hero._bones.get_node(name).visible
	check(shown.call("Lunettes") and shown.call("Brindille") and shown.call("Doudoune") and not shown.call("Bonnet"), "chaque accessoire se met et s'enlève seul")
	Net._looks[99] = Look.clean([0, 1, 1, 1, 1, 1, 1])
	check(Net.look(99).slice(0, 7) == [0, 1, 1, 1, 0, 0, 1], "les autres ne voient pas les accessoires d'un joueur qui n'est pas admin")
	Net._looks.erase(99)
	main._on_leave_lobby()
	check(main.hud.at_home(), "retour au menu")
	await _open("chalet")
	check(Net.look(1)[Look.SKIN] == 1 and (main.level.player.figure as Hero).look[Look.SKIN] == 1, "la tenue est portée en jeu")
	Account.admin = admin
	Game.look = Look.DEFAULT.duplicate()


# --- Skis, zoom, portes, glissade, secousses ---------------------------------------

## Tous les passants s'en vont : la station est vide.
func _clear_people(level: Node) -> void:
	for kind in 3:
		for who: Dictionary in level._list(kind):
			who.speed = 0.0
			who.home = Vector3(-200, 0, 0)
			who.goal = who.home
			who.node.position = who.home
			if kind == level.SKIER:
				who.lane = -200.0


## Un promeneur vient se tenir ici, sans bouger.
func _bring_walker(level: Node, i: int, at: Vector3) -> Figure:
	var who: Dictionary = level._crowd[i]
	who.home = level.ground(at)
	who.goal = who.home
	who.push = Vector3.ZERO
	who.node.position = who.home
	return who.node


## La station, à pied et les poches vides : l'hôte a déjà donné ses skis au joueur,
## il ne les lui rendra pas au milieu d'un test.
func _on_foot() -> void:
	await _open("ski")
	await _until(func() -> bool: return main.level.loot.held(1, Game.SKIS) >= 0, 120)
	Game.clear_items()
	Game.selected = 0
	_clear_people(main.level)
	await _frames(2)


## Deux accroupissements coup sur coup.
func _double_crouch() -> void:
	var crouch := InputEventAction.new()
	crouch.action = "crouch"
	crouch.pressed = true
	main.player._last_crouch = -9999
	main.player._unhandled_input(crouch)
	main.player._unhandled_input(crouch)


## Le sniper est prêt à tirer de nouveau, sans attendre.
func _reloaded() -> void:
	main.player._reload = 0.0
	main.level.shots._last.clear()


## Un bouton de la souris, tel que le joueur le reçoit. Sans capture de la souris,
## le clic gauche n'est lu que sur un écran tactile.
func _mouse(button: MouseButton, node: Node = null) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	Game.touch = true
	(node if node else main.player)._unhandled_input(event)
	Game.touch = false


## Les skis se portent à la place des bottes ; sans eux, on marche.
func _test_skis() -> void:
	await _open("ski", false)
	var level: Node = main.level
	var player: Player = main.player
	var loot: Loot = level.loot
	var feet := Game.GEAR + 3
	check(Game.items.is_empty() and player.mode == Player.Mode.WALK, "on arrive les mains vides, à pied")
	var racks := get_tree().get_nodes_in_group("interactable").filter(func(it: Interactable) -> bool: return it.prompt == "Prendre des skis")
	racks[0].use()
	await _frames(3)
	check(await _until(func() -> bool: return loot.held(1, Game.SKIS) >= 0, 120) and Game.slots[feet] == Game.SKIS and player.mode == Player.Mode.SKI, "au râtelier du départ, on se sert : des skis à la place des bottes")
	check(Game.items == [Game.SKIS] and loot.carried(1).size() == 1, "une seule paire")
	check(Game.fits(Game.SKIS, feet) and not Game.fits(Game.SKIS, Game.GEAR) and Game.fits(Game.SKIS, 4) and Game.fits(Game.SKIS, Game.OFFHAND), "ils vont aux pieds ou dans le sac, pas sur la tête")
	Game.swap_slots(feet, 5)
	await _frames(2)
	check(player.mode == Player.Mode.WALK and not player._skis.visible and Game.slots[5] == Game.SKIS, "retirés, on marche")
	Game.slots[0] = "Bottes"
	Game.equip(0)
	Game.equip(5)
	await _frames(2)
	check(Game.slots[feet] == Game.SKIS and Game.slots[5] == "Bottes" and player.mode == Player.Mode.SKI and player._skis.visible, "remis à la place des bottes, on skie")
	check(Game.worn() == 0, "les skis ne protègent pas comme des bottes")
	player.ski_speed = 8.0
	Game.item_thrown.emit(feet)
	await _frames(3)
	check(player.mode == Player.Mode.WALK and loot.held(1, Game.SKIS) < 0 and Game.slots[feet].is_empty(), "jetés, on se retrouve à pied")
	_top()
	await _frames(2)
	await _frames(60)
	check(loot.held(1, Game.SKIS) < 0, "personne ne m'en rend")
	level._take_skis()
	await _frames(2)
	check(player.mode == Player.Mode.SKI and loot.held(1, Game.SKIS) >= 0, "mais le râtelier du départ en a pour tous")
	level._take_skis()
	check(loot.carried(1).size() == 1, "jamais deux paires")
	level._wake_all(3)
	await _frames(5)
	check(player.mode == Player.Mode.SKI and Game.items.count(Game.SKIS) == 1, "tout le monde à terre : on repart d'en haut, avec ce qu'on avait")
	var other := _fake_player(player.global_position + Vector3(2, 0, 0))
	await _frames(2)
	check(other._figure._loose.all(func(ski: Node3D) -> bool: return ski.visible), "on voit les skis des autres")
	other._apply(99, _state(other._goal, Player.Mode.WALK))
	await _frames(2)
	check(not other._figure._loose.any(func(ski: Node3D) -> bool: return ski.visible), "et qu'ils les ont retirés")
	other.free()
	await _open("chalet")
	main.level.santa.active = false
	var said: Array[String] = []
	Game.message_shown.connect(func(text: String) -> void: said.append(text))
	Game.add_item(Game.SKIS)
	Game.equip(0)
	await _frames(3)
	check(main.player.mode == Player.Mode.WALK and said.any(func(text: String) -> bool: return text.contains("neige")), "dans le chalet, ils ne servent à rien, et le jeu le dit")


## La molette règle le zoom tant qu'on le garde ; sinon elle change de case.
func _test_zoom() -> void:
	await _open("chalet")
	main.level.santa.active = false
	var player: Player = main.player
	Game.selected = 2
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, main.hud)
	check(Game.selected == 3, "sans zoomer, la molette change de case")
	Input.action_press("zoom")
	await _frames(60)
	var usual := player.camera.fov
	check(absf(usual - Game.fov * Player.ZOOM) < 0.5, "le zoom habituel (%.1f°)" % usual)
	for i in 3:
		_mouse(MOUSE_BUTTON_WHEEL_UP, main.hud)
	await _frames(60)
	var close := player.camera.fov
	check(close < usual * 0.6 and Game.selected == 3, "molette vers le haut : on zoome plus, sans changer de case (%.1f°)" % close)
	for i in 6:
		_mouse(MOUSE_BUTTON_WHEEL_DOWN, main.hud)
	await _frames(60)
	check(player.camera.fov > usual * 1.5 and Game.selected == 3, "vers le bas : on zoome moins (%.1f°)" % player.camera.fov)
	for i in 40:
		_mouse(MOUSE_BUTTON_WHEEL_UP, main.hud)
	await _frames(90)
	check(absf(player.camera.fov - Game.fov * Player.ZOOM_NEAR) < 0.2, "jusqu'à une limite (%.1f°)" % player.camera.fov)
	var before := player.rotation.y
	player._look(Vector2(0.1, 0))
	check(absf(player.rotation.y - before) < 0.02, "zoomé, la souris vise plus finement")
	Input.action_release("zoom")
	await _frames(120)
	check(absf(player.camera.fov - Game.fov) < 0.5, "relâché, la vue normale revient")
	Input.action_press("zoom")
	await _frames(60)
	check(absf(player.camera.fov - usual) < 0.5, "et le prochain zoom est de nouveau l'habituel")
	_release()
	Input.action_release("zoom")


## En créatif, aucune porte ne résiste : ni action à finir, ni objet qui la bloque.
func _test_gates() -> void:
	Net.creative.clear()
	await _open("ski")
	main.level._enter_lodge()
	await _frames(3)
	check(main.phase == "ski" and not main.level.closed, "en survie, les vestiaires attendent la dernière descente")
	Net.creative[1] = true
	main.level._enter_lodge()
	check(await _in_phase("locker"), "en créatif, on y entre tout de suite")
	Net.creative.clear()
	main.level._leave()
	await _frames(3)
	check(main.phase == "locker" and main.level.removed == 0, "en survie, on ne sort pas sans ranger son équipement")
	Net.creative[1] = true
	main.level._leave()
	check(await _in_phase("night"), "en créatif, si")
	main.level._enter_lodge()
	check(await _in_phase("locker"), "même la porte fermée de l'intérieur s'ouvre")
	await _open("chalet")
	var level: Node = main.level
	level.santa.active = false
	Net.creative.clear()
	Net.request("dial", [0])
	Net.request("lever", [level.order[1]])
	check(level.opened.is_empty(), "en survie, il faut le bon code et le bon ordre")
	Net.creative[1] = true
	Net.request("dial", [0])
	Net.request("lever", [level.order[1]])
	level._try_open("attic")
	level._try_open("chest")
	check(["safe", "levers", "attic", "chest"].all(func(what: String) -> bool: return level.opened.has(what)), "en créatif, un geste ouvre le coffre-fort, les leviers, le grenier et le coffre")
	check(level.remaining.size() + level.barred.size() == level.LOCKS.size(), "la porte du garage a encore ses planches, son fusible et sa serrure")
	level._try_exit()
	check(await _in_phase("route"), "elle s'ouvre quand même")
	await _open("chalet")
	main.level.santa.active = false
	var front: Interactable = main.level.front_door
	Net.creative.clear()
	front.use()
	await _frames(3)
	check(main.phase == "chalet", "en survie, la porte d'entrée reste verrouillée")
	Net.creative[1] = true
	front.use()
	check(await _in_phase("route"), "en créatif, elle s'ouvre malgré ses cinq verrous")
	Net.creative.clear()


## Deux accroupissements rapprochés : une glissade, allongé, qui double la vitesse.
func _test_slide() -> void:
	await _open("ski")
	await _frames(20)
	_double_crouch()
	check(not main.player.skid.on, "à ski, pas de glissade")
	await _on_foot()
	var level: Node = main.level
	var player: Player = main.player
	var crouch := InputEventAction.new()
	crouch.action = "crouch"
	crouch.pressed = true
	# Sur le plat du village.
	var flat: Vector3 = level.ground(Vector3(4.3, 0, -300)) + Vector3.UP * 0.05
	player.place(Transform3D(Basis(Vector3.UP, PI / 2), flat))
	await _frames(5)
	player._last_crouch = -9999
	player._unhandled_input(crouch)
	check(not player.skid.on, "un seul accroupissement ne suffit pas")
	for running: bool in [false, true]:
		player.place(Transform3D(Basis(Vector3.UP, PI / 2), flat))
		player.stamina = 1.0
		Input.action_press("forward")
		if running:
			Input.action_press("run")
		await _frames(40)
		var pace := player.velocity.length()
		_double_crouch()
		await _frames(2)
		var fast := Vector2(player.velocity.x, player.velocity.z).length()
		check(player.skid.on and absf(fast / pace - 2.0) < 0.05, "%s, deux fois : on glisse deux fois plus vite (%.1f puis %.1f m/s)" % ["en courant" if running else "en marchant", pace, fast])
		var from := player.global_position
		var frames := [2]
		var low := [9.0, 0.0]
		await _until(func() -> bool:
			frames[0] += 1
			low[0] = minf(low[0], player.camera.position.y)
			low[1] = maxf(low[1], player.figure._flat)
			return not player.skid.on, 200)
		_release()
		check(frames[0] in range(58, 64), "pendant une seconde (%d images)" % frames[0])
		check(low[0] < 0.6 and low[1] > 0.95, "allongé par terre (yeux à %.2f m)" % low[0])
		check(player.global_position.distance_to(from) > fast * 0.85, "sur %.1f m" % player.global_position.distance_to(from))
		await _frames(50)
		check(player.figure._flat < 0.05 and player.camera.position.y > 1.5, "puis on se relève")
	# La piste descend de plus de dix degrés : on glisse sans fin, de plus en plus vite.
	var top: Vector3 = level.ground(Vector3(4.3, 0, -20)) + Vector3.UP * 0.05
	player.place(Transform3D(Basis.IDENTITY, top))
	Input.action_press("forward")
	await _frames(40)
	_double_crouch()
	_release()
	await _frames(30)
	var walker := _bring_walker(level, 0, player.global_position + player.skid.way * 3.0)
	await _frames(45)
	check(player.skid.on and player.skid.time < 3.0 and not walker.down and player.global_position.z < walker.position.z, "avant trois secondes, on passe sans renverser")
	check(await _until(func() -> bool: return player.skid.time > 3.05, 200) and player.skid.on, "dans la pente, la glissade continue")
	var pace := Vector2(player.velocity.x, player.velocity.z).length()
	check(absf(pace - 3.0 * Player.WALK_SPEED) < 0.3, "jusqu'à trois fois notre vitesse (%.1f m/s)" % pace)
	walker = _bring_walker(level, 0, player.global_position + player.skid.way * 3.0)
	check(await _until(func() -> bool: return walker.down, 60) and player.skid.on, "après trois secondes, on fauche un passant")
	var other := _fake_player(player.global_position + player.skid.way * 4.0)
	other._apply(99, _state(level.ground(player.global_position + player.skid.way * 4.0), Player.Mode.WALK, 32))
	other.global_position = other._goal
	await _frames(40)
	check(other.sliding and not other.fallen() and other._figure._flat > 0.9, "un joueur qui glisse aussi n'est pas renversé, et on le voit allongé")
	other._apply(99, _state(level.ground(player.global_position + player.skid.way * 4.0)))
	other.global_position = other._goal
	check(await _until(func() -> bool: return other.fallen(), 60), "un joueur debout, si : ragdoll")
	other.free()
	check(player.skid.on and player.skid.time > 4.0, "toujours en glissade après %.1f s" % player.skid.time)
	player._unhandled_input(crouch)
	check(not player.skid.on, "s'accroupir l'arrête")
	# Pente douce, puis montée : la glissade s'arrête au bout d'une seconde.
	for spot: Array in [[Vector3(4.3, 0, -246), 0.0, "pente de moins de dix degrés"], [Vector3(4.3, 0, -60), PI, "vers le haut"]]:
		player.place(Transform3D(Basis(Vector3.UP, spot[1]), level.ground(spot[0]) + Vector3.UP * 0.05))
		await _frames(10)
		_double_crouch()
		check(player.skid.on, "%s : on glisse" % spot[2])
		await _frames(75)
		check(not player.skid.on, "%s : une seconde seulement" % spot[2])
	# Sur un mur, on s'arrête net.
	await _open("chalet")
	main.level.santa.active = false
	player = main.player
	player.place(Transform3D(Basis.IDENTITY, Maze.world(Vector2i(5, 5)) + Vector3.UP * 0.05))
	await _frames(10)
	_double_crouch()
	check(player.skid.on and await _until(func() -> bool: return not player.skid.on, 40), "un mur arrête la glissade")


## La caméra bouge avec les pas, les chocs et la vitesse, sans déranger la visée.
func _test_shake() -> void:
	var most := func(shake: Shake, pace: float, frames: int) -> float:
		var far := 0.0
		for i in frames:
			shake.step(1.0 / 60.0, pace)
			far = maxf(far, shake.offset.length())
		return far
	# Le souffle est tiré au hasard : ici, toujours le même.
	var steady := func() -> Shake:
		var shake := Shake.new()
		shake._noise.seed = 1
		return shake
	var calm: float = most.call(steady.call(), 0.0, 200)
	var walking: float = most.call(steady.call(), 3.0, 200)
	var running: float = most.call(steady.call(), 4.7, 200)
	check(calm > 0.002 and calm < 0.02, "immobile, à peine un souffle (%.3f m)" % calm)
	check(walking > calm * 1.5 and running > walking and running < 0.09, "les pas balancent la vue, la course davantage (%.3f puis %.3f m)" % [walking, running])
	var jolted: Shake = steady.call()
	jolted.hit(1.0)
	var blow: float = most.call(jolted, 0.0, 20)
	most.call(jolted, 0.0, 60)
	check(blow > 0.06 and most.call(jolted, 0.0, 60) < 0.02, "un choc secoue fort, puis tout se calme (%.2f m)" % blow)
	var fallen: Shake = steady.call()
	fallen.land(9.0)
	var low := 0.0
	for i in 20:
		fallen.step(1.0 / 60.0, 0.0)
		low = minf(low, fallen._dip) # Sans le souffle, qui peut la masquer.
	check(low < -0.03, "une réception plie les genoux (%.2f m)" % low)
	await _open("chalet")
	var player: Player = main.player
	main.level.santa.active = false
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(3, 7)) + Vector3.UP * 0.05))
	await _frames(20)
	var aim := player.ahead()
	player.shake(1.0)
	await _frames(3)
	check(absf(player.camera.h_offset) + absf(player.camera.v_offset) > 0.01 and player.ahead().is_equal_approx(aim), "en jeu, l'image tremble mais la visée ne bouge pas")
	player._shaker = Shake.new()
	player.hurt(Vector3.ZERO)
	check(player._shaker._jolt > 0.5, "un coup reçu secoue")
	player._shaker = Shake.new()
	main.level.vehicles.event("burst", [player.global_position + Vector3(20, 0, 0), 0])
	check(player._shaker._jolt > 0.3, "une explosion aussi, de loin")
	player._shaker = Shake.new()
	main.level.santa.global_position = player.global_position + Vector3(4, 0, 0)
	main.level.santa._stomp(2.0)
	check(player._shaker._jolt > 0.1, "et les pas du Père Noël, quand il approche")


# --- Vanish --------------------------------------------------------------------------

## Un admin caché : ni vu, ni touché, ni nommé, et il ne ramasse rien.
func _test_vanish() -> void:
	await _open("chalet")
	var level: Node = main.level
	var player: Player = main.player
	var hud: Hud = main.hud
	var santa: Santa = level.santa
	santa.active = false
	Net.vanish(true)
	check(not Net.vanishing and not Net.is_vanished(1), "réservé aux admins")
	main._pause()
	await _frames(2)
	check(not hud._vanish.visible, "un joueur ordinaire ne voit pas l'interrupteur")
	Account.admin = true
	await _frames(2)
	check(hud._vanish.visible and not hud._vanish.button_pressed, "un admin, si : dans le menu pause")
	for screen: Callable in [func() -> void: hud._controls.pressed.emit(), hud.show_quit]:
		screen.call()
		await _frames(2)
		check(hud._vanish.visible, "et dans les autres menus")
	hud.go_back()
	hud.go_back()
	await _frames(2)
	check(not hud._vanish.visible and not hud.menu_open(), "en jeu, il disparaît")
	hud.hotbar.open()
	await _frames(2)
	check(hud._vanish.visible, "il est aussi dans l'inventaire")
	hud._vanish.button_pressed = true
	hud.hotbar.close()
	await _frames(2)
	check(Net.vanishing and Net.is_vanished(1), "un clic, et on est caché")
	# Ce que je vois de moi.
	Game.view = 1
	await _frames(3)
	check(player.figure.visible and player.figure.pieces()[0].material_override == Figure.mist(), "je me vois à moitié transparent")
	Game.view = 0
	# Ni objets, ni Père Noël, ni coups.
	var table: Interactable = level.loot.things[3].node
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if not level._is_wall(Maze.cell_of(table.global_position + side * Maze.CELL)):
			player.place(Transform3D(Basis.IDENTITY, Vector3(table.global_position.x, 0.05, table.global_position.z) + side * 0.9))
	await _frames(60)
	check(level.loot.things[3].holder == Loot.LYING and Game.items.is_empty(), "je ne ramasse rien en passant")
	Net.request("take", [3])
	check(level.loot.things[3].holder == Loot.LYING, "ni en le demandant")
	santa.global_position = player.global_position + Vector3(0.4, 0, 0)
	check(not santa.touches(player) and not santa.sees(player), "le Père Noël ne me voit pas")
	santa.active = true
	santa.state = Santa.State.PATROL
	Net.request("noise", [player.global_position, 25.0])
	check(santa.state == Santa.State.PATROL, "et ne m'entend pas")
	santa.active = false
	player._grace = 0.0
	player.hurt(Vector3(4, 0, 0))
	check(Game.health == 100.0 and not player.knock(Vector3.UP * 5.0) and player.mode == Player.Mode.WALK, "aucun coup ne porte")
	level.death(1, Vector3.ZERO)
	check(level.downed.is_empty(), "et rien ne me met à terre")
	Net.vanish(false)
	check(not Net.is_vanished(1) and await _until(func() -> bool: return level.loot.things[3].holder == 1, 90), "réapparu, je ramasse de nouveau")
	santa.global_position = player.global_position + Vector3(0.4, 0, 0)
	check(santa.touches(player), "et le Père Noël me revoit")
	# Un autre admin se cache : rien ici ne doit parler de lui.
	Game.clear_items()
	Net.online = true
	Net._awaiting.append(99)
	Net._looks[99] = Look.DEFAULT
	Net._names[99] = "Lila"
	var other := _fake_player(player.global_position + Vector3(1.2, 0, 0))
	await _frames(3)
	var commands := Commands.new(main)
	check(other.visible and hud.who.rows().size() == 2 and commands._find(1, ["lila"]) == 99, "Lila est là")
	var said: Array[String] = []
	var note := func(text: String) -> void: said.append(text)
	Game.message_shown.connect(note)
	Net._vanished.rpc(99, true)
	await _frames(3)
	check(not other.visible and not other.can_fall(), "elle disparaît, et on lui passe au travers")
	check(hud.who.rows().size() == 1 and Net.seen() == [1] and Net.crew() == [1], "elle n'est plus dans la liste des joueurs")
	check(commands._find(1, ["lila"]) == 0 and commands._tpall(1, []).begins_with("0"), "ni pour les commandes")
	hud.chat.open("/tp Li")
	hud.chat.entry.caret_column = 6
	await _press(KEY_TAB)
	check(hud.chat.entry.text == "/tp Li", "Tab ne souffle pas son nom")
	await _press(KEY_ESCAPE)
	level.loot._taken(2, 99)
	level.death(99, Vector3.ZERO)
	check(level.downed.is_empty() and said.is_empty(), "aucun message ne parle d'elle %s" % [said])
	check(not santa.touches(other), "le Père Noël ne la voit pas non plus")
	check(not level.gravity._known(GravityGun.PLAYER, 99), "un gravity gun ne peut pas la trouver")
	Net._vanished.rpc(99, false)
	await _frames(3)
	check(other.visible and hud.who.rows().size() == 2, "elle peut revenir")
	Game.message_shown.disconnect(note)
	other.free()
	Net._awaiting.clear()
	Net.online = false
	# Dehors : pas de choc avec les passants.
	await _open("ski")
	level = main.level
	player = main.player
	_clear_people(level)
	await _until(func() -> bool: return level.loot.held(1, Game.SKIS) >= 0, 120)
	Net.vanish(true)
	for hidden: bool in [true, false]:
		if not hidden:
			Net.vanish(false)
		player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(4.3, 0, -200)) + Vector3.UP * 0.1))
		player.ski_speed = 11.0
		player.velocity = Vector3(0, 0, -11)
		var walker := _bring_walker(level, 0, Vector3(4.3, 0, -205))
		await _frames(40)
		check(walker.down != hidden and player.global_position.z < -205.0, "à ski, on traverse les passants" if hidden else "sinon, on les renverse")
	Net.vanish(true)
	Account.admin = false
	Account.changed.emit()
	check(not Net.vanishing and not Net.is_vanished(1), "ne plus être admin fait réapparaître")
	Net.leave()


## Tous les objets servent en survie, et pas seulement en créatif.
func _test_survival() -> void:
	await _on_foot()
	var level: Node = main.level
	var player: Player = main.player
	var garage: Vehicles = level.vehicles
	check(not Net.is_creative(1), "on est en survie")
	var here: Vector3 = level.ground(Vector3(4.3, 0, -300)) + Vector3.UP * 0.05
	for kind: String in Game.VEHICLES:
		player.place(Transform3D(Basis.IDENTITY, here))
		await _frames(3)
		Net.event("unstowed", [Game.ITEMS.find(kind), 1, 1])
		Game.add_item(kind)
		Game.selected = Game.slots.find(kind)
		_aim_at(player, level.ground(here + Vector3(0, 0, -6)))
		await _frames(3)
		player.target = null
		player.interact()
		await _frames(2)
		check(garage.all.size() == 1 and kind not in Game.items and level.loot.held(1, kind) < 0, "%s : on le pose, il quitte l'inventaire" % kind)
		if garage.all.is_empty():
			continue
		var it: Vehicle = garage.all.values()[0]
		player.place(Transform3D(Basis.IDENTITY, it.global_position + Vector3(it.spec.size.x / 2.0 + 0.8, 0.2, 0)))
		Net.request("ride", [it.id])
		check(player.vehicle == it and player.seat == 0, "%s : on le conduit" % kind)
		player.get_off()
		garage.harm(it, 999.0)
		check(garage.all.is_empty() and level.loot.things[-1].item == kind, "%s : détruit, il redevient un objet" % kind)
		level.loot.things[-1].holder = Loot.USED
		level.loot._refresh(level.loot.things.size() - 1)
		Game.clear_items()
		await _frames(2)
	await _open("chalet")
	level = main.level
	player = main.player
	level.santa.active = false
	Net.event("unstowed", [Game.ITEMS.find(Game.PORTALS), 1, 1])
	Game.add_item(Game.PORTALS)
	Game.selected = Game.slots.find(Game.PORTALS)
	player.place(Transform3D(Basis(Vector3.UP, PI / 2), Maze.world(Vector2i(2, 7)) + Vector3.UP * 0.05))
	await _frames(3)
	player.shoot(0)
	check(level.portals.all.has(1) and level.portals.all[1][0] != null, "le pistolet à portails tire")
	Net.event("unstowed", [Game.ITEMS.find(Game.GRAVITY), 1, 1])
	Game.add_item(Game.GRAVITY)
	Game.selected = Game.slots.find(Game.GRAVITY)
	level.gravity.toggle()
	await _frames(5)
	check(level.gravity.on(), "le gravity gun reste allumé")
	level.gravity.stop()
	Game.slots[Game.GEAR + 1] = Game.CAPE
	await _frames(2)
	check(player.invisible, "la cape rend invisible")
	Game.slots[Game.GEAR + 1] = ""
	await _frames(2)
	# Attrapé au volant : le véhicule reste, sans conducteur.
	var hall := Maze.world(Vector2i(6, 7))
	Net.event("parked", [80, Game.VEHICLES.find("Moto"), hall, 0.0])
	player.place(Transform3D(Basis.IDENTITY, hall + Vector3(1.2, 0.05, 0)))
	Net.request("ride", [80])
	check(player.mode == Player.Mode.RIDE, "en moto dans le chalet")
	Game.chances = 3
	level.santa.reset_to(hall + Vector3(0, 0, 1.0))
	level.santa.active = true
	check(await _until(func() -> bool: return Game.chances == 2, 300), "le Père Noël nous attrape même en moto")
	await _frames(5)
	check(level.vehicles.all[80].empty() and player.vehicle == null and player.mode == Player.Mode.WALK, "et la moto reste là, vide")
	Game.clear_items()


# --- Gravity gun et sniper --------------------------------------------------------------

func _test_gravity() -> void:
	# Jamais posé sur la carte, dans aucune phase.
	for phase: String in ["ski", "locker", "night", "chalet"]:
		await _open(phase)
		check(not main.level.loot.things.any(func(thing: Dictionary) -> bool: return thing.item == Game.GRAVITY), "%s : aucun gravity gun par terre" % phase)
	await _on_foot()
	var level: Node = main.level
	var player: Player = main.player
	var gun: GravityGun = level.gravity
	Game.add_item(Game.GRAVITY)
	await _frames(2)
	var here: Vector3 = level.ground(Vector3(4.3, 0, -300)) + Vector3.UP * 0.05
	player.place(Transform3D(Basis.IDENTITY, here))
	await _frames(5)
	_mouse(MOUSE_BUTTON_RIGHT)
	check(gun.on(), "il marche en survie")
	gun.stop()
	Net.creative[1] = true
	# Clic droit maintenu, sur une voiture.
	level.vehicles.event("parked", [1, Game.VEHICLES.find("Ferrari F40"), level.ground(Vector3(4.3, 0, -309)) + Vector3.UP * 0.1, 0.8])
	var car: Vehicle = level.vehicles.all[1]
	await _frames(30)
	_aim_at(player, car.global_position + Vector3.UP * 0.6)
	await _frames(2)
	Input.action_press("interact")
	_mouse(MOUSE_BUTTON_RIGHT)
	await _frames(5)
	check(gun.on() and gun.holds[1].color == 0 and gun.holds[1].kind == GravityGun.VEHICLE, "clic droit : un rayon bleu prend la voiture")
	var beam: Beam = gun.holds[1].beam
	var tint := func(one: Beam, i: int) -> Color: return (one._strands[i].material_override as ShaderMaterial).get_shader_parameter("tint")
	var core: Color = tint.call(beam, 1)
	var around: Color = tint.call(beam, 3)
	check(beam.visible and core.b > core.r and around.b > around.r and around.get_luminance() > core.get_luminance(), "le rayon enroulé autour est d'un bleu plus clair")
	var spiral: ShaderMaterial = beam._strands[3].material_override
	var gap: float = spiral.get_shader_parameter("coil") - spiral.get_shader_parameter("thick") - (beam._strands[1].material_override as ShaderMaterial).get_shader_parameter("thick")
	check(gap > 0.03 and beam._strands[1].material_override.shader.code.contains("shine"), "avec un espace entre les deux (%.2f m), et un éclat qui les parcourt" % gap)
	var low := car.global_position.y
	player._look(Vector2(0.4, -0.3))
	await _frames(80)
	check(car.global_position.y > low + 2.0 and car.global_position.x > 6.0, "la voiture suit le regard (%.1f m plus haut)" % (car.global_position.y - low))
	var near := car.global_position.distance_to(player.global_position)
	_mouse(MOUSE_BUTTON_WHEEL_UP, main.hud)
	_mouse(MOUSE_BUTTON_WHEEL_UP, main.hud)
	await _frames(60)
	check(car.global_position.distance_to(player.global_position) > near + 1.0 and Game.selected == 0, "la molette l'éloigne")
	Input.action_release("interact")
	await _frames(3)
	check(not gun.on(), "relâcher le clic éteint le rayon")
	check(await _until(func() -> bool: return car.is_on_floor(), 200), "et la voiture retombe")
	# Clic gauche : il tient tout seul.
	var walker := _bring_walker(level, 0, here + Vector3(0, 0, -6))
	player.place(Transform3D(Basis.IDENTITY, here))
	_aim_at(player, walker.position + Vector3.UP)
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(40)
	check(gun.on() and gun.holds[1].color == 1 and gun.holds[1].kind == GravityGun.NPC, "clic gauche : un rayon orange prend un passant, sans maintenir")
	beam = gun.holds[1].beam
	var aura: Aura = gun.holds[1].get("aura")
	check(aura != null and aura.target == walker and aura.pieces() > 0 and aura._skin.get_shader_parameter("tint") == GravityGun.COLORS[1], "un contour orange l'entoure")
	check(aura._skin.shader.code.contains("cull_front"), "seulement son tour")
	core = tint.call(beam, 1)
	around = tint.call(beam, 3)
	check(core.r > 0.9 and core.g < 0.6 and core.b < 0.3 and around.r > 0.9 and around.g > 0.8, "orange, enroulé de jaune")
	player._look(Vector2(0, -0.25))
	await _frames(50)
	check(walker.position.y > here.y + 1.0 and not walker.down, "il est soulevé (%.1f m)" % (walker.position.y - here.y))
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	check(not gun.on() and walker.down, "un second clic gauche le lâche : il tombe")
	check(aura.pieces() == 0 and walker.find_children("*", "MeshInstance3D", true, false).all(func(piece: MeshInstance3D) -> bool: return piece.is_queued_for_deletion() or piece.material_override != aura._skin), "et le contour s'en va")
	# Encore par terre, il se reprend : le corps mou pend au bout du rayon.
	await _frames(50)
	_aim_at(player, walker.body().global_position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	check(gun.holds[1].kind == GravityGun.NPC and walker.limp(), "un passant renversé se prend aussi")
	player._look(Vector2(0, -0.35))
	await _frames(60 * 5)
	check(walker.limp() and walker.body().global_position.y > here.y + 1.5, "son ragdoll est soulevé, sans se relever (%.1f m)" % (walker.body().global_position.y - here.y))
	var span := walker.body().global_position.distance_to(player.eye())
	for i in 4:
		_mouse(MOUSE_BUTTON_WHEEL_UP, main.hud)
	await _frames(60)
	check(walker.body().global_position.distance_to(player.eye()) > span + 1.2, "la molette l'éloigne")
	for i in 7:
		_mouse(MOUSE_BUTTON_WHEEL_DOWN, main.hud)
	await _frames(60)
	check(walker.body().global_position.distance_to(player.eye()) < span and gun.on(), "et le rapproche")
	_mouse(MOUSE_BUTTON_LEFT)
	check(await _until(func() -> bool: return not walker.down, 60 * 10), "lâché, il finit par se relever")
	# Dans le vide non plus, la molette ne range pas l'arme.
	player.rotation.y = PI
	player._look(Vector2(0, -1.0))
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(2)
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, main.hud)
	await _frames(2)
	check(gun.on() and gun.holds[1].kind == GravityGun.NOTHING and Game.selected == 0, "rayon allumé dans le vide, la molette ne change pas de case")
	_mouse(MOUSE_BUTTON_LEFT)
	# Un cadavre, par la jambe.
	walker.global_position = here + Vector3(0, 0, 12) # Relevé, il gênerait le rayon.
	level.on_event(1, "npc", [1, 2, 0.0, here + Vector3(0, 0, -5), Vector3.ZERO, false])
	var corpse: Corpse = level.corpses["npc:1:2"]
	await _frames(120)
	player.place(Transform3D(Basis.IDENTITY, here))
	_aim_at(player, corpse.figure.bodies()[Figure.LEG_L].global_position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	player._look(Vector2(0, -0.5))
	await _frames(60)
	check(gun.holds[1].kind == GravityGun.CORPSE and corpse.torso().global_position.y > here.y + 1.5, "un cadavre aussi, même par une jambe (%.1f m)" % (corpse.torso().global_position.y - here.y))
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(90)
	level.on_event(1, "npc_up", [1, 2])
	# Un objet posé.
	var helmet: int = level.loot.add("Casque", level.ground(here + Vector3(0, 0, 4)) + Vector3.UP * 0.15)
	player.place(Transform3D(Basis.IDENTITY, here))
	_aim_at(player, level.loot.things[helmet].node.position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	player._look(Vector2(0, -0.6))
	await _frames(40)
	var thing: Dictionary = level.loot.things[helmet]
	check(gun.holds[1].kind == GravityGun.THING and thing.node.position.y > here.y + 1.3 and thing.holder == Loot.LYING, "un objet, sans le ramasser")
	_mouse(MOUSE_BUTTON_LEFT)
	check(await _until(func() -> bool: return thing.node.position.y < here.y + 0.4, 200), "il retombe au sol")
	# Un autre joueur.
	var other := _fake_player(here + Vector3(0, 0, 5))
	other._apply(99, _state(here + Vector3(0, 0, 5)))
	await _frames(3)
	_aim_at(player, other.global_position + Vector3.UP)
	await _frames(2)
	var told := []
	var spy := func(_sender: int, what: String, args: Array) -> void: told.append([what] + args)
	Net.shared.connect(spy)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(5)
	check(gun.holds[1].kind == GravityGun.PLAYER and gun.holds[1].key == 99, "un joueur aussi")
	_mouse(MOUSE_BUTTON_LEFT)
	check(told.size() == 1 and told[0][0] == "release" and told[0][1] == GravityGun.PLAYER and told[0][2] == 99, "tous savent qu'il est lâché")
	Net.shared.disconnect(spy)
	# Renversé, il se prend encore, et chacun déplace son ragdoll.
	other.knock(Vector3(0, 2, 0))
	other._apply(99, _state(other._goal, Player.Mode.DOWN))
	await _frames(40)
	_aim_at(player, other._figure.body().global_position)
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	player._look(Vector2(0, -0.5))
	await _frames(60)
	check(gun.holds[1].kind == GravityGun.PLAYER and other._figure.body().global_position.y > here.y + 1.5, "le ragdoll d'un joueur aussi (%.1f m)" % (other._figure.body().global_position.y - here.y))
	_mouse(MOUSE_BUTTON_LEFT)
	# À l'inverse, on me tient : je ne marche plus, puis on me lance.
	var goal := here + Vector3(0, 5, -3)
	gun.hear(99, "hold", [1, GravityGun.PLAYER, 1, goal])
	check(not gun.holds.has(99), "sans en avoir un, un joueur en survie ne peut pas tricher")
	Net.creative[99] = true
	Input.action_press("back")
	for i in 60:
		gun.hear(99, "hold", [1, GravityGun.PLAYER, 1, goal])
		await _frames(1)
	_release()
	check(player.global_position.distance_to(goal - Vector3.UP * 0.9) < 0.5 and gun.holds[99].beam.visible, "tenu par un autre, je le suis malgré moi (%.1f m du but)" % player.global_position.distance_to(goal - Vector3.UP * 0.9))
	gun.hear(99, "release", [GravityGun.PLAYER, 1, goal, Vector3(0, 6, -14)])
	check(not gun.holds.has(99) and player.mode == Player.Mode.DOWN, "lancé fort, je tombe")
	await _until(func() -> bool: return player.mode == Player.Mode.WALK, 60 * 9)
	for wrong: Array in [[0, GravityGun.PLAYER, 1, Vector3(NAN, 0, 0)], [0, GravityGun.THING, 999, goal], [0, 42, 0, goal], ["x"], [0, GravityGun.PLAYER, 1, goal + Vector3(500, 0, 0)]]:
		gun.hear(99, "hold", wrong)
	check(not gun.holds.has(99), "les messages truqués sont ignorés")
	other.free()
	# Ranger l'arme éteint le rayon.
	_mouse(MOUSE_BUTTON_LEFT)
	check(gun.on(), "rayon allumé dans le vide")
	Game.selected = 1
	await _frames(3)
	check(not gun.on(), "changer de case l'éteint")
	Game.selected = 0
	# Le Père Noël.
	await _open("chalet")
	level = main.level
	player = main.player
	gun = level.gravity
	Game.clear_items()
	Game.add_item(Game.GRAVITY)
	level.santa.active = false
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(2, 7)) + Vector3.UP * 0.05))
	level.santa.global_position = player.global_position + Vector3(5, 0, 0)
	await _frames(3)
	_aim_at(player, level.santa.global_position + Vector3.UP * 1.2)
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	player._look(Vector2(0, -0.12))
	await _frames(40)
	check(gun.holds[1].kind == GravityGun.SANTA and level.santa.global_position.y > 0.3, "même le Père Noël se soulève (%.1f m)" % level.santa.global_position.y)
	_mouse(MOUSE_BUTTON_LEFT)
	check(await _until(func() -> bool: return absf(level.santa.global_position.y - Maze.ground(level.santa.global_position)) < 0.01, 120), "puis retombe sur ses pieds")
	Net.creative.clear()


## Il ne se trouve plus dans le jeu : seul un joueur créatif le fait apparaître.
func _lay_rifle(at: Vector3) -> Interactable:
	return main.level.loot.things[main.level.loot.add(_gun, at)].node


## Le Sniper Lotus : un autre modèle, les mêmes gestes.
func _try_lotus(player: Player) -> void:
	Game.clear_items()
	Game.selected = 0
	Game.add_item(Game.LOTUS)
	await _frames(3)
	var gun := player._hands[0] as Rifle
	check(gun != null and gun.kind == Game.LOTUS and gun._bolt.mesh != Rifle.shape("Culasse"), "le Sniper Lotus a son propre modèle")
	check(Rifle.shape("Corps", Game.LOTUS).get_aabb().size.x > 1.2 and Rifle.shape("Corps", Game.LOTUS).get_aabb().position.x < -0.7, "à la taille du jeu, le canon devant")
	_mouse(MOUSE_BUTTON_RIGHT)
	await _frames(3)
	check(player.scoped, "il a une lunette")
	_mouse(MOUSE_BUTTON_RIGHT)
	await _frames(3)
	var rest := gun._bolt.position.x
	_reloaded()
	_mouse(MOUSE_BUTTON_LEFT)
	check(player._kick > 0.5 and player._reload > 0.0, "il tire et se cabre")
	var back := 0.0
	for i in 70:
		await _frames(1)
		back = maxf(back, gun._bolt.position.x - rest)
	check(back > 0.07 and gun._case != null and is_equal_approx(gun._bolt.position.x, rest), "la culasse recule, éjecte l'étui et revient")


func _test_sniper() -> void:
	for phase: String in ["ski", "night", "chalet"]:
		await _open(phase)
		check(not main.level.loot.things.any(func(thing: Dictionary) -> bool: return thing.item == Game.SNIPER), "%s : aucun sniper ne traîne" % phase)
		var gleams: Array = _lay_rifle(main.level.spawn().origin + Vector3(0, 0.2, 9)).find_children("*", "Gleam", true, false)
		check(gleams.size() == 1 and gleams[0].find_children("*", "CPUParticles3D", true, false)[0].emitting, "%s : au sol, il a un contour et scintille" % phase)
	check(Gleam.EDGE.contains("cull_front") and Rifle.LOOKS.metal[1] == 1.0 and Rifle.CODE.contains("reflect(") and Rifle.shape("Corps").get_surface_count() >= 5, "un métal miroir, et un contour jaune et orange")
	await _on_foot()
	var level: Node = main.level
	var player: Player = main.player
	var hud: Hud = main.hud
	var lying := _lay_rifle(level.ground(Vector3(-20.4, 0, -360.2)) + Vector3.UP * 0.16)
	player.place(Transform3D(Basis.IDENTITY, level.ground(lying.position + Vector3(0.5, 0, 0.6)) + Vector3.UP * 0.05))
	check(await _until(func() -> bool: return player.holding() == Game.SNIPER, 90) and not lying.visible, "on le ramasse en passant")
	await _frames(3)
	check(player._hands[0] is Rifle and player._hands[0].find_children("*", "Gleam", true, false).is_empty(), "dans les mains, plus de contour")
	# Viser puis tirer.
	var here: Vector3 = level.ground(Vector3(4.3, 0, -300)) + Vector3.UP * 0.05
	player.place(Transform3D(Basis.IDENTITY, here))
	var walker := _bring_walker(level, 0, here + Vector3(0, 0, -30))
	await _frames(5)
	_mouse(MOUSE_BUTTON_RIGHT)
	await _frames(60)
	var wide := player.camera.fov
	check(player.scoped and hud._scope.visible and wide < Game.fov / 3.0, "clic droit : l'œil dans la lunette (%.1f°)" % wide)
	check(not player._hands[0].visible and hud._crosshair.self_modulate.a == 0.0, "l'arme et le viseur s'effacent")
	for i in 4:
		_mouse(MOUSE_BUTTON_WHEEL_UP, hud)
	await _frames(60)
	check(player.camera.fov < wide * 0.6 and Game.selected == 0, "la molette grossit davantage (×%.1f)" % player.power)
	var key := Vector2i(level.WALKER, 0)
	_aim_at(player, walker.position + Vector3.UP * 1.0)
	await _frames(2)
	_reloaded()
	_mouse(MOUSE_BUTTON_LEFT)
	check(level._life.get(key) == 25.0, "une balle dans le corps retire les trois quarts de la vie")
	check(player._kick > 0.5 and player._shaker._jolt > 0.3, "l'arme se cabre")
	_mouse(MOUSE_BUTTON_LEFT)
	check(level._life.get(key) == 25.0, "il faut recharger entre deux tirs")
	await _frames(30)
	_reloaded()
	_bring_walker(level, 0, here + Vector3(0, 0, -30))
	_aim_at(player, here + Vector3(0, 1.0, -30))
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT)
	check(level.corpses.has("npc:0:0"), "la deuxième le met à terre")
	walker = _bring_walker(level, 1, here + Vector3(3, 0, -30))
	_aim_at(player, walker.position + Vector3.UP * 1.62)
	await _frames(2)
	_reloaded()
	_mouse(MOUSE_BUTTON_LEFT)
	check(level.corpses.has("npc:0:1"), "dans la tête, une seule suffit")
	# Un mur arrête la balle.
	walker = _bring_walker(level, 2, here + Vector3(-3, 0, -30))
	var wall := LowPoly.solid_box(level, Vector3(4, 4, 0.4), here + Vector3(-2.5, 1.5, -20))
	_aim_at(player, walker.position + Vector3.UP)
	await _frames(3)
	_reloaded()
	_mouse(MOUSE_BUTTON_LEFT)
	check(not level._life.has(Vector2i(0, 2)) and level.shots._holes.size() > 0, "un mur arrête la balle, qui y laisse un trou")
	wall.free()
	# Un véhicule et un objet.
	level.vehicles.event("parked", [1, Game.VEHICLES.find("Ferrari F40"), here + Vector3(6, 0.1, -20), 0.8])
	var car: Vehicle = level.vehicles.all[1]
	await _frames(20)
	_aim_at(player, car.global_position + Vector3.UP * 0.6)
	await _frames(2)
	_reloaded()
	_mouse(MOUSE_BUTTON_LEFT)
	check(car.health == 100.0 - Shots.HULL, "une voiture perd %d %%" % Shots.HULL)
	_mouse(MOUSE_BUTTON_RIGHT)
	await _frames(40)
	check(not player.scoped and not hud._scope.visible and absf(player.camera.fov - Game.fov) < 3.0, "clic droit encore : on sort de la lunette")
	_mouse(MOUSE_BUTTON_RIGHT)
	Game.selected = 1
	await _frames(3)
	check(not player.scoped, "ranger l'arme aussi")
	Game.selected = 0
	await _try_lotus(player)
	Game.clear_items()
	Game.add_item(Game.SNIPER)
	# Un joueur tire sur moi.
	var other := _fake_player(here + Vector3(0, 0, -20))
	var chest := player.global_position + Vector3.UP
	var aimed := [here + Vector3(0, 1.6, -20), chest, GravityGun.PLAYER, 1]
	player._grace = 0.0
	other._apply(99, _state(here + Vector3(0, 0, -20)))
	level.shots.hear(99, aimed)
	check(Game.health == 100.0, "sans sniper en main, il ne peut pas tirer")
	other._apply(99, _state(here + Vector3(0, 0, -20), Player.Mode.WALK, 0, Game.ITEMS.find(Game.SNIPER) + 1))
	await _frames(2)
	level.shots.hear(99, [here + Vector3(0, 1.6, 200), chest, GravityGun.PLAYER, 1])
	level.shots.hear(99, [here + Vector3(0, 1.6, -20), Vector3(NAN, 0, 0), GravityGun.PLAYER, 1])
	check(Game.health == 100.0, "ni de loin, ni avec un message truqué")
	level.shots.hear(99, aimed)
	check(Game.health == 25.0 and other._figure._props[0] is Rifle, "touché, je perds 75 % de ma vie")
	level.shots.hear(99, aimed)
	check(Game.health == 25.0, "il doit recharger, lui aussi")
	Game.health = 100.0
	for i in 4:
		Game.slots[Game.GEAR + i] = Game.ARMOR[i]
	level.shots._last.clear()
	level.shots.hear(99, aimed)
	check(is_equal_approx(Game.health, 55.0), "l'armure complète en arrête 40 %% (reste %.0f)" % Game.health)
	level.shots._last.clear()
	var fell := []
	var ear := func(_sender: int, what: String, _args: Array) -> void: fell.append(what)
	Net.shared.connect(ear)
	level.shots.hear(99, [here + Vector3(0, 1.6, -20), player.global_position + Vector3.UP * 1.6, GravityGun.PLAYER, 1])
	check(fell == ["fell"], "dans la tête, on tombe malgré l'armure")
	Net.shared.disconnect(ear)
	other.free()
	# Le Père Noël est arrêté un moment, pas pour de bon.
	await _open("chalet")
	level = main.level
	player = main.player
	Game.clear_items()
	Game.add_item(Game.SNIPER)
	Game.selected = 0
	var santa: Santa = level.santa
	santa.active = false
	player.place(Transform3D(Basis(Vector3.UP, -PI / 2), Maze.world(Vector2i(2, 7)) + Vector3.UP * 0.05))
	santa.global_position = player.global_position + Vector3(8, 0, 0)
	santa.rotation.y = -PI / 2
	await _frames(3)
	check(player.cold and player._breath.is_visible_in_tree(), "il fait froid, le souffle se voit")
	player.scoped = true
	_aim_at(player, santa.global_position + Vector3.UP * 1.2)
	await _frames(3)
	check(not player._breath.is_visible_in_tree(), "mais aucune buée ne passe devant la lunette")
	santa.active = true
	_reloaded()
	_mouse(MOUSE_BUTTON_LEFT)
	check(santa.state == Santa.State.DAZED, "une balle met le Père Noël à genoux")
	var at := santa.global_position
	await _frames(60 * 4)
	check(santa.state == Santa.State.DAZED and santa.global_position.distance_to(at) < 0.1, "il ne bouge plus pendant cinq secondes")
	check(await _until(func() -> bool: return santa.state != Santa.State.DAZED, 90), "puis se relève")
	_reloaded()
	santa.global_position = player.global_position + Vector3(8, 0, 0)
	_aim_at(player, santa.global_position + Vector3.UP * 1.2)
	await _frames(3)
	_mouse(MOUSE_BUTTON_LEFT)
	check(santa.state == Santa.State.DAZED, "une deuxième balle le touche aussi")
	await _frames(60 * 3)
	_reloaded()
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(60 * 3)
	check(santa.state == Santa.State.DAZED and santa._figure.position.y < -0.2, "et une troisième, à genoux, l'y laisse cinq secondes de plus")
	santa.active = false


# --- Nature, bocal et pétales ------------------------------------------------------------

func _in_level(kind: Variant) -> Array:
	return main.level.get_children().filter(func(node: Node) -> bool: return is_instance_of(node, kind))


func _test_nature() -> void:
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	var breeze: Breeze = level.breeze
	var forces := range(400).map(func(i: int) -> float: return Breeze.gust_at(0.0, -290.0, i * 0.1))
	check(forces.min() < 0.02 and forces.max() > 0.98, "la brise tombe et se relève")
	var moved := range(40).map(func(i: int) -> float: return absf(Breeze.gust_at(12.2, -290.0, i * 0.7 + 1.0) - Breeze.gust_at(0.0, -290.0, i * 0.7)))
	check(moved.max() < 0.2, "chaque rafale avance comme les nuages (écart %.2f)" % moved.max())
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(4.3, 0, -300)) + Vector3.UP * 0.05))
	var seen := [0, 0, 0.0]
	var leaf: float = Breeze.skin("leaf").get_shader_parameter("now")
	for i in 60 * 14:
		await _frames(1)
		seen[0] = maxi(seen[0], breeze._wisps.map(func(wisp: Dictionary) -> int: return wisp.ribbon.length()).max())
		seen[1] += int(breeze._powder.emitting)
		seen[2] = maxf(seen[2], breeze.snow.gravity.x)
	check(seen[0] > 20, "des filets de vent traversent l'air (%d points)" % seen[0])
	check(breeze._wisps.all(func(wisp: Dictionary) -> bool: return wisp.ribbon.material_override.render_priority > SunShafts.PRIORITY), "ils passent devant les rayons du soleil, qui les effaceraient")
	check(seen[1] > 60 and seen[1] < 60 * 14 and seen[2] > 2.0, "la poudreuse court et les flocons filent pendant les rafales")
	check(Breeze.skin("leaf").get_shader_parameter("now") > leaf + 10.0 and level.find_children("*", "MultiMeshInstance3D", true, false).any(func(node: MultiMeshInstance3D) -> bool: return node.multimesh.mesh and node.multimesh.mesh.get_surface_count() > 0 and node.multimesh.mesh.surface_get_material(0) == Breeze.skin("leaf")), "les arbres se penchent avec elle")
	# Oiseaux.
	var birds: Birds = _in_level(Birds)[0]
	check(birds.flocks.size() >= 5, "cinq sortes d'oiseaux le jour %s" % [birds.flocks.map(func(flock: Dictionary) -> String: return flock.kind)])
	check(birds.flocks.all(func(flock: Dictionary) -> bool: return flock.multi.use_colors), "ils gardent leurs couleurs dans un navigateur, qui noircit une nuée sans teinte")
	var lowest := INF
	for flock in birds.flocks:
		for i in flock.multi.instance_count:
			for t in 60:
				lowest = minf(lowest, Birds.place(flock, i, t * 11.0).y)
	check(lowest > 20.0, "tous volent haut (jamais sous %.0f m)" % lowest)
	var before := birds.flocks.map(func(flock: Dictionary) -> Vector3: return Birds.place(flock, 0, birds._now))
	var beats := birds.flocks.map(func(flock: Dictionary) -> Color: return birds._beat(flock, 0))
	await _frames(20)
	check(range(before.size()).all(func(i: int) -> bool: return Birds.place(birds.flocks[i], 0, birds._now).distance_to(before[i]) > 0.5 and birds._beat(birds.flocks[i], 0) != beats[i]), "ils avancent et battent des ailes")
	# Papillons.
	var flies: Butterflies = _in_level(Butterflies)[0]
	var heights := []
	for i in 60:
		await _frames(5)
		for fly in flies.flies:
			heights.append(fly.pos.y - level.ground(fly.pos).y)
	check(flies.flies.size() >= 20 and heights.min() > 0.05 and heights.max() < 3.0, "des papillons volent bas (de %.1f à %.1f m)" % [heights.min(), heights.max()])
	check(flies.flies.all(func(fly: Dictionary) -> bool: return Vector2(fly.pos.x - player.global_position.x, fly.pos.z - player.global_position.z).length() < Butterflies.FAR + 12.0), "autour du joueur")
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(4.3, 0, -100)) + Vector3.UP * 0.05))
	await _frames(20)
	check(flies.flies.any(func(fly: Dictionary) -> bool: return fly.pos.distance_to(player.global_position) < Butterflies.FAR + 4.0), "ils nous suivent sur la piste")
	check(level.fireflies == null and _in_level(Fireflies).is_empty(), "aucune luciole en plein jour")
	# La nuit.
	await _open("night")
	level = main.level
	check(_in_level(Butterflies).is_empty(), "aucun papillon la nuit")
	check(_in_level(Birds)[0].flocks.any(func(flock: Dictionary) -> bool: return flock.kind == "harfang"), "des oiseaux de nuit")
	var fireflies: Fireflies = level.fireflies
	check(fireflies.swarms.size() >= 8, "des lucioles dans tout le village (%d essaims)" % fireflies.swarms.size())
	main.player.place(Transform3D(Basis.IDENTITY, level.ground(fireflies.swarms[0].at + Vector3(2, 0, 2)) + Vector3.UP * 0.05))
	await _frames(120)
	var near := fireflies._lights.filter(func(light: OmniLight3D) -> bool: return light.position.distance_to(fireflies.swarms[0].at) < 0.1)
	check(near.size() == 1 and near[0].light_energy > 0.8, "elles éclairent autour d'elles (%.1f)" % (near[0].light_energy if not near.is_empty() else 0.0))


## Un navigateur se fige trois secondes pour chaque matière que le moteur éclaire,
## la première fois qu'elle se montre : tout doit donc partager la même.
func _test_matter() -> void:
	var was := Daylight.frugal
	Daylight.frugal = true
	var noon := 0.0
	for phase: String in ["pod", "menu", "ski", "locker", "descent", "night", "chalet"]:
		if phase == "menu":
			main._title()
		else:
			await _open(phase)
		var shelf := Node3D.new()
		main.level.add_child(shelf)
		for item in Game.ITEMS:
			shelf.add_child(Loot.prop(item))
		var ghost := Figure.climber(Color.RED)
		shelf.add_child(ghost)
		ghost.fade(true)
		await _frames(3)
		var lit := _lit_skins(main.level)
		lit.erase(LowPoly._suit) # Celle du personnage, compilée une fois, derrière le noir de l'arrivée au menu.
		check(lit.size() == 1, "%s : une seule matière éclairée par le moteur %s" % [phase, lit.values()])
		check(_in_level(Ink).size() == 1, "%s : tout est cerné de noir" % phase)
		if phase == "ski":
			noon = Daylight.shade()
		elif phase == "night":
			check(Daylight.shade() < noon * 0.75, "les autres s'assombrissent la nuit (%.2f, puis %.2f)" % [noon, Daylight.shade()])
	check(Fx._chunk_material().shader.code.contains("depth_draw_never"), "l'encre ne cerne pas les flocons")
	# Ce qui s'éclaire seul suit le soleil du lieu.
	await _open("ski")
	await _frames(3)
	var sun: DirectionalLight3D = _in_level(DirectionalLight3D)[0]
	var wings: ShaderMaterial = _in_level(Birds)[0].get_child(0).material_override
	check((wings.get_shader_parameter("sun_way") as Vector3).is_equal_approx(sun.global_basis.z) and (wings.get_shader_parameter("sun_light") as Vector3).length() > 0.2, "les oiseaux sont éclairés du côté du soleil")
	Daylight.frugal = was


## Les matières de ces objets que le moteur éclaire, chacune avec un objet qui la porte.
func _lit_skins(root: Node) -> Dictionary:
	var found := {}
	for node: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		var skins: Array[Material] = [node.material_override, node.material_overlay]
		var mesh: Mesh = node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh else node.get("mesh")
		if mesh and node.material_override == null:
			for i in mesh.get_surface_count():
				skins.append(node.get_active_material(i) if node is MeshInstance3D else mesh.surface_get_material(i))
		for skin in skins:
			while skin:
				if skin is ShaderMaterial and not skin.shader.code.contains("unshaded"):
					found[skin.shader] = root.get_path_to(node)
				elif skin is BaseMaterial3D and skin.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
					found[skin] = root.get_path_to(node)
				skin = skin.next_pass
	return found


## Attraper des lucioles, s'éclairer avec, et garder le bocal.
func _test_jar() -> void:
	await _open("ski")
	check(main.level.loot.things.any(func(thing: Dictionary) -> bool: return thing.item == Game.JAR and thing.holder == Loot.LYING), "un bocal attend sur une table du village")
	await _open("night")
	var level: Node = main.level
	var player: Player = main.player
	var loot: Loot = level.loot
	var swarms: Array[Dictionary] = level.fireflies.swarms
	var jar: int = loot.things.find_custom(func(thing: Dictionary) -> bool: return thing.item == Game.JAR)
	Net.request("take", [jar])
	Game.selected = Game.slots.find(Game.JAR)
	var spot: Vector3 = swarms[0].at
	var stand := func(far: float) -> void:
		player.place(Transform3D(Basis.IDENTITY, level.ground(spot + Vector3(0, 0, far)) + Vector3.UP * 0.05))
		await _frames(4)
		_aim_at(player, spot)
		await _frames(2)
	await stand.call(9.0)
	_mouse(MOUSE_BUTTON_RIGHT)
	check(loot.things[jar].item == Game.JAR and swarms[0].away == 0.0, "de trop loin, on n'attrape rien")
	await stand.call(3.0)
	check(player._shown == "Attraper les lucioles", "de près, le jeu le propose (%s)" % player._shown)
	player.rotation.y += PI
	await _frames(2)
	_mouse(MOUSE_BUTTON_RIGHT)
	check(loot.things[jar].item == Game.JAR, "il faut les viser")
	await stand.call(3.0)
	_mouse(MOUSE_BUTTON_RIGHT)
	await _frames(45)
	check(loot.things[jar].item == Game.LIT_JAR and Game.slots[Game.selected] == Game.LIT_JAR, "clic droit : elles entrent dans le bocal")
	check(not swarms[0].node.visible and swarms[0].away > 80.0, "elles ne sont plus dans l'air")
	var shine := func(hand: int) -> float: return (player._hands[hand] as Jar).light.light_energy if player._hands[hand] is Jar and (player._hands[hand] as Jar).light else 0.0
	check(shine.call(0) > 1.0 and player._hands[0].visible, "il éclaire dans la main principale (%.1f)" % shine.call(0))
	Game.swap_slots(Game.selected, Game.OFFHAND)
	await _frames(3)
	check(player._hands[0] == null and shine.call(1) > 1.0, "et dans la seconde main (%.1f)" % shine.call(1))
	Game.swap_slots(Game.selected, Game.OFFHAND)
	Game.selected = 8
	await _frames(3)
	check(shine.call(0) == 0.0 and shine.call(1) == 0.0, "rangé, il n'éclaire plus")
	Game.selected = Game.slots.find(Game.LIT_JAR)
	var other := _fake_player(player.global_position + Vector3(2, 0, 0))
	other._apply(99, _state(other._goal, Player.Mode.WALK, 0, Game.ITEMS.find(Game.LIT_JAR) + 1))
	await _frames(2)
	check(other._figure._props[0] is Jar and other._figure._props[0].light != null, "on voit la lumière du bocal des autres")
	other.free()
	# Un seul essaim par bocal, et rien sans bocal.
	spot = swarms[1].at
	await stand.call(3.0)
	_mouse(MOUSE_BUTTON_RIGHT)
	Net.request("catch", [1])
	Net.request("catch", [99])
	Net.request("catch", ["x"])
	await _frames(3)
	check(swarms[1].away == 0.0 and swarms[1].node.visible, "un bocal plein n'en prend pas d'autres")
	var copy: Dictionary = level.snapshot()
	check(copy.swarms[0] > 0.0 and copy.swarms[1] == 0.0 and copy.loot[jar][0] == Game.LIT_JAR, "un joueur qui arrive le saura")
	swarms[0].away = 0.0
	swarms[0].node.visible = true
	level.restore(1, "", [copy])
	check(not swarms[0].node.visible and loot.things[jar].item == Game.LIT_JAR, "et le verra pareil")
	swarms[0].away = 0.05
	await _frames(10)
	check(swarms[0].node.visible and swarms[0].away == 0.0, "elles reviennent plus tard")
	# Le bocal nous suit dans le chalet.
	main.busy = false
	main.go("chalet")
	await _frames(5)
	main.level.santa.active = false
	check(Game.items == [Game.LIT_JAR] and main.level.loot.held(1, Game.LIT_JAR) == IN_CHALET, "le bocal nous suit dans le chalet, sans changer l'ordre des autres objets")
	await _open("ski")
	await _frames(40)
	check(not Game.items.has(Game.LIT_JAR), "une nouvelle partie repart sans lui")


## La souris laisse du vent et des pétales, dans tous les menus et là seulement.
func _test_petals() -> void:
	main._title()
	var hud: Hud = main.hud
	var layer: Petals = hud.petals
	var wave := func() -> void:
		layer._last = Vector2.INF
		for i in 40:
			var motion := InputEventMouseMotion.new()
			motion.position = Vector2(300.0 + i * 14.0, 300.0 + 80.0 * sin(i * 0.3))
			layer._input(motion)
			await get_tree().process_frame
	check(layer.get_index() == hud.get_child_count() - 1 and layer.mouse_filter == Control.MOUSE_FILTER_IGNORE, "au-dessus de tout, sans gêner les boutons")
	await wave.call()
	check(layer.petals.size() > 10 and layer.trail.size() > 8 and layer._strength == 1.0, "à l'accueil : une traînée et %d pétales" % layer.petals.size())
	for i in 20:
		await wave.call()
	check(layer.petals.size() <= Petals.MOST, "jamais trop de pétales (%d)" % layer.petals.size())
	await _frames(60)
	check(layer.trail.is_empty() and not layer.petals.is_empty(), "souris immobile, la traînée s'efface et les pétales tombent encore")
	check(await _until(func() -> bool: return layer.petals.is_empty(), 60 * 16), "tous finissent en bas, puis s'effacent")
	for screen: Array in [["les contrôles", func() -> void: hud._controls.pressed.emit()], ["le vestiaire", hud.show_wardrobe], ["Jouer", hud.show_together]]:
		screen[1].call()
		layer.petals.clear()
		await wave.call()
		check(layer.petals.size() > 10, "aussi dans %s" % screen[0])
	await _open("chalet")
	main.level.santa.active = false
	await _frames(40)
	check(layer.petals.is_empty() and layer.trail.is_empty(), "le menu fermé, tout s'est effacé")
	await wave.call()
	check(layer.petals.is_empty() and layer.trail.is_empty(), "en jeu, la souris ne laisse rien")
	for screen: Array in [["la pause", main._pause, hud.go_back], ["l'inventaire", hud.hotbar.open, hud.hotbar.close], ["le chat", hud.chat.open.bind(""), hud.chat.close]]:
		screen[1].call()
		await wave.call()
		check(layer.petals.size() > 10, "aussi dans %s" % screen[0])
		screen[2].call()
		await _frames(40)
	# Rouge partout, sauf dans l'inventaire : la couleur de son rang.
	check(layer.tint.call() == Petals.RED, "rouge")
	hud.hotbar.open()
	check(layer.tint.call() == Tiers.color(hud.hotbar.tier()), "de la couleur du rang dans l'inventaire")
	layer.petals.clear()
	await wave.call()
	check(layer.petals.size() > 5, "des pétales y tombent")
	hud.hotbar.close()
	# Il prend feu, brûle lentement, puis disparaît.
	var lit := {"age": 0.0, "wait": 1.0, "burn": 3.0}
	var parts := []
	for age: float in [0.5, 2.5, 4.0]:
		lit.age = age
		parts.append(Petals.burnt(lit))
	check(parts[0] == 0.0 and is_equal_approx(parts[1], 0.5) and parts[2] == 1.0 and Petals.BURN.x >= 2.0, "il brûle lentement jusqu'au bout")
	# Un pétale tombe comme une plume : lentement, en se balançant.
	var petal := {"at": Vector2(600, 0), "vel": Vector2.ZERO, "swing": 0.3, "rate": 2.6, "turn": 0.0, "spin": 0.2, "flip": 0.0, "size": 9.0, "age": 0.0, "down": 0.0}
	var fastest := 0.0
	var turns := 0
	var side := 0.0
	var frames := 0
	while petal.down == 0.0 and frames < 2000:
		Petals.fall(petal, 1.0 / 60.0, 720.0)
		fastest = maxf(fastest, petal.vel.y)
		if side != 0.0 and signf(petal.vel.x) != signf(side) and petal.vel.x != 0.0:
			turns += 1
		side = petal.vel.x
		frames += 1
	check(frames > 60 * 4 and fastest < 200.0, "il met %.1f s à tomber, sans jamais prendre de vitesse (%.0f px/s)" % [frames / 60.0, fastest])
	check(turns >= 3 and absf(petal.at.x - 600.0) < 300.0, "en se balançant de gauche à droite (%d fois)" % turns)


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
	Net.chat_received.connect(func(_author: String, text: String, color: Color, _admin: bool, _tier: int) -> void:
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
	await as_chief.call("/pseudo block " + secret + "x")
	check(lines[-1].contains("de nouveau"), "refaire la commande le débloque (%s)" % lines[-1])
	Account.token = mine
	await Account.refresh()
	check(await Account.rename(secret + "w") == "" and await Account.rename(secret + "x") == "", "il peut changer de pseudo")
	await as_chief.call("/pseudo block " + secret + "x")
	Account.token = mine
	await Account.refresh()
	check(await Account.rename(secret + "y") != "", "une troisième fois le bloque encore")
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
	# Le classement : tout le monde en LT5, et seul un admin y touche.
	var ranks: Dictionary = await Account.ask({"op": "ranking", "token": Account.token})
	var mine: Array = ranks.get("list", []).filter(func(who: Dictionary) -> bool: return who.get("me") == true)
	check(ranks.has("ok") and mine.size() == 1 and mine[0].name == "Scorpion" and mine[0].tier == 9 and mine[0].admin == true and mine[0].has("id"), "le classement, chacun en LT5 au départ %s" % [mine])
	check((await Account.ask({"op": "tier", "token": Account.token, "id": mine[0].id, "tier": 10})).has("error") and (await Account.ask({"op": "tier", "token": Account.token, "id": mine[0].id, "tier": 1.5})).has("error"), "un rang qui n'existe pas est refusé")
	check((await Account.ask({"op": "tier", "token": Account.token, "id": "personne", "tier": 1})).get("error") == "unknown", "un joueur inconnu aussi")
	var ranking: Ranking = main.hud.ranking
	await ranking.refresh()
	await ranking.place(mine[0].id, 0)
	check(ranking.rows[0].chips.get_child_count() == 1, "un admin change un rang")
	await _until(func() -> bool: return Account.tier == 0, 600)
	check(Account.tier == 0 and Net.tier(Net.me()) == 0, "il suit le joueur")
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
	var seen_by_all: Dictionary = await Account.ask({"op": "ranking", "token": Account.token})
	check(seen_by_all.has("ok") and seen_by_all.list.any(func(who: Dictionary) -> bool: return who.name == "Scorpion" and who.tier == 0) and not seen_by_all.list.any(func(who: Dictionary) -> bool: return who.has("id")), "tous voient le classement, sans les numéros")
	check((await Account.ask({"op": "tier", "token": Account.token, "id": mine[0].id, "tier": 9})).get("error") == "admin", "un joueur ne peut changer aucun rang")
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
	Game.look[Look.SKIN] = who % 2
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
			if main.level.loot.things[0].holder == Loot.HIDDEN: # Selon le tirage, il est enfermé.
				main.level.loot.reveal(0)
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
	# Le 2 ne part que quand les autres, peut-être plus lents à charger, l'ont vu.
	await wait.call(7.0 if who == 2 else 1.5)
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


## Portée, viseur rouge, charge, recul en courant et coup critique.
func _test_punch() -> void:
	await _open("chalet")
	var level: Node = main.level
	var player: Player = main.player
	var hud: Hud = main.hud
	level.santa.active = false
	hud.hide_menu()
	var hall := Maze.world(Vector2i(3, 7)) + Vector3.UP * 0.05
	var facing := Transform3D(Basis(Vector3.UP, -PI / 2), hall)
	player.place(facing)
	var other := _fake_player(hall + Vector3(2.9, 0, 0))
	var stand := func(where: Vector3) -> void:
		other._goal = where
		other.global_position = where
	await _frames(3)
	check(player.foe == [other] and hud.aim_color() == Hud.HIT and hud._bar_seen == 0.0, "à 2,9 m, le viseur devient rouge, sans barre de charge")
	stand.call(hall + Vector3(3.2, 0, 0))
	await _frames(3)
	check(player.foe.is_empty() and hud.aim_color() != Hud.HIT, "à 3,2 m, c'est trop loin")
	stand.call(hall + Vector3(2.0, 0, 0))
	player.rotation.y += 0.6
	await _frames(3)
	check(player.foe.is_empty(), "viser à côté ne suffit pas")
	player.place(facing)
	var wall := LowPoly.solid_box(level, Vector3(0.1, 3, 2), hall + Vector3(1.0, 1, 0))
	await _frames(3)
	check(player.foe.is_empty(), "un mur protège")
	wall.free()
	Game.slots[Game.selected] = Game.SNIPER
	await _frames(3)
	check(player.foe.is_empty(), "avec le sniper, on tire : pas de viseur rouge")
	Game.slots[Game.selected] = ""
	await _frames(3)
	var hits := []
	var spy := func(_sender: int, what: String, args: Array) -> void:
		if what == "hit":
			hits.append(args)
	Net.shared.connect(spy)
	player.punch()
	player.punch()
	check(hits.size() == 2 and hits[0][2] == Punch.DAMAGE and hits[1][2] < Punch.DAMAGE * 0.3, "on peut toujours taper, mais sans charge le coup est faible")
	await _frames(12)
	check(player.charge() > 0.2 and player.charge() < 0.5 and hud._charge < 0.5 and hud._bar_seen == 1.0, "la barre se remplit (%.2f)" % player.charge())
	player.punch()
	check(hits[2][2] > hits[1][2] and hits[2][2] < Punch.DAMAGE, "à moitié chargé, entre les deux")
	await _frames(45)
	check(player.charge() == 1.0, "puis elle est pleine")
	await _frames(20)
	check(hud._bar_seen == 0.0 and not player.foe.is_empty(), "et disparaît, même en visant quelqu'un")
	# En courant, chargé : la cible recule davantage.
	player._sprinting = true
	player.punch()
	player.punch()
	player._sprinting = false
	var far := func(push: Vector3) -> float: return Vector2(push.x, push.z).length()
	check(far.call(hits[3][1]) > far.call(hits[0][1]) * 1.5 and is_equal_approx(far.call(hits[4][1]), far.call(hits[0][1])), "courir pousse plus loin, seulement si la barre est pleine")
	# Critique : pendant la descente d'un saut, pas pendant la montée.
	await _frames(45)
	check(player.is_on_floor(), "les pieds au sol")
	var glints := func() -> int: return get_tree().get_nodes_in_group("critical").size()
	player.jump()
	await _frames(4)
	player.punch()
	check(hits[5][3] == false and glints.call() == 0, "en montant, un coup ordinaire")
	check(await _until(func() -> bool: return player.plunging() and player.global_position.y < hall.y + 0.7, 60), "puis on redescend")
	player._punch_wait = 0.0
	player.punch()
	check(hits[6][3] == true and is_equal_approx(hits[6][2], Punch.DAMAGE * Punch.CRITICAL), "en descendant, un coup critique fait plus mal")
	check(get_tree().get_nodes_in_group("critical").all(func(p: CPUParticles3D) -> bool:
		var shade: Color = p.color_initial_ramp.sample(0.5) if p.color_initial_ramp else p.color
		return shade.r > 4.0 * shade.g and shade.r > 4.0 * shade.b), "rouges")
	check(glints.call() == 2, "des étoiles jaillissent de la cible")
	var wide: float = (other._figure as Hero)._boxes[0].x / 2.0
	check(get_tree().get_nodes_in_group("critical").all(func(p: CPUParticles3D) -> bool: return p.emission_sphere_radius > wide + 0.1 and p.global_position.distance_to(other.global_position + Vector3.UP * 1.1) < 0.1), "autour de son corps, pas dedans")
	check(_scattered(get_tree().get_nodes_in_group("critical")), "et se dispersent vraiment")
	var before := level.find_children("*", "CPUParticles3D", true, false)
	Fx.explosion(level, hall)
	level.shots._flash(hall)
	level.shots._impact(hall, Vector3.UP, false)
	await _frames(5)
	check(_scattered(level.find_children("*", "CPUParticles3D", true, false).filter(func(p: Node) -> bool: return p not in before)), "comme les flammes d'une explosion et l'éclair du sniper")
	await _until(func() -> bool: return player.is_on_floor(), 60)
	await _frames(2)
	check(not player.plunging(), "plus après l'atterrissage")
	Net.shared.disconnect(spy)
	# Celui qui reçoit borne ce qu'on lui annonce.
	Game.health = 100.0
	player._grace = 0.0
	main._on_shared(99, "hit", [1, Vector3.ZERO, 2.0, false])
	check(hud._health._shake > 0.4 and hud._health.sway().length() > 0.0, "la barre de vie tremble")
	check(is_equal_approx(Game.health, 98.0), "un coup faible retire peu de vie")
	main._on_shared(99, "hit", [1, Vector3.ZERO, 5000.0, false])
	check(is_equal_approx(Game.health, 88.0), "un coup truqué ne dépasse pas le possible")
	main._on_shared(99, "hit", [1, Vector3.ZERO, NAN, true])
	check(is_equal_approx(Game.health, 78.0), "ni un coup illisible")
	check(Punch.most(20, false) < Punch.DAMAGE * 0.4 and Punch.most(9999, false) == Punch.DAMAGE, "l'hôte limite les coups trop rapprochés")
	other.free()
	# Les passants aussi, et le recul en courant les emmène plus loin.
	await _open("ski")
	level = main.level
	player = main.player
	Game.clear_items()
	player.set_mode(Player.Mode.WALK)
	_clear_people(level)
	var here: Vector3 = level.ground(Vector3(0, 0, -250))
	player.place(Transform3D(Basis.IDENTITY, here + Vector3.UP * 0.05))
	var who: Dictionary = level._list(0)[0]
	who.home = level.ground(here + Vector3(0, 0, -2.6))
	who.goal = who.home
	level._bring(0, who, who.home)
	await _frames(3)
	check(player.foe.size() == 3 and player.foe[0] == 0 and hud.aim_color() == Hud.HIT, "le viseur rougit aussi sur un passant")
	Net.request("npc_hit", player.foe + [Vector3(0, 2.8, -4.5), 15.0, true])
	check(level._life[Vector2i(0, 0)] == 85.0 and glints.call() >= 2, "un critique le blesse davantage, avec ses étoiles")
	Net.request("npc_hit", [0, 0, who.node.position, Vector3.ZERO, 10.0, false])
	check(level._life[Vector2i(0, 0)] > 80.0, "deux coups pleins d'affilée : le second ne compte presque pas")


## Tomber de haut fait mal, à tous ; sauter, courir et glisser soulèvent de la poussière.
func _test_falls() -> void:
	await _on_foot()
	var level: Node = main.level
	var player: Player = main.player
	var here: Vector3 = level.ground(Vector3(4.3, 0, -300)) + Vector3.UP * 0.05
	var drop := func(high: float) -> float:
		Game.health = Game.MAX_HEALTH
		player.place(Transform3D(Basis.IDENTITY, here + Vector3.UP * high))
		await _frames(3)
		await _until(func() -> bool: return player.is_on_floor() or player.mode != Player.Mode.WALK, 300)
		return Game.MAX_HEALTH - Game.health
	var low: float = await drop.call(2.0)
	check(low < 0.01, "deux mètres : aucun mal")
	var middle: float = await drop.call(5.0)
	var high: float = await drop.call(9.0)
	check(middle > 10.0 and middle < 45.0 and high > middle + 20.0 and high < 100.0, "plus on tombe de haut, plus on a mal (5 m : %.0f, 9 m : %.0f)" % [middle, high])
	Net.creative[1] = true
	var safe: float = await drop.call(9.0)
	check(safe == 0.0, "rien en mode créatif")
	Net.creative.clear()
	# Un saut ne fait jamais mal, même en descendant une piste à ski.
	Game.health = Game.MAX_HEALTH
	player.place(Transform3D(Basis.IDENTITY, here))
	await _frames(5)
	get_tree().get_nodes_in_group("puffs").all(func(old: Node) -> bool: old.free(); return true)
	player.jump()
	await _frames(3)
	var puffs := func() -> int: return get_tree().get_nodes_in_group("puffs").size()
	check(puffs.call() == 1, "un saut soulève un nuage de poussière")
	await _until(func() -> bool: return player.is_on_floor(), 120)
	await _frames(2)
	check(puffs.call() >= 1 and Game.health == Game.MAX_HEALTH, "retomber aussi, sans mal")
	check(not player.dust._run.emitting, "immobile : pas de traînée")
	Input.action_press("forward")
	await _frames(30)
	check(not player.dust._run.emitting, "en marchant non plus")
	Input.action_press("run")
	await _frames(20)
	check(player.dust._run.emitting and not player.dust._slide.emitting, "en courant, une traînée")
	player.skid.start(-player.basis.z, Player.RUN_SPEED)
	await _frames(5)
	check(player.dust._slide.emitting and not player.dust._run.emitting, "en glissant, une plus grosse")
	_release()
	player.skid.stop()
	await _frames(30)
	check(not player.dust._slide.emitting and not player.dust._run.emitting, "elle s'arrête avec nous")
	# Celle des autres.
	var other := _fake_player(here + Vector3(2, 0, 0))
	var running := _state(here + Vector3(2, 0, 0))
	running[5] = Player.RUN_SPEED
	other._apply(99, running)
	other._apply(99, running)
	await _frames(2)
	check(other.dust._run.emitting, "on voit la poussière des autres")
	other._apply(99, _state(here + Vector3(2, 0, 0), Player.Mode.WALK, 32))
	await _frames(2)
	check(other.dust._slide.emitting, "aussi quand ils glissent")
	other.free()
	# Un ragdoll qui tombe de haut se blesse : moi, ou un passant.
	player.place(Transform3D(Basis.IDENTITY, here))
	player._grace = 0.0
	player.knock(Vector3(0, 17, 0))
	await _until(func() -> bool: return Game.health < Game.MAX_HEALTH, 400)
	check(Game.health < 80.0, "renversé puis retombé de haut, j'ai mal (%.0f)" % Game.health)
	var walker := _bring_walker(level, 0, here + Vector3(0, 0, -6))
	walker.knock(Vector3(0, 17, 0))
	await _until(func() -> bool: return level._life.get(Vector2i(0, 0), 100.0) < 100.0, 400)
	check(level._life.get(Vector2i(0, 0), 100.0) < 95.0, "un passant aussi (%.0f)" % level._life.get(Vector2i(0, 0), 100.0))
	# De très haut, on meurt.
	await _until(func() -> bool: return player.mode == Player.Mode.WALK, 600)
	player._grace = 0.0
	var ends := [0]
	var spy := func(_sender: int, what: String, _args: Array) -> void: ends[0] += int(what == "fell")
	Net.shared.connect(spy)
	await drop.call(24.0)
	Net.shared.disconnect(spy)
	check(ends[0] == 1, "vingt-quatre mètres : mortel")


## Le sang est un liquide : une seule nappe lisse, qui reflète ce qui l'entoure.
func _test_blood() -> void:
	await _open("chalet")
	var blood := Blood.new()
	main.level.add_child(blood)
	var code := Blood._shader.code
	check(code.contains("unshaded") and code.contains("hint_screen_texture") and code.contains("reflect("), "il reflète l'image autour de lui")
	check(blood.multimesh.mesh is QuadMesh, "sa forme vient du shader, pas de facettes")
	check(code.contains("MOST = %d;" % Blood.MOST) and code.contains("POOLS = %d;" % Blood.POOLS), "le shader compte les taches comme le jeu")
	blood.smear(Vector3(1, 0, 0), Vector3(2, 0, 0), Vector3.UP, 0.1, 0.2)
	var plate := Blood.plate(Vector3(1, 0, 0), Vector3(2, 0, 0), Vector3.UP, 0.2)
	check(plate.origin.distance_to(Vector3(1.5, 0, 0)) < 0.05 and plate.basis.z.length() > 0.7 and plate.basis.x.length() > 0.28, "la plaque couvre toute la traînée")
	check(blood._field.get_pixel(0, 0).a == 0.1 or is_equal_approx(blood._field.get_pixel(0, 0).a, 0.1), "le shader connaît ses rayons")
	var first := blood.pool(Vector3.ZERO, Vector3.UP)
	blood.grow(first, Vector3.ZERO, Vector3.UP, 0.8)
	check(blood._pools == [1] and is_equal_approx(blood._field.get_pixel(first, 1).a, 0.8), "une flaque grandit")
	for i in Blood.POOLS + 2:
		blood.pool(Vector3(i, 0, 3), Vector3.UP)
	check(blood._pools.size() == Blood.POOLS and first not in blood._pools, "les vieilles flaques redeviennent des taches ordinaires")
	for i in Blood.MOST:
		blood.smear(Vector3(i, 0, 0), Vector3(i + 1, 0, 0), Vector3.UP, 0.1, 0.1)
	check(blood.size() == Blood.MOST and blood._pools.is_empty(), "leur nombre est limité, les plus anciennes sont reprises")


## Avec explosiveness à 1, Godot laisse toutes les particules au centre du décor :
## on ne voit rien. Sans écran, il ne calcule pas leur place : on vérifie le réglage.
func _scattered(bursts: Array) -> bool:
	return not bursts.is_empty() and bursts.all(func(p: CPUParticles3D) -> bool: return p.explosiveness < 1.0)


## Textes en relief et version affichée.
func _test_letters() -> void:
	main._title()
	await _frames(2)
	var hud: Hud = main.hud
	check(hud._version.text == "V" + str(ProjectSettings.get_setting("application/config/version")), "la version : %s" % hud._version.text)
	var box := hud._version.get_global_rect()
	check(hud._version.is_visible_in_tree() and box.position.x < 30 and box.end.y > hud._root.size.y - 30, "en bas à gauche")
	for label: Label in [hud._objective, hud._message, hud._note]:
		check(label.label_settings.stacked_shadow_count > 0, "%d : texte en relief" % label.label_settings.font_size)
	await _open("ski")
	hud.hide_menu()
	await _frames(2)
	check(not hud._version.is_visible_in_tree(), "seulement au menu principal : pas en jeu")
	main._pause()
	await _frames(2)
	check(not hud._version.is_visible_in_tree(), "ni en pause")
	main._on_play()
	var signs: Array = main.level.find_children("*", "Label3D", false, false)
	check(not signs.is_empty() and signs.all(func(sign: Node) -> bool: return sign.get_child_count() == 3), "les panneaux ont une épaisseur")
	Fonts.rewrite(signs[0], "42")
	check((signs[0].get_child(2) as Label3D).text == "42", "qui suit leur texte")


## On ne traverse plus personne : ni les autres joueurs, ni les passants.
func _test_crowd() -> void:
	await _on_foot()
	var level: Node = main.level
	var player: Player = main.player
	var here: Vector3 = level.ground(Vector3(4, 0, -300))
	var other := _fake_player(here + Vector3(0, 0, -2))
	other._apply(99, _state(level.ground(here + Vector3(0, 0, -2))))
	player.place(Transform3D(Basis.IDENTITY, here + Vector3.UP * 0.05))
	await _frames(5)
	Input.action_press("forward")
	await _frames(90)
	var gap := player.global_position.distance_to(other.global_position)
	check(gap > Player.TOUCH - 0.12 and player.global_position.z > other.global_position.z, "un autre joueur arrête celui qui marche vers lui (%.2f m)" % gap)
	other._apply(99, _state(other._goal, Player.Mode.WALK, 1))
	await _frames(30)
	check(player.global_position.z > other.global_position.z, "invisible sous sa cape, il barre encore le passage")
	Net.vanished[99] = true
	await _frames(60)
	check(player.global_position.z < other.global_position.z - 1.0, "en vanish, on passe à travers lui")
	Net.vanished.erase(99)
	_release()
	# L'un dans l'autre, à la même place : on se dégage sans rester coincé.
	player.place(Transform3D(Basis.IDENTITY, other.global_position))
	await _frames(40)
	gap = Vector2(player.global_position.x - other.global_position.x, player.global_position.z - other.global_position.z).length()
	check(gap > Player.TOUCH - 0.08, "deux joueurs au même endroit s'écartent (%.2f m)" % gap)
	other.queue_free()
	here = level.ground(Vector3(4, 0, -310))
	var walker := _bring_walker(level, 0, here + Vector3(0, 0, -2))
	player.place(Transform3D(Basis.IDENTITY, here + Vector3.UP * 0.05))
	await _frames(5)
	Input.action_press("forward")
	await _frames(90)
	check(player.global_position.z > walker.position.z + 0.45, "un passant aussi arrête celui qui marche vers lui")
	_release()
	level._crowd[0].goal = here + Vector3(0, 0, 6)
	level._crowd[0].speed = 1.5
	player.place(Transform3D(Basis.IDENTITY, level.ground(here) + Vector3.UP * 0.05))
	await _frames(60)
	check(walker.position.distance_to(player.global_position) > 0.55, "un passant ne traverse pas un joueur immobile")


## « Sauter » maintenu : on saute en boucle.
func _test_hops() -> void:
	await _on_foot()
	var level: Node = main.level
	var player: Player = main.player
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(4, 0, -300)) + Vector3.UP * 0.05))
	await _frames(20)
	var press := InputEventAction.new()
	press.action = "jump"
	press.pressed = true
	Input.action_press("jump")
	player._unhandled_input(press)
	var count := [0, false]
	for i in 200:
		await get_tree().physics_frame
		var air := not player.is_on_floor()
		if air and not count[1]:
			count[0] += 1
		count[1] = air
	check(count[0] >= 4, "la touche maintenue, on saute en boucle (%d sauts)" % count[0])
	Input.action_release("jump")
	await _frames(60)
	check(player.is_on_floor() and not player._hopping, "relâchée, on reste au sol")
	Input.action_press("jump") # Déjà enfoncée avant de pouvoir sauter, par exemple en se levant.
	await _frames(20)
	check(player.is_on_floor(), "sans nouvel appui, on ne saute pas")
	_release()
	# Le sniper pendant une roulade, une glissade et une course.
	Game.slots[0] = Game.SNIPER
	Game.selected = 0
	await _frames(3)
	player._peer_in(true)
	player.tumble()
	await _frames(4)
	check(player.dash.kind == Dash.ROLL and player.scoped, "on vise pendant une roulade")
	_reloaded()
	player._snipe()
	check(player._reload > 0.0 and player._kick > 0.9, "et on tire")
	await _until(func() -> bool: return player.dash.kind == Dash.NONE, 90)
	check(player.scoped, "la lunette ne se ferme pas à la fin")
	player.skid.start(Vector3.FORWARD, 5.0)
	await _frames(5)
	_reloaded()
	player._snipe()
	check(player.skid.on and player.scoped and player._kick > 0.9, "on vise et on tire en glissant")
	player.skid.stop()
	Input.action_press("forward")
	Input.action_press("run")
	await _frames(20)
	check(player._sprinting and player.scoped, "et en courant")
	_release()


## /invsee, l'inventaire d'un autre, et ce que Tab propose.
func _test_peek() -> void:
	await _open("chalet")
	var level: Node = main.level
	var hud: Hud = main.hud
	level.santa.active = false
	level.loot.set_physics_process(false)
	Account.admin = true
	var said: Array = []
	var reply := func(message: Array) -> void: said.append(message)
	for item: String in [Game.JAR, Game.SNIPER]:
		Net.request("gain", [Game.ITEMS.find(item), 12 if item == Game.JAR else -1])
	check(Game.slots[12] == Game.JAR and Game.slots[0] == Game.SNIPER and level.loot.held(1, Game.JAR) >= 0, "un objet reçu va dans la case demandée")
	# Chez le joueur regardé.
	Net.peek._obey(["look"], reply)
	check(said[-1][0] == "slots" and said[-1][1][12] == Game.JAR, "l'admin voit ses cases")
	Net.peek._obey(["take", 0, Game.JAR], reply)
	check(Game.slots[0] == Game.SNIPER and said.size() == 1, "une case qui a changé entre-temps n'est pas vidée")
	Net.peek._obey(["take", 12, Game.JAR], reply)
	check(Game.slots[12].is_empty() and level.loot.held(1, Game.JAR) < 0 and said[-1] == ["gave", Game.JAR], "l'admin prend : l'objet part de son sac et de la liste %s" % [said[-1]])
	Net.peek._obey(["put", 20, Game.LIT_JAR], reply)
	check(Game.slots[20] == Game.LIT_JAR, "l'admin donne")
	Net.peek._obey(["swap", 20, 3], reply)
	check(Game.slots[3] == Game.LIT_JAR and Game.slots[20].is_empty(), "l'admin range")
	Net.peek._obey(["drop", 3, Game.LIT_JAR], reply)
	check(Game.slots[3].is_empty() and said[-1][0] == "gave" and said.size() == 2, "l'admin supprime")
	for wrong: Array in [["take", 99, Game.JAR], ["put", 2, "Rien"], ["swap", -1, 3], ["take"], ["put", "a", 4]]:
		Net.peek._obey(wrong, reply)
	check(said.size() == 2 and Game.items == [Game.SNIPER], "une demande abîmée est ignorée")
	# Sans admin, l'hôte refuse d'ajouter ou de retirer un objet à un invité.
	level.loot.request(77, "gain", [0, -1])
	check(level.loot.carried(77).is_empty(), "un joueur ne peut pas se donner d'objets")
	Net.granted[77] = true
	level.loot.request(77, "gain", [0, -1])
	check(level.loot.carried(77).size() == 1, "sauf si un admin a ouvert son inventaire")
	Net.granted.clear()
	# Chez l'admin : la fenêtre.
	Net.peek.look(1)
	await _frames(3)
	check(hud.rummage.visible and Game.ui_open and Net.peek.title == Net.title(1), "/invsee ouvre une fenêtre")
	var theirs: Array = []
	theirs.resize(Game.slots.size())
	theirs.fill("")
	theirs[4] = "Fusible"
	Net.peek._answer(["slots", theirs, theirs.map(func(item: String) -> int: return int(not item.is_empty()))])
	await _frames(2)
	check(hud.rummage.item_in(4) == "Fusible" and hud.rummage.item_in(Rummage.SEEN) == Game.SNIPER, "le sien en haut, le mien en bas")
	for i in Rummage.SEEN * 2:
		if hud.rummage.cell_at(hud.rummage.cell(i).get_center()) != i or not hud.rummage.frame().encloses(hud.rummage.cell(i)):
			check(false, "case %d mal placée" % i)
	Net.peek._coming = 7
	Net.peek._answer(["gave", "Fusible"])
	check(Game.slots[7] == "Fusible", "ce que j'ai pris arrive où je l'ai lâché")
	await _press(KEY_ESCAPE)
	check(not hud.rummage.visible and not Net.peek.active and not Game.ui_open and not hud.menu_open(), "Échap la ferme")
	# Tab.
	var chat: ChatBox = hud.chat
	var typed := func(text: String) -> String:
		chat.close()
		chat.open(text)
		await _press(KEY_TAB)
		return chat.entry.text
	check(await typed.call("/inv") in ["/invite", "/invsee"], "Tab complète le nom d'une commande")
	var first := chat.entry.text
	await _press(KEY_TAB)
	check(chat.entry.text != first and chat.entry.text in ["/invite", "/invsee"], "Tab encore : la suivante")
	check(await typed.call("/scr") == "/screamer ", "une seule possible : on passe à la suite")
	check(await typed.call("/phase ch") == "/phase chalet", "et ses valeurs")
	check(await typed.call("/donner tout") == "/donner tout", "une valeur complète ne change pas")
	check(await typed.call("/") == "/aide" and chat._hint.text.ends_with("…"), "« / » seul les propose toutes")
	Account.admin = false
	check(await typed.call("/scr") == "/scr", "un joueur ne se voit pas proposer les commandes d'admin")
	Account.admin = true
	await _press(KEY_ESCAPE)
	Game.clear_items()
	# Caché, on voit les autres cachés ; en créatif, ceux qui portent la cape.
	var other := _fake_player(main.player.global_position + Vector3(1.2, 0, 0))
	other._apply(99, _state(other._goal, Player.Mode.WALK, 1))
	await _frames(2)
	check(not other.visible, "la cape cache un joueur")
	Net.creative[1] = true
	await _frames(2)
	check(other.visible and other._figure.pieces()[0].material_override == Figure.mist(), "en créatif, on le voit, à moitié transparent")
	Net.vanished[99] = true
	await _frames(2)
	check(not other.visible, "mais pas un admin caché")
	Net.vanished[1] = true
	other._apply(99, _state(other._goal))
	await _frames(2)
	check(other.visible and other._figure.pieces()[0].material_override == Figure.mist() and not other.can_fall(), "caché moi aussi, je le vois")
	Net.vanished.clear()
	await _frames(2)
	check(other.visible and other._figure.pieces()[0].material_override == null, "revenu, il est de nouveau opaque")
	other.free()
	Account.admin = false
	Net.creative.clear()
	# Autant de joueurs qu'on veut : chacun a sa place.
	await _open("ski")
	var places := {}
	for slot in 32:
		places[main.level.spawn_offset(slot)] = true
	check(places.size() == 32, "trente-deux joueurs partent sans se superposer")


## far_1, admin, joue seul ; far_2 aussi. Puis ils se retrouvent, et la connexion tombe.
func _test_far(admin: bool) -> void:
	print("== far ", "admin" if admin else "joueur")
	const CODE := "565656"
	var lines: Array[String] = []
	Net.chat_received.connect(func(_author: String, text: String, _color: Color, _admin: bool, _tier: int) -> void: lines.append(text))
	var told := func(text: String) -> bool: return lines.any(func(line: String) -> bool: return line.contains(text))
	var wait := func(seconds: float) -> void: await get_tree().create_timer(seconds).timeout
	if admin: # Le même compte que online_host, qui le crée s'il tourne aussi.
		for i in 4:
			await wait.call(2.5)
			if await Account.login("Craftor", "motdepasse") == "":
				break
		if Account.token.is_empty():
			await Account.register("Craftor", "motdepasse")
		check(Account.admin, "l'admin est connecté")
	else:
		check(await Account.guest("Lointain") == "", "le joueur est connecté")
	Net.travel("ski")
	await _in_phase("ski")
	main.level.loot.set_physics_process(false)
	var peek := Net.peek
	if admin:
		for i in 12:
			lines.clear()
			Net.chat("/invsee Lointain")
			await wait.call(1.5)
			if peek.active:
				break
		check(peek.active and not Net.online, "/invsee : le serveur trouve un joueur d'une autre partie")
		check(await _until(func() -> bool: return Game.JAR in peek.theirs, 60 * 40), "son inventaire arrive")
		var at := peek.theirs.find(Game.JAR)
		peek.take(at, 5)
		check(await _until(func() -> bool: return Game.slots[5] == Game.JAR, 600) and await _until(func() -> bool: return Game.JAR not in peek.theirs, 600), "l'objet passe d'une partie à l'autre")
		await wait.call(0.5)
		peek.give(5, 13)
		check(await _until(func() -> bool: return not peek.theirs.is_empty() and peek.theirs[13] == Game.JAR, 600) and Game.JAR not in Game.slots, "et revient")
		peek.stop()
		var noise := Image.create(500, 400, false, Image.FORMAT_RGB8)
		for i in 60000:
			noise.set_pixel(randi() % 500, randi() % 400, Color(randf(), randf(), randf()))
		var made := Reel.from_bytes(noise.save_png_to_buffer())
		main.screamer.chooser = func(_title: String) -> Variant: return made
		Net.chat("/screamer Lointain")
		check(await _until(func() -> bool: return told.call("le voit en ce moment"), 60 * 40), "/screamer aussi (%d Ko)" % (made.weight() / 1024))
		check(await _room_open(CODE), "l'autre a ouvert une partie")
		await wait.call(9.0) # Il teste une coupure, seul.
		check(Net.join_online(CODE), "on le rejoint")
		check(await _until(func() -> bool: return Net.peers().size() == 2 and _other() != null and _other().visible, 1800), "ensemble")
		check(await _until(func() -> bool: return Net.is_host(), 1800), "sa connexion tombe : je deviens l'hôte")
		# Le relais annonce le nouvel hôte avant le départ de l'ancien : attendre qu'il soit parti.
		await _until(func() -> bool: return Net.peers().size() == 1, 300)
		check(await _until(func() -> bool: return Net.peers().size() == 2 and _other() != null and _other().visible, 1800), "il revient")
		await wait.call(5.0) # Le temps qu'il me voie aussi.
		Net.leave()
		return
	Net.request("gain", [Game.ITEMS.find(Game.JAR), 11])
	Friends.refresh()
	check(await _until(func() -> bool: return Game.slots[11].is_empty(), 60 * 60), "un admin d'une autre partie me prend mon bocal")
	check(await _until(func() -> bool: return Game.slots[13] == Game.JAR, 900), "et me le rend, dans une autre case")
	check(await _until(func() -> bool: return main.screamer.reel != null, 60 * 60), "son /screamer s'affiche")
	await wait.call(1.5)
	# Une coupure, seul dans la partie : elle continue, et rouvre avec le même code.
	check(Net._open_room(CODE, true), "la partie passe en ligne")
	await _until(func() -> bool: return Net.is_relay_host() and Net._joining == 0.0, 900)
	Net.travel("ski")
	await _until(func() -> bool: return Net.phase == "ski" and main.phase == "ski" and not main.busy and main.level.is_node_ready(), 900)
	await wait.call(2.0)
	var level: Node = main.level
	var skier: Player = main.player
	Net._relay._ws.close()
	check(await _until(func() -> bool: return not Net.online and told.call("Connexion perdue"), 900), "la connexion tombe")
	check(main.level == level and main.phase == "ski" and Net.playing and Net.is_host(), "on n'est pas renvoyé au menu")
	check(await _until(func() -> bool: return Net.online and told.call("Connexion rétablie"), 1800), "elle revient toute seule")
	check(Net.room == CODE and main.level == level and main.player == skier and Net.phase == "ski", "même code, même partie, sans rien recharger")
	check(await _until(func() -> bool: return Net.peers().size() == 2 and _other() != null and _other().visible, 3600), "un autre peut la rejoindre")
	await wait.call(1.5)
	Net._relay._ws.close()
	check(await _until(func() -> bool: return told.call("Te revoilà"), 1800), "une coupure à deux : on y revient")
	check(await _until(func() -> bool: return Net.online and not Net.is_host() and _other() != null and _other().visible and main.phase == "ski", 1800), "avec l'autre, devenu l'hôte")
	await wait.call(1.5)
	Net.leave()


## Un passant ou un joueur qu'on ne réanime pas revient au bout d'une minute.
func _test_back() -> void:
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	var at := _bring_walker(level, 2, Vector3(4, 0, -300)).position
	Net.event("npc", [level.WALKER, 2, 0.0, at, Vector3(0, 3, 2)])
	await _frames(40)
	var corpse: Corpse = level.corpses["npc:%d:2" % level.WALKER]
	check(level._crowd[2].node == null and corpse.handle.prompt.begins_with("Réanimer") and not corpse.cut, "un passant est à terre")
	level._npc_for[corpse.id] = Level.RESPAWN - 0.5
	await _frames(10)
	check(level._crowd[2].node == null, "avant une minute, il attend")
	check(await _until(func() -> bool: return level._crowd[2].node != null, 60), "au bout d'une minute, il revient tout seul")
	check(level._crowd[2].node.position.distance_to(level.ground(level._crowd[2].home)) < 2.0 and level._life.get(Vector2i(level.WALKER, 2), 100.0) == 100.0, "chez lui, en pleine forme")
	check(corpse.cut and corpse.figure.lower() != null and corpse.id in level.corpses, "son ancien corps se coupe en deux")
	await _frames(30)
	check(corpse.handle.prompt == "Traîner le corps", "on ne peut plus le réanimer, seulement le traîner")
	Net.event("npc", [level.WALKER, 2, 0.0, at, Vector3(0, 3, 2)])
	await _frames(5)
	check(level.corpses.size() == 2, "il peut mourir une deuxième fois")
	Net.request("npc_up", [level.WALKER, 2])
	# Le joueur, avec quelqu'un d'autre dans la partie.
	Net.online = true
	Net._awaiting.append(99)
	Net._looks[99] = Look.DEFAULT
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(4, 0, -300)) + Vector3.UP * 0.05))
	await _frames(5)
	level.death(1, Vector3.ZERO)
	await _frames(5)
	check(player.mode == Player.Mode.DEAD and Game.back_in > 55.0, "à terre, on voit le temps qui reste (%.0f s)" % Game.back_in)
	level._down_for[1] = Level.RESPAWN - 0.05
	await _frames(20)
	check(player.mode == Player.Mode.SKI and player.global_position.distance_to(level.spawn().origin) < 6.0 and Game.back_in < 0.0, "on repart du haut, skis aux pieds")
	check(level.corpses["1:1"].cut and level.downed.is_empty(), "en laissant un corps coupé en deux")
	Net._awaiting.clear()
	Net.online = false


## Au vestiaire, on retire vraiment ses skis, puis on les pose. Des bocaux attendent.
func _test_locker() -> void:
	await _open("locker")
	var level: Node = main.level
	var player: Player = main.player
	var feet := Game.GEAR + 3
	check(await _until(func() -> bool: return level.loot.held(1, Game.SKIS) >= 0, 120) and Game.slots[feet] == Game.SKIS and player.mode == Player.Mode.WALK, "on arrive skis aux pieds")
	var boots: Interactable = get_tree().get_nodes_in_group("interactable").filter(func(it: Interactable) -> bool: return it.prompt.begins_with("Enlever les chaussures"))[0]
	boots.use()
	check(level.removed == 0, "les chaussures ne s'enlèvent pas avec les skis")
	var rack: Interactable = get_tree().get_nodes_in_group("interactable").filter(func(it: Interactable) -> bool: return it.prompt.begins_with("Poser les skis"))[0]
	rack.use()
	await _frames(3)
	check(Game.slots[feet].is_empty() and Game.items.has(Game.SKIS) and level.removed == 0, "d'abord on les retire : ils passent dans le sac")
	rack.use()
	await _frames(3)
	check(not Game.items.has(Game.SKIS) and level.removed == 1 and level._racked.size() == 1, "puis on les pose : ils sont au râtelier")
	boots.use()
	check(level.removed == 2, "les chaussures ensuite")
	level.restore(1, "state", [{"chances": 3, "loot": level.loot.snapshot(), "bodies": [], "portals": level.portals.snapshot(), "vehicles": level.vehicles.snapshot(), "swarms": [], "racked": 3}])
	check(level._racked.size() == 3, "un arrivant voit les skis déjà posés")
	var jars: Array = level.loot.things.filter(func(thing: Dictionary) -> bool: return thing.item == Game.JAR)
	check(jars.size() == 6, "six bocaux sur la table")
	player.place(Transform3D(Basis.IDENTITY, Vector3(3.1, 0.05, -2.9)))
	await _frames(90)
	check(Game.items.count(Game.JAR) == 1, "en passant, on n'en prend qu'un (%d)" % Game.items.count(Game.JAR))
	# Jeter ses skis par terre, c'est aussi les poser.
	await _open("ski")
	await _open("locker")
	level = main.level
	await _until(func() -> bool: return level.loot.held(1, Game.SKIS) >= 0 and level._had_skis, 120)
	Net.request("throw", [level.loot.held(1, Game.SKIS), main.player.global_position + Vector3(0, 0.2, -2)])
	await _frames(3)
	check(level.removed == 1, "les poser par terre compte aussi")


## Le Père Noël coupe la lumière : il ne reste que les bocaux de lucioles.
func _test_dark() -> void:
	await _open("chalet")
	var level: Node = main.level
	var player: Player = main.player
	level.santa.active = true
	check(level._lights.all(func(light: Light3D) -> bool: return light.visible) and not level.dark, "la lumière est allumée")
	level._power = 0.05
	await _frames(10)
	check(level.dark and level._lights.all(func(light: Light3D) -> bool: return not light.visible) and level._glows.all(func(glow: Node3D) -> bool: return not glow.visible), "il coupe tout")
	check(level._air.ambient_light_energy < 0.05 and Daylight.shade() < 0.05, "on est dans le noir")
	check(level.snapshot().dark, "un arrivant le saura")
	Net.request("conjure", [])
	level.loot._taken(level.loot.add(Game.LIT_JAR, Vector3.ZERO, Loot.HIDDEN), 1)
	Game.selected = Game.slots.find(Game.LIT_JAR)
	await _frames(20)
	var lamps := player.find_children("*", "OmniLight3D", true, false).filter(func(light: OmniLight3D) -> bool: return light.is_visible_in_tree() and light.light_energy > 1.0)
	check(not lamps.is_empty(), "un bocal de lucioles éclaire encore")
	level._power = 0.05
	await _frames(10)
	check(not level.dark and level._lights[0].visible and level._power > 100.0 and level._air.ambient_light_energy > 0.8, "le courant revient")
	check(level._storeys.all(func(storey: Node3D) -> bool: return storey.get_children().any(func(node: Node) -> bool: return node is Parquet)), "un parquet miroir à chaque étage")


func _floor_shots(folder: String) -> void:
	await _open("locker")
	var player: Player = main.player
	player._grace = 0.0
	await _frames(60)
	main.level._show_rack(3)
	player.place(Transform3D(Basis(Vector3.UP, -1.9), Vector3(-1.4, 0.05, 1.4)))
	await _shot(folder, "f_vestiaire", 1.0)
	player.place(Transform3D(Basis(Vector3.UP, -0.55), Vector3(0.8, 0.05, 0.9)))
	await _shot(folder, "f_bocaux", 1.0)
	await _open("chalet")
	player = main.player
	main.level.santa.active = false
	main.level.santa.global_position = main.level.spawn().origin + Vector3(0, 0, -4.5)
	player._pitch = -0.25
	await _shot(folder, "f_chalet", 1.0)
	var hall := (Maze.world(Maze.find("t")[0]) + Maze.world(Maze.find("t")[-1])) / 2.0
	player.place(Transform3D(Basis(Vector3.UP, 0.5), hall + Vector3(1.0, 0.05, 2.6)))
	await _shot(folder, "f_salle", 1.0)
	main.level._switch(true)
	await _shot(folder, "f_noir", 0.6)
	main.level.loot._taken(main.level.loot.add(Game.LIT_JAR, Vector3.ZERO, Loot.HIDDEN), 1)
	Game.selected = Game.slots.find(Game.LIT_JAR)
	Game.inventory_changed.emit()
	await _shot(folder, "f_noir_bocal", 1.0)


func _ball_shots(folder: String) -> void:
	await _open("night")
	await _ball_view(folder, "nuit")
	await _open("ski")
	main.player.set_mode(Player.Mode.WALK)
	await _ball_view(folder, "jour")


func _ball_view(folder: String, name: String) -> void:
	var level: Node = main.level
	var player: Player = main.player
	Game.clear_items()
	var index: int = level.loot.add(Game.BALL, Vector3.ZERO, Loot.HIDDEN)
	level.loot._taken(index, 1)
	Game.selected = Game.slots.find(Game.BALL)
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(0.3, 0, -290)) + Vector3.UP * 0.1))
	await _shot(folder, "w_main_" + name, 0.8)
	player._pitch = -0.5
	player._hurl()
	await _shot(folder, "w_vol_" + name, 0.3)
	await _until(func() -> bool: return not level.loot._falling.has(index), 200)
	var there: Vector3 = level.loot.things[index].node.global_position
	player.place(Transform3D(Basis(Vector3.UP, 0.3), there + Vector3(0.2, -0.75, 0.75)))
	level.loot._left[index] = true
	player.set_physics_process(false)
	player.camera.global_position = there + Vector3(0.3, 0.4, 0.6)
	player.camera.look_at(there)
	_aim_at(player, there)
	(level.loot.things[index].shape as Ball).open()
	await _shot(folder, "w_ouverte_" + name, 1.2)
	player.set_physics_process(true)


## Le Père Noël sous tous les angles : pas, course, repas, arrestation.
func _noel_shots(folder: String) -> void:
	main._title()
	await _shot(folder, "x_menu", 1.0)
	await _open("chalet")
	var level: Node = main.level
	var player: Player = main.player
	level.santa.active = false
	level.santa.set_physics_process(false)
	var hall := Maze.world(Vector2i(8, 7))
	level.santa.reset_to(hall)
	level.santa.rotation.y = -PI / 2 - 0.5
	player.place(Transform3D(Basis(Vector3.UP, PI / 2), hall + Vector3(3.2, 0.05, 0)))
	var ogre: Noel = level.santa.ogre()
	for one: Array in [["debout", 0.0], ["marche", 1.9], ["course", 4.7]]:
		for i in 25:
			ogre.walk(0.016, one[1])
			await get_tree().process_frame
		await _shot(folder, "x_" + one[0], 0.0)
	ogre.pose(1.1, 0.4)
	await _shot(folder, "x_genoux", 0.1)
	ogre.pose(1.2, 1.4)
	await _shot(folder, "x_assis", 0.1)
	ogre.cuff()
	await _shot(folder, "x_menotte", 0.1)
	ogre.uncuff()
	level.santa.rotation.y = -PI / 2 - 0.9
	ogre.devour(Figure.dressed(Look.clean([0, 1, 1, 1, 0, 0, 1])), Transform3D(Basis.IDENTITY, hall + Vector3(1.2, 0, 0.4)))
	for i in 6:
		await _shot(folder, "x_repas_%d" % i, 0.42)
	player.place(Transform3D(Basis(Vector3.UP, PI / 2), hall + Vector3(1.2, 0.05, 0)))
	Game.fast = false
	level._caught(1)
	for i in 6:
		await _shot(folder, "x_vu_%d" % i, 0.42)
	Game.fast = true


## Le POD : debout, aux commandes, chaque planète visée, puis le menu des aventures.
func _pod_shots(folder: String) -> void:
	await _open("pod")
	var pod: SpacePod = main.level
	await _shot(folder, "o_debout", 0.6)
	main.player.place(Transform3D(Basis(Vector3.UP, 2.6), Vector3(0.6, 0.06, 0.8)))
	await _shot(folder, "o_fond", 0.6)
	main.player.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.06, 1.2)))
	await _shot(folder, "o_devant", 0.6)
	pod.take()
	pod.set_process_unhandled_input(false)
	await _shot(folder, "o_manette", 1.0)
	for spec: Array in [["o_jaune", SpacePod.GOLD], ["o_bleue", SpacePod.BLUE]]:
		var at := pod._eye.unproject_position(pod._eye.global_position + (spec[1] as Vector3) * 500.0)
		pod.set_meta("vise", at)
		for i in 3 if spec[0] == "o_bleue" else 1:
			await _shot(folder, spec[0] + (str(i) if i else ""), 0.5)
	pod.remove_meta("vise")
	pod.travel()
	await _shot(folder, "o_menu", 1.6)


## Le menu de personnalisation, puis l'atelier et quelques coups de pinceau.
func _paint_shots(folder: String) -> void:
	main._title()
	Game.look.assign(Look.DEFAULT)
	Game.look[Look.HOODIE] = 0x102030
	Game.look[Look.SKIN] = Look.HIDE
	Game.look[Look.LUNETTES] = 1
	main.hud.show_wardrobe()
	for page in 3:
		main.hud.wardrobe.turn_to(page)
		await _shot(folder, "p_page%d" % page, 0.8)
	Game.accent = Color("2f7fe0")
	Game.cartoon = false
	await _shot(folder, "p_bleu", 0.8)
	Game.accent = GlowButton.FIRST
	Game.cartoon = true
	Game.look[Look.SKIN] = 0
	var room: PaintRoom = main.hud.atelier
	room.open()
	await _frames(30)
	var middle := Vector2(room._view.size) / 2.0
	for k in 3:
		room.easel.color = [Color("d3122b"), Color("1f8fe0"), Color("ffd23c")][k]
		room.easel.radius = 0.05
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		press.position = middle + Vector2(-90, -60 + k * 45)
		room._on_view(press)
		for i in 40:
			var move := InputEventMouseMotion.new()
			move.position = middle + Vector2(-90 + i * 4.5, -60 + k * 45 + 18.0 * sin(i * 0.4))
			move.button_mask = MOUSE_BUTTON_MASK_LEFT
			room._on_view(move)
			await _frames(1)
		if k == 2:
			await _shot(folder, "p_peint", 0.05)
		press = press.duplicate()
		press.pressed = false
		room._on_view(press)
	room.take(true)
	room._clad.button_pressed = true
	room.take(true)
	await _frames(5)
	for k in 6: # Des fleurs, sur la doudoune et le visage.
		room._kind = k % 4
		room.wheel.color = [Color("ff6fae"), Color("ffd23c"), Color("e0202c"), Color("7ad0ff"), Color.WHITE, Color("ff9a2c")][k]
		var spot := room._under(middle + [Vector2(-70, 0), Vector2(20, 20), Vector2(70, -10), Vector2(-30, 70), Vector2(70, -130), Vector2(-80, -120)][k])
		if not spot.is_empty():
			room.plant(spot)
			room._held = -1
	await _shot(folder, "p_fleurs", 0.6)
	room.close()
	await _shot(folder, "p_porte", 0.8)


func _arrest_shots(folder: String) -> void:
	await _open("descent")
	var level: Node = main.level
	level._arrive()
	for i in 6:
		await _until(func() -> bool: return level.arrest.at_line >= i, 900)
		await _shot(folder, "y_%d" % i, 1.3)
	await _until(func() -> bool: return level.arrest.at_line == 6, 900)
	for i in 6:
		await _shot(folder, "z_%d" % i, 1.4)


## Lancée, la Ball s'ouvre puis se referme, et se ramasse.
func _test_ball() -> void:
	check(Game.ITEMS.has("Ball") and not Game.ITEMS.any(func(item: String) -> bool: return item.contains("Orbe")), "la Ball remplace les orbes")
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	var loot: Loot = level.loot
	check(loot.things.any(func(thing: Dictionary) -> bool: return thing.item == Game.BALL and thing.holder == Loot.LYING), "une Ball attend dans le village")
	await _until(func() -> bool: return loot.held(1, Game.SKIS) >= 0, 120)
	Game.swap_slots(Game.GEAR + 3, 20)
	Net.event("packed", [Game.BALL, 1])
	var index := loot.held(1, Game.BALL)
	Game.selected = Game.slots.find(Game.BALL)
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(0.3, 0, -290)) + Vector3.UP * 0.05))
	await _frames(20)
	check(player.holding() == Game.BALL and not player._boxes(), "je la tiens en main")
	check(loot.kept().has([Game.BALL, 1]), "elle me suit d'une phase à l'autre")
	player._pitch = -0.3
	player._hurl()
	await _frames(4)
	check(not Game.items.has(Game.BALL) and loot._falling.has(index), "elle quitte la main et vole")
	Net.request("take", [index])
	check(loot.things[index].holder == Loot.LYING, "en vol, on ne la ramasse pas")
	var ball: Ball = loot.things[index].shape
	check(ball.opening, "lancée, elle s'ouvre")
	check(await _until(func() -> bool: return ball._lid.rotation.x < -1.7 or ball._lid.rotation.x > 1.7, 200), "le couvercle bascule en grand")
	check(await _until(func() -> bool: return not ball.opening, 300) and absf(ball._lid.rotation.x) < 0.05, "puis se referme")
	check(await _until(func() -> bool: return not loot._falling.has(index), 200) and loot.things[index].item == Game.BALL, "elle reste par terre")
	Net.request("take", [index])
	check(Game.items.has(Game.BALL), "et se ramasse")
	loot.things[index].holder = Loot.LYING
	# Messages truqués.
	Net.request("hurl", [index, Vector3.ZERO, Vector3.ONE])
	Net.request("hurl", ["x", 1, 2])
	Net.request("hurl", [index, Vector3(NAN, 0, 0), Vector3.ONE])
	Net.request("hurl", [])
	check(not loot.things[index].has("hurled"), "on ne lance pas ce qu'on ne tient pas")


## Le modèle du Père Noël : marche, course, et repas quand il attrape quelqu'un.
func _test_noel() -> void:
	await _open("chalet")
	var level: Node = main.level
	var player: Player = main.player
	var santa: Santa = level.santa
	santa.active = false
	var ogre := santa.ogre()
	check(ogre != null, "le Père Noël a son nouveau modèle")
	# Au repos, sans autre ordre, il ne se met pas à manger dans le vide.
	var idle := Noel.new()
	level.add_child(idle)
	idle._player.advance(2.2)
	check(idle._bones.get_bone_pose_scale(idle._bones.find_bone("head")).x < 1.2, "au repos, il reste tranquille")
	idle.queue_free()
	ogre.walk(0.1, 1.9)
	check(ogre._player.current_animation == "marche", "en ronde, il marche")
	ogre.walk(0.1, Santa.SPEED[Santa.State.CHASE])
	check(ogre._player.current_animation == "course", "en chasse, il court")
	ogre.pose(1.1, 0.4)
	check(not ogre._player.is_playing(), "à genoux, ses animations s'arrêtent")
	santa.set_physics_process(false)
	ogre._stand()
	var tall := (ogre.head().global_position.y - santa.global_position.y)
	check(tall > 1.4 and tall < 2.2, "il est à la taille du jeu (tête à %.2f m)" % tall)
	santa.set_physics_process(true)
	# Il attrape : l'animation se joue en entier avant que le corps ne tombe.
	santa.reset_to(Maze.world(Vector2i(8, 7)))
	player.place(Transform3D(Basis.IDENTITY, santa.global_position + Vector3(0.9, 0.05, 0)))
	Game.fast = false
	level._on_caught(player)
	check(ogre.eating > 3.0 and ogre._player.current_animation == "engloutir", "il attrape : il engloutit")
	check(player.mode == Player.Mode.FROZEN and player._eater == ogre, "je le regarde faire")
	check(ogre._hands.get_child_count() == 1, "il tient une silhouette")
	ogre.walk(0.1, 4.0)
	check(ogre._player.current_animation == "engloutir", "rien n'interrompt son repas")
	await get_tree().create_timer(2.4).timeout
	check(ogre._bones.get_bone_pose_scale(ogre._bones.find_bone("head")).x > 3.0, "sa tête devient énorme")
	check(ogre._hands.get_child_count() == 0 and not level.downed.has(1), "elle est avalée, je ne suis pas encore à terre")
	check(await _until(func() -> bool: return level.downed.has(1), 120), "puis je suis à terre")
	check(await _until(func() -> bool: return santa.active, 120) and ogre.eating <= 0.0, "et il repart")
	check(player.camera.position.is_equal_approx(Vector3(0, player.camera.position.y, 0)), "la vue revient à sa place")
	Game.fast = true


# --- Version 24 --------------------------------------------------------------------

## Le POD : on s'y réveille, on y marche, et la manette mène aux aventures.
func _test_pod() -> void:
	await _open("pod")
	var pod: SpacePod = main.level
	var player: Player = main.player
	check(player.mode == Player.Mode.WALK and not main.hud.hotbar.usable(), "on se réveille dans le POD, debout")
	main._pause()
	check(main.hud._exit.visible and not main.hud._quit.visible and not main.hud._pod.visible, "en pause, on peut quitter le jeu")
	main.hud.play_pressed.emit()
	await _frames(2)
	await _frames(20)
	check(player.is_on_floor(), "son plancher nous porte")
	var began := player.global_position
	Input.action_press("back")
	await _frames(25)
	_release()
	check(player.global_position.z > began.z + 0.2 and player.global_position.z < 3.6, "on y marche")
	for way: String in ["left", "right", "forward", "back"]:
		Input.action_press(way)
		await _frames(90)
		_release()
		var at := player.global_position
		check(absf(at.x) < 1.8 and at.z > -1.2 and at.z < 3.7 and at.y > -0.1, "ses parois nous retiennent, %s (%.1v)" % [way, at])
	player.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.06, 1.1)))
	await _frames(3)
	pod._pad.use()
	check(pod.stage == SpacePod.Stage.PILOT and player.mode == Player.Mode.FROZEN and Game.ui_open, "on prend la manette, la souris est libre")
	await _frames(60)
	var spot := func(way: Vector3) -> Vector2: return pod._eye.unproject_position(pod._eye.global_position + way.normalized() * 500.0)
	var click := func(at: Vector2) -> void:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		event.position = at
		pod._unhandled_input(event)
	pod.set_meta("vise", spot.call(SpacePod.GOLD))
	await _frames(20)
	check(pod.aimed == "jaune" and pod._white == 1.0 and not pod._ring.visible and not pod.glitch.on, "la jaune se cerne de blanc")
	pod.set_meta("vise", spot.call(SpacePod.BLUE))
	await _frames(20)
	check(pod.aimed == "bleue" and pod._white == 0.0 and pod._ring.visible and pod.glitch.visible, "la bleue se cerne de rouge, et tout se brouille")
	var spots := {}
	for i in 40:
		await _frames(2)
		for box in pod.glitch._boxes:
			spots[box.at] = true
			if box.at.length() > pod.glitch.reach:
				check(false, "un message rouge s'éloigne trop de sa planète")
	check(spots.size() > 20, "les messages rouges sautent un peu partout autour d'elle (%d endroits)" % spots.size())
	click.call(spot.call(SpacePod.BLUE))
	check(pod.stage == SpacePod.Stage.PILOT, "on ne va pas sur la bleue")
	pod.set_meta("vise", Vector2(4, 4))
	await _frames(20)
	check(pod.aimed.is_empty() and not pod._ring.visible and not pod.glitch.visible, "ailleurs, plus rien")
	var escape := InputEventAction.new()
	escape.action = "pause"
	escape.pressed = true
	pod._unhandled_input(escape)
	check(pod.stage == SpacePod.Stage.WALK and player.mode == Player.Mode.WALK and not Game.ui_open, "Échap lâche la manette")
	pod.take()
	await _frames(50)
	click.call(spot.call(SpacePod.GOLD))
	await _until(func() -> bool: return pod.menu.visible, 60)
	check(pod.menu.visible and pod.menu.cards.size() == 1, "cliquer sur la jaune ouvre le menu des aventures")
	pod.menu.back.pressed.emit()
	check(pod.stage == SpacePod.Stage.PILOT and not pod.menu.visible, "on peut en revenir")
	await _frames(50)
	pod.travel()
	await _until(func() -> bool: return pod.menu.visible, 60)
	pod.menu.cards[0].pressed.emit()
	check(await _until(func() -> bool: return main.phase == "menu" and not main.busy, 120) and main.hud.at_home() and not Game.ui_open, "la carte Hors-Piste mène au jeu")
	main.hud._pod.pressed.emit()
	check(await _until(func() -> bool: return main.level is SpacePod and not main.busy, 120), "et l'on peut retourner au POD")
	main.busy = false
	main._title()


## Les phares, le kit neige, le guidon, la chenille, et la caméra qui ne bouge plus seule.
func _test_beams() -> void:
	main.busy = false
	main.go("ski")
	await _frames(3)
	check(main.level.vehicles.all.values().any(func(v: Vehicle) -> bool: return v.kind == JetBody.JET) and main.level.loot.things.any(func(thing: Dictionary) -> bool: return thing.item == JetBody.KIT), "un jetski et son kit neige attendent au village")
	await _open("ski")
	var level: Node = main.level
	var player: Player = main.player
	var garage: Vehicles = level.vehicles
	_clear_people(level)
	Net.creative[1] = true
	player.set_mode(Player.Mode.WALK)
	var at: Vector3 = level.ground(Vector3(0.3, 0, -300)) + Vector3.UP * 0.1
	player.place(Transform3D(Basis.IDENTITY, at + Vector3(-2.4, 0, 0)))
	Net.event("parked", [901, Game.VEHICLES.find(JetBody.JET), at, 0.0])
	await _frames(4)
	var jet: Vehicle = garage.all[901]
	Net.request("beam", [901, true])
	check(not jet.beams.on, "sans conduire, on n'allume pas les phares")
	Net.request("fit", [901])
	await _frames(3)
	var sled: Vehicle = garage.all[901]
	check(sled.kind == JetBody.SLED and sled != jet, "le kit neige fait du jetski une motoneige")
	Net.request("ride", [901])
	await _frames(3)
	check(player.vehicle == sled, "on la conduit")
	var press := InputEventAction.new()
	press.action = "lights"
	press.pressed = true
	player._unhandled_input(press)
	await _frames(2)
	var lamps := sled.beams.find_children("*", "SpotLight3D", true, false)
	check(sled.beams.on and sled.beams.visible and not lamps.is_empty() and lamps[0].spot_range > 80.0 and lamps[0].light_energy > 20.0, "la touche des phares les allume : ils portent à %d m" % (lamps[0].spot_range if lamps else 0))
	check(lamps[0].global_basis.z.dot(sled.global_basis.z) > 0.9, "ils éclairent devant")
	check(garage.snapshot()[0][6] == true, "celui qui arrive les voit allumés")
	var body := sled.find_children("*", "", true, false).filter(func(one: Node) -> bool: return one is JetBody)[0] as JetBody
	var rolled := body._roll
	Input.action_press("forward")
	await _frames(40)
	Input.action_press("right")
	await _frames(20)
	check(body.steer > 0.4 and not body._hoop.basis.is_equal_approx(body._rest) and body._skis.all(func(ski: Node3D) -> bool: return absf(ski.basis.get_euler().y) > 0.1), "tourner fait pivoter le guidon et les skis")
	check(body._roll > rolled + 3.0 and body._shown_at == body._roll and not JetBody.along(0.0).is_equal_approx(JetBody.along(0.4)), "la chenille défile")
	_release()
	player._unhandled_input(press)
	await _frames(2)
	check(not sled.beams.on and not sled.beams.visible, "la même touche les éteint")
	player.get_off()
	for kind: String in Game.VEHICLES.filter(func(one: String) -> bool: return CarBody.FILES.has(one)):
		var car := Vehicle.create(950, kind, Vector3.ZERO, Vector3.ZERO)
		add_child(car)
		check(car.beams != null and car.beams._front.size() >= 1, "%s a des phares" % kind)
		car.queue_free()
	Net.creative.clear()


## Les personnages du village et la police bougent avec leurs propres animations.
func _test_folk() -> void:
	for kind: String in Folk.WALKERS + Folk.SKIERS + Folk.COPS:
		var who := Folk.create(kind)
		add_child(who)
		await _frames(1)
		var library := who._moves.get_animation_library(who._moves.get_animation_library_list()[0])
		check(library.has_animation("marche") and library.has_animation("relever"), "%s a ses propres animations" % kind)
		for i in 20:
			who.walk(0.02, 1.4)
		var walks := who._clip
		for i in 20:
			who.walk(0.02, 6.0)
		check(walks == "marche" and who._clip == ("course" if library.has_animation("course") else "marche"), "%s marche, et court s'il sait le faire" % kind)
		who.queue_free()
	await _open("ski")
	check(main.level._crowd.all(func(one: Dictionary) -> bool: return one.node is Folk), "tous les passants sont les nouveaux modèles")


## Le personnage : bottes, cuir, sweat et capuche, bouche, peinture.
func _test_atelier() -> void:
	var admin := Account.admin
	var look := Game.look.duplicate()
	# Le bug des bottes : elles partageaient l'image des habits, qu'un raccord aux coordonnées
	# géantes recouvrait. Elles ont la leur, et aucun triangle ne s'étale dessus.
	var model := (load(Hero.MODEL) as PackedScene).instantiate()
	var boots: MeshInstance3D = model.find_child("Bottes", true, false)
	var most := 0.0
	for i in boots.mesh.get_surface_count():
		var arrays := boots.mesh.surface_get_arrays(i)
		var spots: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, order.size(), 3):
			most = maxf(most, absf((spots[order[t + 1]] - spots[order[t]]).cross(spots[order[t + 2]] - spots[order[t]])) / 2.0)
	check(Hero.SHOES != Hero.CLOTHES and most < 0.05, "les bottes ont leur image, sans face qui la recouvre (%.4f)" % most)
	model.free()
	# Le cuir est noir par défaut, et le sweat n'est qu'à Craftor.
	check(Look.color(Look.DEFAULT, Look.LEATHER).get_luminance() < 0.13, "le cuir est noir par défaut")
	var sweat := Look.DEFAULT.duplicate()
	sweat[Look.DOUDOUNE] = Look.SWEAT
	check(Look.allowed(sweat, true)[Look.DOUDOUNE] == Look.COAT and Look.allowed(sweat, false, true)[Look.DOUDOUNE] == Look.SWEAT, "le sweat est réservé à Craftor, même face aux admins")
	var dressed := Hero.create(sweat)
	var other := Hero.create(Look.DEFAULT)
	add_child(dressed)
	add_child(other)
	check(dressed.can_hood() and not other.can_hood(), "la capuche va avec le sweat")
	dressed.hood(true)
	for i in 30:
		dressed.walk(0.1, 0.0)
		await get_tree().process_frame
	check(dressed.hooded, "elle se met")
	# La bouche suit le volume.
	check(Voice.gape(0.001) == 0.0 and Voice.gape(0.03) > 0.1 and Voice.gape(0.03) < 0.5 and Voice.gape(0.4) == 1.0, "chuchoter entrouvre la bouche, crier l'ouvre en grand")
	dressed.queue_free()
	other.queue_free()
	# Le pinceau : tout ce qu'il couvre est de la même couleur, sans transparence.
	var easel := _easel()
	var skin := easel.hit(Vector3(0, 1.0, -3), Vector3(0, 0, 1))
	check(not skin.is_empty(), "le pinceau touche la peau")
	easel.color = Color.RED
	easel.touch(skin.position, skin.normal)
	for i in 30:
		var next := easel.hit(Vector3(sin(i * 0.2) * 0.1, 1.0 - i * 0.003, -3), Vector3(0, 0, 1))
		if not next.is_empty():
			easel.drag(next.position, next.normal)
	easel.lift()
	easel.refresh()
	var shades := {}
	for y in Easel.SIDE:
		for x in Easel.SIDE:
			shades[easel.image.get_pixel(x, y).to_html()] = true
	check(shades.keys().size() == 2 and shades.has("ff0000ff"), "il peint à 100 %%, sans nuance (%s)" % [shades.keys().slice(0, 4)])
	# Une fleur se pose, voyage avec la peinture, et suit l'habit qui la porte.
	var bunch: Array[Array] = [Bouquet.one(8, 3, Vector3(0.1, 0.2, 0.3), Vector3.UP, 1.0, 0.1, 2, Color("ff8800")), Bouquet.one(0, 5, Vector3(0, 0.4, 0), Vector3.BACK, 0.0, 0.05, 0, Color.WHITE)]
	var id := Paints.keep(easel.image, bunch)
	check(id > 0 and Paints.texture(id) != null and Paints.number(PackedByteArray([1, 2])) != Paints.number(PackedByteArray([1, 3])), "la peinture a son numéro")
	var bytes := Paints._mine
	var again := Bouquet.unpack(bytes.slice(Paints._ends(bytes)))
	check(Paints._open(bytes) != null and again.size() == 2 and again[0][Bouquet.PART] == 8 and again[0][Bouquet.KIND] == 2 and (again[0][Bouquet.AT] as Vector3).distance_to(Vector3(0.1, 0.2, 0.3)) < 0.001 and again[0][Bouquet.COLOR] == Color("ff8800"), "les fleurs voyagent avec elle")
	bytes[Paints._ends(bytes) + 4] = 200
	check(Bouquet.unpack(bytes.slice(Paints._ends(bytes))).size() == 1, "une fleur bancale est laissée de côté")
	var florid := Look.DEFAULT.duplicate()
	florid[Look.PAINT] = id
	var bearer := Hero.create(florid)
	add_child(bearer)
	var on_coat: MeshInstance3D = bearer._bunches[0]
	check(bearer._bunches.size() == 2 and on_coat.visible, "les fleurs sont sur lui")
	florid[Look.DOUDOUNE] = 0
	bearer.dye(florid)
	check(not bearer._bunches[0].visible and bearer._bunches[1].visible, "sans sa doudoune, celle qu'elle portait disparaît")
	bearer.queue_free()
	easel.undo()
	easel.refresh()
	check(easel.image.is_invisible() and Paints.keep(easel.image) == 0, "on peut annuler")
	check(Look.clean([0, 1, 1, 1, 0, 0, 1, 1, 2, 3, 4, 1, 5, 77])[Look.PAINT] == 77, "une tenue de la version 24 garde sa peinture")
	# Le style cartoon et la couleur des boutons.
	var wheel := ColorWheel.create(200)
	add_child(wheel)
	var got: Array[Color] = []
	wheel.picked.connect(func(color: Color) -> void: got.append(color))
	for part in 6:
		wheel.take(Vector2(100, 100) + Vector2.from_angle(part * TAU / 6.0) * 60.0)
	check(got.size() == 6 and got.all(func(color: Color) -> bool: return got.count(color) == 1), "la roue donne toutes les teintes")
	wheel.queue_free()
	check(Hotbar.AIMED == Color(1, 1, 1, 0.25), "la case visée est blanche, à 25 %")
	# Les touches d'un clavier français : « - » et « _ ».
	var french := Controls._defaults(true)
	check(french.lights.has(KEY_6) and french.hood == [KEY_8] and not french.slot_6.has(KEY_6) and not french.slot_8.has(KEY_8), "« - » allume les phares, « _ » met la capuche")
	Game.look = look
	Account.admin = admin


func _easel() -> Easel:
	var hero := Hero.create(Look.DEFAULT)
	hero.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(hero)
	var skin: Array[Mesh] = []
	for part in hero._skins:
		if str(part.name) in Hero.FLESH:
			skin.append(part.mesh)
	var made := Easel.new(skin, hero._way)
	hero.queue_free()
	return made


## La carte : le terrain vu d'en haut, les têtes des joueurs, les marqueurs.
func _test_map() -> void:
	check(Controls.DEFAULTS.map == [KEY_QUOTELEFT] and Controls.LABELS.has("map"), "« ² » ouvre la carte, et la touche se change")
	await _open("ski")
	var player: Player = main.player
	var map: MapView = main.hud.map
	MapView.marks.clear()
	await _press(KEY_QUOTELEFT)
	await _frames(3)
	check(map.opened and map.visible and Game.ui_open, "la touche l'ouvre")
	check(map.to_map(player.global_position).distance_to(map.frame().get_center()) < 3.0 and map.faces.keys() == [1], "elle s'ouvre sur moi : ma tête est au milieu")
	var other := _fake_player(player.global_position + Vector3(20, 0, -10))
	Net.online = true
	Net._awaiting.append(99)
	Net._looks[99] = Look.DEFAULT
	await _frames(3)
	check(map.faces.has(99) and (map.faces[99].position + Vector2.ONE * MapView.HEAD * 0.5).distance_to(map.to_map(other.global_position)) < 2.0, "la tête de l'autre est à sa place")
	map.faces[99].mouse_entered.emit()
	check((map.faces[99].material as ShaderMaterial).get_shader_parameter("hot") == 1.0, "survolée, elle a un contour blanc")
	map.faces[99].mouse_exited.emit()
	check((map.faces[99].material as ShaderMaterial).get_shader_parameter("hot") == 0.0, "qui s'en va avec la souris")
	check(map.named.is_empty(), "sans clic, pas de nom")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	map.faces[99].gui_input.emit(click)
	check(map.named == [99], "un clic montre son nom")
	var at := map.frame().get_center() + Vector2(-120, 60)
	var there := map.to_world(at)
	for down: bool in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = down
		press.position = at
		map._gui_input(press)
	check(map._my_marks().size() == 1 and map._my_marks()[0][0].distance_to(there) < 0.01, "un clic pose un marqueur")
	map._zoom(0.5, at)
	check(map.to_world(at).distance_to(there) < 0.01 and map.span < 80.0, "la molette zoome sous la souris")
	map.press(at + Vector2(0, -MapView.PIN))
	check(map._my_marks().is_empty(), "un clic dessus l'enlève")
	other.invisible = true
	await _frames(2)
	check(not map.faces.has(99), "un joueur invisible n'y est pas")
	Net.vanished[1] = true
	await _frames(2)
	check(map.faces.has(99), "sauf pour un joueur en vanish")
	other.invisible = false
	Net.vanished.erase(1)
	Net.vanished[99] = true
	await _frames(2)
	check(not map.faces.has(99), "un joueur en vanish non plus")
	Net.vanished.clear()
	await _press(KEY_QUOTELEFT)
	check(not map.opened and not Game.ui_open and map.faces.is_empty(), "la même touche la ferme")
	other.free()
	Net._awaiting.clear()
	Net._looks.erase(99)
	Net.online = false
	await _open("chalet")
	main.level.santa.active = false
	await _press(KEY_QUOTELEFT)
	await _frames(3)
	check(map.opened and map._camera.position.y < main.player.global_position.y + 3.0, "dedans, on voit l'étage où l'on est, sous le plafond")
	check(main.level.santa.find_children("*", "MeshInstance3D", true, false).all(func(part: MeshInstance3D) -> bool: return part.layers & map._camera.cull_mask == 0 and part.layers & main.player.camera.cull_mask != 0), "le père Fouettard n'y est pas, mais on le voit toujours en vrai")
	await _press(KEY_ESCAPE)
	check(not map.opened and not main.hud.menu_open(), "Échap la ferme, sans mettre en pause")
	await _open("descent")
	await _press(KEY_QUOTELEFT)
	await _frames(3)
	check(map.opened and map.faces.has(1), "dans la descente aussi")
	map.close()


func _map_shots(folder: String) -> void:
	var map: MapView = main.hud.map
	var other := _fake_player(main.player.global_position + Vector3(14, 0, -22))
	Net.online = true
	Net._awaiting.append(99)
	Net._looks[99] = Look.DEFAULT
	map.open()
	map.press(map.frame().get_center() + Vector2(-160, 40))
	map.press(map.frame().get_center() + Vector2(130, 90))
	map.name_of(99)
	map.span = 90.0
	await _shot(folder, "k_piste", 0.8)
	map.faces[99].mouse_entered.emit()
	map.center = Vector2(0, -330)
	map.span = 260.0
	await _shot(folder, "k_village", 0.8)
	map.close()
	other.free()
	Net._awaiting.clear()
	Net.online = false
	for place: String in ["chalet", "prison", "descent"]:
		await _open(place)
		map.open()
		await _shot(folder, "k_" + place, 1.2)
		map.close()


## La fuite : la voiture, les jetskis, la motoneige que l'on monte, le deltaplane volé.
func _test_route() -> void:
	await _open("route")
	var level: Node = main.level
	var player: Player = main.player
	var garage: Vehicles = level.vehicles
	await _frames(5)
	check(level.night and garage.all[1].kind == "Vieille Porsche" and garage.all[1].global_position.distance_to(player.global_position) < 6.0, "la Vieille Porsche attend devant le garage")
	check(garage.all.values().filter(func(v: Vehicle) -> bool: return v.kind == "Jetski").size() == level.FLEET, "les jetskis attendent dans le village")
	check(Game.items.is_empty() and level._step == 0, "on arrive sans rien : à nous de tout prendre")
	garage.all[1].handle.use()
	await _frames(3)
	check(player.vehicle == garage.all[1], "on monte dans la voiture")
	var from: Vector3 = garage.all[1].global_position
	Input.action_press("forward")
	await _frames(150)
	_release()
	check(garage.all[1].global_position.z - from.z > 15.0, "elle roule vers le village (%.0f m)" % (garage.all[1].global_position.z - from.z))
	Net.request("leave")
	await _frames(3)
	var kits: Array = level.loot.things.filter(func(thing: Dictionary) -> bool: return thing.item == JetBody.KIT)
	check(kits.size() == level.FLEET, "un kit neige par jetski")
	var jet: Vehicle = garage.all[3]
	player.place(Transform3D(Basis.IDENTITY, kits[1].node.global_position + Vector3(0.3, 0.1, 0)))
	check(await _until(func() -> bool: return Game.items == [JetBody.KIT], 60) and level._step == 1, "on ramasse un kit")
	Game.selected = Game.slots.find(JetBody.KIT)
	await _frames(3)
	jet.handle.use()
	check(await _until(func() -> bool: return garage.all[3].kind == "Motoneige", 200) and Game.items.is_empty(), "monté sur un jetski, il en fait une motoneige")
	await _frames(3)
	check(level._step == 2, "puis il faut un deltaplane")
	var sled: Vehicle = garage.all[3]
	sled.global_transform = Transform3D(Basis(Vector3.UP, PI), level.ground(Vector3(0, 0, -40)) + Vector3.UP * 0.3)
	player.place(Transform3D(Basis.IDENTITY, sled.global_position + Vector3(2, 0.2, 0)))
	await _frames(3)
	sled.handle.use()
	await _frames(3)
	check(player.vehicle == sled, "on l'enfourche")
	Input.action_press("forward")
	await _frames(260)
	check(player.global_position.z > level.PASS and main.phase == "route", "sans deltaplane, le col ne se passe pas")
	var thieves := get_tree().get_nodes_in_group("interactable").filter(func(it: Interactable) -> bool: return it.prompt == "Voler un deltaplane")
	thieves[0].use()
	await _frames(3)
	check(Game.slots[Game.GEAR + 1] == Game.GLIDER, "volé dans la remise, il est sur le dos")
	check(await _until(func() -> bool: return main.phase == "descent", 400), "alors on bascule dans la descente")
	_release()
	await _frames(5)
	check(Game.slots[Game.GEAR + 1] == Game.GLIDER and main.level.loot.held(1, Game.GLIDER) >= 0, "avec ce que l'on portait")


func _route_shots(folder: String) -> void:
	await _open("route")
	var player: Player = main.player
	for view: Array in [["r_garage", Vector3(24, 0, -386), Vector3(15, 1, -394)], ["r_jetskis", Vector3(12, 0, -312), Vector3(22, 0.8, -322)], ["r_remise", Vector3(22, 0, -326), Vector3(30, 1.4, -327)], ["r_col", Vector3(3, 0, -22), Vector3(0, 65, 0)]]:
		var at: Vector3 = main.level.ground(view[1])
		player.place(Transform3D(Basis.IDENTITY, at))
		player.look_at(Vector3(view[2].x, player.global_position.y, view[2].z))
		player._pitch = 0.0
		player.camera.rotation.x = 0.0
		await _shot(folder, view[0], 0.6)


# --- La fin de l'histoire --------------------------------------------------------

## Appuie deux fois vite sur « s'accroupir ».
func _double_sneak() -> void:
	for i in 2:
		var event := InputEventAction.new()
		event.action = "crouch"
		event.pressed = true
		main.player._unhandled_input(event)
		await _frames(2)


## L'aile ouverte dans le vide, dans n'importe quelle phase qui le permet.
func _test_wing() -> void:
	await _open("villa")
	var level: Level = main.level
	var player: Player = main.player
	await _frames(10)
	check(player.is_on_floor() and player.global_position.y > 25.0, "on arrive sur le toit de la prison")
	var before := Game.items.duplicate()
	player.jump()
	await _frames(2)
	player.jump()
	await _frames(2)
	check(player.mode == Player.Mode.WALK, "au ras du toit, l'aile ne s'ouvre pas")
	player.global_position = Vector3(0, 40, -740)
	player.velocity = Vector3.ZERO
	await _frames(2)
	player.jump()
	await _frames(3)
	check(player.mode == Player.Mode.RIDE and player.vehicle.kind == Vehicle.WING, "dans le vide, sauter ouvre l'aile")
	check((player.figure as Hero).wing().visible and Game.items == before, "on la voit, et l'inventaire n'a pas bougé")
	player.rotation.y = PI
	player.vehicle.rotation.y = PI
	var high := player.global_position.y
	await _frames(60)
	check(player.global_position.z > -738.0 and player.global_position.y > high - 6.0, "elle plane (%.0f m, %.1f de moins)" % [player.global_position.z + 740.0, high - player.global_position.y])
	await _double_sneak()
	check(player.mode == Player.Mode.WALK and level.landings.dropping, "deux fois accroupi : on la lâche")
	check(level.vehicles.all.values().all(func(v: Vehicle) -> bool: return v.kind != Vehicle.WING) and not (player.figure as Hero).wing().visible, "et elle se replie")
	Game.health = Game.MAX_HEALTH
	check(await _until(func() -> bool: return player.is_on_floor(), 240), "on touche la neige")
	await _frames(5)
	check(Game.health == Game.MAX_HEALTH and not player.padded, "sans se faire mal, cette fois seulement")
	# Ailleurs, rien de tel.
	await _open("ski")
	main.player.global_position += Vector3.UP * 20.0
	await _frames(2)
	check(not main.player.open_wing(), "à la station, on ne s'envole pas")


func _test_villa() -> void:
	await _open("villa")
	var level: Node = main.level
	var player: Player = main.player
	await _frames(10)
	check(level.vehicles.all.size() == level.CARS.size() and not level.chased, "des voitures attendent, la police aussi")
	check(Game.items.is_empty(), "on n'a rien reçu")
	# Tomber dans une voiture.
	var car: Vehicle = level.vehicles.all[1]
	player.global_position = car.global_position + Vector3(0, 24, -14)
	player.rotation.y = PI
	Net.request("wing", [player.global_position, PI])
	await _frames(3)
	check(player.mode == Player.Mode.RIDE, "en vol au-dessus de la route")
	check(await _until(func() -> bool: return not level.landings.near(level.landings.landing(player.global_position, player.velocity) + Vector3.UP, 1.0).is_empty(), 240), "la voiture passe dans le viseur")
	await _double_sneak()
	check(await _until(func() -> bool: return player.vehicle != null and player.vehicle.kind != Vehicle.WING, 200), "on tombe au volant")
	check(await _until(func() -> bool: return level.chased, 30), "la police se lance")
	var car_now: Vehicle = player.vehicle
	check(await _until(func() -> bool: return level._goals[0].origin.distance_to(car_now.global_position) < 9.0, 900), "elle nous rattrape si l'on traîne")
	check(await _until(func() -> bool: return player.vehicle == null, 900), "et nous coince")
	check(level._goals[0].origin.distance_to(level._post(0).origin) < 1.0 and player.global_position.z < -660.0, "retour aux voitures")
	# La semer.
	player.global_position = car_now.global_position + Vector3(2.0, 0.3, 0)
	await _frames(2)
	Net.request("ride", [car_now.id])
	await _frames(3)
	check(player.vehicle == car_now, "on reprend la voiture")
	level._rest = 0.0
	car_now.global_position = level.ground(Vector3(0, 0, -390)) + Vector3.UP * 0.2
	car_now.speed = 0.0
	level._far_for = level.ESCAPE - 0.1
	check(await _until(func() -> bool: return level.lost, 200), "assez loin assez longtemps : semée")
	await _frames(3)
	check(not is_instance_valid(level._barrier), "le portail s'ouvre")
	var now: Dictionary = level.snapshot()
	# Le télésiège.
	player.get_off()
	await _frames(2)
	var seat: Seat = level.lift.seats[0]
	for one: Seat in level.lift.seats:
		if one.global_position.z < seat.global_position.z:
			seat = one
	player.sit(seat, Vector3.ZERO)
	check(player.mode == Player.Mode.SIT, "on s'assoit vraiment sur un siège")
	await _frames(20)
	check(level.saint.global_position.distance_to(player.global_position) < 2.0, "le Père Noël s'assoit à côté")
	check(await _until(func() -> bool: return main.phase == "den", 3000), "là-haut, chez le père Fouettard")
	await _open("villa")
	main.level.restore(1, "state", [now])
	check(main.level.lost and main.level.chased, "un nouveau venu retrouve la poursuite où elle en est")


func _test_den() -> void:
	await _open("den")
	var level: Node = main.level
	var player: Player = main.player
	await _frames(10)
	player.set_mode(Player.Mode.WALK)
	check(player.is_on_floor() and Game.items.is_empty(), "devant la maison, les mains vides")
	Net.request("tie")
	check(level.knots == 0, "de dehors, on ne ligote personne")
	# Il dort : le bruit le dérange.
	player.place(Transform3D(Basis.IDENTITY, level.BED + Vector3(3.0, 0.1, 0)))
	await _frames(5)
	Net.request("tie")
	check(level.knots == 0, "sans corde non plus")
	Game.noise(player.global_position, 1.5)
	check(level.stirring == 0.0, "accroupi, il n'entend rien")
	Game.noise(player.global_position, 9.0)
	check(level.stirring > 0.2, "courir près du lit le fait remuer")
	for i in 6:
		Game.noise(player.global_position, 14.0)
	await _frames(3)
	check(player.global_position.distance_to(level.BED) > 20.0 and level.stirring == 0.0 and not level.tied, "réveillé, il nous jette dehors et se recouche")
	# Un jouet.
	player.place(Transform3D(Basis.IDENTITY, Vector3(level.TOYS[1].x, 0.15, level.TOYS[1].y)))
	await _frames(12)
	check(level.stirring > 0.0, "un jouet couine sous le pied")
	level.stirring = 0.0
	# La corde, et les nœuds.
	var rope: int = level.loot.things.find_custom(func(thing: Dictionary) -> bool: return thing.item == "Corde")
	Net.request("take", [rope])
	check(Game.items.has("Corde"), "la corde est dans le salon")
	player.place(Transform3D(Basis.IDENTITY, level.BED + Vector3(3.0, 0.1, 0)))
	await _frames(3)
	for i in level.KNOTS:
		Net.request("tie")
	check(level.tied and not Game.items.has("Corde") and level.ogre.get_parent() == level.saint, "ligoté, sur l'épaule du Père Noël")
	var now: Dictionary = level.snapshot()
	# Le Père Noël vient jusqu'à la chambre et ressort sans traverser les murs.
	check(await _until(func() -> bool: return level.saint.position.z < level.HOUSE.z + 6.0, 1200), "il entre dans la maison")
	player.place(Transform3D(Basis.IDENTITY, level.ground(Vector3(9.5, 0, -6)) + Vector3.UP * 0.1))
	check(await _until(func() -> bool: return level.saint.position.distance_to(level._sleigh.position) < 9.0, 1500), "puis il nous suit jusqu'au traîneau")
	Net.request("load")
	check(level.loaded and level.ogre.get_parent() == level._sleigh, "chargé à l'arrière")
	player.sit(level._seats[0], level._seats[0].places()[0])
	check(await _in_phase("tour"), "on monte, et l'on s'envole")
	await _open("den")
	main.level.restore(1, "state", [now])
	check(main.level.tied and main.level.knots == 5, "un nouveau venu le trouve ligoté")


func _test_tour() -> void:
	await _open("tour")
	var level: Node = main.level
	var player: Player = main.player
	await _frames(10)
	check(player.mode == Player.Mode.SIT and level.stage == level.Stage.DROP, "assis dans le traîneau")
	Input.action_press("forward")
	Input.action_press("jump")
	await _frames(10)
	_release()
	check(player.mode == Player.Mode.SIT, "on n'en tombe pas par mégarde")
	check(player.outer.current and player.outer.global_position.y > player.global_position.y + 3.0, "la caméra passe au-dessus du dossier : on voit où viser")
	# Trop tôt : raté. Au-dessus de la cour : gagné.
	level.clock = 0.0
	await _frames(2)
	await _double_sneak()
	check(level.falling >= 0.0, "le père Fouettard est lâché")
	check(await _until(func() -> bool: return level.falling < 0.0, 300) and level.stage == level.Stage.DROP, "à côté : on le rattrape, et l'on refait un tour")
	check(await _until(func() -> bool: return Vector2(level.landings.landing(level.ogre.global_position, level._speed).x, level.landings.landing(level.ogre.global_position, level._speed).z).length() < 5.0, 2400), "le rond passe sur la cour")
	await _double_sneak()
	check(await _until(func() -> bool: return level.stage == level.Stage.TOUR, 300), "en plein dedans : direction la ville")
	# Les cadeaux.
	await _double_sneak()
	check(player.mode == Player.Mode.SIT, "sans cadeau, on ne saute pas")
	level.clock = level.LEAVE + 1.0
	await _frames(3)
	check(level.seated_prompt() != "" and Game.items.is_empty(), "la hotte est à portée de main")
	player.interact()
	await _frames(2)
	check(Game.items == [Game.GIFT] and level._sleigh.left < Sleigh.GIFTS, "on prend un cadeau, la hotte se vide")
	player.interact()
	await _frames(2)
	check(Game.items == [Game.GIFT], "un seul à la fois")
	var over := func() -> bool:
		var goal: Dictionary = level.landings.near(level.landings.landing(player.global_position + Vector3.UP * 0.8, level._speed) + Vector3.UP, 1.2)
		return not goal.is_empty() and goal.at.y < 40.0
	check(await _until(over, 3000), "le traîneau passe au-dessus d'une cheminée")
	await _double_sneak()
	check(await _until(func() -> bool: return level._inside >= 0, 240), "on tombe dedans")
	var home: int = level._inside
	await _frames(5)
	check(player.global_position.distance_to(level._home(home)) < 5.0, "et l'on est au salon")
	Net.request("deliver", [(home + 1) % 5])
	check(level.done.is_empty(), "pas sous le sapin d'à côté")
	Net.request("deliver", [home])
	await _frames(2)
	check(level.done == [home] and Game.items.is_empty() and level._placed[home].visible, "le cadeau est sous le sapin")
	level._go_up(home)
	await _frames(4)
	check(player.mode == Player.Mode.RIDE and player.vehicle.kind == Vehicle.WING, "la cheminée nous recrache, l'aile ouverte")
	# Au-dessus du traîneau, on se laisse tomber.
	player.vehicle.global_position = level._sleigh.global_position + Vector3.UP * 14.0 - level._speed * 0.2
	player.vehicle.rotation.y = level._sleigh.rotation.y
	await _frames(2)
	await _double_sneak()
	check(await _until(func() -> bool: return player.mode == Player.Mode.SIT, 200), "et l'on retombe sur le traîneau")
	# Dans la rue, il repasse nous chercher.
	player.set_mode(Player.Mode.WALK)
	player.global_position = level.ground(level.TOWN + Vector3(0, 0, 22)) + Vector3.UP * 0.5
	check(await _until(func() -> bool: return player.mode == Player.Mode.SIT, 400), "tombé dans la rue, il nous repêche")
	var now: Dictionary = level.snapshot()
	await _open("tour")
	level = main.level
	level.restore(1, "state", [now])
	check(level.stage == level.Stage.TOUR and level.done == [home] and level._sleigh.left < Sleigh.GIFTS, "un nouveau venu retrouve la tournée")
	for i in level.HOMES.size():
		if i not in level.done:
			Net.event("delivered", [i, 1])
	check(await _until(func() -> bool: return level.stage == level.Stage.FINALE, 200), "tout est livré : le traîneau file vers la lune")
	level.clock = 21.0
	check(await _in_phase("menu"), "et c'est la fin")


func _view(folder: String, name: String, at: Vector3, to: Vector3, sight := 65.0) -> void:
	var eye := Camera3D.new()
	add_child(eye)
	eye.fov = sight
	eye.far = 4000.0
	eye.global_position = at
	eye.look_at(to)
	eye.make_current()
	main.player.set_process(false)
	main.player.set_physics_process(false)
	await _frames(12)
	eye.make_current()
	await _shot(folder, name)
	main.player.set_process(true)
	main.player.set_physics_process(true)
	eye.queue_free()


func _villa_shots(folder: String) -> void:
	await _open("villa")
	var level: Node = main.level
	await _frames(25)
	await _shot(folder, "v1_toit")
	await _view(folder, "v2_prison", Vector3(40, 34, -725), Vector3(0, 14, -800))
	await _view(folder, "v3_domaine", Vector3(0, 60, -650), Vector3(0, 0, -510))
	await _view(folder, "v4_villa", Vector3(26, 6, -578), Vector3(0, 5, -520))
	main.player.global_position = Vector3(0, 36, -735)
	Net.request("wing", [main.player.global_position, PI])
	await _frames(50)
	await _shot(folder, "v5_vol")
	main.player.get_off()
	main.player.global_position = level.vehicles.all[2].global_position + Vector3.UP * 2.0
	await _frames(2)
	Net.request("ride", [2])
	Input.action_press("forward")
	await _frames(200)
	await _shot(folder, "v6_poursuite")
	_release()
	var car: Vector3 = level.vehicles.all[2].global_position
	await _view(folder, "v7_police", car + Vector3(7, 4, 9), car + Vector3(0, 1, -6))
	await _view(folder, "v8_portail", Vector3(6, 5, -385), Vector3(0, 6, -300))


func _den_shots(folder: String) -> void:
	await _open("den")
	var level: Node = main.level
	await _frames(25)
	await _shot(folder, "d1_arrivee")
	await _view(folder, "d2_salon", Vector3(1.0, 2.6, -21.0), Vector3(-2, 0.6, -30))
	await _view(folder, "d3_lit", Vector3(0.6, 2.9, -32.4), Vector3(-4.6, 1.0, -36.6))
	await _view(folder, "d4_traineau", Vector3(2.0, 4.5, 6), Vector3(12, 1.5, -6))
	Net.event("tied")
	level.saint.position = Vector3(3, 0, -10)
	main.player.global_position = Vector3(3, 0.1, -6)
	await _view(folder, "d5_ligote", Vector3(3.6, 2.6, -4.6), Vector3(3, 1.7, -10))
	Net.event("loaded")
	await _view(folder, "d6_charge", Vector3(6.5, 3.6, 2.5), Vector3(13, 1.4, -4))


func _tour_shots(folder: String) -> void:
	await _open("tour")
	var level: Node = main.level
	Game.view = 1
	level.clock = 2.0
	await _frames(25)
	await _shot(folder, "t1_prison")
	await _view(folder, "t2_cible", Vector3(60, 52, 60), Vector3(0, 6, 0))
	Net.event("stage", [level.Stage.TOUR, level._sleigh.position])
	level.clock = level.LEAVE + 2.0
	await _frames(20)
	await _shot(folder, "t3_ville")
	await _view(folder, "t4_vue", Vector3(0, 62, -330), Vector3(0, 30, -500))
	await _view(folder, "t5_place", level.TOWN + Vector3(5, 3, 40), level.TOWN + Vector3(-3, 11, 0))
	Net.event("gifted", [1])
	Net.event("gifted", [1])
	Net.event("gifted", [1])
	var sleigh: Node3D = level._sleigh
	await _view(folder, "t6_hotte", sleigh.global_transform * Vector3(5.5, 5.0, 7.0), sleigh.global_transform * Vector3(0, 1.6, 0))
	await _view(folder, "t7_salon", level._home(1) + Vector3(-2.6, 2.4, 3.6), level._home(1) + Vector3(0.9, 1.0, -3))
	Net.event("delivered", [1, 1])
	await _view(folder, "t8_livre", level._home(1) + Vector3(0.2, 1.8, 1.0), level._home(1) + Vector3(2.8, 1.0, -2.4))
	level.clock = PI * 81.0 / level.PACE
	await _frames(10)
	await _view(folder, "t9_lune", level.TOWN + Vector3(0, 14, 60), sleigh.global_position + Vector3.UP * 10.0, 50.0)
