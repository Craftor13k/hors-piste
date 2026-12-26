class_name House
extends Level
## Un bâtiment à étages dessiné par Maze, avec quelqu'un qui y rôde : ce que le
## chalet (chalet.gd) et la prison (prison.gd) ont en commun. Murs, escaliers,
## lampes, cachettes, coupures de courant, captures.

const HEIGHT := 3.0
const SYNC_EVERY := 4 ## Position du Père Noël toutes les 4 images (15 Hz).
const FIRST_CUT := 80.0 ## Secondes avant la première coupure de courant.
const DARK_TIME := 45.0
const LIT_TIME := 130.0 ## Entre deux coupures.
const RAIL := 0.7 ## Hauteur des garde-corps : on peut sauter par-dessus.

var maze: Maze
var santa := _prowler() ## Celui qui rôde ; en prison, c'est un gardien.
var opened: Dictionary[String, bool] = {}
var gates: Dictionary[String, Interactable] = {}
## Les couleurs du bâtiment.
var walls: Array[Color] = [Color("8a6244"), Color("7a553a")]
var boards: Array[Color] = [Color("6b4a33"), Color("5e402c")]
var ceiling := Color("33261f")
var beams := Color("2c1d15")
var posts := Color("3f2a1e")
var lamp_color := Color("ffa95a")
var waxed := true ## Le sol reflète la pièce.
var cuts := true ## Le courant se coupe de temps en temps.
var stone := false ## Escaliers et garde-corps en béton et en acier plutôt qu'en bois.
var needs := {} ## Ce qui s'ouvre avec un objet…
var amount := {} ## … et combien il en faut, si c'est plus d'un.
var prompts := {}
var locks := {} ## Objet -> [verrou, texte une fois retiré, sortie]
var _storeys: Array[Node3D] = []
var _leaves: Dictionary[String, Node3D] = {} ## Ce qui pivote à l'ouverture.
var _traps: Array[Dictionary] = []
var _lights: Array[OmniLight3D] = []
var _attic_holes: Array[Vector3] = []
var _catching := false
var _power := FIRST_CUT ## Hôte : secondes avant la prochaine coupure, ou avant le retour du courant.
var _glows: Array[Node3D] = [] ## Tout ce qui luit au plafond et aux murs.
var _air: Environment
var _quiet := false ## Ouvertures déjà faites avant notre arrivée.
var _tick := 0


## À surcharger : une autre silhouette, une autre allure.
func _prowler() -> Santa:
	return Santa.new()


func status() -> String:
	return "Chances : %s\n%s" % ["• ".repeat(Game.chances), names()[Maze.storey_at(player.global_position.y)]]


## Le nom des étages.
func names() -> Array[String]:
	return ["Rez-de-chaussée", "1er étage", "Grenier"]


func snapshot() -> Dictionary:
	return super().merged({"opened": opened.keys(), "dark": dark})


func restore(sender: int, what: String, args: Array) -> void:
	var now: Dictionary = args[0]
	if not now.is_empty():
		_quiet = true
		for name: String in now.get("opened", []):
			if not opened.has(name):
				_open(name)
		_switch(now.get("dark", false))
		_quiet = false
	super(sender, what, args)


func _open(what: String) -> void:
	opened[what] = true


func on_event(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	match what:
		"santa":
			santa.follow_host(args[0], args[1], args[2])
			santa.active = args[3]
		"dazed":
			santa.redden()
			Game.say("Touché ! Il vacille… mais il va se relever.")
		"opened":
			_open(args[0])
		"caught":
			_caught(args[0])
		"thrown": # Ce qu'on jette fait du bruit en tombant : de quoi l'attirer ailleurs.
			if Net.is_host():
				santa.hear(args[1], 9.0)


## Murs, étages et lampes ; puis cachettes, pièges et celui qui rôde.
func _raise() -> void:
	for f in Maze.plans.size():
		var storey := Node3D.new()
		add_child(storey)
		_storeys.append(storey)
		_build_walls(f)
		_build_lights(f)
	for stair in Maze.stairs:
		_staircase(stair)
	for cell: Vector2i in Maze.find("_") + Maze.find("v"):
		if Maze.storey(cell) == 2:
			_attic_holes.append(Maze.world(cell))
	for cell in Maze.find("h"):
		_wardrobe(cell)
	for cell in Maze.find("b"):
		_bell_trap(Maze.world(cell))
	for cell in Maze.find("z"):
		_creaky(Maze.world(cell))


func _let_in(where: Vector3) -> void:
	santa.maze = maze
	santa.puppet = not Net.is_host()
	santa.position = where
	santa.caught.connect(_on_caught)
	santa.spotted.connect(func(victim: Node3D) -> void: Net.event("spotted", [peer_of(victim)]))
	add_child(santa)
	Game.noise_made.connect(func(where_: Vector3, radius: float) -> void: Net.request("noise", [where_, radius]))


## Hôte : une demande que tous les bâtiments comprennent.
func on_request(sender: int, what: String, args: Array) -> void:
	if loot.request(sender, what, args) or vehicles.request(sender, what, args) or downed.has(sender):
		return
	if what == "noise":
		if not Net.is_creative(sender) and not Net.is_vanished(sender):
			santa.hear(args[0], minf(args[1], 25.0))
	else:
		ask(sender, what, args)


## Hôte : les demandes propres à ce bâtiment.
func ask(_sender: int, _what: String, _args: Array) -> void:
	pass


func _is_wall(cell: Vector2i) -> bool:
	return Maze.symbol(cell) == "#"


## Une demi-rangée = un maillage, pour rester sous la limite de lumières par objet.
func _build_walls(f: int) -> void:
	var plan: Array = Maze.plans[f]
	var width: int = plan[0].length()
	var size := Vector2(width, plan.size()) * Maze.CELL
	var center := Vector3(size.x - Maze.CELL, 0, size.y - Maze.CELL) * 0.5
	if f == 0:
		LowPoly.solid_box(self, Vector3(size.x, 0.2, size.y), center + Vector3.DOWN * 0.1)
	var tiles: Array[Vector3] = []
	for z in plan.size():
		var lp := LowPoly.new()
		for x in width:
			if x == width / 2:
				lp.node(_storeys[f])
				lp = LowPoly.new()
			var cell := Vector2i(f * Maze.SHIFT + x, z)
			var symbol := Maze.symbol(cell)
			var at := Vector3(x * Maze.CELL, f * Maze.STOREY, z * Maze.CELL)
			if symbol == "#":
				_wall_block(lp, cell, at)
				continue
			_rails(lp, cell, at)
			if symbol not in Maze.HOLES:
				tiles.append(at)
				for k in 4:
					var tone := boards[(x * 4 + k) % 2]
					lp.box(Vector3(Maze.CELL / 4 - 0.015, 0.1, Maze.CELL), at + Vector3((k - 1.5) * Maze.CELL / 4, -0.05, 0), tone)
			if not Maze.open_above(cell):
				lp.box(Vector3(Maze.CELL, 0.1, Maze.CELL), at + Vector3.UP * (HEIGHT + 0.05), ceiling)
				lp.box(Vector3(0.2, 0.22, Maze.CELL), at + Vector3(-Maze.CELL / 2, HEIGHT - 0.1, 0), beams)
				lp.box(Vector3(Maze.CELL, 0.18, 0.18), at + Vector3(0, HEIGHT - 0.09, -Maze.CELL / 2), beams)
		lp.node(_storeys[f])
		# Murs, puis plafond percé au-dessus des escaliers.
		_solid_runs(f, z, _is_wall, 0.0, Maze.STOREY)
		_solid_runs(f, z, func(cell: Vector2i) -> bool: return not Maze.open_above(cell), HEIGHT, Maze.STOREY - HEIGHT)
	if waxed:
		Parquet.create(_storeys[f], tiles, Vector2.ONE * Maze.CELL, Maze.CELL / 4)


func _grain(wood: String) -> Color:
	var color := Color(wood)
	return Color.from_hsv(0.6, 0.12, minf(1.0, color.v * 1.05)) if stone else color


## Garde-corps entre une case où l'on marche et un vide, sauf en haut des marches.
func _rails(lp: LowPoly, cell: Vector2i, at: Vector3) -> void:
	if Maze.symbol(cell) in "#_v":
		return
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if Maze.symbol(cell + dir) not in Maze.HOLES or Maze.stairs.any(func(stair: Array) -> bool: return Maze.top_of(stair) == cell and stair[1] == -dir):
			continue
		var along := Vector3(absi(dir.y), 0, absi(dir.x))
		var across := Vector3(absi(dir.x), 0, absi(dir.y))
		var edge := at + Vector3(dir.x, 0, dir.y) * (Maze.CELL / 2 - 0.06)
		lp.box(along * Maze.CELL + across * 0.12 + Vector3.UP * 0.1, edge + Vector3.UP * RAIL, _grain("a5794a"))
		lp.box(along * Maze.CELL + across * 0.08 + Vector3.UP * 0.06, edge + Vector3.UP * 0.12, _grain("7a5236"))
		for i in 6:
			lp.box(Vector3(0.07, RAIL, 0.07), edge + along * ((i - 2.5) * Maze.CELL / 6) + Vector3.UP * RAIL / 2, _grain("8a6244") if i % 2 == 0 else _grain("7a553a"))
		# Tranche du plancher.
		lp.box(along * Maze.CELL + across * 0.1 + Vector3.UP * 0.3, edge + Vector3.DOWN * 0.12, _grain("2c1d15"))
		LowPoly.solid_box(self, along * Maze.CELL + across * 0.14 + Vector3.UP * RAIL, edge + Vector3.UP * RAIL / 2)


## Une boîte par suite de cases qui répondent oui à cette question.
func _solid_runs(f: int, z: int, wanted: Callable, from: float, tall: float) -> void:
	var width: int = Maze.plans[f][z].length()
	var x := 0
	while x < width:
		if not wanted.call(Vector2i(f * Maze.SHIFT + x, z)):
			x += 1
			continue
		var start := x
		while x < width and wanted.call(Vector2i(f * Maze.SHIFT + x, z)):
			x += 1
		LowPoly.solid_box(self, Vector3((x - start) * Maze.CELL, tall, Maze.CELL), Vector3((start + x - 1) * 0.5 * Maze.CELL, f * Maze.STOREY + from + tall / 2, z * Maze.CELL))


func _staircase(stair: Array) -> void:
	var f := Maze.storey(stair[0])
	var dir := Vector3(stair[1].x, 0, stair[1].y)
	var side := dir.cross(Vector3.UP)
	var foot := Vector3(posmod(stair[0].x, Maze.SHIFT) * Maze.CELL, f * Maze.STOREY, stair[0].y * Maze.CELL) - dir * Maze.CELL / 2
	var length := Maze.CELL * 2
	var lp := LowPoly.new()
	const STEPS := 13
	for i in STEPS:
		var top := Maze.STOREY * (i + 1) / STEPS
		var at := foot + dir * length * (i + 0.5) / STEPS
		var tone := _grain("7a5236") if i % 2 == 0 else _grain("6b4730")
		lp.box((dir.abs() * length / STEPS + side.abs() * (Maze.CELL - 0.12)) + Vector3.UP * 0.12, at + Vector3.UP * (top - 0.06), tone)
		lp.box((dir.abs() * 0.05 + side.abs() * (Maze.CELL - 0.14)) + Vector3.UP * top, at - dir * length * 0.4 / STEPS + Vector3.UP * top / 2, _grain("3f2a1e"))
		for s: float in [-1.0, 1.0]:
			lp.box(dir.abs() * length / STEPS + side.abs() * 0.06 + Vector3.UP * top, at + side * s * (Maze.CELL / 2 - 0.05) + Vector3.UP * top / 2, _grain("6b4730").darkened(0.1 * (i % 2)))
	for s: float in [-1.0, 1.0]:
		# Le dessous est fermé : on ne passe pas sous les marches.
		for k in 4:
			var tall := Maze.STOREY * (k + 0.5) / 4.0
			LowPoly.solid_box(self, dir.abs() * length / 4.0 + side.abs() * 0.1 + Vector3.UP * tall, foot + dir * length * (k + 0.5) / 4.0 + side * s * (Maze.CELL / 2 - 0.05) + Vector3.UP * tall / 2)
		var edge := side * s * (Maze.CELL / 2 - 0.1)
		lp.rod(foot + edge + Vector3.UP * 0.95, foot + edge + dir * length + Vector3.UP * (Maze.STOREY + 0.95), 0.08, _grain("a5794a"))
		# Tranche du plancher, autour de la trémie.
		lp.box(dir.abs() * length + side.abs() * 0.2 + Vector3.UP * 0.4, foot + edge + dir * length / 2 + Vector3.UP * (HEIGHT + 0.1), _grain("2c1d15"))
	lp.box(side.abs() * Maze.CELL + dir.abs() * 0.12 + Vector3.UP * 0.4, foot + Vector3.UP * (HEIGHT + 0.12), _grain("2c1d15"))
	lp.node(self)
	# On monte sur une rampe lisse, sous les marches.
	var along := (dir * length + Vector3.UP * Maze.STOREY)
	var ramp := LowPoly.solid_box(self, Vector3(Maze.CELL, 0.3, along.length() + 0.1), Vector3.ZERO)
	var up := along.cross(side).normalized() * signf(along.cross(side).y)
	ramp.global_transform = Transform3D(Basis(up.cross(along.normalized()), up, along.normalized()), foot + along / 2 - up * 0.15)


## Mur en rondins : seules les faces visibles sont construites.
func _wall_block(lp: LowPoly, cell: Vector2i, at: Vector3) -> void:
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if _is_wall(cell + dir):
			continue
		var face := at + Vector3(dir.x, 0, dir.y) * (Maze.CELL / 2 - 0.05)
		lp.at(face, atan2(dir.x, dir.y))
		for row in 7:
			var tone := walls[row % 2]
			lp.box(Vector3(Maze.CELL, 0.42, 0.1 if row % 2 == 0 else 0.07), Vector3(0, 0.21 + row * 0.43, 0), tone.darkened(0.12 * LowPoly.rand(cell.x, cell.y, row)))
		lp.box(Vector3(Maze.CELL, 0.26, 0.16), Vector3(0, 0.13, 0.02), posts)
		lp.box(Vector3(0.18, HEIGHT, 0.16), Vector3(-Maze.CELL / 2 + 0.06, HEIGHT / 2, 0.02), posts)
	lp.at(Vector3.ZERO)


func _build_lights(f: int) -> void:
	var cells: Array[Vector2i] = []
	for cell in maze.floors:
		if Maze.storey(cell) == f and Maze.symbol(cell) == "." and not Maze.open_above(cell) and cells.all(func(other: Vector2i) -> bool: return Vector2(other - cell).length() > 4.6):
			cells.append(cell)
	_chandelier(f)
	for cell in cells:
		var at := Maze.world(cell) + Vector3.UP * 2.45
		var light := bulb(at, lamp_color, 2.0, 9.0)
		light.reparent(_storeys[f])
		_lights.append(light)
		var lamp := LowPoly.new()
		lamp.cyl(0.02, 0.02, 0.45, Vector3(0, 0.35, 0), Color("20242c"), 4)
		lamp.cyl(0.06, 0.24, 0.16, Vector3(0, 0.14, 0), Color("39424e"), 7)
		lamp.node(_storeys[f], at)
		var lp := LowPoly.new()
		lp.ball(0.1, Vector3.ZERO, lamp_color.lightened(0.3))
		_glows.append(lp.node(_storeys[f], at, "glow"))


## Un lustre au milieu du plus grand vide, vu des deux étages.
func _chandelier(f: int) -> void:
	var holes := Maze.find("v").filter(func(cell: Vector2i) -> bool: return Maze.storey(cell) == f)
	if holes.size() < 6:
		return
	var at := (Maze.world(holes[0]) + Maze.world(holes[-1])) / 2.0 + Vector3.UP * 1.5
	var iron := LowPoly.new()
	var glow := LowPoly.new()
	iron.cyl(0.03, 0.03, HEIGHT - 1.5, Vector3.UP * (HEIGHT - 1.5) / 2, Color("20242c"), 5)
	for i in 8:
		var a := TAU * i / 8.0
		var tip := Vector3(cos(a), 0, sin(a)) * 1.1
		iron.rod(Vector3.UP * 0.1, tip, 0.05, Color("39424e"))
		iron.rod(tip, Vector3(cos(a + TAU / 8), 0, sin(a + TAU / 8)) * 1.1, 0.05, Color("39424e"))
		glow.ball(0.09, tip + Vector3.UP * 0.12, Color("ffd08a"))
	iron.node(_storeys[f], at)
	_glows.append(glow.node(_storeys[f], at, "glow"))
	var light := bulb(at + Vector3.DOWN * 0.3, Color("ffb066"), 2.0, 13.0)
	light.reparent(_storeys[f])
	_lights.append(light)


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
	it.prompt = "Sortir de l'armoire"


func _bell_trap(at: Vector3) -> void:
	var lp := LowPoly.new()
	for i in 7:
		var p := Vector3((i - 3) * 0.26, 0.09, sin(i * 2.0) * 0.15)
		lp.ball(0.085, p, Color("d8a93a"))
		lp.box(Vector3(0.1, 0.02, 0.18), p, Color("6b4a14"))
	lp.box(Vector3(1.7, 0.02, 0.03), Vector3(0, 0.05, 0), Color("8f1f2b"))
	lp.node(self, at)
	_traps.append({"at": at, "cooldown": 0.0, "loud": 20.0, "text": "Des grelots au sol ! Passe accroupi pour ne pas les faire sonner."})


## Une planche qui grince : on la voit à peine, on l'entend de loin.
func _creaky(at: Vector3) -> void:
	var lp := LowPoly.new()
	for i in 3:
		lp.box(Vector3(0.5, 0.03, 2.2), at + Vector3((i - 1) * 0.55, 0.012 + 0.01 * (i % 2), 0), boards[i % 2].darkened(0.28), Vector3(0, 0.03 * (i - 1), 0.015 * (i - 1)))
	lp.node(_storeys[Maze.storey_at(at.y)])
	_traps.append({"at": at, "cooldown": 0.0, "loud": 13.0, "text": "Le plancher grince ici ! Accroupi, il se tait."})


func _table(at: Vector3) -> void:
	var table := LowPoly.new()
	table.box(Vector3(0.95, 0.07, 0.72), Vector3(0, 0.6, 0), Color("7a5236"))
	for x: float in [-0.4, 0.4]:
		for z: float in [-0.28, 0.28]:
			table.box(Vector3(0.08, 0.58, 0.08), Vector3(x, 0.29, z), Color("4a3022"))
	table.box(Vector3(0.8, 0.05, 0.6), Vector3(0, 0.2, 0), Color("5f3f2a"))
	table.box(Vector3(0.6, 0.012, 0.45), Vector3(0, 0.642, 0), Color("8f2a34"))
	table.node(self, at)


## Repère posé contre le mur de la case : +Z vers la pièce.
func _against(cell: Vector2i) -> Transform3D:
	var side := Maze.wall_side(cell)
	return Transform3D(Basis(Vector3.UP, atan2(-side.x, -side.y)), Maze.world(cell) + Vector3(side.x, 0, side.y) * (Maze.CELL / 2 - 0.1))


func _text(text: String, at: Transform3D, size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.004
	label.modulate = color
	# De l'encre sur du papier n'a ni lueur ni relief : ils empâtent les lettres.
	var ink := color.get_luminance() < 0.3
	label.outline_modulate = Color("1b120c")
	label.outline_size = 0 if ink else 10
	label.transform = at
	add_child(label)
	if not ink:
		Fonts.raise(label)
	return label


func _frame(xf: Transform3D, size: Vector2, y: float) -> void:
	var lp := LowPoly.new()
	lp.box(Vector3(size.x + 0.16, size.y + 0.16, 0.06), Vector3(0, y, 0.06), Color("b8892f"))
	lp.box(Vector3(size.x, size.y, 0.06), Vector3(0, y, 0.08), Color("e9dfc6"))
	lp.node(self).transform = xf


func grabbable(_limp := false) -> Array:
	return [[GravityGun.SANTA, 0, santa.global_transform, AABB(Vector3(-0.6, 0.0, -0.6), Vector3(1.2, 2.3, 1.2))]]


func solids(_near: Vector3) -> Array:
	return [santa.global_position]


func held(kind: int, _key: Variant) -> Node3D:
	return santa if kind == GravityGun.SANTA else null


func tow(kind: int, _key: Variant, goal: Vector3, dt: float) -> Vector3:
	if kind != GravityGun.SANTA:
		return Vector3.INF
	if Net.is_host():
		santa.tow(goal - Vector3.UP * 1.1, dt)
	return santa.global_position + Vector3.UP * 1.1


func toss(kind: int, _key: Variant, _at: Vector3, push: Vector3) -> void:
	if kind == GravityGun.SANTA and Net.is_host():
		santa.toss(push)


func shot(kind: int, _key: Variant, _spot: Vector3, _push: Vector3) -> void:
	if kind == GravityGun.SANTA and santa.daze():
		Net.event("dazed")


## Nouvel hôte : le Père Noël obéit maintenant à cet ordinateur.
func take_over() -> void:
	santa.puppet = false


## Plus personne debout : une chance de moins.
func wiped() -> void:
	if Game.chances <= 1:
		Net.travel("lose")
	else:
		Net.event("wipe", [Game.chances - 1])


## Hôte : le Père Noël vient d'attraper quelqu'un.
func _on_caught(victim: Node3D) -> void:
	if _catching or not Net.is_host():
		return
	_catching = true
	santa.active = false
	Net.event("caught", [peer_of(victim)])
	if not Game.fast:
		await get_tree().create_timer(maxf(2.6, Noel.MEAL + 0.2 if santa.ogre() else 0.0), false).timeout
	if not is_inside_tree():
		return
	santa.walk_away(spawn().origin)
	santa.active = true
	_catching = false


func _caught(peer: int) -> void:
	var victim := body_of(peer)
	var push := Vector3.UP * 1.5
	if victim:
		push += (victim.feet() - santa.global_position).normalized() * 2.0
	var meal := 0.0
	if victim and not Game.fast:
		meal = santa.devour(victim, Figure.dressed(Net.look(peer) if peer != Net.me() else Game.look))
	var wait := maxf(0.7, meal - 0.1)
	if peer != Net.me():
		if meal > 0.0 and victim is Avatar:
			(victim as Avatar).swallow(meal)
		death(peer, push, wait)
		return
	player.set_mode(Player.Mode.FROZEN)
	var face := santa.global_position + Vector3.UP * 1.8
	if face.distance_to(player.camera.global_position) > 0.2:
		player.camera.look_at(face)
	player.shake(1.0)
	Game.say("Il t'a eu…")
	if player.hide_spot:
		player.hide_spot.prompt = "Se cacher"
	if meal > 0.0:
		player.be_eaten(santa.ogre())
		santa.ogre().hide_meal() # C'est moi : je vois par ses yeux.
	death(peer, push, wait)


## Il reste là où il est : qui se réveille au départ a le temps de s'éloigner.
func _respawn(peer: int, chances: int) -> void:
	if downed.has(peer):
		santa.spare(peer)
	super(peer, chances)


func _wake_all(chances: int) -> void:
	for peer in downed:
		santa.spare(peer)
	super(chances)


## Revenir tout seul coûte une chance, sauf la dernière.
func _chances_after() -> int:
	return maxi(1, Game.chances - 1)


## Dans le noir, il ne reste que ce que chacun apporte.
func _switch(off: bool) -> void:
	if off == dark:
		return
	dark = off
	_power = DARK_TIME if dark else LIT_TIME
	for glow in _glows:
		glow.visible = not dark
	for light in _lights:
		light.visible = not dark
	_air.ambient_light_energy = (0.035 if dark else 1.05) * (0.85 if Game.on_web else 1.0)
	# La buée et la poussière ne brillent pas toutes seules.
	for body in get_tree().get_nodes_in_group("players"):
		for cloud: CPUParticles3D in body.find_children("*", "CPUParticles3D", true, false):
			cloud.visible = not dark
	Daylight.set_sky(_air.ambient_light_color, _air.ambient_light_energy)
	Daylight.refit()


func _physics_process(dt: float) -> void:
	_count_down(dt)
	_power -= dt
	if cuts and _power <= 0.0 and Net.is_host() and (dark or santa.active):
		Net.event("power", [dark])
	_tick += 1
	if _tick % 10 == 1:
		_show_storeys()
	if _tick % SYNC_EVERY == 0:
		Net.stream("santa", [santa.global_position, santa.rotation.y, santa.state, santa.active or _catching])
	# Les ampoules vacillent, surtout quand il approche.
	for i in _lights.size():
		var near := clampf(1.0 - _lights[i].position.distance_to(santa.position) / 9.0, 0.0, 1.0)
		_lights[i].light_energy = 2.0 - (0.15 + near) * LowPoly.rand(_tick / 5, i)
	for trap in _traps:
		trap.cooldown -= dt
		var p := player.global_position
		if trap.cooldown <= 0.0 and absf(p.y - trap.at.y) < 0.5 and Vector2(p.x - trap.at.x, p.z - trap.at.z).length() < 0.8 and not player.crouching:
			trap.cooldown = 3.0
			Game.noise(trap.at, trap.loud)
			Game.say(trap.text)


## Le balcon relie les deux premiers niveaux : on les voit ensemble. Le grenier
## n'apparaît que de près, par son escalier ou par son trou.
func _show_storeys() -> void:
	var p := player.global_position
	var here := Maze.storey_at(p.y)
	var close := here > 0 and _attic_holes.any(func(at: Vector3) -> bool: return Vector2(at.x - p.x, at.z - p.z).length() < 10.0)
	for f in _storeys.size():
		_storeys[f].visible = close or (here < 2) == (f < 2)
	# Un joueur à terre se devine à travers les murs, mais pas ses anciens corps.
	for corpse: Corpse in corpses.values():
		corpse.figure.outline(corpse.peer != 0 and corpse.peer != Net.me() and downed.get(corpse.peer) == corpse, true)


# --- Verrous et cachettes -------------------------------------------------------

static func _shuffled(list: Array, rng: RandomNumberGenerator) -> Array:
	var out := list.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = out[i]
		out[i] = out[j]
		out[j] = swap
	return out


func _try_open(what: String) -> void:
	var many: int = amount.get(what, 1)
	if Game.items.count(needs[what]) >= many or Net.is_creative(Net.me()):
		Net.request("open", [what])
		return
	Game.say("Il faut : %s%s." % [needs[what], " ×%d" % many if many > 1 else ""])


func _gate(what: String, at: Vector3, size: Vector3, yaw: float) -> void:
	gates[what] = Interactable.create(self, at, prompts[what], _try_open.bind(what), 2.8, size, yaw)


func _leaf(what: String, at: Transform3D, lp: LowPoly, kind := "lit") -> Node3D:
	var leaf := lp.node(self, Vector3.ZERO, kind)
	leaf.transform = at
	_leaves[what] = leaf
	return leaf


## Une grille d'aération vissée au ras du sol.
func _vent(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var hole := LowPoly.new()
	hole.box(Vector3(1.1, 0.9, 0.1), Vector3(0, 0.6, 0.02), Color("6c7680"))
	hole.box(Vector3(0.9, 0.7, 0.06), Vector3(0, 0.6, 0.06), Color("0c0e12"))
	hole.node(self).transform = xf
	var grate := LowPoly.new()
	for i in 6:
		grate.box(Vector3(0.96, 0.06, 0.04), Vector3(0, -0.32 + i * 0.13, 0), Color("a9b2bc"), Vector3(0.4, 0, 0))
	for x: float in [-0.5, 0.5]:
		grate.box(Vector3(0.06, 0.8, 0.05), Vector3(x, 0, 0), Color("8b949e"))
		for y: float in [-0.36, 0.36]:
			grate.cyl(0.03, 0.03, 0.03, Vector3(x, y, 0.04), Color("4d555e"), 6, Vector3(PI / 2, 0, 0))
	_leaf("vent", xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0.13)), grate)
	_gate("vent", xf * Vector3(0, 0.65, 0.2), Vector3(1.2, 1.1, 0.35), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.45, 0.45)


func _crate(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	for side: float in [-1.0, 1.0]:
		lp.box(Vector3(0.08, 0.8, 0.9), Vector3(side * 0.6, 0.4, 0.55), Color("a5794a"))
		lp.box(Vector3(1.2, 0.8, 0.08), Vector3(0, 0.4, 0.55 + side * 0.45), Color("b58856"))
	lp.box(Vector3(1.2, 0.08, 0.9), Vector3(0, 0.04, 0.55), Color("7a553a"))
	lp.box(Vector3(1.36, 0.1, 0.06), Vector3(0, 0.42, 1.03), Color("7a553a"), Vector3(0, 0, 0.5))
	lp.node(self).transform = xf
	var lid := LowPoly.new()
	for i in 4:
		lid.box(Vector3(1.34, 0.06, 0.22), Vector3(0, 0, (i - 1.5) * 0.25), Color("b58856") if i % 2 == 0 else Color("a5794a"))
	for x: float in [-0.55, 0.55]:
		lid.box(Vector3(0.1, 0.05, 0.96), Vector3(x, 0.05, 0), Color("8a6244"))
	_leaf("crate", xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.83, 0.55)), lid)
	_gate("crate", xf * Vector3(0, 0.5, 0.55), Vector3(1.4, 1.0, 1.1), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.98, 0.7)


func _try_out(way: String, left: Array[String]) -> void:
	if left.is_empty() or left.any(func(item: String) -> bool: return Game.items.has(item)) or Net.is_creative(Net.me()):
		Net.request("unlock", [way])
		return
	Game.noise(player.global_position, 6.0)
	Game.say("Il manque : " + ", ".join(left.map(func(item: String) -> String: return "%s (%s)" % [item, locks[item][0]])))


## Hôte : retire un verrou de cette sortie avec ce que porte ce joueur. Vrai si la
## voie est libre ; en créatif, elle l'est même avec ses verrous.
func _force(sender: int, left: Array[String], tools: Array[String]) -> bool:
	if left.is_empty() or Net.is_creative(sender):
		return true
	for index in loot.carried(sender):
		var item: String = loot.things[index].item
		if left.has(item):
			if item not in tools:
				loot.spend(index)
			Net.event("unlocked", [item, sender])
			return false
	return false


## Hôte : ce qu'il faut pour ouvrir, le joueur le porte-t-il ? Ce qui n'est pas un outil est dépensé.
func _pay(sender: int, what: String, tools: Array[String]) -> bool:
	var many: int = amount.get(what, 1)
	var keys := loot.carried(sender).filter(func(index: int) -> bool: return loot.things[index].item == needs[what])
	if keys.size() < many and not Net.is_creative(sender):
		return false
	if needs[what] not in tools:
		for index: int in keys.slice(0, many):
			loot.spend(index)
	return true
