class_name BlockCloud
extends Node3D
## Le ciel de nuages en blocs : de larges nappes faites de cubes, à base plate,
## éclairés bloc par bloc. Ils dérivent avec le vent, leurs contours changent
## lentement, et leur ombre glisse sur la neige.
## Les formes sont calculées d'avance par tools/clouds.gd (assets/clouds).

const BLOCK := 4.0 ## Côté d'un cube, en mètres.
const BAND := 1.0 ## Profondeur que l'érosion peut retirer, en blocs.
const REACH := 640.0 ## Au-delà, un nuage se dissout et revient de l'autre côté.
const WIND := 1.5
const MAX_SHADOWS := 14
const MESHES: Array[String] = ["cloud_0", "cloud_1", "cloud_2", "cloud_3", "cloud_4", "cloud_5"]
## Rayon approximatif de chaque forme, en blocs, pour les ombres.
const RADIUS: Array[float] = [37.0, 31.0, 23.5, 18.0, 12.0, 9.0]
## Ordre d'apparition : de gros nuages espacés, des petits autour.
const ORDER: Array[int] = [2, 4, 3, 0, 5, 3, 2, 4, 5, 3, 1, 5, 4, 2]
const ORDER_LOW: Array[int] = [2, 4, 3, 2, 5, 3, 4, 5]

const SHADER := "
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform vec3 lit : source_color;
uniform vec3 soft : source_color;
uniform vec3 deep : source_color;
uniform vec3 haze : source_color;
uniform vec3 sun_dir;
uniform float erosion = 0.0;
varying flat vec4 light;
varying flat float face;
varying vec3 world;
void vertex() {
	light = COLOR;
	// Une face sans son cube, ou collée à un autre cube, est réduite à un point.
	if (UV.x <= erosion || UV.y > erosion) VERTEX = vec3(0.0);
	face = NORMAL.y > 0.5 ? 1.0 : (NORMAL.y < -0.5 ? 0.68 : (abs(NORMAL.x) > 0.5 ? 0.9 : 0.8));
	face *= mix(0.72, 1.0, clamp(NORMAL.z * 0.5 + 0.5, 0.0, 1.0));
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 ray = world - CAMERA_POSITION_WORLD;
	float far = length(ray);
	// Dedans, les blocs trop proches s'effacent au lieu de boucher la vue.
	if (far < 7.0) discard;
	float glare = pow(max(dot(ray / far, sun_dir), 0.0), 8.0);
	float grain = light.a - 0.5;
	float direct = clamp(light.r * light.r * max(face, glare) * 1.15 * (1.0 + 0.3 * grain), 0.0, 1.0);
	float ambient = clamp((0.45 + 0.55 * light.g) * (0.35 + 0.95 * light.b + 0.3 * grain) * face, 0.0, 1.0);
	vec3 color = mix(mix(deep, soft, ambient), lit, direct) * (0.95 + 0.1 * grain);
	ALBEDO = mix(color, haze, (1.0 - exp(-far / 900.0)) * 0.75);
}
"
## Assombrit le sol sous les nuages. Calculé par sommet : presque gratuit.
const SHADOW_SHADER := "
shader_type spatial;
render_mode unshaded, blend_mix, shadows_disabled, fog_disabled, depth_draw_never;
uniform vec4 spots[14];
uniform vec3 tint : source_color;
varying float shade;
void vertex() {
	vec2 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	shade = 0.0;
	for (int i = 0; i < 14; i++) {
		if (spots[i].z <= 0.0) break;
		vec2 away = (at - spots[i].xy) * vec2(0.8, 1.15);
		away += vec2(sin(at.y * 0.09 + float(i)), cos(at.x * 0.08)) * spots[i].z * 0.12;
		shade = max(shade, spots[i].w * (1.0 - smoothstep(0.55, 1.1, length(away) / spots[i].z)));
	}
}
void fragment() {
	// Un voile, et non une multiplication : le rendu mobile la fausse.
	ALBEDO = tint;
	ALPHA = shade * 0.3;
}
"

static var _shader: Shader
static var _shadow_shader: Shader

var shafts: SunShafts ## Rayons de soleil, le jour seulement.
var _clouds: Array[Dictionary] = []
var _center := Vector3.ZERO
var _sun := Vector3.UP
var _shadow: ShaderMaterial
var _time := 0.0


## sun_dir pointe vers le soleil ou la lune ; tint donne la couleur au soleil.
static func create(parent: Node3D, center: Vector3, sun_dir: Vector3, count: int, tint: Color, haze: Color) -> BlockCloud:
	var sky := BlockCloud.new()
	sky._center = center
	sky._sun = sun_dir.normalized()
	parent.add_child(sky)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var order := ORDER_LOW if Game.low_quality else ORDER
	count = mini(count, order.size())
	for i in count:
		sky._add(i, count, order[i], tint, haze)
	sky._process(0.0)
	return sky


func _add(i: int, count: int, kind: int, tint: Color, haze: Color) -> void:
	var node := MeshInstance3D.new()
	node.mesh = load("res://assets/clouds/%s.res" % MESHES[kind])
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# La lumière est calculée pour un soleil en +Z : on tourne le nuage vers le vrai.
	node.rotation.y = atan2(_sun.x, _sun.z)
	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter("lit", tint)
	material.set_shader_parameter("soft", Color(tint.r * 0.70, tint.g * 0.79, tint.b * 0.92))
	material.set_shader_parameter("deep", Color(tint.r * 0.42, tint.g * 0.52, tint.b * 0.69))
	material.set_shader_parameter("haze", haze)
	material.set_shader_parameter("sun_dir", _sun)
	node.material_override = material
	add_child(node)
	# Répartis en spirale : jamais deux gros nuages l'un dans l'autre.
	var angle := i * 2.39996
	# Au départ, rien ne cache le soleil ni la lune.
	if absf(angle_difference(angle, atan2(_sun.z, _sun.x))) < 0.5:
		angle += 1.0
	var far := REACH * 0.92 * sqrt((i + 0.6) / count)
	var at := Vector3(cos(angle) * far, 95.0 + 40.0 * LowPoly.rand(i, 2), sin(angle) * far)
	_clouds.append({"node": node, "material": material, "at": at, "kind": kind, "phase": LowPoly.rand(i, 7) * TAU, "speed": WIND * (0.8 + 0.4 * LowPoly.rand(i, 8))})


## Projette l'ombre des nuages sur ce sol.
func shade(ground: Array[MeshInstance3D], color: Color) -> void:
	if _shadow == null:
		if _shadow_shader == null:
			_shadow_shader = Shader.new()
			_shadow_shader.code = SHADOW_SHADER
		_shadow = ShaderMaterial.new()
		_shadow.shader = _shadow_shader
		_shadow.set_shader_parameter("tint", color)
	for band in ground:
		band.material_overlay = _shadow
	_process(0.0)


func _process(dt: float) -> void:
	_time += dt
	var spots := PackedVector4Array()
	spots.resize(MAX_SHADOWS)
	for i in _clouds.size():
		var cloud := _clouds[i]
		var at: Vector3 = cloud.at
		at.x = wrapf(at.x + cloud.speed * dt, -REACH, REACH)
		cloud.at = at
		# Il fond avant de sauter d'un bord à l'autre du ciel.
		var life := smoothstep(0.0, 90.0, REACH - absf(at.x))
		var node: MeshInstance3D = cloud.node
		node.visible = life > 0.02
		node.position = _center + at
		node.scale = Vector3.ONE * BLOCK * maxf(life, 0.02)
		var breath := 0.42 + 0.4 * sin(_time * 0.045 + cloud.phase)
		(cloud.material as ShaderMaterial).set_shader_parameter("erosion", clampf(lerpf(1.0, breath, life), 0.0, 0.98))
		var fall := _center + at - _sun * ((_center.y + at.y) / maxf(_sun.y, 0.2))
		spots[i] = Vector4(fall.x, fall.z, RADIUS[cloud.kind] * BLOCK * life, 1.0)
	if _shadow:
		_shadow.set_shader_parameter("spots", spots)
	if shafts:
		shafts.update(spots)
