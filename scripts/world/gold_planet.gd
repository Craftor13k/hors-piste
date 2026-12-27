class_name GoldPlanet
extends MeshInstance3D
## La planète jaune, celle des aventures, et ses anneaux. Comme la bleue (Planet), un
## seul carré : le shader y dessine la sphère, les anneaux, leur ombre, et le contour qui
## s'allume quand on la vise.

const FAR := 920.0
const ROOM := 2.55 ## Place laissée autour d'elle, en rayons, pour ses anneaux.
const OUTER := 2.2 ## Le bord des anneaux, en rayons.
const FLAT := 0.27 ## On les voit presque par la tranche…
const TILT := 0.36 ## … et penchés.

const SHADER := "
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 light = vec3(0.5, 0.6, 0.6);
uniform float room = 2.55;
uniform float outer = 2.2;
uniform float flat_ring = 0.27;
uniform float tilt = 0.36;
uniform vec4 edge : source_color = vec4(1.0, 1.0, 1.0, 0.0);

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

void fragment() {
	vec2 at = (UV * 2.0 - 1.0) * room;
	at.y = -at.y;
	float c = cos(tilt);
	float s = sin(tilt);
	vec2 q = vec2(at.x * c + at.y * s, -at.x * s + at.y * c);
	vec3 sun = normalize(vec3(light.x * c + light.y * s, -light.x * s + light.y * c, light.z));
	float soft = fwidth(at.x) * 1.4;
	float far = length(q);

	// La boule : des bandes de nuages qui s'étirent et se tordent.
	float bulge = sqrt(max(0.0, 1.0 - far * far));
	vec3 n = vec3(q, bulge);
	float turn = atan(n.x, n.z) + TIME * 0.02;
	float wave = noise(vec2(turn * 3.0, q.y * 7.0)) * 0.6 + noise(vec2(turn * 8.0 + 4.0, q.y * 19.0)) * 0.4;
	float band = 0.5 + 0.5 * sin(q.y * 17.0 + wave * 3.4);
	vec3 body = mix(vec3(0.86, 0.47, 0.09), vec3(1.0, 0.77, 0.21), smoothstep(0.1, 0.6, band));
	body = mix(body, vec3(1.0, 0.93, 0.62), smoothstep(0.72, 0.98, band));
	vec2 storm = vec2(sin(turn * 0.5 - 0.7) * 2.4, (q.y + 0.34) * 6.0);
	body = mix(body, vec3(0.93, 0.36, 0.1), 0.75 * smoothstep(0.75, 0.35, length(storm)));
	float lit = max(dot(n, sun), 0.0);
	body *= 0.16 + 1.05 * smoothstep(-0.05, 0.9, lit);
	body += vec3(1.0, 0.72, 0.3) * pow(1.0 - bulge, 3.0) * (0.15 + 0.75 * lit);
	float inside = 1.0 - smoothstep(1.0 - soft, 1.0 + soft, far);

	// Les anneaux, à plat dans leur plan ; devant la boule en bas, derrière en haut.
	float deep = q.y / flat_ring;
	float r = length(vec2(q.x, deep));
	float thin = soft / flat_ring;
	float ring = smoothstep(1.32 - thin, 1.32 + thin, r) * (1.0 - smoothstep(outer - thin, outer + thin, r));
	float grain = noise(vec2(r * 26.0, 2.0)) * 0.6 + noise(vec2(r * 70.0, 9.0)) * 0.4;
	ring *= (0.35 + 0.65 * grain) * (1.0 - 0.85 * smoothstep(0.035, 0.015, abs(r - 1.86)));
	vec3 p = vec3(q.x, q.y, -deep * sqrt(1.0 - flat_ring * flat_ring));
	float along = dot(p, sun);
	float shade = along < 0.0 ? smoothstep(0.93, 1.03, length(p - sun * along)) : 1.0;
	vec3 dust = mix(vec3(0.78, 0.52, 0.24), vec3(1.0, 0.9, 0.66), grain) * (0.12 + 0.95 * shade);
	float front = ring * (deep < 0.0 ? 1.0 : 1.0 - inside);

	float halo = exp(-max(far - 1.0, 0.0) * 7.0) * 0.4 * (1.0 - inside);
	vec3 seen = mix(vec3(1.0, 0.7, 0.25), body, inside);
	float solid = max(inside, halo);
	seen = mix(seen, dust, front);
	solid = max(solid, front);

	// Le contour, autour de la boule et des anneaux réunis.
	float slope = length(vec2(q.x / max(r, 0.001), deep / max(r, 0.001) / flat_ring));
	float gap = min(far - 1.0, (r - outer) / max(slope, 1.0));
	float line = smoothstep(0.03, 0.045, gap) * (1.0 - smoothstep(0.085, 0.1, gap)) * edge.a;
	ALBEDO = mix(seen, edge.rgb, line);
	ALPHA = max(solid, line);
}
"

static var _shader: Shader

var toward := Vector3.FORWARD
var wide := 5.0
var _skin := ShaderMaterial.new()


## toward : où elle est dans le ciel. wide : son demi-angle, sans les anneaux, en degrés.
static func create(parent: Node3D, where: Vector3, angle: float, sun: Vector3) -> GoldPlanet:
	var dome := Scenery.Dome.new()
	parent.add_child(dome)
	var planet := GoldPlanet.new()
	planet.toward = where.normalized()
	planet.wide = angle
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * FAR * tan(deg_to_rad(angle)) * 2.0 * ROOM
	planet.mesh = quad
	planet.transform = Transform3D(Basis.looking_at(planet.toward), planet.toward * FAR)
	planet._skin.shader = _shader
	planet._skin.render_priority = Planet.PRIORITY
	var local := planet.basis.inverse() * sun.normalized()
	planet._skin.set_shader_parameter("light", Vector3(local.x, local.y, maxf(local.z, 0.25)))
	planet._skin.set_shader_parameter("room", ROOM)
	planet._skin.set_shader_parameter("outer", OUTER)
	planet._skin.set_shader_parameter("flat_ring", FLAT)
	planet._skin.set_shader_parameter("tilt", TILT)
	planet.material_override = planet._skin
	planet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.add_child(planet)
	return planet


## Un regard, parti de la caméra, touche-t-il la planète ou ses anneaux ?
func under(way: Vector3) -> bool:
	var local := basis.inverse() * way
	if local.z >= 0.0:
		return false
	var at := Vector2(local.x, local.y) / -local.z / tan(deg_to_rad(wide))
	var q := at.rotated(-TILT)
	return at.length() < 1.08 or Vector2(q.x, q.y / FLAT).length() < OUTER


func outline(much: float) -> void:
	_skin.set_shader_parameter("edge", Color(1, 1, 1, much))
