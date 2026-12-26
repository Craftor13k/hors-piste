class_name Aura
extends RefCounted
## Le contour épais de ce que tient un gravity gun, de la couleur de son rayon.
##
## Chaque pièce reçoit une copie gonflée, dont on ne voit que l'intérieur. Elle est
## repoussée derrière l'objet : le trait en fait donc le tour, sans le traverser.

const CODE := """shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled, skip_vertex_transform;
uniform vec3 tint : source_color;
uniform float deep = 0.4; // Épaisseur de l'objet.

void vertex() {
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 out_way = normalize(mat3(MODELVIEW_MATRIX) * NORMAL + vec3(0.0, 0.0, 0.00001));
	float far = length(at);
	// Aussi large à l'écran de près que de loin.
	at += out_way * clamp(far * 0.020, 0.05, 0.6);
	VERTEX = at * (1.0 + deep / max(far, 0.5));
	NORMAL = out_way;
}

void fragment() {
	ALBEDO = tint;
}"""

static var _shader: Shader
static var _smooth: Dictionary[Mesh, ArrayMesh] = {}

var target: Node3D
var _skin := ShaderMaterial.new()
var _shells: Array[MeshInstance3D] = []


static func around(what: Node3D, color: Color) -> Aura:
	var aura := Aura.new()
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	aura.target = what
	aura._skin.shader = _shader
	aura.paint(color)
	var size := 0.4
	for piece: MeshInstance3D in what.find_children("*", "MeshInstance3D", true, false):
		if not _solid(piece):
			continue
		size = maxf(size, piece.mesh.get_aabb().size.length() * 0.5)
		var shell := MeshInstance3D.new()
		shell.mesh = _swollen(piece.mesh)
		shell.material_override = aura._skin
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.extra_cull_margin = 1.0
		piece.add_child(shell)
		aura._shells.append(shell)
	aura._skin.set_shader_parameter("deep", minf(size, 2.5))
	return aura


func paint(color: Color) -> void:
	_skin.set_shader_parameter("tint", color)


func drop() -> void:
	for shell: Variant in _shells:
		if is_instance_valid(shell):
			shell.queue_free()
	_shells.clear()


func pieces() -> int:
	return _shells.size()


## Ni les lueurs, ni les contours déjà posés.
static func _solid(piece: MeshInstance3D) -> bool:
	if piece.mesh == null or piece.mesh is QuadMesh or piece.mesh.get_surface_count() == 0:
		return false
	var skin := piece.material_override if piece.material_override else piece.mesh.surface_get_material(0)
	if skin is ShaderMaterial and (skin as ShaderMaterial).shader:
		return not (skin as ShaderMaterial).shader.code.contains("cull_front") and not (skin as ShaderMaterial).shader.code.contains("ALPHA")
	if skin is BaseMaterial3D:
		return skin.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and skin.cull_mode != BaseMaterial3D.CULL_FRONT
	return true


## Le même volume, aux normales adoucies : gonflées selon leurs facettes, les
## arêtes s'ouvriraient.
static func _swollen(mesh: Mesh) -> ArrayMesh:
	if _smooth.has(mesh):
		return _smooth[mesh]
	var spots: Dictionary[Vector3i, int] = {}
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var order := PackedInt32Array()
	for corner in mesh.get_faces():
		var key := Vector3i((corner * 2000.0).round())
		if not spots.has(key):
			spots[key] = points.size()
			points.append(corner)
			normals.append(Vector3.ZERO)
		order.append(spots[key])
	for i in range(0, order.size(), 3):
		var a := points[order[i]]
		var b := points[order[i + 1]]
		var c := points[order[i + 2]]
		var flat := (c - a).cross(b - a)
		if flat.length_squared() < 1e-14:
			continue
		flat = flat.normalized()
		# Pesée par l'angle : la diagonale d'une face carrée ne compte pas double.
		for turn: Array in [[i, a, b, c], [i + 1, b, c, a], [i + 2, c, a, b]]:
			normals[order[turn[0]]] += flat * ((turn[2] - turn[1]) as Vector3).angle_to(turn[3] - turn[1])
	for i in normals.size():
		normals[i] = normals[i].normalized() if normals[i].length() > 0.0001 else Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = order
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _smooth.size() > 80: # Les personnages changent de tenue : on ne garde pas tout.
		_smooth.clear()
	_smooth[mesh] = made
	return made
