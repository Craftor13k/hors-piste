class_name Glitch
extends Control
## La planète bleue ne répond pas : l'image se déchire autour d'elle, et des « ERROR »
## rouges, dans leur cadre noir, sautent un peu partout.

const RED := Color("ff1f2e")
const BOXES := 7

const SHADER := "
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float power = 0.0;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	float beat = floor(TIME * 14.0);
	float strip = floor(UV.y * 26.0 + hash(vec2(beat, 3.0)) * 5.0);
	float big = step(0.62, hash(vec2(strip, beat)));
	float push = (hash(vec2(strip, beat + 7.0)) - 0.5) * 0.13 * big;
	vec2 cell = floor(UV * vec2(9.0, 14.0));
	float block = step(0.9, hash(cell + beat));
	float round = 1.0 - smoothstep(0.32, 0.5, length(UV - 0.5));
	float much = power * round;
	vec2 at = SCREEN_UV + vec2(push + block * 0.05, block * 0.02) * much;
	float split = (0.004 + 0.016 * hash(vec2(beat, 1.0))) * much;
	vec3 seen = vec3(texture(screen, at + vec2(split, 0.0)).r, texture(screen, at).g, texture(screen, at - vec2(split, 0.0)).b);
	seen += (hash(floor(UV * 220.0) + beat) - 0.5) * 0.35 * much;
	seen *= 1.0 - 0.35 * much * step(0.5, fract(UV.y * 90.0));
	seen = mix(seen, vec3(1.0, 0.05, 0.1), block * 0.45 * much);
	COLOR = vec4(seen, step(0.001, much));
}
"

var on := false
var middle := Vector2.ZERO ## Le centre de la planète, à l'écran.
var reach := 200.0 ## Son rayon, à l'écran.
var _torn := ColorRect.new()
var _much := 0.0
var _clock := 0.0
var _boxes: Array[Dictionary] = []


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = SHADER
	var skin := ShaderMaterial.new()
	skin.shader = shader
	_torn.material = skin
	_torn.mouse_filter = MOUSE_FILTER_IGNORE
	_torn.show_behind_parent = true
	add_child(_torn)
	for i in BOXES:
		_boxes.append({"at": Vector2.ZERO, "size": 30, "until": 0.0, "shown": false})
	visible = false


func _process(dt: float) -> void:
	_much = move_toward(_much, 1.0 if on else 0.0, dt * 6.0)
	visible = _much > 0.0
	if not visible:
		return
	(_torn.material as ShaderMaterial).set_shader_parameter("power", _much)
	_torn.size = Vector2.ONE * reach * 3.4
	_torn.position = middle - _torn.size / 2.0
	_clock += dt
	for i in _boxes.size():
		var box := _boxes[i]
		if _clock > box.until: # Il saute ailleurs, près du centre.
			box.until = _clock + randf_range(0.05, 0.34)
			box.at = Vector2.from_angle(randf() * TAU) * reach * 0.95 * sqrt(randf()) * (0.35 if i == 0 else 1.0)
			box.size = roundi(reach * (randf_range(0.3, 0.42) if i == 0 else randf_range(0.11, 0.26)))
			box.shown = i == 0 or randf() < 0.72
	queue_redraw()


func _draw() -> void:
	var font := Fonts.title()
	for box in _boxes:
		if not box.shown:
			continue
		var letters: int = maxi(box.size, 10)
		var wide := font.get_string_size("ERROR", HORIZONTAL_ALIGNMENT_LEFT, -1, letters)
		var shake := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * letters * 0.05
		var at: Vector2 = middle + box.at + shake - wide / 2.0
		var room := Rect2(at, wide).grow(letters * 0.22)
		draw_rect(room, Color(0, 0, 0, 0.5 * _much))
		draw_rect(room, Color(RED, _much), false, maxf(1.5, letters * 0.05))
		var base := at + Vector2(0, font.get_ascent(letters))
		var split := letters * randf_range(0.02, 0.09)
		draw_string(font, base + Vector2(-split, 0), "ERROR", HORIZONTAL_ALIGNMENT_LEFT, -1, letters, Color(0.1, 0.9, 1.0, 0.45 * _much))
		draw_string(font, base + Vector2(split, 0), "ERROR", HORIZONTAL_ALIGNMENT_LEFT, -1, letters, Color(1.0, 0.0, 0.7, 0.45 * _much))
		draw_string(font, base, "ERROR", HORIZONTAL_ALIGNMENT_LEFT, -1, letters, Color(RED, _much))
		if randf() < 0.3: # Une tranche du cadre, arrachée.
			draw_rect(Rect2(room.position + Vector2(randf_range(-0.3, 0.3) * room.size.x, randf() * room.size.y), Vector2(room.size.x, letters * 0.1)), Color(RED, 0.7 * _much))
