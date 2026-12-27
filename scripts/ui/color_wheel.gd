class_name ColorWheel
extends Control
## Une roue avec toutes les couleurs : la teinte tourne autour, le centre est blanc, et la
## barre de droite va jusqu'au noir.

signal picked(color: Color) ## À chaque mouvement.
signal settled(color: Color) ## Quand on relâche.

const SHADER := "
shader_type canvas_item;
uniform float light = 1.0;

vec3 pure(float hue) {
	return clamp(abs(mod(hue * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
}

void fragment() {
	vec2 at = (UV - 0.5) * 2.0;
	float far = length(at);
	float edge = fwidth(far);
	COLOR = vec4(mix(vec3(1.0), pure(fract(atan(-at.y, at.x) / TAU)), min(far, 1.0)) * light, 1.0 - smoothstep(1.0 - edge * 1.5, 1.0, far));
}"
const BAR := 26.0
const GAP := 18.0

var color := Color.WHITE:
	set(value):
		color = Color(value, 1.0)
		if not is_equal_approx(color.v, 0.0): # Le noir n'a ni teinte ni pureté : on garde les dernières.
			if color.s > 0.001:
				_hue = color.h
			_pure = color.s
		_light = color.v
		_repaint()
var _hue := 0.0
var _pure := 0.0
var _light := 1.0
var _disc := ColorRect.new()
var _held := 0 ## 1 : la roue ; 2 : la barre.


static func create(side: float) -> ColorWheel:
	var wheel := ColorWheel.new()
	wheel.custom_minimum_size = Vector2(side + GAP + BAR, side)
	return wheel


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	_disc.mouse_filter = MOUSE_FILTER_IGNORE
	_disc.show_behind_parent = true
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = SHADER
	_disc.material = look
	add_child(_disc)
	resized.connect(_repaint)
	_repaint()


func _side() -> float:
	return minf(size.y, size.x - GAP - BAR)


func _repaint() -> void:
	if not is_node_ready():
		return
	_disc.size = Vector2.ONE * _side()
	(_disc.material as ShaderMaterial).set_shader_parameter("light", _light)
	queue_redraw()


func _draw() -> void:
	var side := _side()
	var middle := Vector2.ONE * side / 2.0
	draw_arc(middle, side / 2.0, 0, TAU, 64, Color(GlowButton.PALE, 0.7), 2.0, true)
	var bar := Rect2(side + GAP, 0, BAR, side)
	var top := Color.from_hsv(_hue, _pure, 1.0)
	draw_polygon([bar.position, Vector2(bar.end.x, 0), bar.end, Vector2(bar.position.x, bar.end.y)], [top, top, Color.BLACK, Color.BLACK])
	draw_rect(bar, Color(GlowButton.PALE, 0.7), false, 2.0)
	var spot := middle + Vector2(cos(_hue * TAU), -sin(_hue * TAU)) * _pure * side / 2.0
	draw_circle(spot, 10.0, Color.from_hsv(_hue, _pure, _light))
	draw_arc(spot, 10.0, 0, TAU, 24, Color.BLACK if _light > 0.6 else Color.WHITE, 2.5, true)
	var y := (1.0 - _light) * side
	draw_rect(Rect2(bar.position.x - 5, y - 4, BAR + 10, 8), Color(GlowButton.PALE))
	draw_rect(Rect2(bar.position.x - 5, y - 4, BAR + 10, 8), GlowButton.NAVY, false, 2.0)


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_held = 2 if click.position.x > _side() + GAP / 2.0 else 1
			take(click.position)
		elif _held > 0:
			_held = 0
			settled.emit(color)
		accept_event()
	elif event is InputEventMouseMotion and _held > 0:
		take(event.position)
		accept_event()


## Choisit la couleur sous ce point.
func take(at: Vector2) -> void:
	var side := _side()
	if _held == 2:
		_light = clampf(1.0 - at.y / side, 0.0, 1.0)
	else:
		var way := at - Vector2.ONE * side / 2.0
		_hue = fposmod(atan2(-way.y, way.x) / TAU, 1.0)
		_pure = minf(way.length() / (side / 2.0), 1.0)
		if _light < 0.02: # Depuis le noir, une teinte choisie doit se voir.
			_light = 1.0
	var hue := _hue
	var pure := _pure
	color = Color.from_hsv(hue, pure, _light)
	_hue = hue
	_pure = pure
	_repaint()
	picked.emit(color)
