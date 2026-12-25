class_name HealthBar
extends Control
## Barre de vie, en haut à droite.

const WIDTH := 250.0
const HEIGHT := 22.0

var _shown := 100.0 ## Suit la vie avec un léger retard, en clair.
var _flash := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	Game.hurt_taken.connect(func(_amount: float) -> void: _flash = 1.0)


func box() -> Rect2:
	return Rect2(Vector2(size.x - 28 - WIDTH, 24), Vector2(WIDTH, HEIGHT))


func _process(dt: float) -> void:
	_flash = move_toward(_flash, 0.0, 3.0 * dt)
	_shown = maxf(Game.health, move_toward(_shown, Game.health, 25.0 * dt))
	if visible:
		queue_redraw()


func _draw() -> void:
	var bar := box()
	var low := Game.health <= Game.DANGER
	var color := Color("e2483d") if low else Color("e8a23c").lerp(Color("5fd07a"), (Game.health - Game.DANGER) / (Game.MAX_HEALTH - Game.DANGER))
	draw_rect(bar.grow(3), Color(0.03, 0.05, 0.1, 0.8))
	draw_rect(Rect2(bar.position, Vector2(WIDTH * _shown / Game.MAX_HEALTH, HEIGHT)), Color(1, 1, 1, 0.55))
	draw_rect(Rect2(bar.position, Vector2(WIDTH * Game.health / Game.MAX_HEALTH, HEIGHT)), color.lerp(Color.WHITE, _flash))
	draw_rect(bar.grow(3), Color("8fb4f0", 0.7), false, 1.5)
	var c := bar.position + Vector2(-24, HEIGHT / 2)
	var red := Color("ff5a4e").lerp(Color.WHITE, _flash)
	for side: float in [-5.0, 5.0]:
		draw_circle(c + Vector2(side, -3), 6.4, red)
	draw_colored_polygon([c + Vector2(-11, 0), c + Vector2(11, 0), c + Vector2(0, 12)], red)
	var font := get_theme_default_font()
	var at := bar.position + Vector2(0, HEIGHT - 5)
	var text := "%d %%" % ceili(Game.health)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, 16, 5, Color(0.03, 0.05, 0.1, 0.9))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, 16)