class_name Scope
extends ColorRect
## La vue dans la lunette du sniper : un verre rond cerclé de noir, une croix
## graduée, un point orange lumineux et le grossissement.

const CODE := """shader_type canvas_item;
uniform float ratio = 1.78; // Largeur sur hauteur de l'écran.
uniform vec2 drift; // L'œil n'est jamais tout à fait au centre.
uniform float open = 1.0;
const float LENS = 0.88;

float stroke(float d, float half_width) {
	return 1.0 - smoothstep(half_width, half_width + 0.0024, abs(d));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * vec2(ratio, 1.0);
	float r = length(p - drift);
	float edge = LENS * mix(0.35, 1.0, open);
	float outside = smoothstep(edge - 0.008, edge, r);
	float shade = pow(smoothstep(edge - 0.34, edge, r), 2.0) * 0.7;
	vec3 color = vec3(0.012, 0.014, 0.02);
	float solid = max(outside, shade);
	// Reflets du verre et bague dorée, au bord.
	float glass = smoothstep(edge - 0.07, edge - 0.012, r) * (1.0 - outside);
	color += vec3(0.16, 0.36, 0.85) * glass * (0.35 + 0.65 * smoothstep(-0.4, 0.8, -p.x - p.y));
	float ring = stroke(r - edge - 0.012, 0.0045);
	color = mix(color, vec3(0.95, 0.55, 0.14) * (0.35 + 0.65 * smoothstep(0.6, -0.9, p.x + p.y)), ring);

	vec2 a = abs(p);
	float cross_line = max(stroke(p.y, 0.0009) * step(0.03, a.x), stroke(p.x, 0.0009) * step(0.03, a.y));
	cross_line = max(cross_line, max(stroke(p.y, 0.0055) * step(0.46, a.x), stroke(p.x, 0.0055) * step(0.46, a.y)));
	// Graduations, une longue sur deux.
	for (int i = 1; i <= 8; i++) {
		float at = 0.055 * float(i);
		float half_long = i % 2 == 0 ? 0.017 : 0.009;
		cross_line = max(cross_line, stroke(a.x - at, 0.0009) * step(a.y, half_long));
		cross_line = max(cross_line, stroke(a.y - at, 0.0009) * step(a.x, half_long));
	}
	cross_line *= 1.0 - outside;
	color = mix(color, vec3(0.015, 0.018, 0.025), cross_line);
	solid = max(solid, cross_line * 0.92);

	float middle = length(p);
	float point = 1.0 - smoothstep(0.0055, 0.0085, middle);
	float halo = exp(-middle * 70.0) * 0.55;
	color = mix(color, vec3(1.0, 0.42, 0.06), max(point, halo));
	solid = max(solid, max(point, halo));
	COLOR = vec4(color, solid);
}"""

var _power := Label.new()
var _open := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var shader := Shader.new()
	shader.code = CODE
	var skin := ShaderMaterial.new()
	skin.shader = shader
	material = skin
	_power.set_anchors_preset(Control.PRESET_CENTER)
	_power.position = Vector2(150, 96)
	_power.add_theme_font_size_override("font_size", 22)
	_power.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_power)


func _ready() -> void:
	Fonts.glow(_power)
	_power.add_theme_color_override("font_color", Color("ffa64a"))


## player : null quand personne ne vise.
func follow(player: Player, dt: float) -> void:
	visible = player != null and player.scoped
	if not visible:
		_open = 0.0
		return
	_open = lerpf(_open, 1.0, minf(1.0, 12.0 * dt))
	_power.text = "×%.1f" % player.power
	var skin := material as ShaderMaterial
	skin.set_shader_parameter("ratio", size.x / maxf(1.0, size.y))
	skin.set_shader_parameter("open", _open)
	skin.set_shader_parameter("drift", player.sway * 9.0)
