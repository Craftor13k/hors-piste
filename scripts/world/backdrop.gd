class_name Backdrop
extends MeshInstance3D
## Le fond du ciel, peint : des nuages en couches qui s'étagent au-dessus de
## l'horizon, du bleu du ciel au presque blanc, et de fines traînées plus haut.
## Une demi-sphère qui suit l'œil : on ne les atteint jamais.

const FAR := 900.0 ## Devant la planète, derrière les sommets.
const PRIORITY := -124 ## Après la planète, avant l'encrage (Ink).

const SHADER := "
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 high : source_color; // La couche du fond.
uniform vec3 low : source_color; // Celle de devant.
uniform vec3 glow : source_color;
uniform vec3 white : source_color;
uniform vec3 sun_dir = vec3(0.4, 0.5, 0.7);
uniform float tall = 1.0;
varying vec3 way;
const float TURN = 6.2831853;
void vertex() {
	way = VERTEX;
}
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
// Dessous de zéro : dans une couche faite de ronds posés côte à côte.
float heap(vec2 at, float count, float seed) {
	float cell = TURN / count;
	float x = at.x / cell;
	float best = at.y;
	for (int k = -1; k <= 1; k++) {
		float id = mod(floor(x) + float(k), count);
		float one = hash(vec2(id, seed));
		float two = hash(vec2(seed, id + 3.0));
		vec2 middle = vec2((floor(x) + float(k) + 0.25 + 0.5 * one) * cell, cell * (0.05 + 0.75 * two * two));
		best = min(best, length(at - middle) - cell * (0.55 + 0.35 * two));
	}
	return best;
}
void fragment() {
	vec3 d = normalize(way);
	float up = asin(clamp(d.y, -1.0, 1.0));
	float around = atan(d.x, d.z) + 3.1415927;
	float blur = length(fwidth(d)) * 0.7;
	float toward = 0.5 + 0.5 * dot(normalize(d.xz + vec2(0.0001)), normalize(sun_dir.xz));
	float warm = toward * toward * toward;
	vec3 color = high;
	float solid = 0.0;
	if (up < 0.4 * tall + 0.25) {
		for (int i = 0; i < 5; i++) {
			float f = float(i) / 4.0;
			float count = floor(mix(30.0, 52.0, fract(f * 2.7)));
			float slide = around + TIME * 0.0006 * (1.0 + f * 2.0) + f * 1.7;
			// De grandes vagues : une couche monte ici et s'efface là.
			float wave = 0.07 * sin(slide * 3.0 + f * 9.0) + 0.04 * sin(slide * 7.0 + f * 4.0);
			float line = tall * (mix(0.27, 0.03, f) + wave * (1.0 - 0.6 * f));
			float shape = heap(vec2(mod(slide, TURN), up - line), count, 3.0 + f * 40.0);
			float in_layer = 1.0 - smoothstep(-blur, blur, shape);
			vec3 paint = mix(high, low, 0.12 + 0.88 * f);
			paint = mix(paint, glow, warm * (0.3 + 0.45 * f));
			color = mix(color, paint, in_layer);
			solid = max(solid, in_layer);
		}
	}
	// Les traînées : des croissants très fins, pointus aux deux bouts.
	if (up > 0.2) {
		vec2 grid = vec2(around / TURN * 9.0, (up - 0.2) * 5.0);
		vec2 id = floor(grid);
		float one = hash(id + 17.0);
		vec2 at = (fract(grid) - 0.5) * 2.0;
		at.x -= (one - 0.5) * 0.3;
		float x = at.x / 0.82;
		float lean = (hash(id + 5.0) - 0.5) * 0.5;
		float body = max(0.0, 1.0 - x * x);
		float middle = 0.35 * x * x + lean * x - 0.15;
		// Le dessus est festonné, le dessous lisse.
		float top = middle + body * (0.09 + 0.07 * abs(sin(x * 9.0 + one * 9.0)) * step(0.4, one));
		float bottom = middle - body * 0.05;
		float soft = blur * 10.0;
		float streak = smoothstep(-soft, soft, top - at.y) * smoothstep(-soft, soft, at.y - bottom) * step(0.45, hash(id + 31.0)) * step(0.001, body);
		streak *= (1.0 - solid) * (1.0 - smoothstep(1.0, 1.25, up));
		color = mix(color, mix(white, glow, warm * 0.6), streak);
		solid = max(solid, streak * 0.8);
	}
	ALBEDO = color;
	ALPHA = solid;
}
"

static var _shader: Shader

var _skin := ShaderMaterial.new()


## tall : hauteur des couches ; moins de 1 pour garder la lune ou les étoiles.
static func create(parent: Node3D, now: Dictionary, sun_dir: Vector3, tall := 1.0) -> Backdrop:
	var dome := Scenery.Dome.new()
	parent.add_child(dome)
	var back := Backdrop.new()
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	back._skin.shader = _shader
	back._skin.render_priority = PRIORITY
	back._skin.set_shader_parameter("tall", tall)
	var ball := SphereMesh.new()
	ball.radius = FAR
	ball.height = FAR * 2.0
	ball.radial_segments = 48
	ball.rings = 24
	back.mesh = ball
	back.material_override = back._skin
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	back.paint(now, sun_dir)
	dome.add_child(back)
	return back


func paint(now: Dictionary, sun_dir: Vector3) -> void:
	_skin.set_shader_parameter("high", (now.top as Color).lerp(now.soft, 0.35))
	_skin.set_shader_parameter("low", (now.mid as Color).lerp(now.lit, 0.3))
	_skin.set_shader_parameter("glow", (now.glow as Color).lerp(now.low, 0.4))
	_skin.set_shader_parameter("white", now.lit)
	_skin.set_shader_parameter("sun_dir", sun_dir)
