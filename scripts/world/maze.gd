class_name Maze
extends RefCounted
## Plan d'un bâtiment à étages (chalet, prison) et recherche de chemin.
## #=mur .=sol P=entrée X=sortie S=Père Noël i=objet possible h=armoire b=grelots
## /=escalier qui monte _=trémie au-dessus d'un escalier g=porte du grenier
## c=coffre k=coffre-fort l=leviers o=tableau de l'ordre 123=chiffres du code
## t=grande table v=vide : le palier y forme un balcon au-dessus de l'étage du bas
## z=planche qui grince C=voiture V=grille d'aération n=caisse clouée w=puits
## m=machine à jouets r=renne u=armoire électrique a=sapin de Noël q=horloge
## L=lettre qui donne l'heure. La prison a les siens, voir prison.gd.
##
## Une case est un Vector2i(x, z). Celles du premier étage commencent à x = 100,
## celles du grenier à x = 200 : le reste du jeu n'a pas à connaître les étages.

const CELL := 2.6
const STOREY := 3.2 ## Hauteur d'un niveau, plancher compris.
const SHIFT := 100
const CHALET: Array[Array] = [[
	"########################",
	"#i..h#..c.#..i#.n..#i.m#",
	"#....#....#.S.#....#...#",
	"#..b.....z...o#....#...#",
	"###.###.####.####.###.##",
	"#h...........a#........#",
	"#.....tt......#.....CCX#",
	"#.................z....#",
	"#1...b.......i#h......i#",
	"#..P..h..//#.h#r..#.w..#",
	"########################",
], [
	"########################",
	"#i..h##//g...l#q..#i..h#",
	"#....#####....#...#....#",
	"#b.............z..#....#",
	"#.............#...#....#",
	"#...vvvvvv...k#...#....#",
	"#h..vvvvvv...i#.z.##.###",
	"#...vvvvvv.............#",
	"#2..........b.#u......i#",
	"#i..h....__..h#..L...h.#",
	"########################",
], [
	"########################",
	"#i.....__#######.V...h.#",
	"#.............#........#",
	"#..##......b.i...z.....#",
	"#h.#.vv.###..h#....##..#",
	"#..........#.3#....#i..#",
	"#..b....h....i#.b.....h#",
	"########################",
	"########################",
	"########################",
	"########################",
]]
## Escaliers : première marche, sens de la montée. Deux cases de long.
const CHALET_STAIRS: Array[Array] = [[Vector2i(9, 9), Vector2i.RIGHT], [Vector2i(108, 1), Vector2i.LEFT]]
const SOLID := "#h_vtaC" ## Cases où l'on ne marche pas.
const HOLES := "_v" ## Cases sans plancher.

## Le bâtiment en cours. Il n'y en a qu'un à la fois : voir of().
static var plans: Array[Array] = CHALET
static var stairs: Array[Array] = CHALET_STAIRS

var graph := AStar3D.new()
var floors: Array[Vector2i] = []


static func of(plan: Array[Array], steps: Array[Array]) -> Maze:
	plans = plan
	stairs = steps
	return Maze.new()


func _init() -> void:
	for f in plans.size():
		for z in plans[f].size():
			for x in plans[f][z].length():
				var cell := Vector2i(f * SHIFT + x, z)
				if symbol(cell) not in SOLID:
					floors.append(cell)
					graph.add_point(_id(cell), world(cell))
	for cell in floors:
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			if graph.has_point(_id(cell + step)) and not _over_rail(cell, step):
				graph.connect_points(_id(cell), _id(cell + step))
	for stair in stairs:
		graph.connect_points(_id(stair[0] + stair[1]), _id(top_of(stair)))


## Un escalier se prend par ses bouts, jamais par le côté.
static func _over_rail(cell: Vector2i, step: Vector2i) -> bool:
	for stair in stairs:
		for tread: Vector2i in [stair[0], stair[0] + stair[1]]:
			if (cell == tread or cell + step == tread) and step.x * stair[1].x + step.y * stair[1].y == 0:
				return true
	return false


## Vrai si le niveau du dessus n'a pas de plancher ici : on voit jusqu'en haut.
static func open_above(cell: Vector2i) -> bool:
	return symbol(cell + Vector2i(SHIFT, 0)) in HOLES


static func _id(cell: Vector2i) -> int:
	return cell.x * 64 + cell.y


## Case du niveau supérieur où l'on arrive.
static func top_of(stair: Array) -> Vector2i:
	return stair[0] + stair[1] * 2 + Vector2i(SHIFT, 0)


static func storey(cell: Vector2i) -> int:
	return floori(float(cell.x) / SHIFT)


static func symbol(cell: Vector2i) -> String:
	var f := storey(cell)
	var x := posmod(cell.x, SHIFT)
	if f < 0 or f >= plans.size() or cell.y < 0 or cell.y >= plans[f].size() or x >= plans[f][cell.y].length():
		return "#"
	return plans[f][cell.y][x]


static func world(cell: Vector2i) -> Vector3:
	var f := storey(cell)
	var at := Vector3(posmod(cell.x, SHIFT) * CELL, f * STOREY, cell.y * CELL)
	if symbol(cell) == "/":
		at.y = ground(at + Vector3.UP * 0.5)
	return at


## Niveau d'un point, d'après la hauteur des pieds.
static func storey_at(y: float) -> int:
	return clampi(floori((y + 0.4) / STOREY), 0, plans.size() - 1)


## Escalier où se trouve ce point, [] sinon ; avancée de 0 (bas) à 1 (haut).
static func _stair(point: Vector3) -> Array:
	for stair in stairs:
		var f := storey(stair[0])
		if point.y < f * STOREY - 0.6 or point.y > (f + 1) * STOREY + 0.9:
			continue
		var dir := Vector3(stair[1].x, 0, stair[1].y)
		var from := Vector3(posmod(stair[0].x, SHIFT) * CELL, 0, stair[0].y * CELL)
		var away := Vector3(point.x, 0, point.z) - from
		var along := (away.dot(dir) + CELL / 2) / (CELL * 2)
		if along >= 0.0 and along <= 1.0 and absf(away.cross(dir).y) <= CELL / 2:
			return [stair, along]
	return []


## Hauteur du sol sous un point : marches comprises.
static func ground(point: Vector3) -> float:
	var on := _stair(point)
	if on.is_empty():
		return storey_at(point.y) * STOREY
	return (storey(on[0][0]) + on[1]) * STOREY


static func cell_of(point: Vector3) -> Vector2i:
	var on := _stair(point)
	if not on.is_empty():
		return on[0][0] + (on[0][1] if on[1] > 0.5 else Vector2i.ZERO)
	return Vector2i(roundi(point.x / CELL) + storey_at(point.y) * SHIFT, roundi(point.z / CELL))


## Toutes les cases portant ce symbole, du rez-de-chaussée au grenier.
static func find(wanted: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for f in plans.size():
		for z in plans[f].size():
			for x in plans[f][z].length():
				if plans[f][z][x] == wanted:
					cells.append(Vector2i(f * SHIFT + x, z))
	return cells


func walkable(cell: Vector2i) -> bool:
	return graph.has_point(_id(cell)) and not graph.is_point_disabled(_id(cell))


## Une porte fermée coupe le chemin, y compris pour le Père Noël.
func block(cell: Vector2i, closed: bool) -> void:
	graph.set_point_disabled(_id(cell), closed)


func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	var start := cell_of(from)
	var end := cell_of(to)
	if not walkable(start):
		return result
	if not walkable(end):
		end = beside(end) # Une armoire : la case devant ses portes.
	var goal := _id(end) if walkable(end) else graph.get_closest_point(to)
	var points := graph.get_point_path(_id(start), goal, true)
	for i in points.size():
		# La case de départ est sautée pour éviter un demi-tour à chaque recalcul.
		if i > 0 or points.size() == 1:
			result.append(points[i])
	return result


## Un chemin complet existe-t-il, portes fermées comprises ?
func linked(from: Vector3, to: Vector3) -> bool:
	return walkable(cell_of(from)) and walkable(cell_of(to)) and not graph.get_id_path(_id(cell_of(from)), _id(cell_of(to))).is_empty()


## level_wanted : reste sur ce niveau ; -1 pour tout le chalet.
func random_floor(level_wanted := -1) -> Vector3:
	var cells := floors.filter(func(c: Vector2i) -> bool: return walkable(c) and (level_wanted < 0 or storey(c) == level_wanted))
	return world(cells.pick_random())


func random_near(point: Vector3, cells: int) -> Vector3:
	var center := cell_of(point)
	var near := floors.filter(func(c: Vector2i) -> bool: return walkable(c) and absi(c.x - center.x) + absi(c.y - center.y) <= cells)
	return world(near.pick_random()) if not near.is_empty() else random_floor()


## Case praticable devant une armoire.
func beside(cell: Vector2i) -> Vector2i:
	for step: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
		if graph.has_point(_id(cell + step)):
			return cell + step
	return cell


## Côté d'un mur contre lequel poser un meuble.
static func wall_side(cell: Vector2i) -> Vector2i:
	for step: Vector2i in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
		if symbol(cell + step) == "#":
			return step
	return Vector2i.ZERO
