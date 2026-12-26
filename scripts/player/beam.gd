class_name Beam
extends Node3D
## Rayon du gravity gun : un trait de lumière un peu courbe, un second plus clair
## enroulé autour sans le toucher, et un éclat qui les parcourt sans arrêt.

## Les traits sont pleins, pour garder leur couleur même devant la neige au
## soleil ; seules leurs lueurs sont transparentes.
const CODE := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 start;
uniform vec3 bend;
uniform vec3 finish;
uniform vec3 tint : source_color;
uniform float thick = 0.02;
uniform float coil = 0.0; // Rayon de la spirale, 0 pour le trait du milieu.
uniform float turns = 10.0;
varying float way;

void vertex() {
	float t = UV.y;
	vec3 a = mix(start, bend, t);
	vec3 b = mix(bend, finish, t);
	float far = distance(start, finish);
	vec3 along = normalize(b - a + vec3(0.0, 0.0001, 0.0));
	vec3 side = normalize(cross(along, abs(along.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(side, along);
	// La spirale s'ouvre en quittant la main, et se referme sur l'objet.
	float open = coil * (0.3 + 0.7 * smoothstep(0.0, 0.4, t)) * smoothstep(0.0, 0.04, t) * smoothstep(1.0, 0.96, t);
	float angle = t * turns * 6.2832 - TIME * 7.0;
	vec3 away = cos(angle) * side + sin(angle) * up;
	vec3 turning = cos(angle) * up - sin(angle) * side;
	vec3 path = normalize(along * far + turning * open * turns * 6.2832);
	vec3 across = normalize(cross(path, away));
	float around = UV.x * 6.2832;
	vec3 shell = cos(around) * away + sin(around) * across;
	VERTEX = mix(a, b, t) + away * open + shell * thick * mix(0.35, 1.0, smoothstep(0.0, 0.35, t));
	NORMAL = shell;
	way = t * far;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), VIEW));
	// Un éclat file de l'arme vers l'objet, l'un derrière l'autre.
	float shine = pow(0.5 + 0.5 * cos(way * 1.9 - TIME * 15.0), 9.0);
	LOOK
}"""
const SOLID := "ALBEDO = mix(mix(tint, vec3(1.0), 0.3 * pow(facing, 4.0)), vec3(1.0), 0.8 * shine) * (1.05 + 1.3 * shine);"
const SOFT := "ALBEDO = mix(tint, vec3(1.0), 0.45 * shine); ALPHA = pow(facing, 2.6) * (0.34 + 0.4 * shine);"

static var _shaders: Array[Shader] = [] ## Le trait, puis sa lueur.
static var _tubes: Dictionary[int, ArrayMesh] = {}
static var _spark: StandardMaterial3D

var _strands: Array[MeshInstance3D] = [] ## Lueur, trait, lueur de la spirale, spirale.
var _light: OmniLight3D
var _flares: Array[MeshInstance3D] = [] ## À l'arme puis à l'objet : lueur, cœur blanc.
var _color := -1


func _init() -> void:
	top_level = true
	if _shaders.is_empty():
		for look: String in [SOLID, SOFT]:
			_shaders.append(Shader.new())
			_shaders[-1].code = CODE.replace("LOOK", look)
	# Nombre d'anneaux, épaisseur, part de la spirale, lueur.
	for spec: Array in [[24, 0.13, 0.0, 1], [24, 0.026, 0.0, 0], [160, 0.05, 1.0, 1], [160, 0.0125, 1.0, 0]]:
		var strand := MeshInstance3D.new()
		strand.mesh = _tube(spec[0] / 2 if Game.low_quality else spec[0])
		strand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strand.custom_aabb = AABB(Vector3.ONE * -3000.0, Vector3.ONE * 6000.0)
		var skin := ShaderMaterial.new()
		skin.shader = _shaders[spec[3]]
		skin.set_shader_parameter("thick", spec[1])
		strand.material_override = skin
		strand.set_meta("coil", spec[2])
		add_child(strand)
		_strands.append(strand)
	for size: float in [0.34, 0.12, 1.1, 0.42]:
		var flare := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size
		flare.mesh = quad
		flare.material_override = _flare_skin().duplicate()
		flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(flare)
		_flares.append(flare)
	if not Game.low_quality:
		_light = OmniLight3D.new()
		_light.light_energy = 1.8
		_light.omni_range = 5.0
		add_child(_light)


static func _flare_skin() -> StandardMaterial3D:
	if _spark == null:
		_spark = Fx._puff_material().duplicate()
		_spark.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_spark.vertex_color_use_as_albedo = false
		_spark.disable_fog = true
	return _spark


## Un tube dont seules les coordonnées comptent : UV.y le long, UV.x autour. Sa
## forme est calculée par la carte graphique.
static func _tube(steps: int) -> ArrayMesh:
	if _tubes.has(steps):
		return _tubes[steps]
	const SIDES := 6
	var points := PackedVector3Array()
	var spots := PackedVector2Array()
	var order := PackedInt32Array()
	for i in steps + 1:
		for k in SIDES + 1:
			points.append(Vector3(k, i, 0))
			spots.append(Vector2(float(k) / SIDES, float(i) / steps))
			if i < steps and k < SIDES:
				var at := i * (SIDES + 1) + k
				order.append_array([at, at + 1, at + SIDES + 1, at + 1, at + SIDES + 2, at + SIDES + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = points
	arrays[Mesh.ARRAY_TEX_UV] = spots
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_tubes[steps] = mesh
	return mesh


## color : 0 bleu et bleu clair, 1 orange et jaune.
func paint(color: int) -> void:
	if color == _color:
		return
	_color = color
	for i in _strands.size():
		(_strands[i].material_override as ShaderMaterial).set_shader_parameter("tint", GravityGun.COLORS[color] if i < 2 else GravityGun.PALE[color])
	for i in _flares.size():
		(_flares[i].material_override as StandardMaterial3D).albedo_color = GravityGun.COLORS[color] if i % 2 == 0 else Color(1.6, 1.6, 1.6)
	if _light:
		_light.light_color = GravityGun.COLORS[color]


## De la main à l'objet ; ahead est la direction visée, d'où le rayon se courbe.
func stretch(from: Vector3, ahead: Vector3, to: Vector3) -> void:
	var far := from.distance_to(to)
	for strand in _strands:
		var skin := strand.material_override as ShaderMaterial
		skin.set_shader_parameter("start", from)
		skin.set_shader_parameter("bend", from + ahead * far * 0.5)
		skin.set_shader_parameter("finish", to)
		skin.set_shader_parameter("coil", strand.get_meta("coil") * (0.085 + minf(far, 30.0) * 0.006))
		skin.set_shader_parameter("turns", clampf(far * 1.1, 2.5, 8.0 if Game.low_quality else 16.0))
	for i in 4:
		_flares[i].global_position = from if i < 2 else to
	if _light:
		_light.global_position = to


## Le rayon vient de prendre quelque chose : l'éclat s'agrandit.
func grip(on: bool) -> void:
	var beat := 1.0 + 0.15 * sin(Time.get_ticks_msec() * 0.012)
	for i in [2, 3]:
		_flares[i].scale = Vector3.ONE * beat * (1.0 if on else 0.4)
	if _light:
		_light.light_energy = beat * (1.8 if on else 0.7)
