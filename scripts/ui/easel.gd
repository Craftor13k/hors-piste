class_name Easel
extends RefCounted
## La peinture sur le skin, avec un vrai pinceau : ses poils traînent derrière la main, il
## s'écrase quand on appuie, se vide, laisse des traces de poils quand il est presque sec,
## se mélange à la peinture encore fraîche, et trop de peinture coule.
##
## Tout se passe sur la peau au repos : une image de Paints.SIDE pixels, et pour chaque
## triangle la place de ses pixels sur le corps.

const SIDE := Paints.SIDE
const CELL := 0.08 ## Mètres : le quadrillage où ranger les triangles.
const HAIRS := 48 ## Traces de poils, d'un bord à l'autre du pinceau.
const FULL := 1.0 ## Charge d'un pinceau plein…
const REACH := 2.6 ## … qui peint environ tant de mètres.
const DRY := 14.0 ## Secondes pour que la peinture sèche.
const FLOOD := 1.5 ## Épaisseur au-delà de laquelle elle coule.
const DRIPS := 10
const LAG := 16.0 ## Vitesse à laquelle les poils rejoignent la main.

var image := Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
var texture := ImageTexture.create_from_image(image)
var color := Color("d3122b")
var radius := 0.045 ## Mètres, sur le personnage.
var erasing := false
var juice := 0.0 ## Ce qui reste sur le pinceau.
var tip := Vector3.ZERO ## Le bout des poils, sur la peau.
var normal := Vector3.UP
var bend := Vector3.ZERO ## De combien les poils traînent.
var press := 0.0 ## De 0, effleuré, à 1, écrasé.
var down := false

var _pixels := PackedByteArray()
var _wet := PackedFloat32Array() ## Épaisseur de peinture fraîche…
var _when := PackedFloat32Array() ## … à cet instant.
var _corners := PackedVector3Array()
var _spots := PackedVector2Array()
var _sides := PackedVector3Array() ## La normale de chaque triangle.
var _cells: Dictionary[Vector3i, PackedInt32Array] = {}
var _dots: Dictionary[int, Array] = {} ## Triangle -> [ses pixels, leur place sur le corps].
var _solid := TriangleMesh.new()
var _brush := Color.WHITE ## La couleur du pinceau, salie par ce qu'il traverse.
var _hairs := PackedFloat32Array()
var _time := 0.0
var _drops: Array[Dictionary] = []
var _dirty := false
var _past: Array[PackedByteArray] = []


## meshes : la peau du personnage ; way : du modèle au personnage.
func _init(meshes: Array[Mesh], way: Transform3D) -> void:
	_pixels.resize(SIDE * SIDE * 4)
	_wet.resize(SIDE * SIDE)
	_when.resize(SIDE * SIDE)
	_hairs.resize(HAIRS)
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


## Trempe le pinceau et le pose là.
func touch(at: Vector3, out: Vector3) -> void:
	_past.append(_pixels.duplicate())
	if _past.size() > 12:
		_past.pop_front()
	juice = FULL
	tip = at
	normal = out
	bend = Vector3.ZERO
	press = 0.25
	down = true
	_brush = color
	for i in HAIRS: # Des poils plus ou moins chargés.
		_hairs[i] = randf_range(0.35, 1.0)
	_dab(tip, tip)


## La main est là : les poils suivent, avec du retard.
func drag(at: Vector3, out: Vector3, dt: float) -> void:
	if not down:
		return
	normal = normal.slerp(out, minf(1.0, 12.0 * dt)).normalized() if normal.dot(out) > -0.9 else out
	var from := tip
	if at.distance_to(tip) > 0.3: # La souris a sauté d'une jambe à l'autre.
		tip = at
		from = at
	else:
		tip = tip.lerp(at, 1.0 - exp(-LAG * dt))
	bend = bend.lerp((at - tip).limit_length(radius * 1.2), minf(1.0, 18.0 * dt))
	var speed := from.distance_to(tip) / maxf(dt, 0.001)
	# Immobile, la main s'appuie ; rapide, elle effleure.
	press = lerpf(press, clampf(1.0 - speed * 0.55, 0.3, 1.0), minf(1.0, 7.0 * dt))
	var stops := clampi(ceili(from.distance_to(tip) / (radius * 0.4)), 1, 6)
	for i in stops:
		_dab(from.lerp(tip, float(i) / stops), from.lerp(tip, float(i + 1) / stops))


func lift() -> void:
	down = false
	bend = Vector3.ZERO


## Le temps passe : la peinture sèche, et coule là où il y en a trop.
func settle(dt: float) -> void:
	_time += dt
	for drop in _drops.duplicate():
		var fall: Vector3 = (Vector3.DOWN - drop.out * Vector3.DOWN.dot(drop.out))
		if drop.left <= 0.0 or fall.length() < 0.25:
			_drops.erase(drop)
			continue
		drop.at += fall * drop.speed * dt
		var skin := hit(drop.at + drop.out * 0.03, -drop.out)
		if skin.is_empty() or drop.at.distance_to(skin.position) > 0.05:
			_drops.erase(drop)
			continue
		drop.at = skin.position
		drop.out = skin.normal
		drop.left -= dt * drop.speed * 9.0
		drop.speed = lerpf(drop.speed, 0.015, dt * 0.8)
		_blot(drop.at, drop.out, 0.0055 + 0.0035 * clampf(drop.left, 0.0, 1.0), drop.color)
	refresh()


func refresh() -> void:
	if _dirty:
		_dirty = false
		image.set_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, _pixels)
		texture.update(image)


func undo() -> void:
	if not _past.is_empty():
		_pixels = _past.pop_back()
		_wet.fill(0.0)
		_drops.clear()
		_dirty = true


func can_undo() -> bool:
	return not _past.is_empty()


func wipe() -> void:
	_past.append(_pixels.duplicate())
	_pixels.fill(0)
	_wet.fill(0.0)
	_drops.clear()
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


## Un petit bout de coup de pinceau, d'un point à un autre.
func _dab(from: Vector3, to: Vector3) -> void:
	var wide := radius * (0.55 + 0.45 * press)
	var way := to - from
	var long := way.length()
	var along := way / long if long > 0.0001 else Vector3.ZERO
	var across := along.cross(normal).normalized() if long > 0.0001 else normal.cross(Vector3.RIGHT if absf(normal.x) < 0.8 else Vector3.UP).normalized()
	# Presque vide, seuls les poils les mieux chargés marquent encore.
	var thirst := 1.0 - clampf(juice / FULL * 1.6, 0.0, 1.0)
	var strength := (0.35 + 0.65 * press) * (0.85 if erasing else 0.8)
	var picked := Vector3.ZERO
	var touched := 0.0
	var flooded := -1.0
	var pool := Vector3.ZERO
	for t in _near((from + to) / 2.0, wide + long / 2.0):
		var out := _sides[t]
		if out.dot(normal) < 0.1: # L'autre côté du bras ne se peint pas à travers lui.
			continue
		var dots := _dots_of(t)
		var which: PackedInt32Array = dots[0]
		var where: PackedVector3Array = dots[1]
		for i in which.size():
			var at := where[i] - from
			var on := clampf(at.dot(along), 0.0, long)
			var gap := at - along * on
			var far := gap.length() / wide
			if far >= 1.0:
				continue
			var hair := _hairs[clampi(int((at.dot(across) / wide * 0.5 + 0.5) * HAIRS), 0, HAIRS - 1)]
			var mark := smoothstep(thirst - 0.12, thirst + 0.18, hair) * (0.75 + 0.25 * hair)
			var much := strength * mark * (1.0 - smoothstep(0.55, 1.0, far))
			if much < 0.01:
				continue
			var pixel := which[i]
			var spot := pixel * 4
			var alpha := _pixels[spot + 3] / 255.0
			if erasing:
				_pixels[spot + 3] = int(255.0 * alpha * (1.0 - much))
				continue
			var fresh := _wet[pixel] * exp((_when[pixel] - _time) / DRY)
			var old := Vector3(_pixels[spot], _pixels[spot + 1], _pixels[spot + 2]) / 255.0
			# Sur de la peinture fraîche, les couleurs se mélangent.
			var soft := clampf(fresh, 0.0, 1.0) * alpha
			var cover := much * (1.0 - 0.45 * soft)
			var next := alpha + (1.0 - alpha) * much
			var paint := Vector3(_brush.r, _brush.g, _brush.b)
			var made := old.lerp(paint, clampf(cover / maxf(next, 0.01), 0.0, 1.0)) if alpha > 0.004 else paint
			if soft > 0.05:
				picked += old * soft
				touched += soft
			_pixels[spot] = int(made.x * 255.0 + 0.5)
			_pixels[spot + 1] = int(made.y * 255.0 + 0.5)
			_pixels[spot + 2] = int(made.z * 255.0 + 0.5)
			_pixels[spot + 3] = int(next * 255.0 + 0.5)
			var thick := minf(2.2, fresh + much * 0.11)
			_wet[pixel] = thick
			_when[pixel] = _time
			if thick > FLOOD and thick > flooded:
				flooded = thick
				pool = where[i]
	_dirty = true
	if erasing:
		return
	if touched > 0.0:
		var other := picked / touched
		_brush = _brush.lerp(Color(other.x, other.y, other.z), minf(0.12, 0.02 + long * 0.9))
	juice = maxf(0.0, juice - (long + 0.0006) / REACH * (0.6 + 0.4 * press))
	if flooded > 0.0 and _drops.size() < DRIPS and randf() < 0.12:
		_drops.append({"at": pool, "out": normal, "left": randf_range(0.5, 1.3), "speed": randf_range(0.05, 0.11), "color": _brush})


## Une goutte qui descend.
func _blot(at: Vector3, out: Vector3, wide: float, paint: Color) -> void:
	for t in _near(at, wide):
		if _sides[t].dot(out) < 0.1:
			continue
		var dots := _dots_of(t)
		var which: PackedInt32Array = dots[0]
		var where: PackedVector3Array = dots[1]
		for i in which.size():
			var much := 1.0 - smoothstep(0.5, 1.0, where[i].distance_to(at) / wide)
			if much < 0.05:
				continue
			var spot := which[i] * 4
			var alpha := _pixels[spot + 3] / 255.0
			_pixels[spot] = int(lerpf(_pixels[spot], paint.r * 255.0, much))
			_pixels[spot + 1] = int(lerpf(_pixels[spot + 1], paint.g * 255.0, much))
			_pixels[spot + 2] = int(lerpf(_pixels[spot + 2], paint.b * 255.0, much))
			_pixels[spot + 3] = int((alpha + (1.0 - alpha) * much) * 255.0)
	_dirty = true
