class_name Boom
extends Node3D
## Le mur du son, quand on fait un dash : un cône de vapeur autour de celui qui file, des
## traits de vent le long de sa trajectoire, et deux anneaux qui s'ouvrent derrière lui.
## Il se défait tout seul. Sans bruit.

const TIME := 0.62
const LONG := 4.6 ## Mètres : la longueur du cône.
const CODE := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float age = 0.0; // De 0 à 1.
uniform float ring = 0.0; // 1 : un anneau ; 0 : le cône ; -1 : les traits.

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }

void fragment() {
	float gone = 1.0 - age;
	float a;
	if (ring > 0.5) {
		a = smoothstep(0.0, 0.5, UV.y) * smoothstep(1.0, 0.6, UV.y) * gone * gone * 0.85;
	} else if (ring < -0.5) {
		a = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.5, UV.y) * (1.0 - abs(UV.x * 2.0 - 1.0)) * gone * 1.1;
	} else {
		// Des filets de vapeur qui remontent le cône, plus serrés vers la pointe.
		float lane = UV.x * 34.0;
		float n = floor(lane);
		float thread = 1.0 - abs(fract(lane) * 2.0 - 1.0);
		float run = fract(UV.y * 1.3 - TIME * (5.0 + 4.0 * hash(n)) + hash(n + 7.0));
		a = (0.16 + thread * step(0.35, hash(n + 3.0)) * smoothstep(0.0, 0.5, run)) * smoothstep(0.0, 0.12, UV.y) * smoothstep(1.0, 0.35, UV.y) * gone * 0.75;
	}
	ALBEDO = mix(vec3(0.72, 0.86, 1.0), vec3(1.0), a);
	ALPHA = clamp(a, 0.0, 1.0);
}"""

static var _shader: Shader
static var _cone: ArrayMesh
static var _ring: ArrayMesh
static var _threads: ArrayMesh

var _who: Node3D
var _age := 0.0
var _coats: Array[ShaderMaterial] = []
var _shell: MeshInstance3D
var _rings: Array[MeshInstance3D] = []


## who : celui qui file dans la direction way ; le cône le suit tant qu'il fonce.
static func create(parent: Node, who: Node3D, way: Vector3) -> Boom:
	var one := Boom.new()
	one._who = who
	parent.add_child(one)
	one.global_transform = Transform3D(Basis.looking_at(way), who.global_position + Vector3.UP * 0.95)
	return one


func _ready() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
		# Le profil d'un nez d'avion, évasé vers l'arrière ; la pointe est devant.
		var nose: Array[Vector2] = []
		for i in 7:
			var t := i / 6.0
			nose.append(Vector2(0.12 + 2.3 * pow(t, 0.72), -1.5 + LONG * t))
		_cone = _lathe(nose)
		_ring = _lathe([Vector2(0.82, 0.0), Vector2(1.0, 0.1), Vector2(1.18, 0.0)])
		_threads = _streaks()
	_shell = _part(_cone, 0.0)
	_part(_threads, -1.0)
	for i in 2:
		_rings.append(_part(_ring, 1.0))
		_rings[i].visible = i == 0


func _part(mesh: ArrayMesh, kind: float) -> MeshInstance3D:
	var coat := ShaderMaterial.new()
	coat.shader = _shader
	coat.set_shader_parameter("ring", kind)
	_coats.append(coat)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = coat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


## Un profil (rayon, z) tourné autour de l'axe de la course.
static func _lathe(profile: Array[Vector2]) -> ArrayMesh:
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 28:
		for k in profile.size() - 1:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var a := TAU * (i + corner.x) / 28.0
				var spot := profile[k + corner.y]
				made.set_uv(Vector2((i + corner.x) / 28.0, float(k + corner.y) / (profile.size() - 1)))
				made.add_vertex(Vector3(cos(a) * spot.x, sin(a) * spot.x, spot.y))
	return made.commit()


## De longs traits fins, autour du chemin parcouru.
static func _streaks() -> ArrayMesh:
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 22:
		var a := TAU * LowPoly.rand(i, 1.0)
		var out := Vector3(cos(a), sin(a), 0)
		var at := out * lerpf(0.7, 2.3, LowPoly.rand(i, 2.0))
		var side := out.cross(Vector3.BACK) * 0.022
		var from := -lerpf(0.5, 8.0, LowPoly.rand(i, 3.0))
		var to := from - lerpf(3.0, 6.0, LowPoly.rand(i, 4.0))
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			made.set_uv(Vector2(corner))
			made.add_vertex(at + side * (corner.x * 2.0 - 1.0) + Vector3(0, 0, from if corner.y == 0 else to))
	return made.commit()


func _process(dt: float) -> void:
	_age += dt
	if _age >= TIME:
		queue_free()
		return
	var part := _age / TIME
	for coat in _coats:
		coat.set_shader_parameter("age", part)
	if is_instance_valid(_who):
		var at := to_local(_who.global_position + Vector3.UP * 0.95)
		if _age < Dash.DASH_TIME + 0.03:
			_shell.position = at
		if not _rings[1].visible and _age > Dash.DASH_TIME * 0.6:
			_rings[1].visible = true
			_rings[1].position = at
	_shell.scale = Vector3(1.0 + part * 0.7, 1.0 + part * 0.7, 1.0)
	_rings[0].scale = Vector3.ONE * lerpf(0.5, 4.2, sqrt(part))
	_rings[1].scale = Vector3.ONE * lerpf(0.4, 3.0, sqrt(maxf(0.0, part - 0.23)))
