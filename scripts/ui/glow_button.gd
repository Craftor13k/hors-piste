class_name GlowButton
extends Button
## Boutons du menu. ITEM et MAIN : un grand texte sans cadre, précédé d'un losange.
## BOX : une plaque au coin coupé, pour les panneaux. Au survol, le texte grandit
## et une lueur suit la souris. Le texte est dessiné ici, pour pouvoir l'animer.
## SWITCH : la même plaque, avec un interrupteur à droite. Il tremble quand il bascule.

enum Kind { ITEM, MAIN, BOX, SWITCH }

const FIRST := Color("ff5252")
const PALE := Color("f3eee2")
const NAVY := Color("101a38")
const CUT := 11.0 ## Coin coupé des plaques.
const GLOW := 130.0 ## Rayon de la lueur.
const RAIL := Vector2(58, 24) ## Glissière de l'interrupteur.
const SHAKE := 7.0 ## Pixels, au plus fort du tremblement.

static var RED := FIRST ## La couleur choisie dans la personnalisation.
static var by_key := false ## Au clavier ou à la manette, le bouton choisi s'illumine.
static var _halo: GradientTexture2D

var kind := Kind.BOX
var _hot := 0.0
var _flash := 0.0
var _seen := 1.0 ## Apparition, de 0 à 1.
var _wait := 0.0
var _on := 0.0 ## Interrupteur : sa course, de 0 à 1.
var _shake := 0.0
var _base := Vector2.ZERO ## Décalage dû au tremblement.


static func create(label: String, letters: int, what: Kind) -> GlowButton:
	var button := GlowButton.new()
	button.text = label
	button.kind = what
	button.add_theme_font_size_override("font_size", letters)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.custom_minimum_size = Vector2(300, 52) if what in [Kind.BOX, Kind.SWITCH] else Vector2(340, letters * 1.42)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var room := StyleBoxEmpty.new()
		room.content_margin_left = 34 if what in [Kind.ITEM, Kind.MAIN] else 14
		room.content_margin_right = RAIL.x + 32 if what == Kind.SWITCH else 14.0
		button.add_theme_stylebox_override(state, room)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		button.add_theme_color_override(state, Color.TRANSPARENT)
	button.pressed.connect(func() -> void: button._flash = 1.0)
	if what == Kind.SWITCH:
		button.toggle_mode = true
		button.toggled.connect(func(_down: bool) -> void:
			button._flash = 1.0
			button._shake = 1.0)
	return button


## Une plaque au repos : bleu nuit, ou teintée par la couleur choisie.
static func plate() -> Color:
	return NAVY if RED.is_equal_approx(FIRST) else NAVY.lerp(RED.darkened(0.45), 0.6)


func _ready() -> void:
	Game.styled.connect(queue_redraw)


## Dans une liste qui défile, le doigt posé sur un bouton doit pouvoir la faire glisser.
func _enter_tree() -> void:
	var above := get_parent()
	while above is Control:
		if above is ScrollContainer:
			mouse_filter = MOUSE_FILTER_PASS
			return
		above = above.get_parent()


## Glisse depuis le côté, un peu après le précédent.
func enter(delay: float) -> void:
	if Game.fast:
		return
	_seen = 0.0
	_wait = delay


func lit() -> bool:
	if Game.touch:
		return is_pressed() and not toggle_mode
	return is_hovered() or (by_key and has_focus())


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		_hot = 0.0
		_on = float(toggle_mode and button_pressed)
		_shake = 0.0
		return
	var goal := 1.0 if lit() else 0.0
	var way := float(toggle_mode and button_pressed)
	if _hot == goal and _flash == 0.0 and _seen == 1.0 and goal == 0.0 and _shake == 0.0 and _on == way:
		return
	_hot = move_toward(_hot, goal, 7.0 * dt)
	_flash = move_toward(_flash, 0.0, 4.0 * dt)
	_on = move_toward(_on, way, 8.0 * dt)
	_shake = move_toward(_shake, 0.0, 2.6 * dt)
	_base = Vector2(sin(_shake * 46.0), 0.45 * cos(_shake * 61.0)) * SHAKE * _shake
	_wait -= dt
	if _wait <= 0.0:
		_seen = move_toward(_seen, 1.0, 5.0 * dt)
	queue_redraw()


func _draw() -> void:
	var warm := smoothstep(0.0, 1.0, _hot)
	var slide := 1.0 - pow(1.0 - _seen, 3.0)
	draw_set_transform(_base)
	if kind in [Kind.BOX, Kind.SWITCH]:
		_draw_box(warm, slide)
	else:
		_draw_item(warm, slide)


func _draw_box(warm: float, slide: float) -> void:
	# Mis, un interrupteur reste allumé comme un bouton survolé.
	warm = maxf(warm, 0.55 * _on)
	var shape := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, size.y - CUT), Vector2(size.x - CUT, size.y), Vector2(0, size.y)])
	draw_colored_polygon(shape, Color(plate().lerp(plate().lerp(RED, 0.25) if RED != FIRST else Color("22325f"), warm), 0.86 * slide))
	_shine(shape, Color(RED, 0.75 * warm))
	draw_colored_polygon(shape, Color(1, 1, 1, 0.45 * _flash))
	var edge := shape.duplicate()
	edge.append(Vector2.ZERO)
	draw_polyline(edge, Color(PALE.lerp(RED, warm), (0.35 + 0.65 * warm) * slide), 1.5, true)
	draw_rect(Rect2(0, size.y * (1.0 - warm) / 2.0, 4, size.y * warm), RED)
	var font := get_theme_font("font")
	var letters := get_theme_font_size("font_size")
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	var grow := 1.0 + 0.06 * warm
	var left := 18.0 if kind == Kind.SWITCH else (size.x - wide * grow) / 2.0
	draw_set_transform(_base + Vector2(left, _baseline(font, letters, grow)), 0.0, Vector2.ONE * grow)
	Fonts.halo(self, font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, Fonts.LIGHT.lerp(RED, warm), (0.5 + 1.1 * warm) * slide)
	Fonts.write(self, font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, Color(PALE.lerp(Color.WHITE, warm), slide))
	draw_set_transform(_base)
	if kind == Kind.SWITCH:
		_draw_rail(warm, slide)
	draw_set_transform(Vector2.ZERO)


## La glissière, au coin coupé comme la plaque, et son curseur carré.
func _draw_rail(warm: float, slide: float) -> void:
	var at := Vector2(size.x - RAIL.x - 16.0, (size.y - RAIL.y) / 2.0)
	var end := at + RAIL
	var rail := PackedVector2Array([at, Vector2(end.x, at.y), Vector2(end.x, end.y - 6), Vector2(end.x - 6, end.y), Vector2(at.x, end.y)])
	draw_colored_polygon(rail, Color(Color("0a1128").lerp(RED.darkened(0.25), _on), slide))
	rail.append(at)
	draw_polyline(rail, Color(PALE.lerp(RED, maxf(warm, _on)), (0.45 + 0.55 * warm) * slide), 1.5, true)
	var side := RAIL.y - 8.0
	var knob := Rect2(at + Vector2(4.0 + (RAIL.x - side - 8.0) * _on, 4), Vector2(side, side))
	draw_rect(knob.grow(3.0 + 3.0 * _on), Color(RED, 0.28 * _on * slide))
	draw_rect(Rect2(knob.position + Vector2(1, 2), knob.size), Color(0, 0, 0, 0.4 * slide))
	draw_rect(knob, Color(Color("8d9abb").lerp(Color.WHITE, maxf(_on, warm * 0.6)), slide))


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
