class_name Cumulus
extends Node3D
## Les nuages, dans le style d'un ciel de manga : de gros cumulus faits de boules,
## peints par aplats francs, qui dérivent avec le vent. Ce sont de vrais volumes :
## on peut en faire le tour et passer dedans, où l'on ne voit plus que de la brume.
## Leurs formes sont calculées d'avance par tools/clouds.gd (assets/clouds).

const REACH := 640.0 ## Au-delà, un nuage se dissout et revient de l'autre côté.
const WIND := 1.5
const SHAPES := 6
const SKIN := 7.0 ## La brume commence un peu avant d'entrer, en mètres.
## Ordre d'apparition : de gros nuages espacés, des petits autour.
const ORDER: Array[int] = [2, 4, 3, 0, 5, 3, 2, 4, 5, 3, 1, 5, 4, 2]
const ORDER_LOW: Array[int] = [2, 4, 3, 2, 5, 3, 4, 5]

const SHADER := "
shader_type spatial;
render_mode unshaded, depth_draw_always, shadows_disabled, fog_disabled;
uniform vec3 lit : source_color = vec3(1.0);
uniform vec3 glow : source_color = vec3(1.0);
uniform vec3 mid : source_color = vec3(0.82, 0.94, 0.99);
uniform vec3 soft : source_color = vec3(0.6, 0.85, 0.97);
uniform vec3 deep : source_color = vec3(0.4, 0.74, 0.95);
uniform vec3 haze : source_color = vec3(0.7, 0.88, 0.98);
uniform vec3 sun_dir = vec3(0.4, 0.5, 0.7);
varying vec3 world;
varying vec3 puff; // Où regarde la boule.
varying vec3 whole; // Où regarde ce côté du nuage entier.
varying vec2 place;

float cut(float edge, float value) {
	float blur = max(fwidth(value), 0.002);
	return smoothstep(edge - blur, edge + blur, value);
}

void vertex() {
	mat3 turn = mat3(MODEL_MATRIX);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	puff = turn * NORMAL;
	whole = turn * (VERTEX * vec3(1.0, 1.7, 1.3) + vec3(0.0, -18.0, 0.0));
	place = COLOR.rg;
}

void fragment() {
	vec3 ray = world - CAMERA_POSITION_WORLD;
	float far = length(ray);
	// Dedans, la peau du nuage s'ouvre devant l'œil ; la brume prend le relais.
	if (far < 5.0) discard;
	ray /= far;
	vec3 n = normalize(puff);
	float light = 0.62 * dot(n, sun_dir) + 0.42 * dot(normalize(whole), sun_dir);
	light += 0.42 * (place.r - 0.4) + 0.22 * n.y - 0.12 * (1.0 - place.g);
	// Trois tons, aux bords ronds comme les boules, jamais un dégradé.
	float a = cut(-0.30, light);
	float b = cut(0.12, light);
	float c = cut(0.46, light);
	// La couleur de l'heure ne prend que du côté du soleil, sur ce qu'il éclaire.
	float near_sun = 0.5 + 0.5 * dot(normalize(vec3(ray.x, 0.0, ray.z)), normalize(vec3(sun_dir.x, 0.0, sun_dir.z)));
	float warm = 0.3 + 0.7 * near_sun;
	vec3 top = mix(lit, glow, warm * (0.45 + 0.45 * (1.0 - cut(0.78, light))));
	vec3 color = mix(deep, soft, a);
	color = mix(color, mix(mid, glow, 0.45 * warm), b);
	color = mix(color, top, c);
	// Un reflet en croissant sur les boules les mieux exposées.
	float shine = cut(0.80, dot(n, normalize(sun_dir + vec3(0.0, 0.5, 0.0)))) * (1.0 - cut(0.93, dot(n, normalize(sun_dir + vec3(0.0, 0.8, 0.0)))));
	color = mix(color, vec3(1.0), shine * c * 0.55);
	// À contre-jour, la lumière traverse les bords minces.
	float edge = 1.0 - abs(dot(n, ray));
	float back = pow(max(dot(ray, sun_dir), 0.0), 7.0);
	color = mix(color, mix(glow, vec3(1.0), 0.45), back * cut(0.66, edge) * 0.7);
	// Dessinés comme ce qui est transparent, donc après l'encrage : pas de trait noir.
	ALPHA = smoothstep(5.0, 16.0, far);
	ALBEDO = mix(color, haze, (1.0 - exp(-far / 900.0)) * 0.6);
}
"

## Assombrit le sol sous les nuages, d'après la carte de SunShafts.
const SHADOW_SHADER := "
shader_type spatial;
render_mode unshaded, blend_mix, shadows_disabled, fog_disabled, depth_draw_never;
uniform sampler2D shade_map : filter_linear, repeat_disable;
uniform vec2 center;
uniform float span;
uniform float base;
uniform vec3 sun_dir;
uniform vec3 tint : source_color;
varying vec2 at;
void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 up = world.xz + sun_dir.xz * ((base - world.y) / sun_dir.y);
	at = (up - center) / span + 0.5;
}
void fragment() {
	// Un voile, et non une multiplication : le rendu mobile la fausse.
	ALBEDO = tint;
	ALPHA = smoothstep(0.05, 0.8, texture(shade_map, at).r) * 0.3;
}
"

static var _shader: Shader
static var _shadow_shader: Shader

var shafts: SunShafts ## Rayons de soleil, le jour seulement.
var mist: CloudMist
var _clouds: Array[Dictionary] = []
var _center := Vector3.ZERO
var _sun := Vector3.UP
var _skin := ShaderMaterial.new() ## La même pour tous : ils changent de couleur ensemble.
var _shadow: ShaderMaterial


## sun_dir pointe vers le soleil ou la lune ; tint donne la couleur au soleil.
static func create(parent: Node3D, center: Vector3, sun_dir: Vector3, count: int, tint: Color, haze: Color) -> Cumulus:
	var sky := Cumulus.new()
	sky._center = center
	parent.add_child(sky)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	sky._skin.shader = _shader
	sky._skin.render_priority = Ink.PRIORITY + 1
	var order := ORDER_LOW if Game.low_quality else ORDER
	count = mini(count, order.size())
	for i in count:
		sky._add(i, count, order[i], sun_dir)
	sky.mist = CloudMist.create(sky)
	sky.paint(night(tint, haze), sun_dir)
	sky._process(0.0)
	return sky


## Les tons d'un ciel de lune, à partir de sa couleur la plus claire.
static func night(tint: Color, haze: Color) -> Dictionary:
	return {"lit": tint, "glow": tint.lightened(0.25), "mid": tint.lerp(haze, 0.3), "soft": tint.lerp(haze, 0.6), "deep": haze.darkened(0.08), "low": haze, "top": haze.darkened(0.4), "beam": 0.0, "sun": tint}


func paint(now: Dictionary, sun_dir: Vector3) -> void:
	_sun = sun_dir.normalized()
	for key: String in ["lit", "glow", "mid", "soft", "deep"]:
		_skin.set_shader_parameter(key, now[key])
	_skin.set_shader_parameter("haze", (now.low as Color).lerp(now.mid, 0.4))
	_skin.set_shader_parameter("sun_dir", _sun)
	mist.paint(now)
	if shafts:
		shafts.aim(_sun, now, _clouds)
	if _shadow:
		_shadow.set_shader_parameter("sun_dir", _sun)


func _add(i: int, count: int, kind: int, sun_dir: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = load("res://assets/clouds/cumulus_%d.res" % kind)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = _skin
	node.rotation.y = LowPoly.rand(i, 5) * TAU
	add_child(node)
	# Répartis en spirale : jamais deux gros nuages l'un dans l'autre.
	var angle := i * 2.39996
	# Au départ, rien ne cache le soleil ni la lune.
	if absf(angle_difference(angle, atan2(sun_dir.z, sun_dir.x))) < 0.5:
		angle += 1.0
	var far := REACH * 0.92 * sqrt((i + 0.6) / count)
	var at := Vector3(cos(angle) * far, 95.0 + 45.0 * LowPoly.rand(i, 2), sin(angle) * far)
	_clouds.append({"node": node, "at": at, "wide": float(node.mesh.get_meta("wide")), "puffs": node.mesh.get_meta("puffs"), "speed": WIND * (0.8 + 0.4 * LowPoly.rand(i, 8)), "phase": LowPoly.rand(i, 7) * TAU})


## Projette l'ombre des nuages sur ce sol. Il faut des rayons : ils tiennent la carte.
func shade(ground: Array[MeshInstance3D], color: Color) -> void:
	if _shadow_shader == null:
		_shadow_shader = Shader.new()
		_shadow_shader.code = SHADOW_SHADER
	_shadow = ShaderMaterial.new()
	_shadow.shader = _shadow_shader
	_shadow.set_shader_parameter("tint", color)
	_shadow.set_shader_parameter("sun_dir", _sun)
	shafts.fit(_shadow)
	for band in ground:
		band.material_overlay = _shadow


## Pose un nuage à un endroit précis, où il reste à peu près.
func lay(i: int, at: Vector3) -> void:
	_clouds[i].at = at
	_clouds[i].speed = 0.0
	_process(0.0)


## Épaisseur du nuage à cet endroit : 0 dehors, 1 quand on y est plongé.
func inside(at: Vector3) -> float:
	var depth := 0.0
	for cloud in _clouds:
		var node: MeshInstance3D = cloud.node
		if not node.visible or node.position.distance_squared_to(at) > pow(cloud.wide * 1.6, 2.0):
			continue
		var local := node.transform.affine_inverse() * at
		if local.y < -SKIN * 2.0:
			continue
		for puff: Vector4 in cloud.puffs:
			depth = maxf(depth, smoothstep(-SKIN, SKIN, puff.w - local.distance_to(Vector3(puff.x, puff.y, puff.z))))
	return depth


func _process(dt: float) -> void:
	for cloud in _clouds:
		var at: Vector3 = cloud.at
		at.x = wrapf(at.x + cloud.speed * dt, -REACH, REACH)
		cloud.at = at
		cloud.phase += dt * 0.05
		# Il fond avant de sauter d'un bord à l'autre du ciel, et respire doucement.
		var life := smoothstep(0.0, 90.0, REACH - absf(at.x))
		var node: MeshInstance3D = cloud.node
		node.visible = life > 0.02
		node.position = _center + at
		node.scale = Vector3(1.0 + 0.04 * sin(cloud.phase), 1.0 + 0.07 * sin(cloud.phase * 1.7 + 1.0), 1.0) * maxf(life, 0.02)
	if shafts:
		shafts.update(_clouds)
	var view := get_viewport().get_camera_3d() if is_inside_tree() else null
	if view:
		mist.show_depth(inside(view.global_position))
