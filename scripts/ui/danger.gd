class_name Danger
extends CanvasLayer
## Sous 30 % de vie : bords rouges, air qui tremble comme sur une route brûlante,
## et battements de cœur. Dessiné sous l'interface, qui reste lisible.

const SHADER := "
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength = 0.0;
uniform float pulse = 0.0;
void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float edge = smoothstep(0.5, 1.3, length(c * vec2(0.95, 1.0)));
	// Des vagues d'air chaud qui montent, seulement sur les bords.
	float rise = UV.y * 60.0 + TIME * 6.0;
	vec2 wave = vec2(sin(rise + sin(UV.x * 18.0)) + 0.6 * sin(rise * 2.3 + UV.x * 25.0), 0.5 * cos(rise * 0.7 + UV.x * 40.0));
	vec3 color = texture(screen, SCREEN_UV + wave * 0.0045 * edge * strength).rgb;
	COLOR = vec4(mix(color, vec3(0.5, 0.0, 0.02), min(edge * strength * (0.6 + 0.35 * pulse), 0.9)), 1.0);
}
"

var strength := 0.0
var _pulse := 0.0
var _next := 0.0
var _veil := ColorRect.new()
var _blow := ColorRect.new() ## Teinte rouge d'une demi-seconde après un coup.
var _material := ShaderMaterial.new()


func _ready() -> void:
	layer = 0
	_material.shader = Shader.new()
	_material.shader.code = SHADER
	_veil.material = _material
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.visible = false
	add_child(_veil)
	_blow.color = Color(0.9, 0.03, 0.02, 0.0)
	_blow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_blow)
	Game.hurt_taken.connect(func(_amount: float) -> void: _blow.color.a = 0.5)


## alive : faux à terre, où le cœur se tait et le rouge s'atténue.
func update(dt: float, active: bool, alive: bool) -> void:
	_blow.color.a = move_toward(_blow.color.a, 0.0, dt) if active else 0.0
	_blow.visible = _blow.color.a > 0.0
	var want := 0.0
	if active and Game.health <= Game.DANGER:
		want = lerpf(1.0, 0.65, Game.health / Game.DANGER) if alive else 0.45
	strength = move_toward(strength, want, 1.6 * dt)
	_pulse = move_toward(_pulse, 0.0, 2.6 * dt)
	_veil.visible = strength > 0.0
	if want <= 0.0 or not alive:
		_next = 0.0
	else:
		_next -= dt
		if _next <= 0.0:
			_next = lerpf(0.58, 1.0, Game.health / Game.DANGER)
			_pulse = 1.0
			Sfx.play("heart", 0.0)
	if _veil.visible:
		_material.set_shader_parameter("strength", strength)
		_material.set_shader_parameter("pulse", _pulse)