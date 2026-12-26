class_name GlowButton
extends Button
## Boutons du menu. ITEM et MAIN : un grand texte sans cadre, précédé d'un losange.
## BOX : une plaque au coin coupé, pour les panneaux. Au survol, le texte grandit
## et une lueur suit la souris. Le texte est dessiné ici, pour pouvoir l'animer.

enum Kind { ITEM, MAIN, BOX }

const RED := Color("ff5252")
const PALE := Color("f3eee2")
const NAVY := Color("101a38")
const CUT := 11.0 ## Coin coupé des plaques.
const GLOW := 130.0 ## Rayon de la lueur.

static var by_key := false ## Au clavier ou à la manette, le bouton choisi s'illumine.
static var _halo: GradientTexture2D

var kind := Kind.BOX
var _hot := 0.0
var _flash := 0.0
var _seen := 1.0 ## Apparition, de 0 à 1.
var _wait := 0.0


static func create(label: String, letters: int, what: Kind) -> GlowButton:
	var button := GlowButton.new()
	button.text = label
	button.kind = what
	button.add_theme_font_size_override("font_size", letters)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.custom_minimum_size = Vector2(300, 52) if what == Kind.BOX else Vector2(340, letters * 1.42)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var room := StyleBoxEmpty.new()
		room.content_margin_left = 14 if what == Kind.BOX else 34
		room.content_margin_right = 14
		button.add_theme_stylebox_override(state, room)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		button.add_theme_color_override(state, Color.TRANSPARENT)
	button.pressed.connect(func() -> void: button._flash = 1.0)
	return button


## Glisse depuis le côté, un peu après le précédent.
func enter(delay: float) -> void:
	if Game.fast:
		return
	_seen = 0.0
	_wait = delay


func lit() -> bool:
	if Game.touch:
		return button_pressed or is_pressed()
	return is_hovered() or (by_key and has_focus())


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		_hot = 0.0
		return
	var goal := 1.0 if lit() else 0.0
	if _hot == goal and _flash == 0.0 and _seen == 1.0 and goal == 0.0:
		return
	_hot = move_toward(_hot, goal, 7.0 * dt)
	_flash = move_toward(_flash, 0.0, 4.0 * dt)
	_wait -= dt
	if _wait <= 0.0:
		_seen = move_toward(_seen, 1.0, 5.0 * dt)
	queue_redraw()


func _draw() -> void:
	var warm := smoothstep(0.0, 1.0, _hot)
	var slide := 1.0 - pow(1.0 - _seen, 3.0)
	if kind == Kind.BOX:
		_draw_box(warm, slide)
	else:
		_draw_item(warm, slide)


func _draw_box(warm: float, slide: float) -> void:
	var plate := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, size.y - CUT), Vector2(size.x - CUT, size.y), Vector2(0, size.y)])
	draw_colored_polygon(plate, Color(NAVY.lerp(Color("22325f"), warm), 0.86 * slide))
	_shine(plate, Color(RED, 0.75 * warm))
	draw_colored_polygon(plate, Color(1, 1, 1, 0.45 * _flash))
	var edge := plate.duplicate()
	edge.append(Vector2.ZERO)
	draw_polyline(edge, Color(PALE.lerp(RED, warm), (0.35 + 0.65 * warm) * slide), 1.5, true)
	draw_rect(Rect2(0, size.y * (1.0 - warm) / 2.0, 4, size.y * warm), RED)
	var font := get_theme_font("font")
	var letters := get_theme_font_size("font_size")
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	var grow := 1.0 + 0.06 * warm
	draw_set_transform(Vector2((size.x - wide * grow) / 2.0, _baseline(font, letters, grow)), 0.0, Vector2.ONE * grow)
	Fonts.halo(self, font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, Fonts.LIGHT.lerp(RED, warm), (0.5 + 1.1 * warm) * slide)
	Fonts.write(self, font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, Color(PALE.lerp(Color.WHITE, warm), slide))
	draw_set_transform(Vector2.ZERO)


func _draw_item(warm: float, slide: float) -> void:
	var font := get_theme_font("font")
	var letters := get_theme_font_size("font_size")
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	var grow := 1.0 + 0.12 * warm
	var left := 32.0 + 8.0 * warm - 40.0 * (1.0 - slide)
	var band := Rect2(0, 0, maxf(size.x, left + wide * grow + 24.0), size.y)
	_shine(PackedVector2Array([band.position, Vector2(band.end.x, 0), band.end, Vector2(0, band.end.y)]), Color(RED, 0.3 * warm))
	var tint := RED if kind == Kind.MAIN else PALE
	tint = tint.lerp(Color.WHITE, maxf(warm, _flash))
	# Le losange grandit et tourne d'un quart de tour.
	draw_set_transform(Vector2(11, size.y / 2.0), PI / 4 + PI / 2 * warm, Vector2.ONE * (1.0 + 0.9 * warm))
	draw_rect(Rect2(-3.5, -3.5, 7, 7), Color(tint.lerp(RED, warm), slide))
	draw_set_transform(Vector2(left, _baseline(font, letters, grow)), 0.0, Vector2.ONE * grow)
	var shine := RED if kind == Kind.MAIN else Fonts.LIGHT.lerp(RED, warm)
	Fonts.halo(self, font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, shine, (1.0 + 2.0 * warm) * slide)
	Fonts.write(self, font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, Color(tint, slide))
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(left, size.y - 3, wide * grow * warm, 3), RED)


func _baseline(font: Font, letters: int, grow: float) -> float:
	return size.y / 2.0 + (font.get_ascent(letters) - font.get_descent(letters)) * grow / 2.0


## La lueur est une image ronde, posée sous la souris et découpée par la forme.
func _shine(shape: PackedVector2Array, color: Color) -> void:
	if color.a <= 0.01:
		return
	if _halo == null:
		var fade := Gradient.new()
		fade.set_color(0, Color.WHITE)
		fade.set_color(1, Color(1, 1, 1, 0))
		_halo = GradientTexture2D.new()
		_halo.gradient = fade
		_halo.fill = GradientTexture2D.FILL_RADIAL
		_halo.fill_from = Vector2(0.5, 0.5)
		_halo.fill_to = Vector2(0.98, 0.5)
		_halo.width = 128
		_halo.height = 128
	var at := get_local_mouse_position() if is_hovered() else size * Vector2(0.3, 0.5)
	var spots := PackedVector2Array()
	for point in shape:
		spots.append((point - at) / (2.0 * GLOW) + Vector2.ONE * 0.5)
	draw_colored_polygon(shape, color, spots, _halo)
