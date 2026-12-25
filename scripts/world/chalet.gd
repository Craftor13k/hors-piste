extends Level
## Le chalet-labyrinthe : trouver trois objets, ouvrir le garage, survivre.
## L'hôte décide des ramassages, des serrures et des captures.

const HEIGHT := 3.0
const SYNC_EVERY := 4 ## Position du Père Noël toutes les 4 images (15 Hz).
## Objet requis -> [verrou, texte une fois retiré]
const LOCKS := {
	"Pied-de-biche": ["les planches", "Les planches cèdent dans un craquement !"],
	"Fusible": ["le boîtier électrique", "Le moteur de la porte ronronne."],
	"Clé du garage": ["le cadenas", "Le cadenas tombe."],
}

var maze := Maze.new()
var santa := Santa.new()
var remaining: Array[String] = []
var pickups: Array[Interactable] = []
var exit_door: Interactable
var carried: Dictionary[int, Array] = {} ## Joueur -> numéros d'objets portés.
var conjured: Dictionary[int, Array] = {} ## Joueur -> objets de l'inventaire créatif.
var _traps: Array[Dictionary] = []
var _lock_nodes: Dictionary[String, Node3D] = {}
var _lights: Array[OmniLight3D] = []
var _catching := false
var _tick := 0


func spawn() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Maze.world(Maze.find("P")[0]) + Vector3.UP * 0.05)


## Le couloir de l'entrée est étroit : on s'aligne dans sa longueur.
func spawn_offset(slot: int) -> Vector3:
	return Vector3([0.0, 0.8, -0.8, 1.6][slot], 0, 0)


func status() -> String:
	return "Chances : " + "• ".repeat(Game.chances)


func _ready() -> void:
	remaining.assign(LOCKS.keys())
	sky(Color("05060a"), Color("10131f"), 0.5, Color("0a0b12"), 0.028)
	_build_walls()
	_build_lights()
	_decorate()
	for cell in Maze.find("h"):
		_wardrobe(cell)
	for cell in Maze.find("b"):
		_bell_trap(Maze.world(cell))
	# Même tirage chez tous les joueurs grâce à la graine de l'hôte.
	var spots := Maze.find("i")
	var rng := RandomNumberGenerator.new()
	rng.seed = Net.level_seed
	for i in range(spots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := spots[i]
		spots[i] = spots[j]
		spots[j] = swap
	for i in remaining.size():
		_pickup(i, remaining[i], Maze.world(spots[i]))
	_exit()
	santa.maze = maze
	santa.puppet = not Net.is_host()
	santa.position = Maze.world(Maze.find("S")[0])
	santa.caught.connect(_on_caught)
	santa.spotted.connect(func(victim: Node3D) -> void: Net.event("spotted", [peer_of(victim)]))
	add_child(santa)
	Game.noise_made.connect(func(where: Vector3, radius: float) -> void: Net.request("noise", [where, radius]))


func begin() -> void:
	player.set_mode(Player.Mode.WALK)
	player.cold = true
	player.lamp.visible = true
	Game.clear_items()
	Game.chances = Game.MAX_CHANCES + Net.peers().size() - 1
	Sfx.music("horror")
	Sfx.play("slam", 4.0)
	Game.objective("S'échapper : trouver un pied-de-biche, un fusible et une clé")
	Game.say("La porte s'est verrouillée !  Accroupi : silencieux.")


# --- Construction -----------------------------------------------------------------

func _is_wall(cell: Vector2i) -> bool:
	return cell.y < 0 or cell.y >= Maze.PLAN.size() or cell.x < 0 or cell.x >= Maze.PLAN[0].length() or Maze.PLAN[cell.y][cell.x] == "#"


## Une rangée = un maillage, pour rester sous la limite de lumières par objet.
func _build_walls() -> void:
	var width := Maze.PLAN[0].length()
	var size := Vector2(width, Maze.PLAN.size()) * Maze.CELL
	var center := Vector3(size.x - Maze.CELL, 0, size.y - Maze.CELL) * 0.5
	LowPoly.solid_box(self, Vector3(size.x, 0.2, size.y), center + Vector3.DOWN * 0.1)
	LowPoly.solid_box(self, Vector3(size.x, 0.2, size.y), center + Vector3.UP * (HEIGHT + 0.1))
	for z in Maze.PLAN.size():
		var lp := LowPoly.new()
		for x in width:
			var at := Maze.world(Vector2i(x, z))
			if _is_wall(Vector2i(x, z)):
				_wall_block(lp, x, z, at)
				continue
			for k in 4:
				var tone := Color("6b4a33") if (x * 4 + k) % 2 == 0 else Color("5e402c")
				lp.box(Vector3(Maze.CELL / 4 - 0.015, 0.2, Maze.CELL), at + Vector3((k - 1.5) * Maze.CELL / 4, -0.1, 0), tone)
			lp.box(Vector3(Maze.CELL, 0.2, Maze.CELL), at + Vector3.UP * (HEIGHT + 0.1), Color("33261f"))
			lp.box(Vector3(0.2, 0.22, Maze.CELL), at + Vector3(-Maze.CELL / 2, HEIGHT - 0.1, 0), Color("2c1d15"))
			lp.box(Vector3(Maze.CELL, 0.18, 0.18), at + Vector3(0, HEIGHT - 0.09, -Maze.CELL / 2), Color("2c1d15"))
		lp.node(self)
		var x := 0
		while x < width:
			if not _is_wall(Vector2i(x, z)):
				x += 1
				continue
			var start := x
			while x < width and _is_wall(Vector2i(x, z)):
				x += 1
			LowPoly.solid_box(self, Vector3((x - start) * Maze.CELL, HEIGHT, Maze.CELL), Vector3((start + x - 1) * 0.5 * Maze.CELL, HEIGHT / 2, z * Maze.CELL))
	# Porte d'entrée, verrouillée derrière le joueur.
	var door := LowPoly.new().at(spawn().origin + Vector3(0, 0, Maze.CELL / 2), PI)
	door.box(Vector3(1.7, 2.5, 0.08), Vector3(0, 1.25, 0.02), Color("23150e"))
	for i in 4:
		door.box(Vector3(0.33, 2.3, 0.08), Vector3(-0.52 + i * 0.35, 1.15, 0.07), Color("4a2f20") if i % 2 == 0 else Color("543625"))
	for y: float in [0.5, 1.8]:
		door.box(Vector3(1.4, 0.12, 0.04), Vector3(0, y, 0.13), Color("3b4048"))
	door.box(Vector3(0.2, 0.28, 0.08), Vector3(0.5, 1.15, 0.14), Color("8d949e"))
	door.node(self)
	Interactable.create(self, spawn().origin + Vector3(0, 1.25, Maze.CELL / 2 - 0.12), "Ouvrir la porte",
		func() -> void:
			Sfx.play("slam", -8)
			Game.noise(player.global_position, 14.0)
			Game.say("Verrouillée. Il a dû t'entendre…"), 2.4, Vector3(1.7, 2.5, 0.25))


## Mur en rondins : seules les faces visibles sont construites.
func _wall_block(lp: LowPoly, x: int, z: int, at: Vector3) -> void:
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if _is_wall(Vector2i(x, z) + dir):
			continue
		var face := at + Vector3(dir.x, 0, dir.y) * (Maze.CELL / 2 - 0.05)
		lp.at(face, atan2(dir.x, dir.y))
		for row in 7:
			var tone := Color("8a6244") if row % 2 == 0 else Color("7a553a")
			lp.box(Vector3(Maze.CELL, 0.42, 0.1 if row % 2 == 0 else 0.07), Vector3(0, 0.21 + row * 0.43, 0), tone.darkened(0.12 * LowPoly.rand(x, z, row)))
		lp.box(Vector3(Maze.CELL, 0.26, 0.16), Vector3(0, 0.13, 0.02), Color("3f2a1e"))
		lp.box(Vector3(0.18, HEIGHT, 0.16), Vector3(-Maze.CELL / 2 + 0.06, HEIGHT / 2, 0.02), Color("3f2a1e"))
	lp.at(Vector3.ZERO)


func _build_lights() -> void:
	for cell: Vector2i in [Vector2i(3, 1), Vector2i(9, 3), Vector2i(16, 3), Vector2i(4, 5), Vector2i(11, 7), Vector2i(3, 9), Vector2i(16, 9), Vector2i(7, 11), Vector2i(12, 13), Vector2i(3, 13)]:
		var at := Maze.world(cell) + Vector3.UP * 2.45
		_lights.append(bulb(at, Color("ffa95a"), 1.5, 7.5))
		var lamp := LowPoly.new()
		lamp.cyl(0.02, 0.02, 0.45, Vector3(0, 0.35, 0), Color("20242c"), 4)
		lamp.cyl(0.06, 0.24, 0.16, Vector3(0, 0.14, 0), Color("39424e"), 7)
		lamp.node(self, at)
		var lp := LowPoly.new()
		lp.ball(0.1, Vector3.ZERO, Color("ffd08a"))
		lp.node(self, at, "glow")


func _decorate() -> void:
	for z in Maze.PLAN.size():
		var lp := LowPoly.new()
		var glow := LowPoly.new()
		for x in Maze.PLAN[z].length():
			var cell := Vector2i(x, z)
			var symbol := Maze.PLAN[z][x]
			if symbol in "#hPX":
				continue
			var at := Maze.world(cell)
			if LowPoly.rand(x, z, 4) < 0.24 and symbol != "b":
				var tint := [Color("7d2430"), Color("2f4a63"), Color("5a5230")][int(LowPoly.rand(z, x) * 3)] as Color
				lp.at(at, 0.0 if _is_wall(cell + Vector2i.UP) else PI / 2)
				lp.box(Vector3(2.1, 0.015, 1.2), Vector3(0, 0.008, 0), tint)
				lp.box(Vector3(1.8, 0.018, 0.9), Vector3(0, 0.01, 0), tint.lightened(0.18))
			for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if not _is_wall(cell + dir) or LowPoly.rand(x + dir.x * 0.37, z + dir.y * 0.61, 9) > 0.62:
					continue
				var kind := int(LowPoly.rand(z + dir.x * 0.7, x + dir.y * 0.3, 5) * 12.0)
				var outer := cell.x + dir.x in [0, Maze.PLAN[0].length() - 1] or cell.y + dir.y in [0, Maze.PLAN.size() - 1]
				if kind == 11 and not outer:
					kind = 0
				# Près d'un objet à ramasser, uniquement du décor accroché en hauteur.
				if symbol == "i" and kind in [3, 6, 7, 8, 10]:
					kind = 4
				var face := at + Vector3(dir.x, 0, dir.y) * (Maze.CELL / 2 - 0.02)
				var yaw := atan2(-dir.x, -dir.y)
				Scenery.wall_decor(lp.at(face, yaw), glow.at(face, yaw), kind, LowPoly.rand(x, z) * 10.0)
			# Toiles d'araignée dans les angles.
			if _is_wall(cell + Vector2i.LEFT) and _is_wall(cell + Vector2i.UP):
				lp.at(at + Vector3(-Maze.CELL / 2, HEIGHT - 0.22, -Maze.CELL / 2))
				for k in 3:
					var r := 0.25 + k * 0.2
					lp.box(Vector3(r * 1.5, 0.012, 0.012), Vector3(r * 0.5, -k * 0.05, r * 0.5), Color("b9bec8"), Vector3(0, PI / 4, 0))
		lp.node(self)
		glow.node(self, Vector3.ZERO, "glow")


func _wardrobe(cell: Vector2i) -> void:
	var at := Maze.world(cell)
	var front := Maze.world(maze.beside(cell)) - at
	var turn := atan2(front.x, front.z)
	var lp := LowPoly.new()
	lp.box(Vector3(1.9, 2.4, 1.7), Vector3(0, 1.3, 0), Color("3f5a4a"))
	lp.box(Vector3(2.1, 0.16, 1.9), Vector3(0, 2.55, 0), Color("2f4538"))
	lp.box(Vector3(2.0, 0.18, 1.8), Vector3(0, 0.09, 0), Color("2f4538"))
	for side: float in [-1.0, 1.0]:
		lp.box(Vector3(0.88, 2.15, 0.08), Vector3(side * 0.46, 1.3, 0.86), Color("55775f"))
		for y: float in [0.75, 1.8]:
			lp.box(Vector3(0.6, 0.8, 0.04), Vector3(side * 0.46, y, 0.91), Color("6d9276"))
		for k in 4:
			lp.box(Vector3(0.5, 0.03, 0.03), Vector3(side * 0.46, 1.62 + k * 0.11, 0.94), Color("2f4538"))
		lp.ball(0.05, Vector3(side * 0.1, 1.25, 0.95), Color("d8b45a"))
	lp.node(self, at).rotation.y = turn
	LowPoly.solid_box(self, Vector3(1.9, 2.5, 1.9), at + Vector3.UP * 1.25)
	var it := Interactable.create(self, at + front.normalized() * 0.97 + Vector3.UP * 1.25, "Se cacher", Callable(), 2.6, Vector3(1.8, 2.4, 0.25), turn)
	it.action = func() -> void: _toggle_hide(it, at, front, turn)


func _toggle_hide(it: Interactable, at: Vector3, front: Vector3, turn: float) -> void:
	if player.mode == Player.Mode.HIDDEN:
		player.set_mode(Player.Mode.WALK)
		player.place(Transform3D(Basis(Vector3.UP, turn + PI), at + front * 0.75 + Vector3.UP * 0.05))
		it.prompt = "Se cacher"
		return
	for node in get_tree().get_nodes_in_group("avatars"):
		if node.mode == Player.Mode.HIDDEN and node.feet().distance_to(at) < 1.6:
			Game.say("Il y a déjà quelqu'un là-dedans !")
			return
	# La caméra regarde par la fente des portes.
	player.place(Transform3D(Basis(Vector3.UP, turn + PI), at + front.normalized() * 1.0))
	player.set_mode(Player.Mode.HIDDEN)
	player.hide_spot = it
	player.lamp.visible = false
	it.prompt = "Sortir de l'armoire"


func _bell_trap(at: Vector3) -> void:
	var lp := LowPoly.new()
	for i in 7:
		var p := Vector3((i - 3) * 0.26, 0.09, sin(i * 2.0) * 0.15)
		lp.ball(0.085, p, Color("d8a93a"))
		lp.box(Vector3(0.1, 0.02, 0.18), p, Color("6b4a14"))
	lp.box(Vector3(1.7, 0.02, 0.03), Vector3(0, 0.05, 0), Color("8f1f2b"))
	lp.node(self, at)
	_traps.append({"at": at, "cooldown": 0.0})


func _pickup(index: int, item: String, at: Vector3) -> void:
	var it := Interactable.create(self, at + Vector3.UP * 0.78, "Prendre : " + item, Callable(), 2.6, Vector3(0.95, 0.6, 0.8))
	var table := LowPoly.new()
	table.box(Vector3(0.95, 0.07, 0.72), Vector3(0, 0.6, 0), Color("7a5236"))
	for x: float in [-0.4, 0.4]:
		for z: float in [-0.28, 0.28]:
			table.box(Vector3(0.08, 0.58, 0.08), Vector3(x, 0.29, z), Color("4a3022"))
	table.box(Vector3(0.8, 0.05, 0.6), Vector3(0, 0.2, 0), Color("5f3f2a"))
	table.box(Vector3(0.6, 0.012, 0.45), Vector3(0, 0.642, 0), Color("8f2a34"))
	table.node(self, at)
	var lp := LowPoly.new()
	match item:
		"Pied-de-biche":
			lp.box(Vector3(0.7, 0.05, 0.05), Vector3.ZERO, Color("d2452f"))
			lp.box(Vector3(0.05, 0.05, 0.18), Vector3(0.35, 0, 0.08), Color("d2452f"))
			lp.box(Vector3(0.1, 0.03, 0.12), Vector3(-0.38, 0, 0), Color("9aa2ad"))
		"Fusible":
			lp.cyl(0.07, 0.07, 0.28, Vector3.ZERO, Color("dfe8ea"), 8, Vector3(0, 0, PI / 2))
			for x: float in [-0.14, 0.14]:
				lp.cyl(0.08, 0.08, 0.07, Vector3(x, 0, 0), Color("e0ad45"), 8, Vector3(0, 0, PI / 2))
		_:
			lp.box(Vector3(0.3, 0.05, 0.05), Vector3.ZERO, Color("e3bf4d"))
			lp.box(Vector3(0.05, 0.04, 0.12), Vector3(0.11, 0, 0.06), Color("e3bf4d"))
			lp.cyl(0.1, 0.1, 0.05, Vector3(-0.18, 0, 0), Color("e3bf4d"), 7)
	lp.node(it, Vector3(0, -0.08, 0))
	it.action = func() -> void: Net.request("take", [index])
	pickups.append(it)


func _exit() -> void:
	var at := Maze.world(Maze.find("X")[0]) + Vector3(Maze.CELL / 2, 0, 0)
	var door := LowPoly.new()
	for i in 6:
		door.box(Vector3(0.1, 0.42, 2.3), Vector3(-0.1, 0.22 + i * 0.44, 0), Color("7a868f") if i % 2 == 0 else Color("66717a"))
		door.box(Vector3(0.04, 0.04, 2.3), Vector3(-0.17, 0.42 + i * 0.44, 0), Color("454d55"))
	for side: float in [-1.2, 1.2]:
		door.box(Vector3(0.2, 2.8, 0.14), Vector3(-0.12, 1.4, side), Color("e8b52e") if side > 0 else Color("d9a51f"))
	door.node(self, at)
	var specs := {"Pied-de-biche": Vector3.ZERO, "Fusible": Vector3(-0.24, 1.5, -0.95), "Clé du garage": Vector3(-0.26, 0.5, 0)}
	for item: String in specs:
		var lp := LowPoly.new()
		match item:
			"Pied-de-biche":
				lp.box(Vector3(0.08, 0.2, 2.3), Vector3(-0.22, 1.0, 0), Color("a5794a"), Vector3(0.25, 0, 0))
				lp.box(Vector3(0.08, 0.2, 2.3), Vector3(-0.25, 1.6, 0), Color("b58856"), Vector3(-0.2, 0, 0))
			"Fusible":
				lp.box(Vector3(0.12, 0.44, 0.34), Vector3.ZERO, Color("c9c23c"))
				lp.box(Vector3(0.04, 0.2, 0.06), Vector3(-0.07, 0, 0), Color("20242c"))
			_:
				lp.box(Vector3(0.12, 0.22, 0.2), Vector3.ZERO, Color("d8a93a"))
				lp.cyl(0.08, 0.08, 0.04, Vector3(0, 0.15, 0), Color("9aa2ad"), 7, Vector3(0, 0, PI / 2))
		_lock_nodes[item] = lp.node(self, at + specs[item])
	exit_door = Interactable.create(self, at + Vector3(-0.25, 1.3, 0), "Ouvrir la porte du garage", _try_exit, 3.0, Vector3(0.4, 2.6, 2.4))
	exit_door.auto = true


# --- Règles -------------------------------------------------------------------------

func _try_exit() -> void:
	var useful := remaining.filter(func(item: String) -> bool: return Game.items.has(item))
	if remaining.is_empty() or not useful.is_empty():
		Net.request("unlock")
		return
	var missing := remaining.map(func(item: String) -> String: return "%s (%s)" % [item, LOCKS[item][0]])
	Game.say("Il manque : " + ", ".join(missing))


func conjure(item: String) -> void:
	Net.request("conjure", [LOCKS.keys().find(item)])


## Hôte : valide les demandes des joueurs.
func on_request(sender: int, what: String, args: Array) -> void:
	match what:
		"noise":
			if not Net.is_creative(sender):
				santa.hear(args[0], minf(args[1], 25.0))
		"conjure":
			var wanted: Variant = args[0]
			if Net.is_creative(sender) and wanted is int and wanted >= 0 and wanted < LOCKS.size() and conjured.get(sender, []).size() < Game.BAG_SIZE:
				Net.event("conjured", [wanted, sender])
		"take":
			var index: int = args[0]
			if index >= 0 and index < pickups.size() and pickups[index].enabled:
				Net.event("taken", [index, sender])
		"unlock":
			if remaining.is_empty():
				santa.active = false
				Net.travel("descent")
				return
			for index: int in carried.get(sender, []) + conjured.get(sender, []):
				if remaining.has(LOCKS.keys()[index]):
					Net.event("unlocked", [index, sender])
					return


func on_event(_sender: int, what: String, args: Array) -> void:
	match what:
		"santa":
			santa.follow_host(args[0], args[1], args[2])
		"spotted":
			Game.say("Il t'a vu. COURS !" if args[0] == Net.me() else "Il poursuit %s !" % Net.title(args[0]))
		"taken":
			_taken(args[0], args[1])
		"conjured":
			if not conjured.has(args[1]):
				conjured[args[1]] = []
			conjured[args[1]].append(args[0])
			if args[1] == Net.me():
				Game.add_item(LOCKS.keys()[args[0]])
				Sfx.play("pickup", -8.0)
		"returned":
			for index: int in args[0]:
				pickups[index].enabled = true
				pickups[index].visible = true
		"unlocked":
			_unlocked(LOCKS.keys()[args[0]], args[0], args[1])
		"caught":
			_caught(args[0], args[1])


func _taken(index: int, peer: int) -> void:
	var item: String = LOCKS.keys()[index]
	pickups[index].enabled = false
	pickups[index].visible = false
	if not carried.has(peer):
		carried[peer] = []
	carried[peer].append(index)
	if peer != Net.me():
		Game.say("%s a trouvé : %s" % [Net.title(peer), item])
		return
	Game.add_item(item)
	Sfx.play("pickup")
	if Game.items.size() == 1:
		Game.say("Chaque objet porté fait du bruit quand tu marches…")


func _unlocked(item: String, index: int, peer: int) -> void:
	remaining.erase(item)
	var pockets: Array = carried.get(peer, [])
	(pockets if pockets.has(index) else conjured.get(peer, [])).erase(index)
	_lock_nodes[item].visible = false
	if peer == Net.me():
		Game.use_item(item)
		Game.noise(player.global_position, 10.0)
	Sfx.play("slam", -10.0, 1.4)
	Game.say(LOCKS[item][1])


## Hôte : les objets d'un joueur parti retournent à leur place.
func on_peer_left(peer: int) -> void:
	if Net.is_host() and carried.has(peer) and not carried[peer].is_empty():
		Net.event("returned", [carried[peer].duplicate()])
	carried.erase(peer)
	conjured.erase(peer)


## Hôte : le Père Noël vient d'attraper quelqu'un.
func _on_caught(victim: Node3D) -> void:
	if _catching or not Net.is_host():
		return
	_catching = true
	santa.active = false
	Net.event("caught", [peer_of(victim), Game.chances - 1])
	if Game.chances <= 0:
		Net.travel("lose")
		return
	if not Game.fast:
		await get_tree().create_timer(2.6, false).timeout
	if not is_inside_tree():
		return
	santa.reset_to(Maze.world(Maze.find("S")[0]))
	santa.active = true
	_catching = false


func _caught(peer: int, chances: int) -> void:
	Game.chances = chances
	Sfx.play("caught", 3.0)
	var victim := body_of(peer)
	var push := Vector3.UP * 1.5
	if victim:
		push += (victim.feet() - santa.global_position).normalized() * 2.0
	if peer != Net.me():
		Game.say("Le Père Noël a tué %s !" % Net.title(peer))
		if chances > 0:
			death(peer, push, 0.7)
		return
	player.set_mode(Player.Mode.FROZEN)
	var face := santa.global_position + Vector3.UP * 1.8
	if face.distance_to(player.camera.global_position) > 0.2:
		player.camera.look_at(face)
	player.shake(1.0)
	if chances <= 0:
		return
	Game.say("Il t'a eu… Tu te réveilles dans l'entrée.")
	if player.hide_spot:
		player.hide_spot.prompt = "Se cacher"
	death(peer, push, 0.7)


func _physics_process(dt: float) -> void:
	var chasing := santa.active and santa.state == Santa.State.CHASE
	Sfx.music("chase" if chasing else "horror", -5.0 if chasing else -8.0)
	_tick += 1
	if _tick % SYNC_EVERY == 0:
		Net.stream("santa", [santa.global_position, santa.rotation.y, santa.state])
	# Les ampoules vacillent, surtout quand il approche.
	for i in _lights.size():
		var near := clampf(1.0 - _lights[i].position.distance_to(santa.position) / 9.0, 0.0, 1.0)
		_lights[i].light_energy = 1.5 - (0.15 + near) * LowPoly.rand(_tick / 5, i)
	for trap in _traps:
		trap.cooldown -= dt
		var p := player.global_position
		if trap.cooldown <= 0.0 and Vector2(p.x - trap.at.x, p.z - trap.at.z).length() < 0.8 and not player.crouching:
			trap.cooldown = 3.0
			Sfx.play("bell", 2.0)
			Game.noise(trap.at, 20.0)
			Game.say("Des grelots au sol ! Passe accroupi pour ne pas les faire sonner.")
