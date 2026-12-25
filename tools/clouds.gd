extends SceneTree
## Fabrique les nuages en blocs de assets/clouds. À relancer si on change leur forme :
##   godot --headless --path . --script res://tools/clouds.gd
## Avec -- --only=2, un seul nuage : on peut en lancer plusieurs en parallèle.
##
## Chaque nuage est un champ de « profondeur » calculé sur une grille de cubes :
## des bosses arrondies à base plate, gonflées par un bruit cellulaire. Un cube
## existe si sa profondeur dépasse l'érosion, que le jeu fait varier doucement :
## les contours gagnent et perdent des blocs. On garde donc toutes les faces qui
## peuvent apparaître, avec l'intervalle d'érosion où chacune est visible (UV).
## La lumière est calculée ici, une fois pour toutes, pour un soleil à 34°.

## Sans dépendance aux scripts du jeu : ils ont besoin des singletons, absents ici.
const BAND := 1.0 ## Doit rester égal à BlockCloud.BAND.
const SUN := Vector3(0, 0.5592, 0.829) ## Vers le soleil : +Z, à 34° de hauteur.
const DIRS: Array[Vector3i] = [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]

## Rayon et hauteur du dôme principal, en blocs, puis graine.
const SHAPES: Array[Vector3] = [Vector3(29, 11, 3), Vector3(24, 9, 8), Vector3(18, 8, 21), Vector3(14, 6, 34), Vector3(9, 4.5, 55), Vector3(7, 3.5, 89)]

var _size := Vector3i.ZERO
var _depth := PackedFloat32Array()


func _initialize() -> void:
	var only := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = int(arg.trim_prefix("--only="))
	for i in SHAPES.size():
		if only >= 0 and i != only:
			continue
		var start := Time.get_ticks_msec()
		var mesh := _bake(SHAPES[i])
		var path := "res://assets/clouds/cloud_%d.res" % i
		var error := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
		print("%s : %d faces, %d Ko, %d ms%s" % [path, mesh.surface_get_array_len(0) / 4, FileAccess.get_file_as_bytes(path).size() / 1024, Time.get_ticks_msec() - start, "" if error == OK else " ERREUR"])
	quit()


static func _rand(a: float, b: float, c: float) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453, 1.0)


func _at(x: int, y: int, z: int) -> float:
	if x < 0 or y < 0 or z < 0 or x >= _size.x or y >= _size.y or z >= _size.z:
		return -99.0
	return _depth[(y * _size.z + z) * _size.x + x]


## Les bosses : une grande, d'autres accrochées autour, de plus en plus basses.
func _lobes(shape: Vector3) -> Array[PackedFloat32Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(shape.z)
	var center := Vector2(_size.x, _size.z) * 0.5
	var out: Array[PackedFloat32Array] = [PackedFloat32Array([center.x, center.y, shape.x, shape.y])]
	var turn := rng.randf() * TAU
	for i in 6:
		var angle := turn + i * 2.4
		var radius := shape.x * rng.randf_range(0.34, 0.66)
		# Étiré d'est en ouest, comme poussé par le vent.
		var place := center + Vector2(cos(angle) * 1.45, sin(angle)) * shape.x * rng.randf_range(0.6, 0.95)
		out.append(PackedFloat32Array([place.x, place.y, radius, shape.y * rng.randf_range(0.3, 0.72)]))
	return out


func _bake(shape: Vector3) -> ArrayMesh:
	_size = Vector3i(int(shape.x * 4.8) + 6, int(shape.y * 1.35) + 6, int(shape.x * 3.7) + 6)
	_depth.resize(_size.x * _size.y * _size.z)
	var puffs := FastNoiseLite.new()
	puffs.noise_type = FastNoiseLite.TYPE_CELLULAR
	puffs.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	puffs.seed = int(shape.z)
	puffs.frequency = 0.085 if shape.x > 11 else 0.13
	puffs.fractal_type = FastNoiseLite.FRACTAL_FBM
	puffs.fractal_octaves = 3
	puffs.fractal_gain = 0.45
	var lobes := _lobes(shape)
	# Des nuages étalés : les bosses restent plus petites que leur épaisseur.
	var swell := clampf(minf(shape.x * 0.42, shape.y * 0.5), 2.2, 7.5)
	for y in _size.y:
		for z in _size.z:
			for x in _size.x:
				var best := -99.0
				for lobe in lobes:
					var r := lobe[2]
					var h := lobe[3]
					var away := Vector2(x + 0.5 - lobe[0], z + 0.5 - lobe[1]).length_squared() / (r * r)
					if away > 3.0:
						continue
					var up := (y - 1.0) / h
					best = maxf(best, (1.0 - sqrt(away + up * up)) * minf(r, h))
				if best > -swell * 1.3:
					# Le bruit vaut environ -1 au cœur d'une cellule : il y gonfle le nuage.
					var puff := -puffs.get_noise_3d(x, y * 1.1, z) * 1.9 - 0.62
					best = minf(best + puff * swell, (y - 1.0) * 1.6 + 1.5 + puff * 2.2)
				_depth[(y * _size.z + z) * _size.x + x] = best
	return _mesh()


## Part de lumière qui arrive en partant de `from` dans une direction.
func _reach(from: Vector3, dir: Vector3, fade: float) -> float:
	var thick := 0.0
	var step := 1.25
	var far := 1.4
	for i in 8:
		var p := from + dir * (far + step * 0.5)
		thick += clampf(_at(int(p.x), int(p.y), int(p.z)) - BAND * 0.5, 0.0, 6.0) / 6.0 * step
		far += step
		step *= 1.35
	return exp(-thick * fade)


func _openness(x: int, y: int, z: int) -> float:
	var free := 0
	for dir in DIRS:
		for far: int in [2, 5]:
			free += int(_at(x + dir.x * far, y + dir.y * far, z + dir.z * far) < BAND * 0.5)
	return free / 12.0


func _mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var colors := PackedColorArray()
	var spans := PackedVector2Array()
	var index := PackedInt32Array()
	var origin := Vector3(_size.x * 0.5, 1.0, _size.z * 0.5)
	for y in _size.y:
		for z in _size.z:
			for x in _size.x:
				var here := _at(x, y, z)
				if here <= 0.0:
					continue
				var light := Color(-1, 0, 0)
				for dir in DIRS:
					var next := _at(x + dir.x, y + dir.y, z + dir.z)
					# Visible si le cube existe (ici > érosion) et pas son voisin.
					if maxf(next, 0.0) >= minf(here, BAND):
						continue
					if light.r < 0.0:
						var middle := Vector3(x, y, z) + Vector3.ONE * 0.5
						var grain := _rand(x / 3, y / 3, z / 3) * 0.6 + _rand(x, y, z) * 0.4
						light = Color(_reach(middle, SUN, 0.62), _reach(middle, Vector3.UP, 0.2), _openness(x, y, z), grain)
					var n := Vector3(dir)
					var u := Vector3(n.y, n.z, n.x) * 0.5
					var v := n.cross(u)
					var at := Vector3(x, y, z) + Vector3.ONE * 0.5 - origin + n * 0.5
					var first := verts.size()
					for corner: Vector3 in [-u - v, u - v, u + v, -u + v]:
						verts.append(at + corner)
						norms.append(n)
						colors.append(light)
						spans.append(Vector2(clampf(here / BAND, 0, 1), clampf(next / BAND, 0, 1)))
					for k: int in [0, 2, 1, 0, 3, 2]:
						index.append(first + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = spans
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	return mesh
