class_name HealthBar
extends Control
## Jauge de vie, en haut à gauche : sa couleur va du vert au rouge.

const WIDTH := 250.0
const HEIGHT := 22.0

var _shown := 100.0 ## Suit la vie avec un léger retard, en clair.
var _flash := 0.0
var _shake := 0.0 ## Après un coup : de 0 à 1, plus fort s'il fait très mal.


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	Game.hurt_taken.connect(func(amount: float) -> void:
		_flash = 1.0
		_shake = clampf(0.45 + amount / 40.0, _shake, 1.0))


func box() -> Rect2:
	return Rect2(Vector2(28, 24), Vector2(WIDTH, HEIGHT))


## Vert, puis jaune, orange et rouge.
static func color_at(part: float) -> Color:
	const STEPS: Array[Color] = [Color("e2362d"), Color("f28a24"), Color("f7d32f"), Color("4fce62")]
	var at := clampf(part, 0.0, 1.0) * 3.0
	return STEPS[mini(int(at), 2)].lerp(STEPS[mini(int(at), 2) + 1], at - mini(int(at), 2))


## Où le tremblement pousse la jauge, en pixels.
func sway() -> Vector2:
	return Vector2(sin(_shake * 71.0), 0.7 * cos(_shake * 53.0)) * 13.0 * _shake


func _process(dt: float) -> void:
	_flash = move_toward(_flash, 0.0, 3.0 * dt)
	_shown = maxf(Game.health, move_toward(_shown, Game.health, 25.0 * dt))
	_shake = move_toward(_shake, 0.0, 1.8 * dt)
	if visible:
		queue_redraw()


func _draw() -> void:
	draw_set_transform(sway(), 0.02 * _shake * sin(_shake * 40.0))
	var bar := box()
	var color := color_at(Game.health / Game.MAX_HEALTH)
	draw_rect(bar.grow(3), Color(0.03, 0.05, 0.1, 0.8))
	draw_rect(Rect2(bar.position, Vector2(WIDTH * _shown / Game.MAX_HEALTH, HEIGHT)), Color(1, 1, 1, 0.55))
	draw_rect(Rect2(bar.position, Vector2(WIDTH * Game.health / Game.MAX_HEALTH, HEIGHT)), color.lerp(Color.WHITE, _flash))
	draw_rect(bar.grow(3), Color("8fb4f0", 0.7), false, 1.5)