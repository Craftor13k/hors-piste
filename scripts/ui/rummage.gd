class_name Rummage
extends Control
## La fenêtre de /invsee : en haut les cases de l'autre joueur, en bas les miennes.
## On glisse un objet de l'une à l'autre ; clic droit pour l'envoyer directement, et
## lâché hors du cadre, un objet de l'autre joueur est supprimé.

const CELL := 50.0
const GAP := 5.0
const WIDE := 900.0
const TALL := 640.0
const EDGE := 10.0

var opened := false
var _held := -1 ## Case prise ; à partir de slots.size(), les miennes.
var _fresh := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	Net.peek.opened.connect(func(_name: String) -> void: open())
	Net.peek.closed.connect(close)


func open() -> void:
	opened = true
	visible = true
	_held = -1
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close(grab := true) -> void:
	if not opened:
		return
	opened = false
	visible = false
	_held = -1
	Game.ui_open = false
	Net.peek.stop()
	if not Game.touch and grab and get_tree().get_first_node_in_group("players"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func frame() -> Rect2:
	return Rect2((size - Vector2(WIDE, TALL)) / 2.0, Vector2(WIDE, TALL))


## Les deux inventaires ont la même disposition : armure, sac et barre, seconde main.
func cell(index: int) -> Rect2:
	var count := Game.slots.size()
	var slot := index % count
	var top := frame().position + Vector2((WIDE - 9 * CELL - 8 * GAP) / 2.0, 74.0 + (290.0 if index >= count else 0.0))
	var at := Vector2.ZERO
	if slot == Game.OFFHAND:
		at = Vector2(9 * (CELL + GAP) + 24.0, 3 * (CELL + GAP) + 10.0)
	elif slot >= Game.GEAR:
		at = Vector2(-CELL - 24.0, (slot - Game.GEAR) * (CELL + GAP) + (10.0 if slot == Game.GEAR + 3 else 0.0))
	elif slot < 9: # La barre, sous le sac.
		at = Vector2(slot * (CELL + GAP), 2 * (CELL + GAP) + 10.0)
	else:
		at = Vector2((slot % 9) * (CELL + GAP), (slot / 9 - 1) * (CELL + GAP))
	return Rect2(top + at, Vector2.ONE * CELL)


func cell_at(point: Vector2) -> int:
	for i in Game.slots.size() * 2:
		if cell(i).grow(GAP / 2).has_point(point):
			return i
	return -1


func item_in(index: int) -> String:
	var count := Game.slots.size()
	if index >= count:
		return Game.slots[index - count]
	return Net.peek.theirs[index] if index >= 0 and index < Net.peek.theirs.size() else ""


func _free(mine: bool, item: String) -> int:
	for slot in range(9, Game.GEAR) + range(9):
		if item_in(slot + (Game.slots.size() if mine else 0)).is_empty() and Game.fits(item, slot):
			return slot
	return -1


func put(from: int, to: int) -> void:
	var count := Game.slots.size()
	if from == to or item_in(from).is_empty():
		return
	if from >= count and to >= count:
		Game.swap_slots(from - count, to - count)
	elif from < count and to < count:
		Net.peek.move(from, to)
	elif from < count:
		Net.peek.take(from, to - count)
	else:
		Net.peek.give(from - count, to)


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not opened:
		return
	accept_event()
	var index := cell_at(click.position)
	var count := Game.slots.size()
	if click.button_index == MOUSE_BUTTON_RIGHT and click.pressed and _held < 0 and index >= 0:
		var to := _free(index < count, item_in(index))
		if to >= 0:
			put(index, to + (count if index < count else 0))
		return
	if click.button_index != MOUSE_BUTTON_LEFT:
		return
	if click.pressed and _held < 0:
		_held = index if not item_in(index).is_empty() else -1
		_fresh = true
	elif _held >= 0 and index >= 0 and index != _held:
		put(_held, index)
		_held = -1
	elif _held >= 0 and not frame().has_point(click.position):
		if _held < count:
			Net.peek.destroy(_held)
		_held = -1
	elif click.pressed or index < 0 or not _fresh:
		_held = -1
	else:
		_fresh = false


func _process(_dt: float) -> void:
	if opened:
		if _held >= 0 and item_in(_held).is_empty():
			_held = -1
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.045, 0.04, 0.07, 0.72))
	var box := frame()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("16141e")
	style.border_color = Tiers.red(0.0)
	style.set_border_width_all(int(EDGE))
	style.set_corner_radius_all(14)
	draw_style_box(style, box)
	var count := Game.slots.size()
	var waiting := Net.peek.theirs.is_empty()
	for block: Array in [[0, "Inventaire de " + Net.peek.title], [count, "Le tien"]]:
		var at := cell(block[0] + 9).position + Vector2(0, -16)
		Fonts.halo(self, font, at, block[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Fonts.DARK, 1.6)
		Fonts.write(self, font, at, block[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("f3eee2"))
	for i in count * 2:
		if i < count and waiting:
			continue
		var spot := cell(i)
		var over := not Game.touch and spot.has_point(get_local_mouse_position())
		draw_rect(spot, Color(0.2, 0.2, 0.3, 0.9) if over else Color(0.11, 0.1, 0.16, 0.9))
		draw_rect(spot, Color.WHITE if over else Color("8d86a3", 0.65), false, 1.5)
		var slot := i % count
		if i != _held and not item_in(i).is_empty():
			_icon(item_in(i), spot)
		elif slot >= Game.GEAR and slot < Game.OFFHAND:
			_icon(Game.ARMOR[slot - Game.GEAR], spot)
			draw_rect(spot.grow(-2), Color(0.09, 0.08, 0.14, 0.82))
	if waiting:
		Fonts.write(self, font, cell(9).position + Vector2(0, 90), "Connexion à son jeu…", HORIZONTAL_ALIGNMENT_CENTER, 9 * (CELL + GAP), 20, Color("ffc25c"))
	var help := "Glisse un objet d'un inventaire à l'autre. Hors du cadre, le sien est supprimé." if Game.touch else "Glisse un objet d'un inventaire à l'autre, ou clic droit. Hors du cadre, le sien est supprimé."
	Fonts.write(self, font, Vector2(box.position.x, box.end.y - 24), help, HORIZONTAL_ALIGNMENT_CENTER, WIDE, 15, Color("b5aeca"))
	var hover := cell_at(get_local_mouse_position())
	if _held < 0 and hover >= 0 and not item_in(hover).is_empty():
		Fonts.write(self, font, Vector2(box.position.x, box.end.y - 48), item_in(hover), HORIZONTAL_ALIGNMENT_CENTER, WIDE, 18, Color.WHITE)
	if _held >= 0:
		_icon(item_in(_held), Rect2(get_local_mouse_position() - Vector2.ONE * CELL / 2.0, Vector2.ONE * CELL))


## Le dessin est fait pour les cases plus grandes de l'inventaire.
func _icon(item: String, box: Rect2) -> void:
	var zoom := CELL / Hotbar.CELL
	draw_set_transform(box.position, 0.0, Vector2.ONE * zoom)
	Icons.paint(self, item, Rect2(Vector2.ZERO, Vector2.ONE * Hotbar.CELL))
	draw_set_transform(Vector2.ZERO)
