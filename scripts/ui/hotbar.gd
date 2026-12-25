class_name Hotbar
extends Control
## Les neuf cases en bas de l'écran, la barre de sprint et l'inventaire.
## Les objets sont dans Game.slots : 0 à 8 la barre, 9 à 26 le sac.

const CELL := 58.0
const GAP := 6.0
const YELLOW := Color("ffd52e") ## Barre de sprint.

var player: Player
var opened := false
var catalog := false ## Page des objets du mode créatif, à la place du sac.
var _held := -1 ## Case dont l'objet est au bout du doigt.
var _name_left := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	Game.inventory_changed.connect(func() -> void: _name_left = 1.6)


func cell(index: int) -> Rect2:
	var width := 9 * CELL + 8 * GAP
	var at := Vector2((size.x - width) / 2 + (index % 9) * (CELL + GAP), size.y - CELL - 12)
	if index >= 9:
		at.y = size.y / 2 - 90 + (index / 9 - 1) * (CELL + GAP)
	return Rect2(at, Vector2.ONE * CELL)


## Le bouton « Créatif » n'existe que dans ce mode.
func creative_button() -> Rect2:
	return Rect2(Vector2(cell(17).end.x - 150, cell(9).position.y - 78), Vector2(150, 42))


func catalog_open() -> bool:
	return opened and catalog and Net.is_creative(Net.me())


## Trois objets par rangée, avec leur nom.
func catalog_box(index: int) -> Rect2:
	var width := (9 * CELL + 8 * GAP - 2 * GAP) / 3.0
	return Rect2(cell(9).position + Vector2((index % 3) * (width + GAP), (index / 3) * (CELL + GAP)), Vector2(width, CELL))


func cell_at(point: Vector2) -> int:
	for i in Game.slots.size() if opened and not catalog_open() else 9:
		if cell(i).grow(GAP / 2).has_point(point):
			return i
	return -1


## Le cadre du sac et la barre. Lâcher un objet ailleurs le jette.
func panel() -> Rect2:
	return cell(9).merge(cell(26)).grow(16).merge(Rect2(cell(9).position + Vector2(-16, -86), Vector2.ONE))


func outside(point: Vector2) -> bool:
	return not panel().has_point(point) and not cell(0).merge(cell(8)).grow(10).has_point(point)


func select(index: int) -> void:
	Game.selected = posmod(index, 9)
	_name_left = 1.6


func open() -> void:
	opened = true
	catalog = false
	_held = -1
	Game.ui_open = true
	mouse_filter = MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if not opened:
		return
	opened = false
	_held = -1
	Game.ui_open = false
	mouse_filter = MOUSE_FILTER_IGNORE
	if not Game.touch:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Glisser-déposer, ou un clic pour prendre puis un clic pour poser.
func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if not opened or click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if click.pressed and Net.is_creative(Net.me()) and creative_button().has_point(click.position):
		catalog = not catalog
		_held = -1
		return
	if click.pressed and _held < 0 and catalog_open():
		for i in Game.ITEMS.size():
			if catalog_box(i).has_point(click.position):
				Game.item_wanted.emit(Game.ITEMS[i])
				return
	var index := cell_at(click.position)
	if click.pressed and _held < 0:
		_held = index if index >= 0 and not Game.slots[index].is_empty() else -1
		set_meta("fresh", true)
	elif _held >= 0 and index >= 0 and index != _held:
		Game.swap_slots(_held, index)
		_held = -1
	elif _held >= 0 and outside(click.position):
		Game.item_thrown.emit(_held)
		_held = -1
	elif click.pressed or index < 0 or not get_meta("fresh", false):
		_held = -1
	else:
		set_meta("fresh", false)


## Une touche de case, inventaire ouvert : y envoie l'objet sous la souris.
func send_to(slot: int) -> void:
	var index := cell_at(get_local_mouse_position())
	if index >= 0 and index != slot:
		Game.swap_slots(index, slot)


func _process(dt: float) -> void:
	_name_left -= dt
	if visible:
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	if opened:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.08, 0.6))
		draw_rect(panel(), Color(0.05, 0.08, 0.18, 0.75))
		draw_rect(panel(), Color("8fb4f0", 0.5), false, 1.5)
		var top := cell(9).position
		draw_string(font, top + Vector2(0, -44), "Créatif" if catalog_open() else "Inventaire", HORIZONTAL_ALIGNMENT_LEFT, -1, 30)
		draw_string(font, top + Vector2(0, -16), "Touche un objet pour le recevoir." if catalog_open() else "Range tes objets en les glissant. Hors du cadre, ils sont jetés.", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("c9d8f4"))
		if Net.is_creative(Net.me()):
			var button := creative_button()
			draw_rect(button, Color("2f6fd0"))
			draw_rect(button, Color.WHITE, false, 1.5)
			draw_string(font, button.position + Vector2(0, 28), "Mon sac" if catalog_open() else "Créatif", HORIZONTAL_ALIGNMENT_CENTER, button.size.x, 20)
		if catalog_open():
			_draw_catalog(font)
		elif Game.items.is_empty():
			draw_string(font, top + Vector2(0, 2 * (CELL + GAP) + 24), "Ton sac est vide pour l'instant.", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("ffc25c"))
	for i in Game.slots.size() if opened and not catalog_open() else 9:
		var box := cell(i)
		var chosen := i == Game.selected
		draw_rect(box, Color(0.07, 0.11, 0.23, 0.72))
		draw_rect(box, Color.WHITE if chosen else Color("8fb4f0", 0.55), false, 3.0 if chosen else 1.5)
		if i != _held:
			_icon(Game.slots[i], box)

	if _held >= 0:
		_icon(Game.slots[_held], Rect2(get_local_mouse_position() - Vector2.ONE * CELL / 2, Vector2.ONE * CELL))
	var bar := Rect2(cell(0).position + Vector2(0, -20), Vector2(9 * CELL + 8 * GAP, 10))
	if player and is_instance_valid(player):
		draw_rect(bar.grow(2), Color(0.03, 0.05, 0.1, 0.75))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * player.stamina, bar.size.y)), YELLOW)
		if player.invisible and not opened:
			var spot := bar.position + Vector2(0, -36)
			draw_string_outline(font, spot, "Invisible", HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 18, 6, Color(0.03, 0.05, 0.1, 0.9))
			draw_string(font, spot, "Invisible", HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 18, Color("b9aeff"))
	var item: String = Game.slots[Game.selected]
	if _name_left > 0.0 and not item.is_empty() and not opened:
		var at := bar.position + Vector2(0, -12)
		draw_string_outline(font, at, item, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 20, 6, Color(0.03, 0.05, 0.1, clampf(_name_left, 0, 1)))
		draw_string(font, at, item, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 20, Color(1, 1, 1, clampf(_name_left, 0, 1)))


func _draw_catalog(font: Font) -> void:
	for i in Game.ITEMS.size():
		var box := catalog_box(i)
		var over := not Game.touch and box.has_point(get_local_mouse_position())
		draw_rect(box, Color(0.07, 0.11, 0.23, 0.85) if not over else Color(0.16, 0.26, 0.5, 0.9))
		draw_rect(box, Color.WHITE if over else Color("8fb4f0", 0.55), false, 1.5)
		_icon(Game.ITEMS[i], Rect2(box.position, Vector2.ONE * CELL))
		var letters := 17
		while letters > 10 and font.get_string_size(Game.ITEMS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > box.size.x - CELL - 8:
			letters -= 1
		draw_string(font, box.position + Vector2(CELL + 4, 35), Game.ITEMS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, letters)


func _icon(item: String, box: Rect2) -> void:
	var c := box.get_center() + Vector2(0, 3)
	match item:
		"":
			return
		"Pied-de-biche":
			draw_polyline([c + Vector2(-16, 14), c + Vector2(10, -12), c + Vector2(17, -10), c + Vector2(17, -3)], Color("e0533c"), 5.0, true)
		"Fusible":
			draw_rect(Rect2(c + Vector2(-13, -6), Vector2(26, 12)), Color("dfe8ea"))
			draw_rect(Rect2(c + Vector2(-19, -8), Vector2(8, 16)), Color("e0ad45"))
			draw_rect(Rect2(c + Vector2(11, -8), Vector2(8, 16)), Color("e0ad45"))
		"Clé du garage", "Clé du grenier", "Clé du coffre":
			var metal := Loot.key_color(item)
			draw_arc(c + Vector2(-10, 0), 7, 0, TAU, 20, metal, 4.0, true)
			draw_line(c + Vector2(-3, 0), c + Vector2(18, 0), metal, 4.0)
			draw_line(c + Vector2(13, 0), c + Vector2(13, 8), metal, 4.0)
		Game.CAPE:
			draw_colored_polygon([c + Vector2(-6, -17), c + Vector2(6, -17), c + Vector2(17, 15), c + Vector2(6, 11), c + Vector2(0, 16), c + Vector2(-6, 11), c + Vector2(-17, 15)], Color("7f6fe0"))
			draw_colored_polygon([c + Vector2(-3, -12), c + Vector2(3, -12), c + Vector2(6, 9), c + Vector2(-6, 9)], Color("b9aeff"))
			draw_circle(c + Vector2(0, -15), 3.5, Color("e3e0ff"))
		_:
			draw_string(get_theme_default_font(), box.position + Vector2(0, 38), item.left(3), HORIZONTAL_ALIGNMENT_CENTER, CELL, 18)
