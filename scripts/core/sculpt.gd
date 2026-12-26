class_name Sculpt
extends LowPoly
## Les mêmes formes que LowPoly, mais lisses : sphères rondes, boîtes aux bords
## adoucis, cylindres sans facettes. Les personnages en sont faits.
##
## Une forme est calculée une fois, puis réemployée : la placer ne coûte presque
## rien. rough() donne la même silhouette en bien moins de triangles, pour ce qu'on
## voit de loin.

const FINE := 4 ## Pas par quart de tour.
const ROUGH := 1
const FAR := 16.0 ## Mètres au-delà desquels la version légère suffit.

static var _shapes: Dictionary[String, Array] = {}
static var _made: Dictionary[int, Array] = {} ## Maillages déjà faits : beaucoup de personnages se ressemblent.

var _steps: Array[Array] = [] ## Ce qu'on a posé : [sorte, réglages, repère, couleur].


func _put(kind: String, spec: Array, local: Transform3D, color: Color) -> LowPoly:
	_steps.append([kind, spec, xf * local, color])
	return self


func box(size: Vector3, pos: Vector3, color: Color, rot := Vector3.ZERO) -> LowPoly:
	var least := minf(size.x, minf(size.y, size.z))
	return slab(size, minf(least * 0.42, 0.05), pos, color, rot)


## Boîte dont on choisit l'arrondi.
func slab(size: Vector3, bend: float, pos: Vector3, color: Color, rot := Vector3.ZERO) -> LowPoly:
	return _put("slab", [size.snappedf(0.001), snappedf(bend, 0.001)], Transform3D(Basis.from_euler(rot), pos), color)


func ball(radius: float, pos: Vector3, color: Color, stretch := Vector3.ONE) -> LowPoly:
	return egg(stretch * radius, pos, color)


func egg(radii: Vector3, pos: Vector3, color: Color, rot := Vector3.ZERO) -> LowPoly:
	return _put("ball", [], Transform3D(Basis.from_euler(rot) * Basis.from_scale(radii), pos), color)


func rock(radius: float, pos: Vector3, color: Color, variant := 0.0, stretch := Vector3.ONE, _snow := Color.WHITE, _snow_from := 0.62) -> LowPoly:
	return _put("fluff", [fposmod(variant, 7.0)], Transform3D(Basis.from_scale(stretch * radius * 0.98), pos), color)


func cyl(top: float, bottom: float, height: float, pos: Vector3, color: Color, _sides := 6, rot := Vector3.ZERO) -> LowPoly:
	var bend := minf(height * 0.3, 0.02)
	return turned([[-height / 2, bottom - bend], [-height / 2 + bend, bottom], [height / 2 - bend, top], [height / 2, maxf(0.0, top - bend)]], pos, color, 1.0, rot)


## Forme tournée autour de Y : [[hauteur, rayon], …] de bas en haut. deep aplatit
## d'avant en arrière.
func turned(outline: Array, pos: Vector3, color: Color, deep := 1.0, rot := Vector3.ZERO) -> LowPoly:
	return _put("lathe", [outline], Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3(1.0, 1.0, deep)), pos), color)


## Tube qui suit des points, de rayon donné à chacun : [[point, rayon], …].
func tube(path: Array, color: Color) -> LowPoly:
	return _put("tube", [path], Transform3D.IDENTITY, color)


## Anneau autour de Y : bord de fourrure, col, ceinture.
func ring(radius: float, thick: float, pos: Vector3, color: Color, deep := 1.0, rot := Vector3.ZERO, tall := 1.0) -> LowPoly:
	return _put("ring", [snappedf(radius, 0.001), snappedf(thick, 0.001), tall], Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3(1.0, 1.0, deep)), pos), color)


func rod(from: Vector3, to: Vector3, thickness: float, color: Color) -> LowPoly:
	return tube([[from, thickness * 0.55], [to, thickness * 0.55]], color)


## Les deux maillages : [précis, léger].
func pair(kind := "lit") -> Array:
	var key := hash([kind, _steps])
	if not _made.has(key):
		_made[key] = [_bake(FINE, kind), _bake(ROUGH, kind)]
	return _made[key]


func commit(kind := "lit") -> ArrayMesh:
	return pair(kind)[0]


func _bake(fine: int, kind: String) -> ArrayMesh:
	verts = PackedVector3Array()
	norms = PackedVector3Array()
	colors = PackedColorArray()
	for step in _steps:
		var shape := _shape(step[0], step[1], fine)
		var at: Transform3D = step[2]
		verts.append_array(at * (shape[0] as PackedVector3Array))
		# Les normales d'une forme étirée ne s'étirent pas comme ses points.
		norms.append_array(Transform3D(at.basis.inverse().transposed(), Vector3.ZERO) * (shape[1] as PackedVector3Array))
		var paint := PackedColorArray()
		paint.resize(shape[0].size())
		paint.fill(step[3])
		colors.append_array(paint)
	return super.commit(kind)


# --- Calcul des formes ---------------------------------------------------------------

static func _shape(kind: String, spec: Array, fine: int) -> Array:
	var key := "%s%s%d" % [kind, spec, fine]
	if not _shapes.has(key):
		match kind:
			"slab":
				_shapes[key] = _round(spec[0], spec[1], maxi(1, fine - 1))
			"ball":
				_shapes[key] = _round(Vector3.ONE * 2.0, 1.0, fine)
			"fluff":
				_shapes[key] = _fluffy(spec[0], fine)
			"lathe":
				_shapes[key] = _lathe(spec[0], fine)
			"tube":
				_shapes[key] = _tube(spec[0], fine)
			"ring":
				_shapes[key] = _ring(spec[0], spec[1], spec[2], fine)
	return _shapes[key]


## Une grille de points et leurs normales, en triangles tournés vers l'extérieur.
static func _sew(rows: Array[PackedVector3Array], normals: Array[PackedVector3Array]) -> Array:
	var points := PackedVector3Array()
	var sides := PackedVector3Array()
	for r in rows.size() - 1:
		for i in rows[r].size() - 1:
			for corners: Array in [[[r, i], [r, i + 1], [r + 1, i + 1]], [[r, i], [r + 1, i + 1], [r + 1, i]]]:
				var a := rows[corners[0][0]][corners[0][1]]
				var b := rows[corners[1][0]][corners[1][1]]
				var c := rows[corners[2][0]][corners[2][1]]
				var face := (c - a).cross(b - a)
				if face.length_squared() < 1e-14:
					continue
				var out := normals[corners[0][0]][corners[0][1]] + normals[corners[1][0]][corners[1][1]] + normals[corners[2][0]][corners[2][1]]
				var order := [0, 1, 2] if face.dot(out) >= 0.0 else [0, 2, 1]
				for k: int in order:
					points.append(rows[corners[k][0]][corners[k][1]])
					sides.append(normals[corners[k][0]][corners[k][1]])
	return [points, sides]


## Boîte aux coins ronds : une sphère dont on écarte les huit quartiers.
static func _round(size: Vector3, bend: float, fine: int) -> Array:
	var core := (size / 2.0 - Vector3.ONE * bend).max(Vector3.ZERO)
	var rows: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	for half in 2:
		for k in fine + 1:
			var tall := PI / 2 * (float(k) / fine - 1.0 + half)
			var row := PackedVector3Array()
			var out := PackedVector3Array()
			for quarter in 5:
				for i in fine + 1 if quarter < 4 else 1:
					var a := PI / 2 * (quarter % 4 + float(i) / fine)
					var way := Vector3(sin(a) * cos(tall), sin(tall), cos(a) * cos(tall))
					var side: Vector3 = [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1), Vector3(-1, 0, 1)][quarter % 4]
					side.y = -1.0 if half == 0 else 1.0
					row.append(core * side + way * bend)
					out.append(way)
			rows.append(row)
			normals.append(out)
	return _sew(rows, normals)


## Boule de fourrure ou de laine : des bosses douces.
static func _fluffy(variant: float, fine: int) -> Array:
	var around := fine * 5
	var up := fine * 3
	var rows: Array[PackedVector3Array] = []
	var bump := func(way: Vector3) -> Vector3:
		return way * (0.92 + 0.07 * sin(way.x * 7.0 + variant * 3.0) * sin(way.y * 8.0 + variant) * sin(way.z * 7.0 + variant * 5.0) + 0.05 * sin(way.y * 5.0 + way.x * 4.0 + variant * 2.0))
	var normals: Array[PackedVector3Array] = []
	for r in up + 1:
		var tall := PI * (float(r) / up - 0.5)
		var row := PackedVector3Array()
		var out := PackedVector3Array()
		for i in around + 1:
			var a := TAU * (i % around) / around
			var way := Vector3(sin(a) * cos(tall), sin(tall), cos(a) * cos(tall))
			row.append(bump.call(way))
			var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized() * 0.05
			var top := way.cross(side).normalized() * 0.05
			var here: Vector3 = bump.call(way)
			var n: Vector3 = (bump.call((way + side).normalized()) - here).cross(bump.call((way + top).normalized()) - here).normalized()
			out.append(n if n.dot(way) > 0.0 else -n)
		rows.append(row)
		normals.append(out)
	return _sew(rows, normals)


static func _lathe(outline: Array, fine: int) -> Array:
	var around := 4 * fine if fine > 1 else 7
	var rows: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	var add := func(high: float, wide: float, lean: Vector2) -> void:
		var row := PackedVector3Array()
		var out := PackedVector3Array()
		for i in around + 1:
			var a := TAU * (i % around) / around
			row.append(Vector3(sin(a) * wide, high, cos(a) * wide))
			out.append(Vector3(sin(a) * lean.x, lean.y, cos(a) * lean.x))
		rows.append(row)
		normals.append(out)
	var last := outline.size() - 1
	add.call(outline[0][0], 0.0, Vector2(0, -1))
	add.call(outline[0][0], outline[0][1], Vector2(0, -1))
	for k in last + 1:
		var before: Array = outline[maxi(0, k - 1)]
		var after: Array = outline[mini(last, k + 1)]
		var along := Vector2(after[1] - before[1], after[0] - before[0])
		add.call(outline[k][0], outline[k][1], Vector2(along.y, -along.x).normalized())
	add.call(outline[last][0], outline[last][1], Vector2(0, 1))
	add.call(outline[last][0], 0.0, Vector2(0, 1))
	return _sew(rows, normals)


static func _tube(path: Array, fine: int) -> Array:
	var around := 2 * fine + 2
	var rows: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	var last := path.size() - 1
	var side := Vector3.ZERO
	for k in range(-1, last + 2):
		var here: Vector3 = path[clampi(k, 0, last)][0]
		var along := ((path[mini(last, clampi(k, 0, last) + 1)][0] as Vector3) - (path[maxi(0, clampi(k, 0, last) - 1)][0] as Vector3)).normalized()
		if side == Vector3.ZERO:
			side = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		side = (side - along * side.dot(along)).normalized()
		var up := along.cross(side)
		var wide: float = path[clampi(k, 0, last)][1]
		var tip := k < 0 or k > last
		var row := PackedVector3Array()
		var out := PackedVector3Array()
		for i in around + 1:
			var a := TAU * (i % around) / around
			var way := side * cos(a) + up * sin(a)
			# Les bouts sont bombés.
			row.append(here + (along * wide * 0.6 * (-1.0 if k < 0 else 1.0) if tip else way * wide))
			out.append(along * (-1.0 if k < 0 else 1.0) if tip else way)
		rows.append(row)
		normals.append(out)
	return _sew(rows, normals)


static func _ring(radius: float, thick: float, tall: float, fine: int) -> Array:
	var around := 6 * fine if fine > 1 else 8
	var small := 2 * fine + 2
	var rows: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	for r in small + 1:
		var b := TAU * (r % small) / small
		var row := PackedVector3Array()
		var out := PackedVector3Array()
		for i in around + 1:
			var a := TAU * (i % around) / around
			var way := Vector3(sin(a), 0, cos(a))
			row.append(way * (radius + thick * cos(b)) + Vector3.UP * thick * tall * sin(b))
			out.append((way * cos(b) + Vector3.UP * sin(b)).normalized())
		rows.append(row)
		normals.append(out)
	return _sew(rows, normals)
