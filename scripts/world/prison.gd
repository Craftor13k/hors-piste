class_name Prison
extends House
## La prison où la police nous a jetés, sur trois niveaux : les conduits, le bloc des
## cellules, l'étage des gardiens. Le vrai Père Noël y est au cachot : on en sort avec lui,
## par le toit, et chacun avec un deltaplane volé au magasin des saisies.
##
## La cellule est fermée. On dévisse les toilettes à la cuillère, on les pousse, et l'on
## rampe dans les conduits. Toutes les deux minutes, des gardiens entrent dans la cellule :
## il faut y être, ou avoir couché un mannequin, et les toilettes doivent être à leur place.
##
## Symboles propres à la prison : T toilettes, D porte de la cellule, r brique,
## t lit ou table, H grille d'un conduit, W vapeur, e tableau électrique, K caméra,
## w machine à laver, j serpillière, m caisse à outils, y casiers, p téléphone, f poubelle,
## q registre, d bureau du directeur, J porte du cachot, N le Père Noël, G deltaplanes
## saisis, R échelle du toit, X grande grille.

const LAYOUT: Array[Array] = [[
	"########################",
	"#T###......#############",
	"#.###.####.##H###.....##",
	"#.....####.##.###.###.##",
	"#.###.####.##.###.###.##",
	"#.###..........W......##",
	"#.###.###.###.######.###",
	"#...#.###H###.######.i##",
	"###H#.#######.H#####.###",
	"###.#.###########i...###",
	"###......i########..####",
	"########################",
], [
	"########################",
	"#T.t#N.t#h.t#..i#e..#i.#",
	"#P.r#...#...#H..#..h#..#",
	"##D###J###.###.###.##.##",
	"#.......K..............#",
	"#..b.......S.......K...#",
	"##.####.#####.####.###.#",
	"#w..i#...Hi#y...#......#",
	"#..H.#.tt..#..H.#.....X#",
	"#h..m#3....#i..h#i..h..#",
	"#1..j#//..f#...p#...q..#",
	"########################",
], [
	"########################",
	"#i...h#....d#i...#....G#",
	"#.....#.i...#...2#..R..#",
	"#....u#.....#...h#.....#",
	"###.####g####.######.###",
	"#.............K........#",
	"#..b.......z.......b...#",
	"##.#######.########.####",
	"#.......#.i..n.#..i....#",
	"#i......#......#......h#",
	"#h....__#h...o.#.......#",
	"########################",
]]
const STEPS: Array[Array] = [[Vector2i(107, 10), Vector2i.LEFT]]
## Objet requis -> [verrou, texte une fois retiré, sortie]
const LOCKS := {
	"Clé du toit": ["la trappe", "La trappe est déverrouillée.", "roof"],
	"Pince coupante": ["les barbelés", "Clic, clic. Les barbelés tombent.", "roof"],
}
const NEEDS := {"cell": "Clé des cellules", "jail": "Clé du cachot", "office": "Clé du directeur", "steam": "Clé à molette", "vent": "Tournevis", "crate": "Marteau", "toolbox": "Pince coupante"}
const PROMPTS := {"cell": "Ouvrir la cellule", "jail": "Libérer le Père Noël", "office": "Ouvrir le bureau du directeur", "steam": "Fermer la vanne de vapeur", "vent": "Dévisser la grille", "crate": "Forcer la caisse", "toolbox": "Couper le cadenas"}
const TOOLS: Array[String] = ["Pince coupante", "Tournevis", "Pied-de-biche", "Clé à molette", "Marteau", "Cuillère"]
## Ce qui demande plusieurs gestes, et ce que chacun fait comme bruit.
const WORK := {"brick": [3, 2.0], "mop": [2, 2.0], "toilet": [4, 5.0], "bin": [3, 7.0], "drawer": [1, 3.0]}
## Cachette -> [case, texte]. La brique cache toujours la cuillère, la machine le linge, et le
## casier la clé du cachot ; le tableau et le téléphone n'ouvrent que ce qu'ils commandent.
const HIDEAWAYS := {
	"washer": ["w", "Ding ! Une pile de linge propre : de quoi donner du volume sous une couette."],
	"toolbox": ["m", "La caisse à outils s'ouvre."],
	"panel": ["e", "Les bons interrupteurs ! Le courant des caméras est coupé."],
	"lockers": ["y", "C'est le casier du geôlier : la clé du cachot pend au crochet."],
	"phone": ["p", "« Magasin des saisies : déverrouillé. » À l'étage, une grille s'ouvre."],
	"bin": ["f", "Il y avait quelque chose au fond de la poubelle."],
	"drawer": ["d", "Le tiroir du directeur s'ouvre."],
	"vent": ["u", "La grille d'aération tombe."],
	"crate": ["n", "La caisse est ouverte."],
}
const RANDOM: Array[String] = ["bin", "drawer", "vent", "crate", "toolbox"] ## Celles qui cachent un objet au hasard.
## Les cinq premiers ont chacun leur place ; les autres changent à chaque partie.
const ITEMS: Array[String] = ["Cuillère", "Oreiller", "Perruque", "Linge", "Clé du cachot", Game.COP, "Clé du toit", "Pince coupante", "Clé des cellules", "Clé du directeur", "Clé à molette", "Tournevis", "Marteau"]
const FIXED := 5
const DUMMY: Array[String] = ["Oreiller", "Linge", "Perruque"]
const GUARDS: Array[String] = ["BRUN", "COLIN", "MOREL", "PETIT", "ROCHE", "VIDAL"]
const PACE := 2.4 ## m/s des gardiens pendant l'appel…
const LOOK := 6.0 ## … et le temps qu'ils passent dans la cellule.
const FIRST_ROLL := 170.0 ## Secondes avant le premier appel : le temps de trouver la cuillère.
const ROLL := 120.0
const WARNING := 25.0
const ALARM := 30.0
const WASH := 14.0
const SWITCHES := 5
const DUCT := 1.5 ## Hauteur des conduits : on y rampe.
const FILM := 0.9 ## Secondes devant une caméra avant l'alerte.
const FILM_REACH := 7.5
const STEEL := Color("8d99a8")

var roofed: Array[String] = [] ## Ce qui bloque encore le toit.
var covered := false ## Dévissées, les toilettes cachent-elles le trou ?
var round := -1.0 ## Secondes depuis que les gardiens sont partis pour l'appel, -1 sinon.
var saint := Saint.new() ## Le vrai Père Noël.
var inside: Dictionary[String, int] = {} ## Cachette -> numéro de l'objet.
var code: Array[int] = [] ## Le numéro à composer.
var dials: Array[int] = [0, 0, 0]
var wanted := 0 ## Les interrupteurs à lever, un bit chacun…
var bits := 0 ## … et ceux qui le sont.
var mine := 0 ## Le casier du geôlier.
var number := 0 ## Notre matricule.
var done: Dictionary[String, int] = {} ## Gestes déjà faits, voir WORK.
var stuffed: Array[String] = [] ## Ce que le mannequin porte déjà.
var roll := FIRST_ROLL ## Secondes avant l'appel.
var alarm := 0.0 ## Secondes d'alerte restantes.
var roof_door: Interactable
var _spin := 0.0 ## Hôte : secondes de lavage restantes.
var _film := 0.0
var _told := false
var _filming := false
var _leaving := false
var _judged := false
var _cops: Array[Folk] = []
var _beat := PackedVector3Array() ## Leur chemin, du poste au milieu de la cellule.
var _toilet := Transform3D.IDENTITY
var _digits: Array[Label3D] = []
var _handles: Array[Node3D] = []
var _cameras: Array[Dictionary] = []
var _dolls: Dictionary[String, Node3D] = {}
var _lock_nodes: Dictionary[String, Node3D] = {}
var _walls: Dictionary[String, StaticBody3D] = {}
var _beacons: Array[OmniLight3D] = []


func _init() -> void:
	super()
	maze = Maze.of(LAYOUT, STEPS)
	needs = NEEDS
	prompts = PROMPTS
	locks = LOCKS
	walls = [Color("77808c"), Color("6e7783")]
	boards = [Color("5b626c"), Color("565d67")]
	ceiling = Color("3a4048")
	beams = Color("4a515b")
	posts = Color("3c5a55")
	lamp_color = Color("d6e8ff")
	waxed = false
	cuts = false
	stone = true


func _prowler() -> Santa:
	return Santa.new(Folk.create("policier"))


## Personne n'a demandé de musique ici.
func tune() -> String:
	return ""


func names() -> Array[String]:
	return ["Conduits", "Bloc des cellules", "Étage des gardiens"]


func status() -> String:
	var line := "ALERTE !" if alarm > 0.0 else ("LES GARDIENS ENTRENT" if round >= 0.0 else ("Appel : tu dors, ils y croient" if dummy() else "Appel dans %d s" % ceili(maxf(0.0, roll))))
	return super() + "\n" + line


func spawn() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -0.35), Maze.world(Maze.find("P")[0]) + Vector3.UP * 0.05)


func spawn_offset(slot: int) -> Vector3:
	return [Vector3.ZERO, Vector3(1.1, 0, 0), Vector3(2.2, 0, 0.4), Vector3(1.4, 0, -0.9)][slot % 4]


func _ready() -> void:
	for item: String in LOCKS:
		roofed.append(item)
	_air = sky(Color("05060a"), Color("28323f"), 1.0, Color("0d1118"), 0.018)
	_raise()
	for f in [1, 2]:
		_decorate(f)
	var rng := RandomNumberGenerator.new()
	rng.seed = Net.level_seed
	code = [rng.randi_range(1, 9), rng.randi_range(0, 9), rng.randi_range(0, 9)]
	wanted = rng.randi_range(3, (1 << SWITCHES) - 2)
	mine = rng.randi_range(0, 5)
	number = rng.randi_range(1000, 9999)
	_cell()
	_dungeon(Maze.find("J")[0])
	_mop(Maze.find("j")[0])
	_depot(Maze.find("G")[0])
	_office_door(Maze.find("g")[0])
	_steam(Maze.find("W")[0])
	for cell in Maze.find("H"):
		if Maze.storey(cell) == 1:
			_grate(cell)
	var homes := {
		"washer": _washer(Maze.find("w")[0]), "toolbox": _toolbox(Maze.find("m")[0]), "panel": _panel(Maze.find("e")[0]),
		"lockers": _lockers(Maze.find("y")[0]), "phone": _phone(Maze.find("p")[0]), "bin": _bin(Maze.find("f")[0]),
		"drawer": _desk(Maze.find("d")[0]), "vent": _vent(Maze.find("u")[0]), "crate": _crate(Maze.find("n")[0])}
	_poster(Maze.find("o")[0])
	_register(Maze.find("q")[0])
	for i in 3:
		_graffiti(Maze.find(str(i + 1))[0], i)
	for cell in Maze.find("K"):
		_camera(cell)
	_mess_table()
	var spots := _deal(rng)
	for cell in Maze.find("i"):
		if Maze.storey(cell) > 0:
			_table(Maze.world(cell))
	var bed := _bed()
	for i in ITEMS.size():
		var home: Variant = inside.find_key(i)
		if i == 0:
			loot.add(ITEMS[i], _against(Maze.find("r")[0]) * Vector3(0, 0.75, 0.35), Loot.HIDDEN)
		elif i == 1:
			loot.add(ITEMS[i], bed * Vector3(0, 0.72, -0.75))
		elif i == 2:
			loot.add(ITEMS[i], _against(Maze.find("j")[0]) * Vector3(-0.35, 0.3, 0.9), Loot.HIDDEN)
		elif home:
			loot.add(ITEMS[i], homes[home], Loot.HIDDEN)
		else:
			loot.add(ITEMS[i], Maze.world(spots[i]) + Vector3.UP * (0.78 if Maze.storey(spots[i]) > 0 else 0.15))
	_exits()
	_guards()
	_let_in(Maze.world(Maze.find("S")[0]))


## Répartit les objets, jusqu'à ce que tout puisse s'obtenir.
func _deal(rng: RandomNumberGenerator) -> Dictionary:
	for attempt in 400:
		var pool := _shuffled(range(FIXED, ITEMS.size()), rng)
		inside.clear()
		inside["washer"] = 3
		inside["lockers"] = 4
		for name: String in RANDOM:
			inside[name] = pool.pop_back()
		var free := _shuffled(Maze.find("i"), rng)
		var spots := {}
		for i: int in pool:
			spots[i] = free.pop_back()
		if _rounds(spots) >= 3:
			return spots
	push_error("aucun tirage possible")
	return {}


## Ce qu'il faut ouvrir d'abord pour atteindre cette case.
static func _behind(cell: Vector2i) -> String:
	if Maze.storey(cell) == 0 and cell.x > 15:
		return "steam"
	return "office" if Maze.storey(cell) == 2 and cell.x % Maze.SHIFT in range(7, 12) and cell.y < 4 else ""


## Combien d'allers et retours il faut pour tout trouver ; 0 si c'est impossible.
func _rounds(spots: Dictionary) -> int:
	var got: Array[String] = ["Cuillère", "Oreiller", "Perruque"]
	var open := {}
	for turn in 20:
		var have := got.duplicate()
		for i: int in spots:
			var way := _behind(spots[i])
			if ITEMS[i] not in got and (way.is_empty() or have.has(NEEDS[way])):
				got.append(ITEMS[i])
		for name: String in inside:
			var way := _behind(Maze.find(HIDEAWAYS[name][0])[0])
			if not open.has(name) and (way.is_empty() or have.has(NEEDS[way])) and (not NEEDS.has(name) or have.has(NEEDS[name])):
				open[name] = true
				got.append(ITEMS[inside[name]])
		if got.size() == ITEMS.size():
			return turn + 1
		if got.size() == have.size():
			return 0
	return 0


func begin() -> void:
	player.set_mode(Player.Mode.WALK)
	Game.chances = Game.MAX_CHANCES + Net.crew().size() - 1
	Game.objective("Trouver le vrai Père Noël et s'évader avec lui par le toit")
	Game.say("En cellule !  « Pssst… Ho ho ho ? » On t'appelle, de l'autre côté du mur : le vrai Père Noël est au cachot, à côté !")


# --- Le bâtiment -------------------------------------------------------------------

func _build_walls(f: int) -> void:
	if f == 0:
		_ducts()
	else:
		super(f)


func _build_lights(f: int) -> void:
	if f > 0:
		super(f)
		return
	for cell: Vector2i in [Vector2i(1, 5), Vector2i(5, 7), Vector2i(7, 1), Vector2i(10, 5), Vector2i(13, 7), Vector2i(18, 5), Vector2i(20, 9), Vector2i(4, 10)]:
		var light := bulb(Maze.world(cell) + Vector3.UP * 1.1, Color("9fd0c8"), 1.6, 8.0)
		light.reparent(_storeys[0])
		_lights.append(light)
		var lp := LowPoly.new()
		lp.box(Vector3(0.3, 0.05, 0.12), Vector3(0, 0.36, 0), Color("cfeee6"))
		_glows.append(lp.node(_storeys[0], light.position, "glow"))


## Des conduits de tôle, larges de la moitié d'une case.
func _ducts() -> void:
	const WIDE := 1.3
	const SIDE := (Maze.CELL - WIDE) / 2.0
	var width: int = LAYOUT[0][0].length()
	var size := Vector3(width, 0, LAYOUT[0].size()) * Maze.CELL
	var middle := (size - Vector3(Maze.CELL, 0, Maze.CELL)) / 2.0
	LowPoly.solid_box(self, size + Vector3.UP * 0.2, middle + Vector3.DOWN * 0.1)
	# Debout, on ne tient pas : le corps du joueur a juste la place, il ne peut pas sauter.
	const TOP := 1.75
	LowPoly.solid_box(self, size + Vector3.UP * (Maze.STOREY - TOP), middle + Vector3.UP * (Maze.STOREY + TOP) / 2.0)
	var lp := LowPoly.new()
	var lp_cells := 0 ## Par paquets, pour rester sous la limite de lumières par objet.
	for cell in maze.floors:
		if Maze.storey(cell) != 0:
			continue
		if lp_cells >= 14:
			lp.node(_storeys[0])
			lp = LowPoly.new()
			lp_cells = 0
		lp_cells += 1
		var at := Maze.world(cell)
		var tone := STEEL.darkened(0.12 + 0.1 * LowPoly.rand(cell.x, cell.y))
		for x in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				var part := at + Vector3(x, 0, z) * (WIDE + SIDE) / 2.0
				var span := Vector3(WIDE if x == 0 else SIDE, 0, WIDE if z == 0 else SIDE)
				if (x == 0 and z == 0) or ((x == 0 or z == 0) and Maze.symbol(cell + Vector2i(x, z)) != "#"):
					lp.box(span + Vector3.UP * 0.04, part + Vector3.DOWN * 0.02, tone)
					lp.box(span + Vector3.UP * 0.04, part + Vector3.UP * (DUCT + 0.02), tone.darkened(0.2))
					# Les joints entre deux tôles.
					if x != 0:
						for y: float in [0.015, DUCT - 0.015]:
							lp.box(Vector3(0.07, 0.03, WIDE), part + Vector3(0, y, 0), STEEL)
						for s: float in [-1.0, 1.0]:
							lp.box(Vector3(0.07, DUCT, 0.03), part + Vector3(0, DUCT / 2, s * (WIDE / 2 - 0.015)), STEEL)
					elif z != 0:
						for y: float in [0.015, DUCT - 0.015]:
							lp.box(Vector3(WIDE, 0.03, 0.07), part + Vector3(0, y, 0), STEEL)
						for s: float in [-1.0, 1.0]:
							lp.box(Vector3(0.03, DUCT, 0.07), part + Vector3(s * (WIDE / 2 - 0.015), DUCT / 2, 0), STEEL)
				else:
					lp.box(span + Vector3.UP * DUCT, part + Vector3.UP * DUCT / 2.0, tone.lightened(0.12))
					LowPoly.solid_box(self, span + Vector3.UP * TOP, part + Vector3.UP * TOP / 2.0)
	lp.node(_storeys[0])


## Des murs de béton, peints en vert jusqu'à hauteur d'épaule.
func _wall_block(lp: LowPoly, cell: Vector2i, at: Vector3) -> void:
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if _is_wall(cell + dir):
			continue
		lp.at(at + Vector3(dir.x, 0, dir.y) * (Maze.CELL / 2 - 0.05), atan2(dir.x, dir.y))
		var shade := 0.08 * LowPoly.rand(cell.x, cell.y, dir.x + 2 * dir.y)
		lp.box(Vector3(Maze.CELL, 1.3, 0.1), Vector3(0, 0.65, 0), posts.darkened(shade))
		lp.box(Vector3(Maze.CELL, 0.06, 0.12), Vector3(0, 1.32, 0), Color("d8c26a"))
		for k in 2:
			lp.box(Vector3(Maze.CELL / 2 - 0.02, HEIGHT - 1.35, 0.1), Vector3((k - 0.5) * Maze.CELL / 2, 1.35 + (HEIGHT - 1.35) / 2, 0), walls[k].darkened(shade))
		lp.box(Vector3(Maze.CELL, 0.14, 0.14), Vector3(0, 0.07, 0.01), Color("2c333c"))
	lp.at(Vector3.ZERO)


## Tuyaux au plafond, affiches, fissures.
func _decorate(f: int) -> void:
	var lp := LowPoly.new()
	for cell in maze.floors:
		if Maze.storey(cell) != f or Maze.open_above(cell):
			continue
		var at := Maze.world(cell)
		if cell.y == (4 if f == 1 else 5):
			for k in 2:
				lp.box(Vector3(Maze.CELL, 0.12, 0.12), at + Vector3(0, 2.72, -1.1 + k * 0.2), [Color("a8573a"), Color("7f8a97")][k])
			if cell.x % 3 == 0:
				lp.box(Vector3(0.08, 0.3, 0.45), at + Vector3(0, 2.78, -1.0), Color("3a4048"))
		if Maze.symbol(cell) != ".":
			continue
		for dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var luck := LowPoly.rand(cell.x + dir.x * 0.4, cell.y + dir.y * 0.7, 3)
			if not _is_wall(cell + dir) or luck > 0.3:
				continue
			lp.at(at + Vector3(dir.x, 0, dir.y) * (Maze.CELL / 2 - 0.08), atan2(-dir.x, -dir.y))
			if luck < 0.1: # Une affiche.
				lp.box(Vector3(0.6, 0.8, 0.02), Vector3(0, 1.75, 0.04), Color("d9d2bf"))
				lp.box(Vector3(0.5, 0.2, 0.02), Vector3(0, 2.0, 0.05), [Color("b5453a"), Color("35507a")][cell.x % 2])
				for k in 3:
					lp.box(Vector3(0.42, 0.04, 0.02), Vector3(0, 1.75 - k * 0.12, 0.05), Color("6b7280"))
			elif luck < 0.2: # Des barreaux sur une lucarne.
				lp.box(Vector3(0.9, 0.6, 0.03), Vector3(0, 2.25, 0.03), Color("121a2c"))
				for k in 5:
					lp.box(Vector3(0.05, 0.6, 0.05), Vector3((k - 2) * 0.18, 2.25, 0.07), STEEL)
			else: # Une fissure.
				for k in 4:
					lp.box(Vector3(0.03, 0.32, 0.02), Vector3(0.08 * (k % 2), 1.6 + k * 0.28, 0.04), Color("3a4048"), Vector3(0, 0, 0.5 if k % 2 == 0 else -0.5))
			lp.at(Vector3.ZERO)
	lp.node(_storeys[f])
	for x: int in [4, 11, 18]:
		var place := Maze.world(Vector2i(f * Maze.SHIFT + x, 5)) + Vector3.UP * 2.55
		var cap := LowPoly.new()
		cap.cyl(0.12, 0.16, 0.2, Vector3.ZERO, Color("d8323a"), 8)
		cap.node(_storeys[f], place, "glow")
		var beacon := bulb(place + Vector3.DOWN * 0.3, Color("ff1f1f"), 0.0, 12.0)
		beacon.reparent(_storeys[f])
		beacon.visible = false
		_beacons.append(beacon)


## Des canettes vides, à la place des grelots.
func _bell_trap(at: Vector3) -> void:
	var lp := LowPoly.new()
	for i in 8:
		var a := i * 2.4
		lp.cyl(0.06, 0.06, 0.18, Vector3(cos(a) * 0.1 * i, 0.065, sin(a) * 0.09 * i), [Color("c9463a"), Color("9fb0bf"), Color("3f8f5f")][i % 3], 8, Vector3(PI / 2, a, 0))
	lp.node(self, at)
	_traps.append({"at": at, "cooldown": 0.0, "loud": 18.0, "text": "Des canettes vides ! Accroupi, on passe entre elles sans bruit."})


func _show_storeys() -> void:
	super()
	var below := Maze.storey_at(player.global_position.y) == 0
	for f in 3:
		_storeys[f].visible = (f == 0) == below


# --- La cellule --------------------------------------------------------------------

func _cell() -> void:
	# Les toilettes, et le trou qu'elles cachent.
	var xf := _against(Maze.find("T")[-1]) # La première est le conduit, juste dessous.
	var hole := LowPoly.new()
	hole.box(Vector3(0.95, 0.02, 0.95), Vector3(0, 0.012, 0.62), Color("08090c"))
	for side: float in [-1.0, 1.0]:
		hole.box(Vector3(0.06, 0.05, 1.05), Vector3(side * 0.5, 0.025, 0.62), STEEL)
		hole.box(Vector3(1.05, 0.05, 0.06), Vector3(0, 0.025, 0.62 + side * 0.5), STEEL)
	hole.node(self).transform = xf
	var bowl := LowPoly.new()
	var white := Color("dfe6ec")
	bowl.box(Vector3(1.0, 0.05, 1.0), Vector3(0, 0.05, 0.62), Color("aab4bf"))
	bowl.cyl(0.3, 0.22, 0.42, Vector3(0, 0.28, 0.62), white, 10)
	bowl.cyl(0.33, 0.33, 0.06, Vector3(0, 0.5, 0.62), white.darkened(0.1), 10)
	bowl.cyl(0.2, 0.2, 0.02, Vector3(0, 0.54, 0.62), Color("5f88a0"), 10)
	bowl.box(Vector3(0.6, 0.5, 0.24), Vector3(0, 0.75, 0.2), white)
	for x: float in [-0.42, 0.42]:
		for z: float in [0.22, 1.02]:
			bowl.cyl(0.05, 0.05, 0.05, Vector3(x, 0.09, z), Color("4d555e"), 6)
	_leaf("toilet", xf, bowl)
	gates["toilet"] = Interactable.create(self, xf * Vector3(0, 0.45, 0.6), "Dévisser les toilettes", _unscrew, 2.6, Vector3(1.0, 0.9, 1.0))
	_toilet = xf
	gates["cover"] = Interactable.create(self, xf * Vector3(1.05, 0.7, 0.35), "Remettre les toilettes en place", func() -> void: Net.request("cover", [true]), 2.8, Vector3(1.0, 1.1, 0.8))
	gates["cover"].enabled = false
	gates["pull"] = Interactable.create(self, Maze.world(Vector2i(1, 1)) + Vector3(0, 0.75, -0.55), "Tirer les toilettes au-dessus du trou", func() -> void: Net.request("cover", [true]), 2.2, Vector3(1.1, 0.8, 0.2))
	gates["pull"].enabled = false
	_ladder(Vector2i(1, 1), "Remonter dans la cellule", Vector2i(Maze.SHIFT + 2, 1))
	# La brique, et notre matricule au-dessus.
	xf = _against(Maze.find("r")[0])
	var gap := LowPoly.new()
	gap.box(Vector3(0.5, 0.26, 0.04), Vector3(0, 0.75, 0.04), Color("0c0e12"))
	gap.node(self).transform = xf
	var brick := LowPoly.new()
	brick.box(Vector3(0.46, 0.22, 0.2), Vector3(0, 0.75, 0.05), Color("9a5a44"))
	_leaf("brick", xf, brick)
	gates["brick"] = Interactable.create(self, xf * Vector3(0, 0.75, 0.15), "Tirer sur la brique", func() -> void: Net.request("work", ["brick"]), 2.6, Vector3(0.7, 0.5, 0.4), xf.basis.get_euler().y)
	_text("MATRICULE", xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.15, 0.08)), 40, Color("e9e2cf"))
	_text(str(number), xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.8, 0.08)), 96, Color("e9e2cf"))
	# La porte à barreaux.
	var cell := Maze.find("D")[0]
	maze.block(cell, true)
	_walls["cell"] = LowPoly.solid_box(self, Vector3(Maze.CELL, HEIGHT, 0.2), Maze.world(cell) + Vector3.UP * HEIGHT / 2)
	var bars := LowPoly.new()
	for i in 9:
		bars.box(Vector3(0.06, 2.9, 0.06), Vector3(0.16 + i * 0.285, 1.45, 0), STEEL)
	for y: float in [0.1, 1.2, 2.85]:
		bars.box(Vector3(2.5, 0.1, 0.09), Vector3(1.3, y, 0), STEEL.darkened(0.2))
	bars.box(Vector3(0.3, 0.4, 0.16), Vector3(2.35, 1.2, 0), Loot.key_color("Clé des cellules"))
	_leaf("cell", Transform3D(Basis.IDENTITY, Maze.world(cell) + Vector3(-Maze.CELL / 2, 0, 0)), bars)
	_gate("cell", Maze.world(cell) + Vector3.UP * 1.3, Vector3(2.4, 2.5, 0.35), 0.0)


## Le lit du bas, où dormira le mannequin. Son repère : la tête vers -Z.
func _bed() -> Transform3D:
	var at := Transform3D(Basis.IDENTITY, Maze.world(Maze.find("t")[0]) + Vector3(0.55, 0, 0))
	for cell in Maze.find("t"):
		if cell.y == 1: # Un lit dans chaque cellule.
			var lp := LowPoly.new()
			for y: float in [0.45, 1.75]:
				lp.box(Vector3(1.05, 0.08, 2.2), Vector3(0, y, 0), STEEL.darkened(0.2))
				lp.box(Vector3(0.95, 0.16, 2.1), Vector3(0, y + 0.1, 0), Color("9aa7b5"))
			for x: float in [-0.5, 0.5]:
				for z: float in [-1.08, 1.08]:
					lp.box(Vector3(0.07, 2.1, 0.07), Vector3(x, 1.05, z), STEEL)
			lp.node(self, Maze.world(cell) + Vector3(0.55, 0, 0))
			LowPoly.solid_box(self, Vector3(1.1, 0.7, 2.2), Maze.world(cell) + Vector3(0.55, 0.35, 0))
	var parts := {}
	for item in DUMMY:
		parts[item] = LowPoly.new()
	parts["Oreiller"].ball(0.3, Vector3(0, 0.68, -0.72), Color("eef2f6"), Vector3(1.2, 0.4, 0.8))
	parts["Linge"].ball(0.3, Vector3(0, 0.76, -0.15), Color("b9c7d8"), Vector3(1.05, 0.6, 1.3))
	parts["Linge"].box(Vector3(0.42, 0.22, 1.0), Vector3(0, 0.74, 0.5), Color("aab9cc"))
	parts["Perruque"].ball(0.19, Vector3(0, 0.88, -0.7), Color("6b4a2e"), Vector3(1.0, 0.8, 1.0))
	for i in 7:
		var a := TAU * i / 7.0
		parts["Perruque"].rod(Vector3(0, 0.98, -0.7), Vector3(cos(a) * 0.24, 0.78, -0.7 + sin(a) * 0.22), 0.05, Color("7d5a3a"))
	parts["Linge"].box(Vector3(1.0, 0.1, 1.45), Vector3(0, 0.95, 0.3), Color("d5dfea"))
	for side: float in [-1.0, 1.0]:
		parts["Linge"].box(Vector3(0.06, 0.36, 1.45), Vector3(side * 0.5, 0.78, 0.3), Color("b9c7d8"))
	for item in DUMMY:
		_dolls[item] = parts[item].node(self)
		_dolls[item].transform = at
		_dolls[item].visible = false
	gates["dummy"] = Interactable.create(self, at * Vector3(0, 0.75, 0.25), "Fabriquer un mannequin", _stuff, 2.8, Vector3(1.1, 0.75, 1.5))
	return at


## Vrai si le mannequin est complet : l'appel ne remarquera pas notre absence.
func dummy() -> bool:
	return stuffed.size() == DUMMY.size()


func _stuff() -> void:
	var left := DUMMY.filter(func(item: String) -> bool: return item not in stuffed)
	if Net.is_creative(Net.me()) or left.any(func(item: String) -> bool: return Game.items.has(item)):
		Net.request("stuff", [])
	else:
		Game.say("Un faux dormeur tromperait les gardiens. Il manque : " + ", ".join(left))


func _unscrew() -> void:
	if opened.has("toilet"):
		if covered:
			Net.request("cover", [false])
		else:
			_crawl(Vector2i(1, 1))
	elif Game.items.has("Cuillère") or Net.is_creative(Net.me()):
		Net.request("work", ["toilet"])
	else:
		Game.say("Quatre boulons, et un courant d'air dessous… Il faudrait quelque chose de plat pour les tourner.")


## Les toilettes cachent le trou, ou le découvrent.
func _cover(on: bool) -> void:
	covered = on
	var loose := opened.has("toilet")
	_leaves.toilet.transform = _toilet * Transform3D(Basis.IDENTITY, Vector3(1.05, 0, 0.1)) if loose and not on else _toilet
	gates["toilet"].prompt = "Dévisser les toilettes" if not loose else ("Écarter les toilettes" if on else "Se glisser dans le conduit")
	gates["cover"].enabled = loose and not on
	gates["pull"].enabled = loose and not on


## Le cachot : des barreaux, et le nom de celui qui en a la clé.
func _dungeon(cell: Vector2i) -> void:
	maze.block(cell, true)
	var at := Maze.world(cell)
	_walls["jail"] = LowPoly.solid_box(self, Vector3(Maze.CELL, HEIGHT, 0.2), at + Vector3.UP * HEIGHT / 2)
	var bars := LowPoly.new()
	for i in 9:
		bars.box(Vector3(0.07, 2.9, 0.07), Vector3(0.16 + i * 0.285, 1.45, 0), Color("c9a24a"))
	for y: float in [0.1, 1.2, 2.3]:
		bars.box(Vector3(2.5, 0.12, 0.1), Vector3(1.3, y, 0), STEEL.darkened(0.3))
	bars.box(Vector3(0.34, 0.44, 0.2), Vector3(2.3, 1.2, 0), Loot.key_color("Clé du cachot"))
	_leaf("jail", Transform3D(Basis.IDENTITY, at + Vector3(-Maze.CELL / 2, 0, 0)), bars)
	_gate("jail", at + Vector3.UP * 1.3, Vector3(2.4, 2.5, 0.35), 0.0)
	_text("CACHOT", Transform3D(Basis.IDENTITY, at + Vector3(0, 2.78, 0.16)), 60, Color("e9e2cf"))
	_text("Geôlier : %s" % GUARDS[mine], Transform3D(Basis.IDENTITY, at + Vector3(0, 2.52, 0.16)), 40, Color("d8c26a"))
	add_child(saint)
	saint.position = Maze.world(Maze.find("N")[0]) + Vector3(1.6, 0, 0.6)
	saint.rotation.y = PI


## Un seau, un balai, et la future perruque.
func _mop(cell: Vector2i) -> void:
	var xf := _against(cell)
	var lp := LowPoly.new()
	lp.cyl(0.26, 0.2, 0.4, Vector3(0.3, 0.2, 0.5), Color("3d7fa8"), 10)
	lp.cyl(0.23, 0.23, 0.02, Vector3(0.3, 0.36, 0.5), Color("8fb7c4"), 10)
	lp.rod(Vector3(-0.35, 0.3, 0.45), Vector3(-0.3, 1.75, 0.12), 0.05, Color("b58856"))
	lp.node(self).transform = xf
	var hair := LowPoly.new()
	for i in 9:
		var a := TAU * i / 9.0
		hair.rod(Vector3(0, 0.34, 0), Vector3(cos(a) * 0.24, 0.03, sin(a) * 0.24), 0.06, Color("6b4a2e") if i % 2 == 0 else Color("7d5a3a"))
	_leaf("mop", xf * Transform3D(Basis.IDENTITY, Vector3(-0.36, 0, 0.48)), hair)
	gates["mop"] = Interactable.create(self, xf * Vector3(-0.33, 0.7, 0.4), "Arracher la brosse de la serpillière", func() -> void: Net.request("work", ["mop"]), 2.7, Vector3(0.7, 1.5, 0.7), xf.basis.get_euler().y)


## Le magasin des saisies : des ailes, derrière une grille que commande le téléphone.
func _depot(cell: Vector2i) -> void:
	var xf := _against(cell)
	var lp := LowPoly.new()
	lp.box(Vector3(2.3, 2.3, 0.06), Vector3(0, 1.15, 0.02), Color("2c333c"))
	for y: float in [0.25, 1.15, 2.05]:
		lp.box(Vector3(2.3, 0.06, 0.4), Vector3(0, y, 0.22), Color("56606e"))
	lp.node(self).transform = xf
	for i in 4:
		var wing := Loot.prop(Game.GLIDER)
		add_child(wing)
		wing.scale *= 1.3
		wing.transform = xf * Transform3D(Basis.from_scale(wing.scale), Vector3(-0.55 + 1.1 * (i % 2), 0.5 + 0.9 * (i / 2), 0.25))
	var bars := LowPoly.new()
	for i in 11:
		bars.box(Vector3(0.05, 2.2, 0.05), Vector3(0.1 + i * 0.22, 1.1, 0), STEEL)
	for y: float in [0.1, 1.1, 2.15]:
		bars.box(Vector3(2.35, 0.07, 0.07), Vector3(1.2, y, 0), STEEL.darkened(0.25))
	_leaf("depot", xf * Transform3D(Basis.IDENTITY, Vector3(-1.2, 0, 0.52)), bars)
	_text("OBJETS SAISIS", xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.5, 0.12)), 44, Color("d8c26a"))
	offered.append(Game.GLIDER)
	gates["depot"] = Interactable.create(self, xf * Vector3(0, 1.2, 0.4), "Voler un deltaplane", _steal, 2.9, Vector3(2.2, 2.1, 0.6), xf.basis.get_euler().y)


func _steal() -> void:
	if not opened.has("phone") and not Net.is_creative(Net.me()):
		Game.say("Verrouillé à distance. Une étiquette : « Ouverture par téléphone, depuis le parloir. »")
	elif Game.items.has(Game.GLIDER):
		Game.say("Tu en as déjà un.")
	else:
		Net.request("help", [Game.GLIDER])
		Game.say("Volé ! De quoi quitter le toit.")


## Ceux qui font l'appel : ils partent du poste, entrent à trois, et repartent.
func _guards() -> void:
	var post := Maze.world(Maze.find("S")[0])
	var door := Maze.world(Maze.find("D")[0])
	_beat = PackedVector3Array([post])
	_beat.append_array(maze.path(post, door + Vector3(0, 0, Maze.CELL)))
	_beat.append(door)
	_beat.append(door + Vector3(0, 0, -Maze.CELL * 0.9))
	for i in 3:
		var cop := Folk.create(Folk.COPS[i % 2])
		add_child(cop)
		cop.visible = false
		_cops.append(cop)


static func _along(way: PackedVector3Array, far: float) -> Array:
	for i in way.size() - 1:
		var step := way[i].distance_to(way[i + 1])
		if far <= step and step > 0.0:
			return [way[i].lerp(way[i + 1], maxf(0.0, far) / step), way[i + 1] - way[i]]
		far -= step
	return [way[-1], way[-1] - way[-2]]


func _beat_time() -> float:
	var long := 0.0
	for i in _beat.size() - 1:
		long += _beat[i].distance_to(_beat[i + 1])
	return long / PACE


## Chacun les fait marcher de son côté, à la même heure ; l'hôte seul décide.
func _go_round(dt: float) -> void:
	if round < 0.0:
		return
	round += dt
	var walk := _beat_time()
	var over := round > walk * 2.0 + LOOK + 2.0
	for i in _cops.size():
		var cop := _cops[i]
		cop.visible = not over
		var back := round > walk + LOOK
		var far := (round - i * 0.6) * PACE if not back else (walk * 2.0 + LOOK - round + (2 - i) * 0.6) * PACE
		var spot := _along(_beat, clampf(far, 0.0, walk * PACE))
		var there := far >= walk * PACE
		var aside := smoothstep(walk * PACE - 2.0, walk * PACE, far)
		var goal: Vector3 = spot[0] + Vector3([0.0, -1.1, 1.0][i], 0, [0.0, 0.5, 0.7][i]) * aside
		var way: Vector3 = spot[1] * (-1.0 if back else 1.0)
		cop.position = goal
		var face := atan2(-way.x, -way.z)
		if there and not back: # Ils regardent le lit, les toilettes, puis se retournent.
			face = [0.0, 0.5, -0.7][i] + 0.5 * sin(round * 1.7 + i)
		cop.rotation.y = lerp_angle(cop.rotation.y, face, minf(1.0, 8.0 * dt))
		cop.walk(dt, 0.0 if there or far <= 0.0 else PACE)
	if not opened.has("cell"):
		var ajar := smoothstep(walk - 2.2, walk - 1.2, round) - smoothstep(walk + LOOK + 1.6, walk + LOOK + 2.6, round)
		_leaves.cell.rotation.y = -1.7 * ajar
	if over:
		round = -1.0
	if not Net.is_host():
		return
	if round > walk + LOOK * 0.55 and not _judged:
		_judged = true
		_judge()
	if _tick % 12 == 0 and alarm <= 0.0:
		for peer in Net.crew():
			var body := body_of(peer)
			if body and _noticed(peer, body):
				_raise_alarm("cop", peer)
				return


## L'un des trois croise quelqu'un hors de sa cellule.
func _noticed(peer: int, body: Node3D) -> bool:
	if body.disguised or body.invisible or Net.is_creative(peer) or downed.has(peer) or in_cell(body.feet()) or Maze.storey_at(body.global_position.y) != 1:
		return false
	return _cops.any(func(cop: Folk) -> bool:
		var to: Vector3 = body.eye() - (cop.position + Vector3.UP * 1.6)
		return to.length() < 7.5 and (to.length() < 1.6 or to.normalized().dot(-cop.global_basis.z) > 0.3) and not santa._blocked(cop.position + Vector3.UP * 1.6, body.eye()))


## Hôte : ce qu'ils voient dans la cellule.
func _judge() -> void:
	var gone := missing()
	var hole := opened.has("toilet") and not covered
	var fine := (dummy() or gone.is_empty()) and not hole
	Net.event("roll", [ROLL, fine, hole])
	if not fine:
		_raise_alarm("hole" if hole else "missing", gone.pick_random() if not gone.is_empty() else Net.crew()[0])


## Dans un conduit, ou hors d'un conduit : on arrive accroupi.
func _crawl(to: Vector2i) -> void:
	if player.mode != Player.Mode.WALK:
		return
	player.place(Transform3D(Basis(Vector3.UP, _way_out(to)), Maze.world(to) + Vector3.UP * 0.05))
	_show_storeys()


## L'angle qui regarde vers une case libre.
func _way_out(cell: Vector2i) -> float:
	for step: Vector2i in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
		if maze.walkable(cell + step):
			return atan2(-step.x, -step.y)
	return 0.0


## Dans le conduit, de quoi remonter.
func _ladder(cell: Vector2i, text: String, to: Vector2i) -> void:
	var at := Maze.world(cell)
	var lp := LowPoly.new()
	for i in 6:
		lp.box(Vector3(0.9, 0.05, 0.06), at + Vector3(0, DUCT - 0.02, (i - 2.5) * 0.16), Color("d6e8ff"))
	lp.node(_storeys[0], Vector3.ZERO, "glow")
	Interactable.create(self, at + Vector3.UP * (DUCT - 0.1), text, _crawl.bind(to), 2.2, Vector3(1.1, 0.35, 1.1))


## Une grille au sol : descendre dans le conduit, ou en remonter.
func _grate(cell: Vector2i) -> void:
	var at := Maze.world(cell)
	var under := cell - Vector2i(Maze.SHIFT, 0)
	var lp := LowPoly.new()
	lp.box(Vector3(1.0, 0.02, 1.0), at + Vector3(0, 0.012, 0), Color("08090c"))
	for i in 7:
		lp.box(Vector3(0.95, 0.03, 0.05), at + Vector3(0, 0.03, (i - 3) * 0.145), STEEL)
	for side: float in [-1.0, 1.0]:
		lp.box(Vector3(0.07, 0.05, 1.05), at + Vector3(side * 0.5, 0.03, 0), STEEL.lightened(0.2))
	lp.node(self)
	Interactable.create(self, at + Vector3.UP * 0.1, "Se glisser dans le conduit", _crawl.bind(under), 2.8, Vector3(1.1, 0.25, 1.1))
	_ladder(under, "Pousser la grille", cell)


func _office_door(cell: Vector2i) -> void:
	var at := Maze.world(cell)
	maze.block(cell, true)
	_walls["office"] = LowPoly.solid_box(self, Vector3(Maze.CELL, HEIGHT, 0.2), at + Vector3.UP * HEIGHT / 2)
	var frame := LowPoly.new()
	for side: float in [-1.0, 1.0]:
		frame.box(Vector3(0.4, HEIGHT, 0.26), Vector3(side * 1.1, HEIGHT / 2, 0), Color("4a515b"))
	frame.box(Vector3(Maze.CELL, 0.6, 0.26), Vector3(0, HEIGHT - 0.3, 0), Color("4a515b"))
	frame.node(self, at)
	var door := LowPoly.new()
	door.box(Vector3(1.8, 2.4, 0.1), Vector3(0.9, 1.2, 0), Color("6b4a33"))
	door.box(Vector3(1.1, 0.6, 0.12), Vector3(0.9, 1.8, 0), Color("a9c4d4"))
	door.ball(0.07, Vector3(1.6, 1.1, 0.1), Loot.key_color("Clé du directeur"))
	_leaf("office", Transform3D(Basis.IDENTITY, at + Vector3(-0.9, 0, 0)), door)
	_text("DIRECTEUR", Transform3D(Basis.IDENTITY, at + Vector3(0, 2.62, 0.15)), 40, Color("e9e2cf"))
	_gate("office", at + Vector3.UP * 1.25, Vector3(2.0, 2.5, 0.4), 0.0)
	gates["office"].auto = true


## Un jet de vapeur barre le conduit ; la vanne est juste devant.
func _steam(cell: Vector2i) -> void:
	var at := Maze.world(cell)
	maze.block(cell, true)
	_walls["steam"] = LowPoly.solid_box(self, Vector3(0.3, 1.75, 1.4), at + Vector3.UP * 0.87)
	var pipe := LowPoly.new()
	pipe.box(Vector3(0.16, 0.16, 1.3), at + Vector3(0, 1.38, 0), Color("a8573a"))
	pipe.rod(at + Vector3(-0.35, 1.38, 0.5), at + Vector3(-0.35, 0.7, 0.5), 0.1, Color("a8573a"))
	pipe.cyl(0.18, 0.18, 0.05, at + Vector3(-0.42, 0.75, 0.42), Color("d8323a"), 10, Vector3(0, 0, PI / 2))
	pipe.node(_storeys[0])
	var jet := Node3D.new()
	_storeys[0].add_child(jet)
	jet.position = at
	for z: float in [-0.4, 0.0, 0.4]:
		var puff := Fx.smoke(jet, Vector3(0, 1.3, z))
		puff.amount = 12
		puff.mesh = puff.mesh.duplicate()
		(puff.mesh as QuadMesh).size = Vector2.ONE * 0.55
		puff.lifetime = 0.7
		puff.color_ramp = null
		puff.color = Color(0.92, 0.96, 1.0, 0.3)
		puff.gravity = Vector3.ZERO
		puff.direction = Vector3.DOWN
		puff.spread = 12.0
		puff.initial_velocity_min = 1.4
		puff.initial_velocity_max = 2.0
		puff.emitting = true
	_leaves["steam"] = jet
	_gate("steam", at + Vector3(-0.3, 0.8, 0), Vector3(0.6, 1.5, 1.3), 0.0)


# --- Les cachettes ------------------------------------------------------------------

func _washer(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	lp.box(Vector3(1.2, 1.3, 0.85), Vector3(0, 0.65, 0.42), Color("d5dce3"))
	lp.box(Vector3(1.1, 0.2, 0.04), Vector3(0, 1.15, 0.86), Color("35507a"))
	lp.cyl(0.4, 0.4, 0.05, Vector3(0, 0.6, 0.86), Color("8d99a8"), 14, Vector3(PI / 2, 0, 0))
	lp.box(Vector3(0.9, 0.35, 0.5), Vector3(1.15, 0.2, 0.5), Color("c4ae80"))
	lp.ball(0.3, Vector3(1.15, 0.4, 0.5), Color("d5dfea"), Vector3(1.2, 0.5, 0.7))
	lp.node(self).transform = xf
	var drum := LowPoly.new()
	drum.cyl(0.31, 0.31, 0.05, Vector3.ZERO, Color("7fb4d0"), 14, Vector3(PI / 2, 0, 0))
	for i in 3:
		var a := TAU * i / 3.0
		drum.ball(0.1, Vector3(cos(a) * 0.17, sin(a) * 0.17, 0.02), [Color("f08a2c"), Color("d5dfea"), Color("35507a")][i], Vector3(1, 1, 0.4))
	_leaf("washer", xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0.88)), drum)
	LowPoly.solid_box(self, Vector3(1.2, 1.4, 0.9), xf * Vector3(0, 0.7, 0.45), xf.basis.get_euler().y)
	gates["washer"] = Interactable.create(self, xf * Vector3(0, 0.75, 0.6), "Lancer la machine à laver", func() -> void: Net.request("wash", []), 2.7, Vector3(1.3, 1.4, 0.7), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.5, 1.15)


func _toolbox(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	lp.box(Vector3(1.1, 0.5, 0.6), Vector3(0, 0.27, 0.45), Color("b5453a"))
	lp.node(self).transform = xf
	var lid := LowPoly.new()
	lid.box(Vector3(1.14, 0.14, 0.64), Vector3(0, 0.06, 0.3), Color("9a3830"))
	lid.box(Vector3(0.4, 0.05, 0.06), Vector3(0, 0.17, 0.3), STEEL)
	lid.box(Vector3(0.14, 0.18, 0.06), Vector3(0, -0.02, 0.64), Color("d8a93a"))
	_leaf("toolbox", xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.53, 0.15)), lid)
	_gate("toolbox", xf * Vector3(0, 0.4, 0.45), Vector3(1.2, 0.8, 0.8), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.68, 0.5)


## Le tableau électrique : cinq interrupteurs, dans la position que montre l'affiche.
func _panel(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	lp.box(Vector3(1.8, 1.0, 0.16), Vector3(0, 1.5, 0.05), Color("56606e"))
	lp.box(Vector3(1.66, 0.6, 0.04), Vector3(0, 1.6, 0.14), Color("20262e"))
	lp.rod(Vector3(0.6, 2.0, 0.05), Vector3(0.6, 2.95, 0.05), 0.06, Color("20242c"))
	lp.box(Vector3(0.7, 0.4, 0.3), Vector3(0, 0.55, 0.1), Color("39424e"))
	lp.node(self).transform = xf
	var door := LowPoly.new()
	door.box(Vector3(0.62, 0.34, 0.04), Vector3(0.31, 0, 0), Color("7a868f"))
	_leaf("panel", xf * Transform3D(Basis.IDENTITY, Vector3(-0.31, 0.55, 0.27)), door)
	for i in SWITCHES:
		var x := (i - 2) * 0.32
		var pivot := Node3D.new()
		add_child(pivot)
		pivot.transform = xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.6, 0.18))
		var handle := LowPoly.new()
		handle.box(Vector3(0.12, 0.2, 0.1), Vector3(0, -0.12, 0.03), Color("e8b52e"))
		handle.node(pivot)
		_handles.append(pivot)
		gates["switch_%d" % i] = Interactable.create(self, xf * Vector3(x, 1.6, 0.22), "Basculer l'interrupteur %d" % (i + 1), func() -> void: Net.request("switch", [i]), 2.6, Vector3(0.28, 0.6, 0.25), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.5, 0.5)


## L'affiche de la bibliothèque : les interrupteurs levés sont allumés.
func _poster(cell: Vector2i) -> void:
	var xf := _against(cell)
	_frame(xf, Vector2(1.8, 0.9), 1.6)
	_text("CAMÉRAS : COUPURE", xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.88, 0.13)), 34, Color("8f2a34"))
	var lp := LowPoly.new()
	for i in SWITCHES:
		var up := wanted >> i & 1
		lp.box(Vector3(0.2, 0.42, 0.03), Vector3((i - 2) * 0.32, 1.5, 0.12), Color("4a515b"))
		lp.box(Vector3(0.14, 0.18, 0.03), Vector3((i - 2) * 0.32, 1.5 + (0.1 if up else -0.1), 0.14), Color("e8b52e") if up else Color("9aa7b5"))
	lp.node(self).transform = xf


## Six casiers de gardiens : dans celui du geôlier, la clé du cachot.
func _lockers(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	lp.box(Vector3(2.3, 2.1, 0.5), Vector3(0, 1.05, 0.2), Color("35507a"))
	lp.node(self).transform = xf
	for i in 6:
		var at := Vector3((i % 3 - 1) * 0.76, 1.55 if i < 3 else 0.55, 0.46)
		var door := LowPoly.new()
		door.box(Vector3(0.7, 0.92, 0.04), Vector3(0.35, 0, 0), Color("4a6a96"))
		for k in 3:
			door.box(Vector3(0.4, 0.03, 0.02), Vector3(0.35, 0.36 - k * 0.07, 0.03), Color("22304a"))
		var leaf := _leaf("locker_%d" % i, xf * Transform3D(Basis.IDENTITY, at - Vector3(0.35, 0, 0)), door)
		_text(str(i + 1), Transform3D.IDENTITY, 60, Color("e9e2cf")).reparent(leaf)
		(leaf.get_child(-1) as Node3D).transform = Transform3D(Basis.IDENTITY, Vector3(0.35, -0.1, 0.03))
		gates["locker_%d" % i] = Interactable.create(self, xf * (at + Vector3(0, 0, 0.05)), "Ouvrir le casier %d" % (i + 1), func() -> void: Net.request("locker", [i]), 2.7, Vector3(0.72, 0.95, 0.2), xf.basis.get_euler().y)
	var spot := Vector3((mine % 3 - 1) * 0.76, 1.3 if mine < 3 else 0.35, 0.75)
	return xf * spot


## Le registre du hall : quel gardien a quel casier.
func _register(cell: Vector2i) -> void:
	var xf := _against(cell)
	_frame(xf, Vector2(1.7, 1.3), 1.55)
	_text("REGISTRE DES CASIERS", xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.05, 0.13)), 30, Color("8f2a34"))
	for i in 6:
		_text("%s : casier %d" % [GUARDS[i], i + 1], xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.85 - i * 0.16, 0.13)), 28, Color("3a3f48"))


## Le téléphone du parloir : on y compose les trois chiffres écrits sur les murs.
func _phone(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	lp.box(Vector3(1.5, 1.2, 0.2), Vector3(0, 1.45, 0.05), Color("20262e"))
	lp.box(Vector3(0.24, 0.62, 0.14), Vector3(-0.55, 1.5, 0.22), Color("b5453a"))
	lp.box(Vector3(0.5, 0.26, 0.3), Vector3(0.15, 0.72, 0.1), Color("39424e"))
	lp.rod(Vector3(-0.55, 1.2, 0.2), Vector3(-0.3, 0.95, 0.15), 0.04, Color("0c0e12"))
	lp.node(self).transform = xf
	_text("COMPOSEZ LE NUMÉRO", xf * Transform3D(Basis.IDENTITY, Vector3(0.15, 1.92, 0.17)), 24, Color("e9e2cf"))
	var flap := LowPoly.new()
	flap.box(Vector3(0.4, 0.2, 0.03), Vector3(0.2, 0, 0), STEEL)
	_leaf("phone", xf * Transform3D(Basis.IDENTITY, Vector3(-0.05, 0.72, 0.27)), flap)
	for i in 3:
		var at := Vector3(-0.2 + i * 0.36, 1.5, 0.18)
		_digits.append(_text("0", xf * Transform3D(Basis.IDENTITY, at), 96, Color("9fe0c0")))
		gates["dial_%d" % i] = Interactable.create(self, xf * at, "Changer le chiffre", func() -> void: Net.request("dial", [i]), 2.6, Vector3(0.32, 0.6, 0.2), xf.basis.get_euler().y)
	return xf * Vector3(0.15, 0.7, 0.5)


## Un chiffre gravé dans le béton.
func _graffiti(cell: Vector2i, i: int) -> void:
	var xf := _against(cell)
	_text("TÉL. " + ["1er", "2e", "3e"][i], xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.2, 0.08)), 36, Color("d8c26a"))
	_text(str(code[i]), xf * Transform3D(Basis(Vector3.BACK, 0.08), Vector3(0, 1.8, 0.08)), 170, Color("e9e2cf"))


func _bin(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	lp.cyl(0.42, 0.34, 0.95, Vector3(0, 0.48, 0.55), Color("4a5a50"), 10)
	lp.node(self).transform = xf
	var trash := LowPoly.new()
	trash.cyl(0.36, 0.36, 0.03, Vector3(0, 0.9, 0.55), Color("2c333c"), 10)
	for i in 6:
		trash.rock(0.13, Vector3(cos(i * 2.2) * 0.2, 0.98, 0.55 + sin(i * 2.2) * 0.2), [Color("c9463a"), Color("d9d2bf"), Color("7a868f")][i % 3], i)
	_leaf("bin", xf, trash)
	LowPoly.solid_box(self, Vector3(0.8, 0.95, 0.8), xf * Vector3(0, 0.47, 0.55))
	gates["bin"] = Interactable.create(self, xf * Vector3(0, 0.7, 0.55), "Fouiller la poubelle", func() -> void: Net.request("work", ["bin"]), 2.7, Vector3(0.9, 1.2, 0.9))
	return xf * Vector3(0, 1.1, 0.7)


func _desk(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	lp.box(Vector3(1.9, 0.09, 0.9), Vector3(0, 0.84, 0.6), Color("6b4a33"))
	lp.box(Vector3(0.6, 0.8, 0.8), Vector3(0.6, 0.4, 0.6), Color("543625"))
	lp.box(Vector3(0.1, 0.8, 0.8), Vector3(-0.85, 0.4, 0.6), Color("543625"))
	lp.box(Vector3(0.5, 0.02, 0.36), Vector3(-0.3, 0.9, 0.6), Color("e9e2cf"))
	lp.cyl(0.02, 0.1, 0.3, Vector3(0.65, 1.03, 0.4), Color("3f8f5f"), 8)
	Scenery.gift(lp.at(Vector3(0.25, 0.89, 0.35)), 0.26, Color("7d1420"), Color("d8c078")) # Voilà pourquoi il croit le Père Noël.
	lp.node(self).transform = xf
	var drawer := LowPoly.new()
	drawer.box(Vector3(0.54, 0.26, 0.7), Vector3.ZERO, Color("7a553a"))
	drawer.ball(0.04, Vector3(0, 0, 0.38), Color("d8a93a"))
	_leaf("drawer", xf * Transform3D(Basis.IDENTITY, Vector3(0.6, 0.62, 0.68)), drawer)
	LowPoly.solid_box(self, Vector3(1.9, 0.9, 0.9), xf * Vector3(0, 0.45, 0.6), xf.basis.get_euler().y)
	gates["drawer"] = Interactable.create(self, xf * Vector3(0.6, 0.62, 0.95), "Ouvrir le tiroir", func() -> void: Net.request("work", ["drawer"]), 2.7, Vector3(0.7, 0.5, 0.3), xf.basis.get_euler().y)
	return xf * Vector3(0.6, 0.92, 1.35)


func _mess_table() -> void:
	var cells: Array[Vector2i] = Maze.find("t").filter(func(cell: Vector2i) -> bool: return cell.y == 8)
	var at := (Maze.world(cells[0]) + Maze.world(cells[-1])) / 2.0
	var lp := LowPoly.new()
	lp.box(Vector3(4.4, 0.09, 1.2), Vector3(0, 0.78, 0), Color("8d99a8"))
	for x: float in [-1.7, 1.7]:
		lp.box(Vector3(0.14, 0.76, 0.9), Vector3(x, 0.38, 0), Color("4a515b"))
	for i in 4:
		var x := (i - 1.5) * 1.0
		lp.box(Vector3(0.5, 0.03, 0.36), Vector3(x, 0.84, 0.25 * (1 if i % 2 else -1)), Color("c98d4a"))
		lp.cyl(0.05, 0.05, 0.12, Vector3(x + 0.3, 0.89, 0), Color("d5dce3"), 7)
	lp.node(self, at)
	LowPoly.solid_box(self, Vector3(4.4, 1.2, 1.2), at + Vector3.UP * 0.6)


## Une caméra qui balaie le couloir. Le tableau électrique les coupe toutes.
func _camera(cell: Vector2i) -> void:
	var xf := _against(cell)
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.5, 0.25))
	var lp := LowPoly.new()
	lp.box(Vector3(0.2, 0.2, 0.42), Vector3(0, 0, 0.1), Color("d5dce3"))
	lp.cyl(0.07, 0.08, 0.1, Vector3(0, 0, 0.35), Color("14171d"), 9, Vector3(PI / 2, 0, 0))
	lp.node(pivot).rotation.x = 0.45
	var eye := LowPoly.new()
	eye.ball(0.035, Vector3(0.07, 0.12, 0.28), Color("ff3a3a"))
	eye.node(pivot, Vector3.ZERO, "glow")
	var cone := SpotLight3D.new()
	cone.light_color = Color("ff6a5a")
	cone.light_energy = 2.5
	cone.spot_range = FILM_REACH
	cone.spot_angle = 26.0
	cone.rotation = Vector3(-0.45, PI, 0)
	pivot.add_child(cone)
	_cameras.append({"pivot": pivot, "yaw": xf.basis.get_euler().y, "phase": cell.x * 0.7})


## Vrai si cette caméra voit ce point.
func _films(camera: Dictionary, at: Vector3) -> bool:
	var pivot: Node3D = camera.pivot
	var way := at - pivot.global_position
	if way.length() > FILM_REACH or absf(way.y) > 2.6:
		return false
	var flat := Vector3(way.x, 0, way.z).normalized()
	return flat.dot(pivot.global_basis.z) > 0.88 and not santa._blocked(pivot.global_position + pivot.global_basis.z * 0.3, at)


# --- Les sorties ----------------------------------------------------------------------

func _exits() -> void:
	var xf := _against(Maze.find("X")[0])
	var gate := LowPoly.new()
	gate.box(Vector3(2.4, 2.8, 0.04), Vector3(0, 1.4, 0.02), Color("101a30"))
	for i in 10:
		gate.box(Vector3(0.07, 2.7, 0.07), Vector3((i - 4.5) * 0.25, 1.35, 0.1), STEEL)
	for y: float in [0.2, 1.4, 2.6]:
		gate.box(Vector3(2.4, 0.12, 0.1), Vector3(0, y, 0.12), STEEL.darkened(0.25))
	_leaf("gate", xf, gate)
	_text("SORTIE", xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.86, 0.16)), 44, Color("9fe0c0"))
	Interactable.create(self, xf * Vector3(0, 1.3, 0.2), "Regarder dehors", func() -> void:
		Game.say("La grande grille est gardée jour et nuit. Par ici, c'est impossible. Mais personne ne surveille le toit…"), 2.8, Vector3(2.4, 2.6, 0.4), xf.basis.get_euler().y)
	var up := Transform3D(Basis.IDENTITY, Maze.world(Maze.find("R")[0]))
	var ladder := LowPoly.new()
	for x: float in [-0.3, 0.3]:
		ladder.box(Vector3(0.07, HEIGHT, 0.07), Vector3(x, HEIGHT / 2, 0), Color("d8a93a"))
	for i in 9:
		ladder.box(Vector3(0.6, 0.05, 0.05), Vector3(0, 0.25 + i * 0.32, 0), Color("d8a93a"))
	ladder.box(Vector3(1.4, 0.08, 1.4), Vector3(0, HEIGHT - 0.05, -0.4), Color("56606e"))
	ladder.node(self).transform = up
	LowPoly.solid_box(self, Vector3(0.7, HEIGHT, 0.12), up.origin + Vector3.UP * HEIGHT / 2)
	_text("TOIT", up * Transform3D(Basis.IDENTITY, Vector3(0, 2.3, 0.1)), 44, Color("9fe0c0"))
	roof_door = Interactable.create(self, up.origin + Vector3.UP * 1.4, "Monter sur le toit", _try_roof, 2.8, Vector3(1.0, 2.6, 0.7))
	for item: String in LOCKS:
		var lp := LowPoly.new()
		match item:
			"Pince coupante":
				for i in 12:
					var a := TAU * i / 12.0
					lp.rod(Vector3(cos(a) * 0.6, HEIGHT - 0.25, -0.35 + sin(a) * 0.6), Vector3(cos(a + 0.7) * 0.6, HEIGHT - 0.15 + 0.1 * (i % 2), -0.35 + sin(a + 0.7) * 0.6), 0.03, STEEL)
			_:
				lp.box(Vector3(0.26, 0.34, 0.1), Vector3(0.35, HEIGHT - 0.25, 0.1), Loot.key_color(item))
		_lock_nodes[item] = lp.node(self)
		_lock_nodes[item].transform = up


## Personne ne part sans le Père Noël, ni sans aile.
func _try_roof() -> void:
	if not Net.is_creative(Net.me()):
		if not opened.has("jail"):
			Game.say("Pas sans le vrai Père Noël ! Il est au cachot, juste à côté de ta cellule.")
			return
		if saint.global_position.distance_to(player.global_position) > 9.0:
			Game.say("Attends le Père Noël : il arrive, il souffle un peu.")
			return
		if roofed.is_empty() and not Game.items.has(Game.GLIDER):
			Game.say("Du toit, on ne redescend qu'en volant. Il te faut un deltaplane : regarde au magasin des saisies.")
			return
	_try_out("roof", roofed)


# --- Règles ----------------------------------------------------------------------------

func snapshot() -> Dictionary:
	return super().merged({"dials": dials, "bits": bits, "done": done, "stuffed": stuffed, "roll": roll, "alarm": alarm, "covered": covered, "round": round, "saint": saint.position, "remaining": roofed})


func restore(sender: int, what: String, args: Array) -> void:
	var now: Dictionary = args[0]
	if not now.is_empty():
		_show_dials(now.dials)
		_show_bits(now.bits)
		done.assign(now.done)
		for item: String in now.stuffed:
			_put(item)
		roll = now.roll
		alarm = now.alarm
		round = now.round
		_judged = false
		saint.position = now.saint
		for item: String in LOCKS:
			if item not in now.remaining:
				_unlock(item)
	super(sender, what, args)
	if not now.is_empty():
		_cover(now.covered)


## Hôte : valide les demandes des joueurs.
func ask(sender: int, what: String, args: Array) -> void:
	var free := Net.is_creative(sender)
	match what:
		"open":
			if args.size() == 1 and NEEDS.has(args[0]) and not opened.has(args[0]) and _pay(sender, args[0], TOOLS):
				Net.event("opened", [args[0]])
				if args[0] in ["steam", "crate"]:
					santa.hear(_leaves[args[0]].global_position, 9.0)
		"work":
			if args.size() != 1 or not WORK.has(args[0]) or opened.has(args[0]) or (args[0] == "toilet" and not free and loot.held(sender, "Cuillère") < 0):
				return
			var count: int = WORK[args[0]][0] if free else done.get(args[0], 0) + 1
			Net.event("worked", [args[0], count])
			santa.hear(_leaves[args[0]].global_position, WORK[args[0]][1])
			if count >= WORK[args[0]][0]:
				Net.event("opened", [args[0]])
		"cover":
			if args.size() == 1 and args[0] is bool and opened.has("toilet"):
				Net.event("covered", [args[0]])
				santa.hear(_leaves.toilet.global_position, 3.0)
		"stuff":
			for item in DUMMY:
				if item not in stuffed and (free or loot.held(sender, item) >= 0):
					if not free:
						loot.spend(loot.held(sender, item))
					Net.event("stuffed", [item])
		"wash":
			if _spin <= 0.0 and not opened.has("washer"):
				_spin = WASH
				Net.event("washing")
		"switch":
			if args.size() == 1 and args[0] is int and args[0] >= 0 and args[0] < SWITCHES and not opened.has("panel"):
				Net.event("bits", [wanted if free else bits ^ (1 << args[0])])
				santa.hear(_leaves["panel"].global_position, 6.0)
				if bits == wanted:
					Net.event("opened", ["panel"])
		"locker":
			if args.size() != 1 or not args[0] is int or args[0] < 0 or args[0] > 5 or opened.has("lockers"):
				return
			if args[0] == mine or free:
				Net.event("opened", ["lockers"])
			else:
				Net.event("slam", [args[0]])
				santa.hear(Maze.world(Maze.find("y")[0]), 22.0)
		"dial":
			if args.size() == 1 and args[0] is int and args[0] in [0, 1, 2] and not opened.has("phone"):
				var turned := dials.duplicate()
				turned[args[0]] = (turned[args[0]] + 1) % 10
				Net.event("dials", [code if free else turned])
				if dials == code:
					Net.event("opened", ["phone"])
					santa.hear(Maze.world(Maze.find("p")[0]), 14.0)
		"filmed":
			if not free and not opened.has("panel") and body_of(sender):
				_raise_alarm("filmed", sender)
		"unlock":
			if args != ["roof"] or _leaving or not (opened.has("jail") or free):
				return
			if _force(sender, roofed, TOOLS):
				santa.active = false
				_leaving = true
				Net.event("away", [args[0]])
				if not Game.fast:
					await get_tree().create_timer(2.2, false).timeout
				if is_inside_tree():
					Net.travel("villa")


func on_event(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	match what:
		"wipe":
			Game.say("Retour en cellule, avec tout ce que tu portais.")
		"spotted":
			alarm = ALARM
			Game.say("Le gardien t'a repéré. COURS !" if args[0] == Net.me() else "Le gardien poursuit %s !" % Net.title(args[0]))
		"alarm":
			alarm = ALARM
			Game.say("ALERTE ! " + ({"filmed": "Une caméra a vu %s.", "cop": "Les gardiens de l'appel ont vu %s.", "hole": "Ils ont trouvé le trou sous les toilettes !"}.get(args[0], "Il manque quelqu'un à l'appel !") as String).replace("%s", "ton visage" if args[1] == Net.me() else Net.title(args[1])))
		"roll":
			roll = args[0]
			_told = false
			if args[2]: # Ils revissent tout : il faudra recommencer.
				opened.erase("toilet")
				done.erase("toilet")
				_cover(false)
			if args[1]:
				Game.say("Appel terminé. « Tout le monde dort. »" if dummy() else "Appel terminé. « Tout le monde est là. »")
		"round":
			round = 0.0
			_judged = false
			Game.say("L'APPEL ! Trois gardiens viennent vérifier la cellule.")
		"covered":
			_cover(args[0])
		"worked":
			done[args[0]] = args[1]
			_budge(args[0])
		"stuffed":
			_put(args[0])
			Game.say("Le mannequin est parfait : à l'appel, on n'y verra que du feu." if dummy() else "Le mannequin prend forme : %d sur %d." % [stuffed.size(), DUMMY.size()])
		"washing":
			_spin = WASH
			gates["washer"].enabled = false
			Game.say("La machine démarre… et elle fait un boucan terrible. Cache-toi !")
		"bits":
			_show_bits(args[0])
		"slam":
			Game.say("Vide. La porte du casier %d claque dans tout le couloir !" % (args[0] + 1))
		"dials":
			_show_dials(args[0])
		"unlocked":
			_unlock(args[0])
			if args[1] == Net.me():
				Game.noise(player.global_position, 8.0)
			Game.say(LOCKS[args[0]][1])
		"away":
			Game.say("La trappe, l'échelle… et l'air glacé du toit.")


## Un boulon de moins, une brique qui bouge.
func _budge(what: String) -> void:
	var count: int = done[what]
	match what:
		"brick":
			_leaves.brick.translate_object_local(Vector3(0, 0, 0.05))
		"toilet":
			_leaves.toilet.rotate_y(0.04)
			if count < WORK.toilet[0]:
				Game.say("Un boulon de moins : %d sur %d." % [count, WORK.toilet[0]])


func _put(item: String) -> void:
	if item not in stuffed:
		stuffed.append(item)
	_dolls[item].visible = true
	if dummy():
		gates["dummy"].enabled = false


func _open(what: String) -> void:
	super(what)
	var leaf := _leaves["locker_%d" % mine if what == "lockers" else what]
	match what:
		"toilet":
			_cover(false)
		"brick":
			leaf.transform = leaf.transform * Transform3D(Basis(Vector3.UP, 0.7), Vector3(0.5, -0.63, 0.35))
		"steam", "bin", "mop":
			leaf.visible = false
		"washer":
			leaf.rotate_object_local(Vector3.UP, -1.9)
			leaf.translate_object_local(Vector3(-0.2, 0, 0.3))
		"drawer":
			leaf.translate_object_local(Vector3(0, 0, 0.45))
		"toolbox":
			leaf.rotate_object_local(Vector3.RIGHT, -1.7)
		"vent":
			leaf.transform = leaf.transform * Transform3D(Basis(Vector3.RIGHT, 1.45), Vector3(0, -0.35, 0.3))
		"crate":
			leaf.transform = leaf.transform * Transform3D(Basis(Vector3.BACK, 0.5), Vector3(0.75, -0.55, 0))
		_:
			leaf.rotate_object_local(Vector3.UP, -1.7)
	for name in gates:
		if (name == what and what != "toilet") or (what == "phone" and name.begins_with("dial")) or (what == "panel" and name.begins_with("switch")) or (what == "lockers" and name.begins_with("locker")):
			gates[name].enabled = false
	if _walls.has(what):
		_walls[what].queue_free()
		_walls.erase(what)
		maze.block(Maze.find({"cell": "D", "jail": "J", "office": "g", "steam": "W"}[what])[0], false)
	if what == "phone":
		_leaves.depot.rotate_object_local(Vector3.UP, -1.9)
	if what == "jail":
		saint.free = true
	if what == "panel":
		for camera in _cameras:
			for part: Node in camera.pivot.get_children():
				if part is SpotLight3D:
					part.visible = false
	if not _quiet:
		Game.say({"toilet": "Les toilettes glissent sur le côté : un conduit !", "brick": "La brique tombe. Une cuillère était cachée derrière !", "cell": "La cellule est ouverte. Le gardien aussi peut y entrer…", "jail": "« Ho ho… merci ! L'autre, là-haut, c'est le PÈRE FOUETTARD : il a volé mon manteau et mon traîneau. Je te suis ! »", "mop": "La brosse vient d'un coup : on dirait une perruque.", "office": "Le bureau du directeur est ouvert.", "steam": "La vapeur s'arrête : le conduit continue."}.get(what, HIDEAWAYS[what][1] if HIDEAWAYS.has(what) else ""))
		if Net.is_host() and (inside.has(what) or what in ["brick", "mop"]):
			loot.reveal(inside.get(what, 2 if what == "mop" else 0))


func _unlock(item: String) -> void:
	roofed.erase(item)
	_lock_nodes[item].visible = false


func _show_dials(values: Array) -> void:
	dials.assign(values)
	for i in 3:
		Fonts.rewrite(_digits[i], str(dials[i]))


func _show_bits(value: int) -> void:
	bits = value
	for i in SWITCHES:
		_handles[i].rotation.z = PI if bits >> i & 1 else 0.0


# --- L'appel et l'alerte ------------------------------------------------------------------

func in_cell(at: Vector3) -> bool:
	var cell := Maze.cell_of(at)
	return Maze.storey(cell) == 1 and cell.x % Maze.SHIFT < 4 and cell.y < 3


## Ceux qui devraient être dans la cellule, et n'y sont pas.
func missing() -> Array[int]:
	var gone: Array[int] = []
	for peer: int in Net.crew():
		var body := body_of(peer)
		if body and not downed.has(peer) and not Net.is_creative(peer) and not Net.is_vanished(peer) and not in_cell(body.feet()):
			gone.append(peer)
	return gone


## Hôte.
func _raise_alarm(why: String, peer: int) -> void:
	if alarm > ALARM - 6.0 or not santa.active:
		return
	Net.event("alarm", [why, peer])
	var body := body_of(peer)
	if body:
		santa.hear(body.feet(), 200.0)


func _call_roll() -> void:
	Net.event("round")


func _physics_process(dt: float) -> void:
	super(dt)
	var crawling := Maze.storey_at(player.global_position.y) == 0
	player.cramped = crawling
	var frozen := Net.is_host() and not santa.active
	if not frozen:
		roll -= dt
	if roll < WARNING and not _told and (not dummy() or (opened.has("toilet") and not covered)):
		_told = true
		Game.say("L'APPEL dans %d secondes : retourne en cellule, et remets les toilettes en place !" % ceili(roll))
	if Net.is_host():
		if roll <= 0.0 and round < 0.0 and not frozen:
			_call_roll()
		if _spin > 0.0:
			_spin -= dt
			if _tick % 90 == 0:
				santa.hear(Maze.world(Maze.find("w")[0]), 14.0)
			if _spin <= 0.0 and not opened.has("washer"):
				Net.event("opened", ["washer"])
		santa.haste = 1.22 if alarm > 0.0 else 1.0
		if alarm > 0.0 and _tick % 240 == 0: # Pendant l'alerte, on lui dit où chercher.
			var gone := missing()
			if not gone.is_empty():
				santa.hear(maze.random_near(body_of(gone.pick_random()).feet(), 2), 200.0)
	if _leaves.washer.visible and gates["washer"].enabled == false and not opened.has("washer"):
		_leaves.washer.rotate_object_local(Vector3.BACK, 9.0 * dt)
	alarm = maxf(0.0, alarm - dt)
	_go_round(dt)
	_lead(dt)
	_flash()
	_watch(dt)


## Libre, le Père Noël suit le plus proche d'entre nous. Il ne rentre pas dans les conduits.
func _lead(dt: float) -> void:
	var near: Node3D = null
	if saint.free:
		for peer in Net.crew():
			var body := body_of(peer)
			if body and not downed.has(peer) and Maze.storey_at(body.global_position.y) > 0 and (near == null or saint.position.distance_to(body.feet()) < saint.position.distance_to(near.feet())):
				near = body
	saint.follow(near, dt, maze.path)
	if saint.free:
		saint.position.y = Maze.ground(saint.position)


## Les gyrophares, et les néons qui rougissent avec eux.
func _flash() -> void:
	var beat := absf(sin(Time.get_ticks_msec() * 0.005)) if alarm > 0.0 else 0.0
	for beacon in _beacons:
		beacon.visible = alarm > 0.0
		beacon.light_energy = 5.0 * beat
	for i in _lights.size():
		_lights[i].light_color = lamp_color.lerp(Color("ff2a2a"), 0.85) if alarm > 0.0 else lamp_color
		if alarm > 0.0:
			_lights[i].light_energy = 0.3 + 1.6 * beat
	_air.ambient_light_color = Color("5a6470").lerp(Color("a02a2a"), beat * 0.8)


## Les caméras tournent ; la mienne, celle qui me filme, je la signale moi-même.
func _watch(dt: float) -> void:
	var off := opened.has("panel")
	var now := _tick / 60.0
	_filming = false
	for camera in _cameras:
		if off:
			camera.pivot.rotation.x = 0.6
			continue
		camera.pivot.rotation.y = camera.yaw + sin(now * 0.7 + camera.phase) * 1.1
		if player.mode == Player.Mode.WALK and not player.invisible and not player.disguised and not Net.is_creative(Net.me()) and not Net.is_vanished(Net.me()) and not in_cell(player.feet()) and _films(camera, player.eye()):
			_filming = true
	_film = _film + dt if _filming else maxf(0.0, _film - dt)
	if _film > FILM:
		_film = 0.0
		Net.request("filmed", [])
