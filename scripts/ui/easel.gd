class_name Easel
extends RefCounted
## La peinture sur le skin : un rond bien net, qui recouvre tout ce qu'il touche de la même
## couleur, sans transparence. La matière (LowPoly) garde par-dessus les mailles, les plis
## et les yeux du skin. On y pose aussi des fleurs (Bouquet), sur la peau ou les habits.
##
## Tout se passe sur le corps au repos : une image de Paints.SIDE pixels, et pour chaque
## triangle la place de ses pixels sur le corps.

const SIDE := Paints.SIDE
const CELL := 0.08 ## Mètres : le quadrillage où ranger les triangles.
const BEHIND := 0.1 ## L'autre côté du bras ne se peint pas à travers lui.

var image := Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
var texture := ImageTexture.create_from_image(image)
var color := Color("d3122b")
var radius := 0.045 ## Mètres, sur le personnage.
var erasing := false
var down := false
var blooms: Array[Array] = [] ## Ses fleurs, voir Bouquet.

var _tip := Vector3.ZERO
var _pixels := PackedByteArray()
var _corners := PackedVector3Array()
var _spots := PackedVector2Array()
var _sides := PackedVector3Array() ## La normale de chaque triangle.
var _cells: Dictionary[Vector3i, PackedInt32Array] = {}
var _dots: Dictionary[int, Array] = {} ## Triangle -> [ses pixels, leur place sur le corps].
var _solid := TriangleMesh.new()
var _dirty := false
var _past: Array[Array] = [] ## [pixels, fleurs] d'avant chaque geste.


## meshes : la peau du personnage ; way : du modèle au personnage.
func _init(meshes: Array[Mesh], way: Transform3D) -> void:
	_pixels.resize(SIDE * SIDE * 4)
	for mesh in meshes:
		for i in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(i)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var spots: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			for v: int in arrays[Mesh.ARRAY_INDEX]:
				_corners.append(way * verts[v])
				_spots.append(spots[v])
	_solid.create_from_faces(_corners)
	for t in _corners.size() / 3:
		var a := _corners[t * 3]
		var b := _corners[t * 3 + 1]
		var c := _corners[t * 3 + 2]
		_sides.append((c - a).cross(b - a).normalized())
		var low := (a.min(b).min(c) / CELL).floor()
		var high := (a.max(b).max(c) / CELL).floor()
		for x in range(int(low.x), int(high.x) + 1):
			for y in range(int(low.y), int(high.y) + 1):
				for z in range(int(low.z), int(high.z) + 1):
					var cell := Vector3i(x, y, z)
					if not _cells.has(cell):
						_cells[cell] = PackedInt32Array()
					_cells[cell].append(t)


## Reprend une peinture déjà faite.
func resume(picture: Image) -> void:
	if picture:
		_pixels = picture.get_data()
		_dirty = true
		refresh()


## Où ce rayon touche le personnage : {position, normal} ou rien.
func hit(from: Vector3, way: Vector3) -> Dictionary:
	var skin := _solid.intersect_ray(from, way.normalized())
	if not skin.is_empty():
		skin.normal = _sides[skin.face_index]
	return skin


## Avant un geste, pour pouvoir l'annuler.
func remember() -> void:
	_past.append([_pixels.duplicate(), blooms.duplicate(true)])
	if _past.size() > 12:
		_past.pop_front()


## Pose le pinceau là.
func touch(at: Vector3, out: Vector3) -> void:
	remember()
	_tip = at
	down = true
	_dab(at, at, out)


## La main est là : tout ce qu'elle a survolé est peint, sans trou.
func drag(at: Vector3, out: Vector3) -> void:
	if not down or at.is_equal_approx(_tip):
		return
	if at.distance_to(_tip) > 0.3: # La souris a sauté d'une jambe à l'autre.
		_tip = at
	_dab(_tip, at, out)
	_tip = at


func lift() -> void:
	down = false


func refresh() -> void:
	if _dirty:
		_dirty = false
		image.set_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, _pixels)
		texture.update(image)


func undo() -> void:
	if not _past.is_empty():
		var before: Array = _past.pop_back()
		_pixels = before[0]
		blooms = before[1]
		_dirty = true


func can_undo() -> bool:
	return not _past.is_empty()


func wipe() -> void:
	remember()
	_pixels.fill(0)
	blooms.clear()
	_dirty = true


## Les triangles autour d'un point.
func _near(at: Vector3, far: float) -> Dictionary[int, bool]:
	var all: Dictionary[int, bool] = {}
	var low := ((at - Vector3.ONE * far) / CELL).floor()
	var high := ((at + Vector3.ONE * far) / CELL).floor()
	for x in range(int(low.x), int(high.x) + 1):
		for y in range(int(low.y), int(high.y) + 1):
			for z in range(int(low.z), int(high.z) + 1):
				for t in _cells.get(Vector3i(x, y, z), PackedInt32Array()):
					all[t] = true
	return all


## Les pixels d'un triangle, calculés à la première caresse. Il déborde un peu, pour ne
## pas laisser de liseré entre deux morceaux de l'image.
func _dots_of(t: int) -> Array:
	if _dots.has(t):
		return _dots[t]
	var a := _spots[t * 3] * SIDE
	var b := _spots[t * 3 + 1] * SIDE
	var c := _spots[t * 3 + 2] * SIDE
	var which := PackedInt32Array()
	var where := PackedVector3Array()
	var area := (b - a).cross(c - a)
	if absf(area) > 0.02:
		var low := a.min(b).min(c) - Vector2.ONE
		var high := a.max(b).max(c) + Vector2.ONE
		var give := minf(0.9, 1.1 * maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / absf(area))
		for y in range(maxi(0, int(low.y)), mini(SIDE - 1, int(high.y)) + 1):
			for x in range(maxi(0, int(low.x)), mini(SIDE - 1, int(high.x)) + 1):
				var p := Vector2(x + 0.5, y + 0.5)
				var u := (b - p).cross(c - p) / area
				var v := (c - p).cross(a - p) / area
				var w := 1.0 - u - v
				if u > -give and v > -give and w > -give:
					which.append(y * SIDE + x)
					where.append(_corners[t * 3] * u + _corners[t * 3 + 1] * v + _corners[t * 3 + 2] * w)
	_dots[t] = [which, where]
	return _dots[t]


## Peint d'un point à un autre, d'un bord à l'autre du rond.
func _dab(from: Vector3, to: Vector3, normal: Vector3) -> void:
	var long := from.distance_to(to)
	var paint := PackedByteArray([color.r8, color.g8, color.b8, 0 if erasing else 255])
	for t in _near((from + to) / 2.0, radius + long / 2.0):
		if _sides[t].dot(normal) < BEHIND:
			continue
		var dots := _dots_of(t)
		var which: PackedInt32Array = dots[0]
		var where: PackedVector3Array = dots[1]
		for i in which.size():
			if Geometry3D.get_closest_point_to_segment(where[i], from, to).distance_squared_to(where[i]) > radius * radius:
				continue
			for part in 4:
				_pixels[which[i] * 4 + part] = paint[part]
	_dirty = true
