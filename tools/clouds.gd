extends SceneTree
## Fabrique les cumulus de assets/clouds. À relancer si on change leur forme :
##   godot --headless --path . --script res://tools/clouds.gd
##
## Chaque nuage est un tas de boules : quelques grosses, d'autres accrochées dessus,
## puis des petites, à base presque plate. Seule leur surface commune est gardée, et
## leurs boules (centre et rayon) sont notées à côté : le jeu s'en sert pour savoir
## qui est dedans et par où passe la lumière.
## Couleur d'un sommet : rouge = hauteur dans le nuage, vert = creux (0) ou bosse (1).

## Rayon et hauteur visés, en mètres, puis graine.
const SHAPES: Array[Vector3] = [Vector3(150, 96, 3), Vector3(122, 84, 8), Vector3(96, 58, 21), Vector3(72, 50, 34), Vector3(50, 30, 55), Vector3(36, 21, 89)]
const FLAT := 0.16 ## Ce qu'il reste de la hauteur sous la base.

var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	for i in SHAPES.size():
		var path := "res://assets/clouds/cumulus_%d.res" % i
		var mesh := _bake(SHAPES[i])
		var error := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
		print("%s : %d triangles, %d boules, %d Ko%s" % [path, mesh.surface_get_array_index_len(0) / 3, mesh.get_meta("puffs").size(), FileAccess.get_file_as_bytes(path).size() / 1024, "" if error == OK else " ERREUR"])
	quit()


## Les boules : x, y, z, rayon.
func _pile(shape: Vector3) -> Array[Vector4]:
	_rng.seed = int(shape.z)
	var out: Array[Vector4] = []
	var wide := shape.x
	var high := shape.y
	out.append(Vector4(0, high * 0.42, 0, high * 0.58))
	for i in 7:
		var a := i * 2.4 + _rng.randf() * 0.8
		var far := wide * _rng.randf_range(0.3, 0.72)
		var r := lerpf(high * 0.46, high * 0.24, far / wide) * _rng.randf_range(0.85, 1.15)
		out.append(Vector4(cos(a) * far, r * 0.45, sin(a) * far * 0.72, r))
	var core := out.size()
	for i in 21:
		out.append(_bud(out[i % core], 0.42, 0.62))
	for i in 26:
		out.append(_bud(out[core + i % 21], 0.4, 0.6))
	return out


## Une boule plus petite, accrochée sur le dessus ou le flanc d'une autre.
func _bud(on: Vector4, least: float, most: float) -> Vector4:
	var a := _rng.randf() * TAU
	var up := _rng.randf_range(0.0, 0.92)
	var way := Vector3(cos(a) * sqrt(1.0 - up * up), up, sin(a) * sqrt(1.0 - up * up))
	var r := on.w * _rng.randf_range(least, most)
	var at := Vector3(on.x, on.y, on.z) + way * on.w * 0.86
	return Vector4(at.x, maxf(at.y, r * 0.2), at.z, r)


func _bake(shape: Vector3) -> ArrayMesh:
	var puffs := _pile(shape)
	var top := 0.0
	for p in puffs:
		top = maxf(top, p.y + p.w)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	for one in puffs.size():
		var p := puffs[one]
		var middle := Vector3(p.x, p.y, p.z)
		var sphere := SphereMesh.new()
		sphere.radius = p.w
		sphere.height = p.w * 2.0
		sphere.radial_segments = clampi(int(p.w * 1.1), 16, 36)
		sphere.rings = sphere.radial_segments / 2
		var arrays := sphere.get_mesh_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var facing: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var start := verts.size()
		var hidden := PackedByteArray()
		for k in points.size():
			var at := middle + points[k]
			var normal := facing[k]
			var free := 99.0
			for j in puffs.size():
				if j != one:
					free = minf(free, (at.distance_to(Vector3(puffs[j].x, puffs[j].y, puffs[j].z)) - puffs[j].w) / p.w)
			hidden.append(1 if free < -0.12 else 0)
			if at.y < 0.0:
				at.y *= FLAT
				normal = (normal + Vector3.DOWN * 0.6).normalized()
			verts.append(at)
			norms.append(normal)
			colors.append(Color(clampf(at.y / top, 0.0, 1.0), clampf(free * 1.6, 0.0, 1.0), fposmod(one * 0.618, 1.0)))
		for k in range(0, order.size(), 3):
			if hidden[order[k]] + hidden[order[k + 1]] + hidden[order[k + 2]] < 3:
				for n in 3:
					index.append(start + order[k + n])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = verts
	data[Mesh.ARRAY_NORMAL] = norms
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	mesh.set_meta("puffs", puffs)
	mesh.set_meta("wide", shape.x)
	return mesh
