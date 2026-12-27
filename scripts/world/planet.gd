class_name Planet
extends MeshInstance3D
## La planète bleue du ciel. Elle est si près qu'elle frôle notre air : une calotte
## de plasma s'allume sous elle, et ses flammes remontent le long de ses flancs.
##
## Un seul carré : le shader y dessine une vraie sphère, qui tourne sur son axe. Son
## motif d'acier damassé vient de assets/planete.png (tools/planet.gd).

const FAR := 930.0 ## Derrière la lune et les sommets, devant le vide.
const ROOM := 1.55 ## Place laissée autour d'elle, en rayons, pour l'air et le feu.
const PRIORITY := -125 ## Avant l'encrage (Ink) et tout ce qui est transparent.
## Elle est dessinée une seconde fois, à moitié, par-dessus tous les nuages : ils ne
## peuvent donc jamais la cacher à plus de 50 %.
const THROUGH := 0.5
const OVER := Ink.PRIORITY + 2 ## Juste après les cumulus.

const SHADER := "
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D steel : filter_linear_mipmap, repeat_enable;
uniform vec3 light = vec3(0.5, 0.6, 0.6); // Vers le soleil ou la lune, face à nous.
uniform vec3 haze : source_color; // L'air de l'horizon, qui la voile par le bas.
uniform float room = 1.55;
uniform float veil = 0.5;
uniform float day = 0.0;
//AFTER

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
	float far = length(at);
	float soft = fwidth(far);
	vec3 sun = normalize(light);

	// La boule d'acier.
	float bulge = sqrt(max(0.0, 1.0 - far * far));
	vec3 n = vec3(at, bulge);
	float lean = 0.42;
	vec3 p = vec3(n.x * cos(lean) + n.y * sin(lean), -n.x * sin(lean) + n.y * cos(lean), n.z);
	float turn = atan(p.x, p.z) / 6.2831853 + TIME * 0.0022;
	vec2 spot = vec2(turn, 0.5 - asin(clamp(p.y, -1.0, 1.0)) / 3.1415927);
	// Au bord, le motif se tasse : on y prend une image plus floue.
	float grain = textureLod(steel, spot, 0.4 + 3.0 * pow(1.0 - bulge, 2.0)).r;
	vec3 body = mix(vec3(0.008, 0.035, 0.22), vec3(0.05, 0.24, 0.86), smoothstep(0.12, 0.70, grain));
	body = mix(body, vec3(0.34, 0.62, 1.0), smoothstep(0.72, 1.0, grain));
	float lit = max(dot(n, sun), 0.0);
	// Le métal brille davantage sur ses lignes claires.
	float gloss = pow(max(dot(n, normalize(sun + vec3(0.0, 0.0, 1.0))), 0.0), 26.0) * (0.25 + 0.9 * grain);
	body = body * (0.34 + 0.95 * lit) + vec3(0.55, 0.78, 1.0) * gloss * 0.4;

	// Son air : un liseré clair au bord, qui déborde en halo.
	float rim = pow(1.0 - bulge, 2.6);
	body += vec3(0.16, 0.52, 1.0) * rim * (0.55 + 0.6 * lit);
	float inside = 1.0 - smoothstep(1.0 - soft, 1.0 + soft, far);
	float halo = exp(-max(far - 1.0, 0.0) * 9.0) * 0.55 * (1.0 - inside);

	// Elle entre dans notre air par le bas, vers la gauche.
	vec2 fall = normalize(vec2(-0.32, -1.0));
	float ahead = dot(at / max(far, 0.001), fall);
	float around = atan(dot(at, vec2(-fall.y, fall.x)), dot(at, fall));
	float flow = TIME * 0.35;
	float wisps = noise(vec2(around * 7.0, far * 5.0 - flow * (0.6 + abs(around)))) * 0.65 + noise(vec2(around * 21.0, far * 13.0 - flow * 2.6)) * 0.35;
	// L'onde de choc, serrée devant, s'écarte et s'effiloche sur les flancs.
	float open = 0.018 + 0.16 * abs(around) * abs(around) * 0.28;
	float shell = exp(-abs(far - 1.015 - open) / (0.034 + 0.06 * abs(around)));
	float cap = smoothstep(-0.25, 0.85, ahead);
	float fire = shell * cap * (0.7 + 0.9 * wisps);
	float tail = exp(-max(far - 1.0, 0.0) * 5.5) * smoothstep(-0.75, 0.5, ahead) * smoothstep(0.42, 0.78, wisps) * (1.0 - inside);
	float skin = inside * smoothstep(0.62, 1.0, far) * cap * (0.45 + 0.65 * wisps);
	vec3 hot = mix(vec3(0.18, 0.55, 1.0), vec3(1.0, 0.93, 0.86), clamp(fire * 1.1, 0.0, 1.0));
	hot = mix(hot, vec3(1.0, 0.45, 0.16), 0.8 * smoothstep(0.35, 0.8, wisps) * smoothstep(0.35, 0.95, ahead));

	// La brume de l'horizon est entre elle et nous.
	float low = smoothstep(0.75, -1.0, at.y);
	float mist = veil * (0.35 + 0.65 * low);
	body = mix(body, haze, inside * mist);
	float flame = clamp(fire + tail * 0.8 + skin * 0.75, 0.0, 1.0);
	vec3 seen = mix(mix(vec3(0.22, 0.56, 1.0), body, inside), hot, flame);
	float solid = max(inside, max(halo * (1.0 - 0.5 * day), flame * (1.0 - 0.45 * mist)));
	// Rien ne coupe net au bord du carré.
	ALBEDO = seen;
	ALPHA = solid * (1.0 - smoothstep(room * 0.82, room, far));
	//LAST
}
"

## Les cumulus écrivent leur profondeur : le test habituel la cacherait derrière eux.
## On lit celle du décor, copiée avant eux : montagnes et maisons passent devant.
const AFTER := "
uniform float through = 0.5;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
"
const LAST := "
	float raw = texture(depth_map, SCREEN_UV).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	float near = (INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, raw) * 2.0 - 1.0, 1.0)).w;
#else
	float near = (INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0)).w;
#endif
	ALPHA *= through * step(near, 0.00112);
"

static var _shader: Shader
static var _ghost: Shader

var _over: MeshInstance3D ## Son double, par-dessus les nuages.


## toward : où elle est dans le ciel. wide : son demi-angle, en degrés. sun : vers
## ce qui l'éclaire. haze : couleur de l'horizon ; veil : ce qu'il en cache, de 0 à 1.
static func create(parent: Node3D, toward: Vector3, wide: float, sun: Vector3, haze: Color, veil: float) -> Planet:
	var dome := Scenery.Dome.new()
	parent.add_child(dome)
	var planet := Planet.new()
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
		_ghost = Shader.new()
		_ghost.code = SHADER.replace("//AFTER", AFTER).replace("//LAST", LAST).replace("depth_draw_never", "depth_draw_never, depth_test_disabled")
	toward = toward.normalized()
	var size := FAR * tan(deg_to_rad(wide)) * 2.0 * ROOM
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	planet.mesh = quad
	planet.transform = Transform3D(Basis.looking_at(toward), toward * FAR)
	var skin := ShaderMaterial.new()
	skin.shader = _shader
	skin.render_priority = PRIORITY
	skin.set_shader_parameter("steel", load("res://assets/planete.png"))
	# La lumière, dans le repère du carré. Trop derrière elle, on ne verrait qu'une ombre.
	var local := planet.basis.inverse() * sun.normalized()
	skin.set_shader_parameter("light", Vector3(local.x, local.y, maxf(local.z, 0.35)))
	skin.set_shader_parameter("haze", haze)
	skin.set_shader_parameter("room", ROOM)
	skin.set_shader_parameter("veil", veil)
	planet.material_override = skin
	var over := skin.duplicate() as ShaderMaterial
	over.shader = _ghost
	over.render_priority = OVER
	over.set_shader_parameter("through", THROUGH)
	planet._over = MeshInstance3D.new()
	planet._over.mesh = quad
	planet._over.material_override = over
	planet._over.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet.add_child(planet._over)
	planet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet.add_to_group("planets")
	dome.add_child(planet)
	return planet


## La lumière tourne avec l'heure, et l'air de l'horizon change de couleur.
func light_from(sun: Vector3, haze: Color) -> void:
	var local := basis.inverse() * sun.normalized()
	for skin: ShaderMaterial in [material_override, _over.material_override]:
		skin.set_shader_parameter("light", Vector3(local.x, local.y, maxf(local.z, 0.35)))
		skin.set_shader_parameter("haze", haze)


## En plein jour, le ciel clair noie son halo.
func day(much := 1.0) -> void:
	for skin: ShaderMaterial in [material_override, _over.material_override]:
		skin.set_shader_parameter("day", much)
