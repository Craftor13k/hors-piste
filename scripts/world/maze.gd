class_name Maze
extends RefCounted
## Plan du chalet et recherche de chemin.
## #=mur .=sol P=entrée X=sortie S=Père Noël i=objet possible h=armoire b=grelots

const CELL := 2.6
const PLAN: Array[String] = [
	"###################",
	"#i....#....h#....i#",
	"#.##..#.##..#.##..#",
	"#.#h..b..#....#...#",
	"#.####.#.####.#.###",
	"#......#....#.b...#",
	"###.####.##.####..#",
	"#i..#h.S.#....i#..#",
	"#.#.#.####.###.#.h#",
	"#.#...#....#h..b..#",
	"#.###.#.##.###.##.#",
	"#...b...#i...#...i#",
	"#.##.##.####.#.##.#",
	"#h...#..P........X#",
	"###################",
]

var grid := AStarGrid2D.new()
var floors: Array[Vector2i] = []


func _init() -> void:
	grid.region = Rect2i(0, 0, PLAN[0].length(), PLAN.size())
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for z in PLAN.size():
		for x in PLAN[z].length():
			var cell := Vector2i(x, z)
			if PLAN[z][x] in "#h":
				grid.set_point_solid(cell)
			else:
				floors.append(cell)


static func world(cell: Vector2i) -> Vector3:
	return Vector3(cell.x * CELL, 0, cell.y * CELL)


static func cell_of(point: Vector3) -> Vector2i:
	return Vector2i(roundi(point.x / CELL), roundi(point.z / CELL))


static func find(symbol: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for z in PLAN.size():
		for x in PLAN[z].length():
			if PLAN[z][x] == symbol:
				cells.append(Vector2i(x, z))
	return cells


func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	var start := cell_of(from)
	var end := cell_of(to)
	if not grid.is_in_boundsv(start) or not grid.is_in_boundsv(end) or grid.is_point_solid(start):
		return result
	var cells := grid.get_id_path(start, end, true)
	for i in cells.size():
		# La case de départ est sautée pour éviter un demi-tour à chaque recalcul.
		if i > 0 or cells.size() == 1:
			result.append(world(cells[i]))
	return result


func random_floor() -> Vector3:
	return world(floors.pick_random())


func random_near(point: Vector3, cells: int) -> Vector3:
	var center := cell_of(point)
	var near := floors.filter(func(c: Vector2i) -> bool: return absi(c.x - center.x) + absi(c.y - center.y) <= cells)
	return world(near.pick_random()) if not near.is_empty() else random_floor()


## Case praticable devant une armoire.
func beside(cell: Vector2i) -> Vector2i:
	for step: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
		if not grid.is_point_solid(cell + step):
			return cell + step
	return cell
