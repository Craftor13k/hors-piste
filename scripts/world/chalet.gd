extends Level
## Le chalet-labyrinthe, sur trois niveaux : trouver trois objets, ouvrir le
## garage, survivre. L'hôte décide des ramassages, des serrures et des captures.
##
## D'où vient chaque objet (les tests vérifient que tout reste faisable) :
##   Clé du grenier   posée au rez-de-chaussée
##   Clé du coffre    posée au grenier, derrière la porte de la Clé du grenier
##   Fusible          dans le coffre (Clé du coffre)
##   Pied-de-biche    dans le placard aux leviers ; l'ordre est sur un tableau
##   Clé du garage    dans le coffre-fort ; un chiffre du code à chaque niveau

const HEIGHT := 3.0
const SYNC_EVERY := 4 ## Position du Père Noël toutes les 4 images (15 Hz).
## Objet requis -> [verrou, texte une fois retiré]
const LOCKS := {
	"Pied-de-biche": ["les planches", "Les planches cèdent dans un craquement !"],
	"Fusible": ["le boîtier électrique", "Le moteur de la porte ronronne."],
	"Clé du garage": ["le cadenas", "Le cadenas tombe."],
}
## Ce qui s'ouvre avec une clé, et ce que contient chaque cachette.
const NEEDS := {"attic": "Clé du grenier", "chest": "Clé du coffre"}
const GIVES := {"chest": "Fusible", "safe": "Clé du garage", "levers": "Pied-de-biche"}
const OPENED := {
	"attic": "La porte du grenier est ouverte.",
	"chest": "Le coffre s'ouvre : il y a un fusible !",
	"safe": "Clac ! Le coffre-fort s'ouvre : une clé !",
	"levers": "Un placard s'ouvre : un pied-de-biche !",
}
const LEVER_COLORS: Array[Color] = [Color("d8453a"), Color("3f8fd2"), Color("f0b62e"), Color("58a65c")]
const FIRST_CUT := 80.0 ## Secondes avant la première coupure de courant.
const DARK_TIME := 45.0
const LIT_TIME := 130.0 ## Entre deux coupures.
const SPECIAL := "/_gcklo123vt"
const RAIL := 0.7 ## Hauteur des garde-corps : on peut sauter par-dessus.

var maze := Maze.new()
var santa := Santa.new()
var remaining: Array[String] = []
var exit_door: Interactable
var opened: Dictionary[String, bool] = {}
var code: Array[int] = [] ## Les trois chiffres du coffre-fort.
var order: Array[int] = [] ## Les leviers, dans l'ordre où les baisser.
var dials: Array[int] = [0, 0, 0]
var pulled: Array[int] = []
var gates: Dictionary[String, Interactable] = {}
var _storeys: Array[Node3D] = []
var _leaves: Dictionary[String, Node3D] = {} ## Ce qui pivote à l'ouverture.
var _attic_wall: StaticBody3D
var _digits: Array[Label3D] = []
var _handles: Array[Node3D] = []
var _traps: Array[Dictionary] = []
var _lock_nodes: Dictionary[String, Node3D] = {}
var _lights: Array[OmniLight3D] = []
var _attic_holes: Array[Vector3] = []
var _catching := false
var _power := FIRST_CUT ## Hôte : secondes avant la prochaine coupure, ou avant le retour du courant.
var _glows: Array[Node3D] = [] ## Tout ce qui luit au plafond et aux murs.
var _air: Environment
var _quiet := false ## Ouvertures déjà faites avant notre arrivée.
var _tick := 0


func spawn() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Maze.world(Maze.find("P")[0]) + Vector3.UP * 0.05)


## Le couloir de l'entrée est étroit : on s'aligne dans sa longueur.
func spawn_offset(slot: int) -> Vector3:
	return Vector3([0.0, 0.8, -0.8, 1.6][slot % 4], 0, 0)


func status() -> String:
	return "Chances : %s\n%s" % ["• ".repeat(Game.chances), ["Rez-de-chaussée", "1er étage", "Grenier"][Maze.storey_at(player.global_position.y)]]


func _ready() -> void:
	remaining.assign(LOCKS.keys())
	_air = sky(Color("05060a"), Color("1c2236"), 1.05, Color("0c0e17"), 0.02)
	for f in Maze.PLANS.size():
		var storey := Node3D.new()
		add_child(storey)
		_storeys.append(storey)
		_build_walls(f)
		_build_lights(f)
		_decorate(f)
	for stair in Maze.STAIRS:
		_staircase(stair)
	for cell: Vector2i in Maze.find("_") + Maze.find("v"):
		if Maze.storey(cell) == 2:
			_attic_holes.append(Maze.world(cell))
	_front_door()
	_dining_table()
	for cell in Maze.find("h"):
		_wardrobe(cell)
	for cell in Maze.find("b"):
		_bell_trap(Maze.world(cell))
	# Même tirage chez tous les joueurs grâce à la graine de l'hôte.
	var rng := RandomNumberGenerator.new()
	rng.seed = Net.level_seed
	code = [rng.randi_range(1, 9), rng.randi_range(0, 9), rng.randi_range(0, 9)]
	order = [0, 1, 2, 3]
	for i in range(3, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := order[i]
		order[i] = order[j]
		order[j] = swap
	_attic_door(Maze.find("g")[0])
	var homes := {"levers": _lever_wall(Maze.find("l")[0]), "chest": _chest(Maze.find("c")[0]), "safe": _safe(Maze.find("k")[0])}
	_order_painting(Maze.find("o")[0])
	for i in 3:
		_clue(Maze.find(str(i + 1))[0], i)
	# Même ordre que Game.ITEMS : les numéros servent aux commandes.
	for item: String in LOCKS:
		loot.add(item, homes[GIVES.find_key(item)], Loot.HIDDEN)
	var taken: Array[Vector3] = []
	for spec: Array in [["Clé du grenier", 0], ["Clé du coffre", 2]]:
		var spots := Maze.find("i").filter(func(cell: Vector2i) -> bool: return Maze.storey(cell) == spec[1])
		var at := Maze.world(spots[rng.randi_range(0, spots.size() - 1)])
		_table(at)
		loot.add(spec[0], at + Vector3.UP * 0.78)
		taken.append(at)
	# Une arme, à l'étage : elle arrête le Père Noël un moment, pas pour de bon.
	var free := Maze.find("i").filter(func(cell: Vector2i) -> bool: return Maze.storey(cell) == 1 and Maze.world(cell) not in taken)
	var rack := Maze.world(free[rng.randi_range(0, free.size() - 1)])
	_table(rack)
	loot.add(Game.SNIPER, rack + Vector3.UP * 0.82)
	loot.taken.connect(func(_index: int, peer: int) -> void:
		if peer == Net.me() and Game.items.size() == 1:
			Game.say("Chaque objet porté fait du bruit quand tu marches…"))
	_exit()
	santa.maze = maze
	santa.puppet = not Net.is_host()
	santa.position = Maze.world(Maze.find("S")[0])
	santa.caught.connect(_on_caught)
	santa.spotted.connect(func(victim: Node3D) -> void: Net.event("spotted", [peer_of(victim)]))
	add_child(santa)
	Game.noise_made.connect(func(where: Vector3, radius: float) -> void: Net.request("noise", [where, radius]))


func begin() -> void:
	Fx.drift(player, Color("cdbda6"), 2.3, 130, 0.6).position.y = 0.24 # La poussière du plancher.
	player.set_mode(Player.Mode.WALK)
	player.cold = true
	Game.chances = Game.MAX_CHANCES + Net.crew().size() - 1
	Game.objective("S'échapper : trouver pied-de-biche, fusible et clé")
	Game.say("La porte s'est verrouillée !  Accroupi : silencieux.")


# --- Construction -----------------------------------------------------------------

func _is_wall(cell: Vector2i) -> bool:
	return Maze.symbol(cell) == "#"


## Une rangée = un maillage, pour rester sous la limite de lumières par objet.
func _build_walls(f: int) -> void:
	var plan: Array = Maze.PLANS[f]
	var width: int = plan[0].length()
	var size := Vector2(width, plan.size()) * Maze.CELL
	var center := Vector3(size.x - Maze.CELL, 0, size.y - Maze.CELL) * 0.5
	if f == 0:
		LowPoly.solid_box(self, Vector3(size.x, 0.2, size.y), center + Vector3.DOWN * 0.1)
	var tiles: Array[Vector3] = []
	for z in plan.size():
		var lp := LowPoly.new()
		for x in width:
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
					var tone := Color("6b4a33") if (x * 4 + k) % 2 == 0 else Color("5e402c")
					lp.box(Vector3(Maze.CELL / 4 - 0.015, 0.1, Maze.CELL), at + Vector3((k - 1.5) * Maze.CELL / 4, -0.05, 0), tone)
			if not Maze.open_above(cell):
				lp.box(Vector3(Maze.CELL, 0.1, Maze.CELL), at + Vector3.UP * (HEIGHT + 0.05), Color("33261f"))
				lp.box(Vector3(0.2, 0.22, Maze.CELL), at + Vector3(-Maze.CELL / 2, HEIGHT - 0.1, 0), Color("2c1d15"))
				lp.box(Vector3(Maze.CELL, 0.18, 0.18), at + Vector3(0, HEIGHT - 0.09, -Maze.CELL / 2), Color("2c1d15"))
		lp.node(_storeys[f])
		# Murs, puis plafond percé au-dessus des escaliers.
		_solid_runs(f, z, _is_wall, 0.0, Maze.STOREY)
		_solid_runs(f, z, func(cell: Vector2i) -> bool: return not Maze.open_above(cell), HEIGHT, Maze.STOREY - HEIGHT)
	Parquet.create(_storeys[f], tiles, Vector2.ONE * Maze.CELL, Maze.CELL / 4)


## Garde-corps entre une case où l'on marche et un vide, sauf en haut des marches.
func _rails(lp: LowPoly, cell: Vector2i, at: Vector3) -> void:
	if Maze.symbol(cell) in "#_v":
		return
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if Maze.symbol(cell + dir) not in Maze.HOLES or Maze.STAIRS.any(func(stair: Array) -> bool: return Maze.top_of(stair) == cell and stair[1] == -dir):
			continue
		var along := Vector3(absi(dir.y), 0, absi(dir.x))
		var across := Vector3(absi(dir.x), 0, absi(dir.y))
		var edge := at + Vector3(dir.x, 0, dir.y) * (Maze.CELL / 2 - 0.06)
		lp.box(along * Maze.CELL + across * 0.12 + Vector3.UP * 0.1, edge + Vector3.UP * RAIL, Color("a5794a"))
		lp.box(along * Maze.CELL + across * 0.08 + Vector3.UP * 0.06, edge + Vector3.UP * 0.12, Color("7a5236"))
		for i in 6:
			lp.box(Vector3(0.07, RAIL, 0.07), edge + along * ((i - 2.5) * Maze.CELL / 6) + Vector3.UP * RAIL / 2, Color("8a6244") if i % 2 == 0 else Color("7a553a"))
		# Tranche du plancher.
		lp.box(along * Maze.CELL + across * 0.1 + Vector3.UP * 0.3, edge + Vector3.DOWN * 0.12, Color("2c1d15"))
		LowPoly.solid_box(self, along * Maze.CELL + across * 0.14 + Vector3.UP * RAIL, edge + Vector3.UP * RAIL / 2)


## Une boîte par suite de cases qui répondent oui à cette question.
func _solid_runs(f: int, z: int, wanted: Callable, from: float, tall: float) -> void:
	var width: int = Maze.PLANS[f][z].length()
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
		var tone := Color("7a5236") if i % 2 == 0 else Color("6b4730")
		lp.box((dir.abs() * length / STEPS + side.abs() * (Maze.CELL - 0.12)) + Vector3.UP * 0.12, at + Vector3.UP * (top - 0.06), tone)
		lp.box((dir.abs() * 0.05 + side.abs() * (Maze.CELL - 0.14)) + Vector3.UP * top, at - dir * length * 0.4 / STEPS + Vector3.UP * top / 2, Color("3f2a1e"))
		for s: float in [-1.0, 1.0]:
			lp.box(dir.abs() * length / STEPS + side.abs() * 0.06 + Vector3.UP * top, at + side * s * (Maze.CELL / 2 - 0.05) + Vector3.UP * top / 2, Color("6b4730").darkened(0.1 * (i % 2)))
	for s: float in [-1.0, 1.0]:
		# Le dessous est fermé : on ne passe pas sous les marches.
		for k in 4:
			var tall := Maze.STOREY * (k + 0.5) / 4.0
			LowPoly.solid_box(self, dir.abs() * length / 4.0 + side.abs() * 0.1 + Vector3.UP * tall, foot + dir * length * (k + 0.5) / 4.0 + side * s * (Maze.CELL / 2 - 0.05) + Vector3.UP * tall / 2)
		var edge := side * s * (Maze.CELL / 2 - 0.1)
		lp.rod(foot + edge + Vector3.UP * 0.95, foot + edge + dir * length + Vector3.UP * (Maze.STOREY + 0.95), 0.08, Color("a5794a"))
		# Tranche du plancher, autour de la trémie.
		lp.box(dir.abs() * length + side.abs() * 0.2 + Vector3.UP * 0.4, foot + edge + dir * length / 2 + Vector3.UP * (HEIGHT + 0.1), Color("2c1d15"))
	lp.box(side.abs() * Maze.CELL + dir.abs() * 0.12 + Vector3.UP * 0.4, foot + Vector3.UP * (HEIGHT + 0.12), Color("2c1d15"))
	lp.node(self)
	# On monte sur une rampe lisse, sous les marches.
	var along := (dir * length + Vector3.UP * Maze.STOREY)
	var ramp := LowPoly.solid_box(self, Vector3(Maze.CELL, 0.3, along.length() + 0.1), Vector3.ZERO)
	var up := along.cross(side).normalized() * signf(along.cross(side).y)
	ramp.global_transform = Transform3D(Basis(up.cross(along.normalized()), up, along.normalized()), foot + along / 2 - up * 0.15)


func _front_door() -> void:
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
			if Net.is_creative(Net.me()):
				Net.ready_for("night")
				return
			Game.noise(player.global_position, 14.0)
			Game.say("Verrouillée. Il a dû t'entendre…"), 2.4, Vector3(1.7, 2.5, 0.25))


## Mur en rondins : seules les faces visibles sont construites.
func _wall_block(lp: LowPoly, cell: Vector2i, at: Vector3) -> void:
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if _is_wall(cell + dir):
			continue
		var face := at + Vector3(dir.x, 0, dir.y) * (Maze.CELL / 2 - 0.05)
		lp.at(face, atan2(dir.x, dir.y))
		for row in 7:
			var tone := Color("8a6244") if row % 2 == 0 else Color("7a553a")
			lp.box(Vector3(Maze.CELL, 0.42, 0.1 if row % 2 == 0 else 0.07), Vector3(0, 0.21 + row * 0.43, 0), tone.darkened(0.12 * LowPoly.rand(cell.x, cell.y, row)))
		lp.box(Vector3(Maze.CELL, 0.26, 0.16), Vector3(0, 0.13, 0.02), Color("3f2a1e"))
		lp.box(Vector3(0.18, HEIGHT, 0.16), Vector3(-Maze.CELL / 2 + 0.06, HEIGHT / 2, 0.02), Color("3f2a1e"))
	lp.at(Vector3.ZERO)


func _build_lights(f: int) -> void:
	var cells: Array[Vector2i] = []
	for cell in maze.floors:
		if Maze.storey(cell) == f and Maze.symbol(cell) == "." and not Maze.open_above(cell) and cells.all(func(other: Vector2i) -> bool: return Vector2(other - cell).length() > 4.2):
			cells.append(cell)
	_chandelier(f)
	for cell in cells:
		var at := Maze.world(cell) + Vector3.UP * 2.45
		var light := bulb(at, Color("ffa95a"), 2.0, 9.0)
		light.reparent(_storeys[f])
		_lights.append(light)
		var lamp := LowPoly.new()
		lamp.cyl(0.02, 0.02, 0.45, Vector3(0, 0.35, 0), Color("20242c"), 4)
		lamp.cyl(0.06, 0.24, 0.16, Vector3(0, 0.14, 0), Color("39424e"), 7)
		lamp.node(_storeys[f], at)
		var lp := LowPoly.new()
		lp.ball(0.1, Vector3.ZERO, Color("ffd08a"))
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


## Longue table de la grande salle : on tourne autour, on voit par-dessus.
func _dining_table() -> void:
	var cells := Maze.find("t")
	var at := (Maze.world(cells[0]) + Maze.world(cells[-1])) / 2.0
	var long := cells.size() * Maze.CELL - 0.7
	var lp := LowPoly.new()
	lp.box(Vector3(long, 0.09, 1.3), Vector3(0, 0.78, 0), Color("7a5236"))
	lp.box(Vector3(long - 0.3, 0.012, 0.6), Vector3(0, 0.83, 0), Color("8f2a34"))
	for x: float in [-1.0, 1.0]:
		lp.box(Vector3(0.16, 0.76, 1.0), Vector3(x * (long / 2 - 0.4), 0.38, 0), Color("4a3022"))
	for i in 5:
		var x := (i - 2) * long / 5.5
		for side: float in [-1.0, 1.0]:
			lp.cyl(0.14, 0.14, 0.02, Vector3(x, 0.84, side * 0.42), Color("dfe5ea"), 9)
		lp.cyl(0.03, 0.04, 0.16, Vector3(x, 0.91, 0.05 * (i % 2)), Color("e9dfc6"), 6)
	for side: float in [-1.0, 1.0]:
		lp.box(Vector3(long - 0.5, 0.08, 0.34), Vector3(0, 0.45, side * 0.95), Color("6b4730"))
		Seat.add(self, at + Vector3(0, 0.49, side * 0.95), long - 0.5, PI if side < 0.0 else 0.0)
		for x: float in [-1.0, 1.0]:
			lp.box(Vector3(0.1, 0.42, 0.3), Vector3(x * (long / 2 - 0.6), 0.21, side * 0.95), Color("4a3022"))
	lp.node(self, at)
	# Un peu plus haut que le plateau : monter dessus mettrait hors d'atteinte.
	LowPoly.solid_box(self, Vector3(long, 1.2, 1.3), at + Vector3.UP * 0.6)


func _decorate(f: int) -> void:
	for z in Maze.PLANS[f].size():
		var lp := LowPoly.new()
		var glow := LowPoly.new()
		for column in Maze.PLANS[f][z].length():
			var x: int = f * Maze.SHIFT + column
			var cell := Vector2i(x, z)
			var symbol := Maze.symbol(cell)
			if symbol in "#hPX" or symbol in SPECIAL:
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
				var outer: bool = column + dir.x in [0, Maze.PLAN[0].length() - 1] or cell.y + dir.y in [0, Maze.PLAN.size() - 1]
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
		lp.node(_storeys[f])
		_glows.append(glow.node(_storeys[f], Vector3.ZERO, "glow"))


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
	_traps.append({"at": at, "cooldown": 0.0})


func _table(at: Vector3) -> void:
	var table := LowPoly.new()
	table.box(Vector3(0.95, 0.07, 0.72), Vector3(0, 0.6, 0), Color("7a5236"))
	for x: float in [-0.4, 0.4]:
		for z: float in [-0.28, 0.28]:
			table.box(Vector3(0.08, 0.58, 0.08), Vector3(x, 0.29, z), Color("4a3022"))
	table.box(Vector3(0.8, 0.05, 0.6), Vector3(0, 0.2, 0), Color("5f3f2a"))
	table.box(Vector3(0.6, 0.012, 0.45), Vector3(0, 0.642, 0), Color("8f2a34"))
	table.node(self, at)


# --- Énigmes ----------------------------------------------------------------------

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
	label.outline_modulate = Color("1b120c")
	label.outline_size = 10
	label.transform = at
	add_child(label)
	Fonts.raise(label)
	return label


func _frame(xf: Transform3D, size: Vector2, y: float) -> void:
	var lp := LowPoly.new()
	lp.box(Vector3(size.x + 0.16, size.y + 0.16, 0.06), Vector3(0, y, 0.06), Color("b8892f"))
	lp.box(Vector3(size.x, size.y, 0.06), Vector3(0, y, 0.08), Color("e9dfc6"))
	lp.node(self).transform = xf


func _attic_door(cell: Vector2i) -> void:
	var at := Maze.world(cell)
	maze.block(cell, true)
	_attic_wall = LowPoly.solid_box(self, Vector3(0.2, HEIGHT, Maze.CELL), at + Vector3.UP * HEIGHT / 2)
	var frame := LowPoly.new()
	for side: float in [-1.0, 1.0]:
		frame.box(Vector3(0.26, HEIGHT, 0.4), Vector3(0, HEIGHT / 2, side * 1.1), Color("3f2a1e"))
	frame.box(Vector3(0.26, 0.6, Maze.CELL), Vector3(0, HEIGHT - 0.3, 0), Color("3f2a1e"))
	frame.node(self, at)
	var hinge := Node3D.new()
	hinge.position = at + Vector3(0, 0, -0.9)
	add_child(hinge)
	var door := LowPoly.new()
	for i in 5:
		door.box(Vector3(0.1, 2.4, 0.34), Vector3(0, 1.2, 0.18 + i * 0.36), Color("5b4a63") if i % 2 == 0 else Color("66546f"))
	for y: float in [0.5, 1.9]:
		door.box(Vector3(0.16, 0.14, 1.7), Vector3(0, y, 0.9), Color("3b4048"))
	for x: float in [-0.1, 0.1]:
		door.box(Vector3(0.08, 0.3, 0.22), Vector3(x, 1.15, 1.6), Loot.key_color("Clé du grenier"))
	door.node(hinge)
	_leaves["attic"] = hinge
	gates["attic"] = Interactable.create(self, at + Vector3.UP * 1.25, "Ouvrir la porte du grenier", _try_open.bind("attic"), 2.8, Vector3(0.4, 2.5, 2.0))
	gates["attic"].auto = true


func _chest(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var body := LowPoly.new()
	body.box(Vector3(1.3, 0.55, 0.8), Vector3(0, 0.3, 0.5), Color("7a4a2a"))
	for x: float in [-0.5, 0.0, 0.5]:
		body.box(Vector3(0.1, 0.58, 0.84), Vector3(x, 0.3, 0.5), Color("8d949e"))
	body.node(self).transform = xf
	var hinge := Node3D.new()
	add_child(hinge)
	hinge.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.58, 0.1))
	var lid := LowPoly.new()
	lid.box(Vector3(1.32, 0.22, 0.82), Vector3(0, 0.1, 0.4), Color("8d5832"))
	lid.box(Vector3(0.24, 0.26, 0.08), Vector3(0, 0.0, 0.84), Loot.key_color("Clé du coffre"))
	lid.node(hinge)
	_leaves["chest"] = hinge
	gates["chest"] = Interactable.create(self, xf * Vector3(0, 0.45, 0.55), "Ouvrir le coffre", _try_open.bind("chest"), 2.8, Vector3(1.4, 0.95, 1.0), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.85, 0.7)


func _safe(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var yaw := xf.basis.get_euler().y
	var body := LowPoly.new()
	body.box(Vector3(1.7, 1.7, 0.5), Vector3(0, 0.95, 0.2), Color("3b444f"))
	body.box(Vector3(1.4, 1.4, 0.06), Vector3(0, 0.95, 0.45), Color("14171d"))
	body.node(self).transform = xf
	var hinge := Node3D.new()
	add_child(hinge)
	hinge.transform = xf * Transform3D(Basis.IDENTITY, Vector3(-0.78, 0.95, 0.5))
	var door := LowPoly.new()
	door.box(Vector3(1.5, 1.5, 0.08), Vector3(0.78, 0, 0), Color("5a6673"))
	door.box(Vector3(1.3, 0.5, 0.04), Vector3(0.78, 0.2, 0.05), Color("20262e"))
	door.cyl(0.16, 0.16, 0.08, Vector3(0.78, -0.35, 0.08), Color("c9ced6"), 9, Vector3(PI / 2, 0, 0))
	door.node(hinge)
	_leaves["safe"] = hinge
	for i in 3:
		var at := Vector3((i - 1) * 0.42, 1.15, 0.6)
		var digit := _text("0", Transform3D.IDENTITY, 96, Color("ffe9a0"))
		digit.reparent(hinge)
		digit.position = Vector3(0.78 + (i - 1) * 0.42, 0.2, 0.09)
		digit.rotation = Vector3.ZERO
		_digits.append(digit)
		_text(["I", "II", "III"][i], xf * Transform3D(Basis.IDENTITY, Vector3(at.x, 1.98, 0.3)), 48, Color("c9ced6"))
		gates["dial_%d" % i] = Interactable.create(self, xf * at, "Tourner la molette %s" % ["I", "II", "III"][i], func() -> void: Net.request("dial", [i]), 2.6, Vector3(0.4, 0.55, 0.2), yaw)
	return xf * Vector3(0, 0.8, 0.85)


func _lever_wall(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var board := LowPoly.new()
	board.box(Vector3(2.2, 0.75, 0.1), Vector3(0, 1.45, 0.05), Color("39424e"))
	board.box(Vector3(1.0, 0.8, 0.5), Vector3(0, 0.42, 0.15), Color("4a3022"))
	board.box(Vector3(0.86, 0.66, 0.06), Vector3(0, 0.42, 0.4), Color("14100c"))
	board.node(self).transform = xf
	var hinge := Node3D.new()
	add_child(hinge)
	hinge.transform = xf * Transform3D(Basis.IDENTITY, Vector3(-0.45, 0.42, 0.45))
	var door := LowPoly.new()
	door.box(Vector3(0.9, 0.7, 0.05), Vector3(0.45, 0, 0), Color("6b4730"))
	door.node(hinge)
	_leaves["levers"] = hinge
	for i in 4:
		var x := (i - 1.5) * 0.52
		var pivot := Node3D.new()
		add_child(pivot)
		pivot.transform = xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.42, 0.12))
		var lp := LowPoly.new()
		lp.rod(Vector3.ZERO, Vector3(0, 0.26, 0.12), 0.05, Color("c9ced6"))
		lp.ball(0.085, Vector3(0, 0.28, 0.13), LEVER_COLORS[i])
		lp.node(pivot)
		_handles.append(pivot)
		gates["lever_%d" % i] = Interactable.create(self, xf * Vector3(x, 1.45, 0.2), "Baisser le levier %s" % ["rouge", "bleu", "jaune", "vert"][i], func() -> void: Net.request("lever", [i]), 2.6, Vector3(0.44, 0.7, 0.3), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.7, 0.85)


## Le tableau qui donne l'ordre des leviers, de gauche à droite.
func _order_painting(cell: Vector2i) -> void:
	var xf := _against(cell)
	_frame(xf, Vector2(1.7, 0.9), 1.6)
	var lp := LowPoly.new()
	for i in 4:
		lp.box(Vector3(0.3, 0.42, 0.04), Vector3((i - 1.5) * 0.4, 1.68, 0.12), LEVER_COLORS[order[i]])
		_text(str(i + 1), xf * Transform3D(Basis.IDENTITY, Vector3((i - 1.5) * 0.4, 1.33, 0.13)), 42, Color("4a3022"))
	var picture := lp.node(self, Vector3.ZERO, "glow")
	picture.transform = xf
	_glows.append(picture)


func _clue(cell: Vector2i, i: int) -> void:
	var xf := _against(cell)
	_frame(xf, Vector2(0.8, 0.95), 1.6)
	_text(["I", "II", "III"][i], xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.9, 0.13)), 48, Color("8f2a34"))
	_text(str(code[i]), xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.52, 0.13)), 130, Color("4a3022"))


func _try_open(what: String) -> void:
	if Game.items.has(NEEDS[what]) or Net.is_creative(Net.me()):
		Net.request("open", [what])
		return
	Game.say("Fermé à clé. Il faut : %s." % NEEDS[what])


## Ouvre une porte ou une cachette, chez tous les joueurs.
func _open(what: String) -> void:
	opened[what] = true
	if not _quiet:
		Game.say(OPENED[what])
	var turn := {"attic": Vector3(0, 1.5, 0), "chest": Vector3(-1.9, 0, 0), "safe": Vector3(0, -1.9, 0), "levers": Vector3(0, -1.9, 0)}[what] as Vector3
	var leaf := _leaves[what]
	leaf.basis = leaf.basis * Basis.from_euler(turn)
	for name in gates:
		if name == what or (what == "safe" and name.begins_with("dial")) or (what == "levers" and name.begins_with("lever")):
			gates[name].enabled = false
	if what == "attic":
		_attic_wall.queue_free()
		maze.block(Maze.find("g")[0], false)
	elif Net.is_host() and not _quiet:
		loot.reveal(LOCKS.keys().find(GIVES[what]))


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


func snapshot() -> Dictionary:
	return super().merged({"opened": opened.keys(), "dials": dials, "pulled": pulled, "remaining": remaining, "dark": dark})


func restore(sender: int, what: String, args: Array) -> void:
	var now: Dictionary = args[0]
	if not now.is_empty():
		_quiet = true
		for name: String in now.opened:
			if not opened.has(name):
				_open(name)
		_switch(now.get("dark", false))
		_show_dials(now.dials)
		_show_levers(now.pulled)
		for item: String in remaining.duplicate():
			if item not in now.remaining:
				remaining.erase(item)
				_lock_nodes[item].visible = false
		_quiet = false
	super(sender, what, args)


# --- Gravity gun : le Père Noël aussi peut être pris, par l'hôte qui le dirige ------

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


# --- Règles -------------------------------------------------------------------------

func _try_exit() -> void:
	var useful := remaining.filter(func(item: String) -> bool: return Game.items.has(item))
	if remaining.is_empty() or not useful.is_empty() or Net.is_creative(Net.me()):
		Net.request("unlock")
		return
	var missing := remaining.map(func(item: String) -> String: return "%s (%s)" % [item, LOCKS[item][0]])
	Game.say("Il manque : " + ", ".join(missing))


## Hôte : valide les demandes des joueurs.
func on_request(sender: int, what: String, args: Array) -> void:
	if loot.request(sender, what, args) or vehicles.request(sender, what, args) or downed.has(sender):
		return
	match what:
		"noise":
			if not Net.is_creative(sender) and not Net.is_vanished(sender):
				santa.hear(args[0], minf(args[1], 25.0))
		"open":
			var key := loot.held(sender, NEEDS.get(args[0], ""))
			# En créatif, les portes s'ouvrent sans clé.
			if NEEDS.has(args[0]) and (key >= 0 or Net.is_creative(sender)) and not opened.has(args[0]):
				if key >= 0:
					loot.spend(key)
				Net.event("opened", [args[0]])
		"dial":
			if args[0] is int and args[0] in [0, 1, 2] and not opened.has("safe"):
				var turned := dials.duplicate()
				turned[args[0]] = (turned[args[0]] + 1) % 10
				if Net.is_creative(sender):
					turned = code # En créatif, un seul geste suffit, ici comme aux leviers.
				Net.event("dials", [turned])
				if turned == code:
					Net.event("opened", ["safe"])
		"lever":
			if args[0] is int and args[0] in order and not opened.has("levers") and Net.is_creative(sender):
				Net.event("levers", [order, args[0]])
				Net.event("opened", ["levers"])
			elif args[0] is int and args[0] in order and not opened.has("levers") and not pulled.has(args[0]):
				var down := pulled.duplicate()
				down.append(args[0])
				var right: bool = order[pulled.size()] == args[0]
				Net.event("levers", [down if right else [], args[0]])
				if right and down.size() == 4:
					Net.event("opened", ["levers"])
				elif not right:
					santa.hear(Maze.world(Maze.find("l")[0]), 25.0)
		"unlock":
			# En créatif, la porte s'ouvre même avec ses planches et son cadenas.
			if remaining.is_empty() or Net.is_creative(sender):
				santa.active = false
				Net.travel("descent")
				return
			for index in loot.carried(sender):
				var item: String = loot.things[index].item
				if remaining.has(item):
					loot.spend(index)
					Net.event("unlocked", [item, sender])
					return


func on_event(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	match what:
		"wipe":
			Game.say("Tu te réveilles dans l'entrée. Tes objets sont restés là où tu es tombé.")
		"santa":
			santa.follow_host(args[0], args[1], args[2])
			santa.active = args[3]
		"spotted":
			Game.say("Il t'a vu. COURS !" if args[0] == Net.me() else "Il poursuit %s !" % Net.title(args[0]))
		"power":
			_switch(not args[0])
			Game.say("Le courant est revenu." if args[0] else "Le Père Noël a coupé la lumière ! Il te faut un bocal de lucioles.")
		"dazed":
			santa.redden()
			Game.say("Touché ! Il vacille… mais il va se relever.")
		"opened":
			_open(args[0])
		"dials":
			_show_dials(args[0])
		"levers":
			var wrong: bool = args[0].is_empty()
			_show_levers(args[0])
			if wrong:
				Game.say("Mauvais ordre ! Les leviers remontent… et ça fait du bruit.")
		"unlocked":
			_unlocked(args[0], args[1])
		"caught":
			_caught(args[0])


func _show_dials(values: Array) -> void:
	dials.assign(values)
	for i in 3:
		Fonts.rewrite(_digits[i], str(dials[i]))


func _show_levers(down: Array) -> void:
	pulled.assign(down)
	for i in 4:
		_handles[i].rotation.x = 0.0
		if pulled.has(i):
			_handles[i].rotate_object_local(Vector3.RIGHT, 1.7)


func _unlocked(item: String, peer: int) -> void:
	remaining.erase(item)
	_lock_nodes[item].visible = false
	if peer == Net.me():
		Game.noise(player.global_position, 10.0)
	Game.say(LOCKS[item][1])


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
		await get_tree().create_timer(2.6, false).timeout
	if not is_inside_tree():
		return
	santa.reset_to(Maze.world(Maze.find("S")[0]))
	santa.active = true
	_catching = false


func _caught(peer: int) -> void:
	var victim := body_of(peer)
	var push := Vector3.UP * 1.5
	if victim:
		push += (victim.feet() - santa.global_position).normalized() * 2.0
	if peer != Net.me():
		death(peer, push, 0.7)
		return
	player.set_mode(Player.Mode.FROZEN)
	var face := santa.global_position + Vector3.UP * 1.8
	if face.distance_to(player.camera.global_position) > 0.2:
		player.camera.look_at(face)
	player.shake(1.0)
	Game.say("Il t'a eu…")
	if player.hide_spot:
		player.hide_spot.prompt = "Se cacher"
	death(peer, push, 0.7)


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
	if _power <= 0.0 and Net.is_host() and (dark or santa.active):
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
			Game.noise(trap.at, 20.0)
			Game.say("Des grelots au sol ! Passe accroupi pour ne pas les faire sonner.")


## Le balcon relie les deux premiers niveaux : on les voit ensemble. Le grenier
## n'apparaît que de près, par son escalier ou par son trou.
func _show_storeys() -> void:
	var p := player.global_position
	var here := Maze.storey_at(p.y)
	var close := here > 0 and _attic_holes.any(func(at: Vector3) -> bool: return Vector2(at.x - p.x, at.z - p.z).length() < 10.0)
	_storeys[0].visible = here < 2 or close
	_storeys[1].visible = here < 2 or close
	_storeys[2].visible = here == 2 or close
	# Un corps à terre se devine à travers les murs.
	for peer in downed:
		downed[peer].figure.outline(peer != Net.me(), true)
