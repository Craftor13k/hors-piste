class_name Blood
extends MultiMeshInstance3D
## Du sang liquide : des gouttes et des traînées qui se fondent en une seule nappe
## lisse, au bord bombé, où se reflète ce qui l'entoure.
##
## Chaque tache est une plaque transparente. Son shader connaît les taches voisines
## (texture field) et dessine leur forme commune : on ne voit ni plaque, ni
## raccord. Le reflet suit un rayon dans l'image déjà dessinée ; ce que l'écran ne
## montre pas, il l'emprunte au ciel.

const MOST := 220
const POOLS := 8 ## Flaques que toutes les taches connaissent.
const MARGIN := 0.16 ## Autour d'une tache, la place de se fondre dans les autres.

const SHADER := "
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;

const int MOST = 220;
const int POOLS = 8;
const int NEAR = 4; // Taches voisines regardées de chaque côté.
const float BLEND = 0.035; // Rayon des raccords.
const float SOAK = 0.05; // Le sol boit un peu de sang autour.

uniform sampler2D field : filter_nearest, repeat_disable; // Bouts et rayons des taches.
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform int pools[8];
uniform int steps = 22;
uniform vec3 thin : source_color = vec3(0.56, 0.008, 0.016);
uniform vec3 deep : source_color = vec3(0.27, 0.003, 0.008);
uniform vec3 sky_top = vec3(0.2, 0.4, 0.8);
uniform vec3 sky_low = vec3(0.7, 0.8, 0.9);
//DAYLIGHT

varying vec3 world;
varying flat int me;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	me = INSTANCE_ID;
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Distance au bord d'une tache, négative dedans.
float gap(int i, float swell) {
	vec4 a = texelFetch(field, ivec2(i, 0), 0);
	vec4 b = texelFetch(field, ivec2(i, 1), 0);
	vec3 line = b.xyz - a.xyz;
	float along = clamp(dot(world - a.xyz, line) / max(dot(line, line), 0.000001), 0.0, 1.0);
	return length(world - a.xyz - line * along) - mix(a.w, b.w, along) * swell;
}

// L'inverse de la distance ; zéro pour le ciel.
float near(vec2 at, mat4 back) {
	float raw = textureLod(depth_map, at, 0.0).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return (back * vec4(vec3(at, raw) * 2.0 - 1.0, 1.0)).w;
#else
	return (back * vec4(at * 2.0 - 1.0, raw, 1.0)).w;
#endif
}

vec2 spot(vec3 at, mat4 lens) {
	vec4 clip = lens * vec4(at, 1.0);
	return clip.xy / clip.w * 0.5 + 0.5;
}

void fragment() {
	float swell = 1.0 + 0.55 * (noise(world.xz * 2.3) - 0.5) + 0.22 * (noise(world.xz * 7.0) - 0.5);
	float own = gap(me, swell);
	float sum = exp(-own / BLEND);
	bool mine = true;
	for (int i = 0; i < POOLS; i++) {
		if (pools[i] >= 0 && pools[i] != me) {
			float other = gap(pools[i], swell);
			sum += exp(-other / BLEND);
			mine = mine && (own < other + (me < pools[i] ? 0.002 : 0.0005));
		}
	}
	for (int j = -NEAR; j <= NEAR; j++) {
		int i = (me + j + MOST) % MOST;
		bool seen = i == me;
		for (int k = 0; k < POOLS; k++) {
			seen = seen || pools[k] == i;
		}
		if (!seen) {
			float other = gap(i, swell);
			sum += exp(-other / BLEND);
			mine = mine && (own < other + (me < i ? 0.002 : 0.0005));
		}
	}
	float d = -BLEND * log(sum + 1e-30);

	// Le bord est bombé, comme celui d'une goutte ; au milieu, un miroir.
	vec3 flat_up = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	flat_up *= sign(dot(flat_up, VIEW));
	vec3 across = dFdx(VERTEX);
	vec3 down = dFdy(VERTEX);
	vec3 r1 = cross(down, flat_up);
	vec3 r2 = cross(flat_up, across);
	float area = dot(across, r1);
	vec3 slope = (r1 * dFdx(d) + r2 * dFdy(d)) / (abs(area) > 1e-12 ? area : 1e-12);
	slope /= max(1.0, length(slope));
	float blur = clamp(fwidth(d), 0.0005, 0.05);
	// Chaque point n'est dessiné que par la tache la plus proche.
	if (!mine || d > SOAK) {
		discard;
	}
	float under = max(-d, 0.0);
	float round_edge = exp(-under / 0.014);
	vec3 normal = normalize(flat_up + slope * round_edge * 0.95);
	// La surface ondule à peine : le reflet se tord, comme sur un liquide.
	vec2 sway = vec2(noise(world.xz * 5.0), noise(world.zx * 5.0 + 40.0)) - 0.5;
	normal = normalize(normal + (VIEW_MATRIX * vec4(sway.x, 0.0, sway.y, 0.0)).xyz * 0.07);

	vec3 look = normalize(VERTEX);
	vec3 ray = reflect(look, normal);
	float rise = (INV_VIEW_MATRIX * vec4(ray, 0.0)).y;
	vec3 mirror = mix(sky_low, sky_top, smoothstep(0.0, 0.55, rise));
	vec3 at = VERTEX + flat_up * 0.012;
	float stride = 0.05;
	vec2 last = SCREEN_UV;
	bool inside = true;
	bool hit = false;
	for (int i = 0; i < steps; i++) {
		at += ray * stride;
		if (at.z > -0.05) {
			inside = false;
			break;
		}
		vec2 uv = spot(at, PROJECTION_MATRIX);
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			inside = false;
			break;
		}
		last = uv;
		float behind = -at.z - 1.0 / max(near(uv, INV_PROJECTION_MATRIX), 0.00001);
		if (behind > 0.0 && behind < stride * 1.6 + 0.08) {
			// Trouvé : on revient au plus près de la surface.
			float back = stride;
			for (int k = 0; k < 5; k++) {
				back *= 0.5;
				vec3 test = at - ray * back;
				if (-test.z - 1.0 / max(near(spot(test, PROJECTION_MATRIX), INV_PROJECTION_MATRIX), 0.00001) > 0.0) {
					at = test;
				}
			}
			last = spot(at, PROJECTION_MATRIX);
			hit = true;
			break;
		}
		stride *= 1.33;
	}
	if (hit || (inside && near(last, INV_PROJECTION_MATRIX) < 0.0006)) {
		vec2 rim = smoothstep(vec2(0.0), vec2(0.09), last) * smoothstep(vec2(0.0), vec2(0.09), 1.0 - last);
		mirror = mix(mirror, textureLod(screen, last, 0.0).rgb, rim.x * rim.y);
	}

	float graze = pow(1.0 - clamp(dot(normal, -look), 0.0, 1.0), 3.0);
	float shine = 0.34 + 0.6 * graze;
	// Vu de haut, le reflet traverse le sang et rougit : sous le ciel, il virerait au bleu.
	float pale = dot(mirror, vec3(0.3, 0.5, 0.2));
	mirror = mix(vec3(1.15, 0.13, 0.13) * pale * pale * 1.3, mix(vec3(pale), mirror, 0.6) * vec3(1.15, 0.60, 0.52), graze);
	vec3 clear = max(daylight(normal, VIEW_MATRIX), vec3(0.34));
	vec3 body = mix(thin, deep, 1.0 - exp(-under / 0.045)) * clear;
	vec3 toward = normalize((VIEW_MATRIX * vec4(sun_way, 0.0)).xyz);
	vec3 glint = sun_light * 4.0 * pow(max(dot(ray, toward), 0.0), 600.0);
	float wet = 1.0 - smoothstep(-blur, blur, d);
	ALBEDO = mix(thin * clear, body * (1.0 - shine) + mirror * shine + glint, wet);
	ALPHA = max(wet, 0.5 * pow(clamp(1.0 - d / SOAK, 0.0, 1.0), 2.0));
}
"

static var _shader: Shader

var count := 0 ## Taches posées depuis le début ; les plus anciennes sont reprises.
var _field := Image.create(MOST, 2, false, Image.FORMAT_RGBAF)
var _texture: ImageTexture
var _pools: Array[int] = []
var _skin := ShaderMaterial.new()


func _init() -> void:
	if _shader == null:
		_shader = Daylight.shader(SHADER)
	# Une place vide est loin de tout.
	_field.fill(Color(0, -90000, 0, 0))
	_texture = ImageTexture.create_from_image(_field)
	_skin.shader = _shader
	_skin.set_shader_parameter("field", _texture)
	_skin.set_shader_parameter("steps", 10 if Game.low_quality else 22)
	_skin.set_shader_parameter("sky_top", Daylight.dome[0])
	_skin.set_shader_parameter("sky_low", Daylight.dome[1])
	Daylight.fit(_skin)
	var plate := QuadMesh.new()
	plate.size = Vector2.ONE * 2.0
	plate.orientation = PlaneMesh.FACE_Y
	plate.material = _skin
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = plate
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-600, -400, -2000), Vector3(1200, 800, 4000))
	_tell_pools()


func size() -> int:
	return mini(count, MOST)


## Une traînée d'un point à l'autre ; ses bouts ont chacun leur rayon.
func smear(from: Vector3, to: Vector3, normal: Vector3, wide_from: float, wide_to: float) -> void:
	_lay(_next(), from, to, normal, wide_from, wide_to)


## Une flaque ronde, encore minuscule. Renvoie son numéro, pour grow().
func pool(at: Vector3, normal: Vector3) -> int:
	var index := _next()
	_pools.append(index)
	if _pools.size() > POOLS:
		_pools.pop_front()
	_tell_pools()
	_lay(index, at, at, normal, 0.001, 0.001)
	return index


func grow(index: int, at: Vector3, normal: Vector3, radius: float) -> void:
	_lay(index, at, at, normal, radius, radius)


func _next() -> int:
	var index := count % MOST
	count += 1
	multimesh.visible_instance_count = size()
	if index in _pools: # Sa place est reprise.
		_pools.erase(index)
		_tell_pools()
	return index


func _tell_pools() -> void:
	var list := PackedInt32Array()
	list.resize(POOLS)
	list.fill(-1)
	for i in _pools.size():
		list[i] = _pools[i]
	_skin.set_shader_parameter("pools", list)


## La plaque où se dessine une tache : elle la déborde, le shader fait ondoyer le
## rayon de 40 % au plus.
static func plate(from: Vector3, to: Vector3, normal: Vector3, wide: float) -> Transform3D:
	var along := to - from
	var side := normal.cross(along).normalized()
	if side.length() < 0.5:
		side = normal.cross(Vector3.FORWARD).normalized()
	var room := wide * 1.4 + MARGIN
	var half := Vector3(room, 1, along.length() / 2.0 + room)
	return Transform3D(Basis(side, normal, side.cross(normal)).scaled_local(half), (from + to) / 2.0)


func _lay(index: int, from: Vector3, to: Vector3, normal: Vector3, wide_from: float, wide_to: float) -> void:
	# Chaque tache est un cheveu plus haute : pas de scintillement.
	var lift := normal * (0.02 + (index % 60) * 0.0002)
	from += lift
	to += lift
	multimesh.set_instance_transform(index, plate(from, to, normal, maxf(wide_from, wide_to)))
	_field.set_pixel(index, 0, Color(from.x, from.y, from.z, wide_from))
	_field.set_pixel(index, 1, Color(to.x, to.y, to.z, wide_to))
	_texture.update(_field)
