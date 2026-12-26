class_name Hotbar
extends Control
## Les neuf cases en bas de l'écran, la barre de sprint et l'inventaire.
## Les objets sont dans Game.slots : 0 à 8 la barre, 9 à 26 le sac.
##
## Ouvert, un grand cadre de la couleur du rang entoure le personnage, qui en dépasse :
## le rang en haut à gauche, le pseudo et le grade en haut à droite.

const CELL := 58.0
const GAP := 6.0
const SPACE := 18.0 ## Entre l'armure et la seconde main, et entre elle et la barre.
const PER_ROW := 6 ## Objets par rangée de l'inventaire créatif.
const YELLOW := Color("ffd52e") ## Barre de sprint.

var player: Player
var opened := false
var catalog := false ## Page des objets du mode créatif, à la place du sac.
var _held := -1 ## Case dont l'objet est au bout du doigt.
var _name_left := 0.0
var _back := Control.new() ## Le cadre, derrière mon personnage.
var hero := HeroView.new() ## Moi, avec mon armure, derrière les cases.


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	for behind: Control in [_back, hero]:
		behind.show_behind_parent = true
		behind.visible = false
		hero.near = 23.0
		hero.armored = true
		hero.greeting = false
		add_child(behind)
		behind.mouse_filter = MOUSE_FILTER_IGNORE
	_back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_back.draw.connect(_draw_frame)
	Game.inventory_changed.connect(func() -> void: _name_left = 1.6)


const EDGE := 12.0 ## Épaisseur du cadre.
const INSET := 34.0


## Le cadre de l'inventaire.
func frame() -> Rect2:
	var wide := minf(size.x - 60.0, 1190.0)
	var top := 74.0
	return Rect2((size.x - wide) / 2.0, top, wide, size.y - top - 22.0)


func cell(index: int) -> Rect2:
	var width := 9 * CELL + 8 * GAP
	if opened:
		var box := frame()
		if index == Game.OFFHAND: # À droite, en face de l'armure.
			return Rect2(box.end.x - INSET - CELL, _row(0).y, CELL, CELL)
		if index >= Game.GEAR: # À gauche, de haut en bas : casque, plastron, pantalon, bottes.
			return Rect2(box.position.x + INSET, _row(0).y - (Game.OFFHAND - 1 - index) * (CELL + GAP), CELL, CELL)
		return Rect2(_row(index / 9) + Vector2((index % 9) * (CELL + GAP), 0), Vector2.ONE * CELL)
	if index >= Game.GEAR:
		# À gauche de la barre : casque, plastron, pantalon, bottes, seconde main.
		var second := cell(0).position - Vector2(SPACE + CELL, 0)
		if index == Game.OFFHAND:
			return Rect2(second, Vector2.ONE * CELL)
		# Les pièces portées se serrent contre celle de droite, sans trou.
		var after := 0
		for other in range(index + 1, Game.OFFHAND):
			after += int(not Game.slots[other].is_empty())
		return Rect2(second - Vector2(SPACE + CELL + after * (CELL + GAP), 0), Vector2.ONE * CELL)
	var at := Vector2((size.x - width) / 2 + (index % 9) * (CELL + GAP), size.y - CELL - 12)
	if index >= 9:
		at.y -= SPACE + (3 - index / 9) * (CELL + GAP)
	return Rect2(at, Vector2.ONE * CELL)


## Début d'une rangée, inventaire ouvert : 0 la barre, tout en bas, puis le sac.
func _row(number: int) -> Vector2:
	var width := 9 * CELL + 8 * GAP
	var low := frame().end.y - EDGE - 16.0 - CELL
	return Vector2((size.x - width) / 2.0, low if number == 0 else low - SPACE - (3 - number) * (CELL + GAP) + GAP)


## Le bouton « Créatif » n'existe que dans ce mode.
func creative_button() -> Rect2:
	return Rect2(Vector2(frame().end.x - INSET - 122, frame().position.y + 214), Vector2(122, 42))


func catalog_open() -> bool:
	return opened and catalog and Net.is_creative(Net.me())


## Les objets créatifs, avec leur nom.
func catalog_box(index: int) -> Rect2:
	var width := 140.0
	var left := cell(Game.GEAR).end.x + 22.0 + maxf(0.0, frame().size.x - 1190.0) / 2.0
	var rows := ceili(Game.ITEMS.size() / float(PER_ROW))
	return Rect2(Vector2(left + (index % PER_ROW) * (width + GAP), _row(0).y - SPACE - (rows - index / PER_ROW) * (CELL + GAP) + GAP), Vector2(width, CELL))


func cell_at(point: Vector2) -> int:
	for i in Game.slots.size() if opened else 9:
		if (i < 9 or i >= Game.GEAR or not catalog_open()) and cell(i).grow(GAP / 2).has_point(point):
			return i
	return -1


## Lâcher un objet hors du cadre le jette.
func outside(point: Vector2) -> bool:
	return not frame().has_point(point)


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


## Sans reprendre la souris si c'est Échap, dans un navigateur : il la relâcherait aussitôt.
func close(grab := true) -> void:
	if not opened:
		return
	opened = false
	_held = -1
	Game.ui_open = false
	mouse_filter = MOUSE_FILTER_IGNORE
	if not Game.touch and grab:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Glisser-déposer, ou un clic pour prendre puis un clic pour poser.
func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if opened and click and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT and _held < 0:
		accept_event()
		var piece := cell_at(click.position)
		if piece >= 0:
			Game.equip(piece)
		return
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
	if _back.visible != opened:
		_back.visible = opened
		hero.visible = opened
	if opened:
		# Sa tête dépasse du cadre, et ses pieds touchent presque le bas.
		hero.position = Vector2(size.x / 2.0 - size.y * 0.45, 0)
		hero.size = Vector2(size.y * 0.9, size.y - 4.0)
		_back.queue_redraw()
	if visible:
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	if opened:
		_draw_names(font)
		if Net.is_creative(Net.me()):
			var button := creative_button()
			_plate(button, Color("1b1826", 0.92), Tiers.color(tier()))
			Fonts.write(self, font, button.position + Vector2(0, 28), "Mon sac" if catalog_open() else "Créatif", HORIZONTAL_ALIGNMENT_CENTER, button.size.x, 17)
		if catalog_open():
			_draw_catalog(font)
		elif Game.items.is_empty():
			var empty := cell(9).position + Vector2(0, -12)
			Fonts.halo(self, font, empty, "Ton sac est vide pour l'instant.", HORIZONTAL_ALIGNMENT_CENTER, 9 * CELL + 8 * GAP, 15, Fonts.DARK, 1.6)
			Fonts.write(self, font, empty, "Ton sac est vide pour l'instant.", HORIZONTAL_ALIGNMENT_CENTER, 9 * CELL + 8 * GAP, 15, Color("ffc25c"))
		var side := cell(Game.GEAR)
		Fonts.halo(self, font, side.position + Vector2(0, -10), "Armure", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Fonts.DARK, 1.6)
		Fonts.write(self, font, side.position + Vector2(0, -10), "Armure", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("c9d8f4"))
		var second := cell(Game.OFFHAND)
		var name := "2e main" if Game.touch else "2e main (%s)" % Controls.name_of("swap")
		Fonts.halo(self, font, second.position + Vector2(-70, -10), name, HORIZONTAL_ALIGNMENT_RIGHT, CELL + 70, 13, Fonts.DARK, 1.6)
		Fonts.write(self, font, second.position + Vector2(-70, -10), name, HORIZONTAL_ALIGNMENT_RIGHT, CELL + 70, 13, Color("c9d8f4"))
	for i in Game.slots.size():
		# Fermé, l'armure et la seconde main ne se montrent qu'occupées.
		if i >= 9 and (not opened or (i < Game.GEAR and catalog_open())) and not (i >= Game.GEAR and not Game.slots[i].is_empty()):
			continue
		var box := cell(i)
		var chosen := i == Game.selected
		draw_rect(box, Color(0.11, 0.1, 0.16, 0.74) if opened else Color(0.07, 0.11, 0.23, 0.72))
		var line := Color("8d86a3", 0.65) if opened else Color("8fb4f0", 0.55)
		draw_rect(box, Color.WHITE if chosen else line, false, 3.0 if chosen else 1.5)
		if i != _held:
			_icon(Game.slots[i], box)
		if i >= Game.GEAR and i < Game.OFFHAND and (Game.slots[i].is_empty() or i == _held):
			_icon(Game.ARMOR[i - Game.GEAR], box)
			draw_rect(box.grow(-2), Color(0.07, 0.11, 0.23, 0.78))

	if _held >= 0:
		_icon(Game.slots[_held], Rect2(get_local_mouse_position() - Vector2.ONE * CELL / 2, Vector2.ONE * CELL))
	var bar := Rect2(cell(0).position + Vector2(0, -20), Vector2(9 * CELL + 8 * GAP, 10))
	if player and is_instance_valid(player) and not opened:
		if not Net.is_creative(Net.me()):
			draw_rect(bar.grow(2), Color(0.03, 0.05, 0.1, 0.75))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * player.stamina, bar.size.y)), YELLOW)
		if player.unseen():
			var spot := bar.position + Vector2(0, -36)
			var state := "Vanish : personne ne te voit" if Net.is_vanished(Net.me()) else "Invisible"
			Fonts.halo(self, font, spot, state, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 18, Fonts.DARK, 1.6)
			Fonts.write(self, font, spot, state, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 18, Color("b9aeff"))
	var item: String = Game.slots[Game.selected]
	if _name_left > 0.0 and not item.is_empty() and not opened:
		var at := bar.position + Vector2(0, -12)
		Fonts.halo(self, font, at, item, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 20, Fonts.DARK, 1.6 * clampf(_name_left, 0, 1))
		Fonts.write(self, font, at, item, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 20, Color(1, 1, 1, clampf(_name_left, 0, 1)))


func tier() -> int:
	return Net.tier(Net.me())


## Le fond, et le cadre épais de la couleur du rang.
func _draw_frame() -> void:
	_back.draw_rect(Rect2(Vector2.ZERO, size), Color(0.045, 0.04, 0.07, 0.8))
	var box := frame()
	var tint := Tiers.color(tier())
	var style := StyleBoxFlat.new()
	style.bg_color = Color("16141e")
	style.border_color = tint
	style.set_border_width_all(int(EDGE))
	style.set_corner_radius_all(16)
	style.shadow_color = Color(tint, 0.22)
	style.shadow_size = 26
	_back.draw_style_box(style, box)
	var inside := box.grow(-EDGE)
	# De larges bandes à peine plus claires, et la lueur du rang derrière le personnage.
	for i in 6:
		_back.draw_rect(Rect2(inside.position.x + inside.size.x * i / 6.0, inside.position.y, inside.size.x / 12.0, inside.size.y), Color(1, 1, 1, 0.018))
	_back.draw_texture_rect(_glow(), Rect2(size.x / 2.0 - 330, inside.position.y, 660, inside.size.y), false, Color(tint, 0.3))


static var _round: GradientTexture2D


static func _glow() -> Texture2D:
	if _round == null:
		var fade := Gradient.new()
		fade.set_color(0, Color.WHITE)
		fade.set_color(1, Color(1, 1, 1, 0))
		_round = GradientTexture2D.new()
		_round.gradient = fade
		_round.fill = GradientTexture2D.FILL_RADIAL
		_round.fill_from = Vector2(0.5, 0.5)
		_round.fill_to = Vector2(1.0, 0.5)
		_round.width = 128
		_round.height = 128
	return _round


## Une plaque au coin coupé, comme les boutons des menus.
func _plate(box: Rect2, fill: Color, edge: Color) -> void:
	var cut := 11.0
	var shape := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), Vector2(box.end.x, box.end.y - cut), Vector2(box.end.x - cut, box.end.y), Vector2(box.position.x, box.end.y)])
	draw_colored_polygon(shape, fill)
	shape.append(box.position)
	draw_polyline(shape, edge, 2.0, true)


## Le rang à gauche ; à droite, le grade dans sa plaque, puis le pseudo et l'aide.
func _draw_names(font: Font) -> void:
	var box := frame()
	var tint := Tiers.color(tier())
	var left := box.position + Vector2(INSET, 0)
	Fonts.write(self, font, left + Vector2(2, 52), "Rang", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("a9a2bd"))
	Fonts.halo(self, font, left + Vector2(0, 116), Tiers.title(tier()), HORIZONTAL_ALIGNMENT_LEFT, -1, 66, tint, 1.3)
	Fonts.write(self, font, left + Vector2(0, 116), Tiers.title(tier()), HORIZONTAL_ALIGNMENT_LEFT, -1, 66, tint)
	var right := box.end.x - INSET
	var admin := Net.is_admin(Net.me())
	var grade := Tiers.BADGE if admin else "JOUEUR"
	var wide := font.get_string_size(grade, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var badge := Rect2(right - wide - 32, box.position.y + 32, wide + 32, 36)
	_plate(badge, Color("2a0508") if admin else Color("232032"), Tiers.red(0.0) if admin else tint)
	draw_rect(Rect2(badge.position, Vector2(5, badge.size.y)), Tiers.red(0.0) if admin else tint)
	var x := badge.position.x + 17
	for i in grade.length():
		Fonts.write(self, font, Vector2(x, badge.position.y + 26), grade[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Tiers.red(i / (grade.length() - 1.0)) if admin else Color("eee9f8"))
		x += font.get_string_size(grade[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	# Le pseudo rétrécit s'il est long : il ne doit pas passer sur le personnage.
	var name := Net.title(Net.me())
	var room := box.size.x / 2.0 - INSET - 165.0
	var letters := 48
	while letters > 16 and font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > room:
		letters -= 1
	var at := Vector2(right - room, badge.end.y + 14 + font.get_ascent(letters))
	Fonts.halo(self, font, at, name, HORIZONTAL_ALIGNMENT_RIGHT, room, letters, Fonts.LIGHT, 0.7)
	Fonts.write(self, font, at, name, HORIZONTAL_ALIGNMENT_RIGHT, room, letters, Color("f3eee2"))
	var help := ["Touche un objet", "pour le recevoir."] if catalog_open() else ["Glisse tes objets.", "Hors du cadre, ils sont jetés."]
	for i in help.size():
		Fonts.write(self, font, Vector2(right - room, badge.end.y + 98 + i * 21), help[i], HORIZONTAL_ALIGNMENT_RIGHT, room, 15, Color("b5aeca"))


func _draw_catalog(font: Font) -> void:
	for i in Game.ITEMS.size():
		var box := catalog_box(i)
		var over := not Game.touch and box.has_point(get_local_mouse_position())
		draw_rect(box, Color(0.07, 0.11, 0.23, 0.85) if not over else Color(0.16, 0.26, 0.5, 0.9))
		draw_rect(box, Color.WHITE if over else Color("8fb4f0", 0.55), false, 1.5)
		_icon(Game.ITEMS[i], Rect2(box.position, Vector2.ONE * CELL))
		# Sur deux lignes au besoin, coupé à un espace.
		var room := box.size.x - CELL - 6
		var lines: Array[String] = [Game.ITEMS[i]]
		var cut := Game.ITEMS[i].rfind(" ")
		if cut > 0 and font.get_string_size(Game.ITEMS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > room:
			lines = [Game.ITEMS[i].left(cut), Game.ITEMS[i].substr(cut + 1)]
		var letters := 15
		while letters > 8 and lines.any(func(line: String) -> bool: return font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > room):
			letters -= 1
		for k in lines.size():
			Fonts.write(self, font, box.position + Vector2(CELL + 2, 35 + (k - (lines.size() - 1) / 2.0) * (letters + 3)), lines[k], HORIZONTAL_ALIGNMENT_LEFT, -1, letters)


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
		Game.PORTALS:
			draw_arc(c + Vector2(-9, -5), 8, 0, TAU, 20, Portals.COLORS[0], 3.0, true)
			draw_arc(c + Vector2(10, -5), 8, 0, TAU, 20, Portals.COLORS[1], 3.0, true)
			draw_line(c + Vector2(-12, 13), c + Vector2(12, 9), Color("eef2f6"), 7.0, true)
			draw_line(c + Vector2(6, 11), c + Vector2(9, 18), Color("9aa6b5"), 4.0, true)
		"Casque":
			var steel := Color("8fa3bd")
			draw_circle(c + Vector2(0, -2), 15, steel)
			draw_rect(Rect2(c + Vector2(-15, -2), Vector2(30, 13)), steel)
			draw_rect(Rect2(c + Vector2(-9, 1), Vector2(18, 10)), Color("22304f"))
			draw_line(c + Vector2(0, -18), c + Vector2(0, 0), Color("e0ad45"), 4.0)
		"Plastron":
			draw_colored_polygon([c + Vector2(-18, -13), c + Vector2(-7, -15), c + Vector2(0, -9), c + Vector2(7, -15), c + Vector2(18, -13), c + Vector2(17, -2), c + Vector2(12, -2), c + Vector2(11, 14), c + Vector2(-11, 14), c + Vector2(-12, -2), c + Vector2(-17, -2)], Color("8fa3bd"))
			draw_line(c + Vector2(0, -8), c + Vector2(0, 13), Color("e0ad45"), 3.0)
		"Pantalon":
			draw_colored_polygon([c + Vector2(-12, -15), c + Vector2(12, -15), c + Vector2(14, 14), c + Vector2(4, 14), c + Vector2(0, -3), c + Vector2(-4, 14), c + Vector2(-14, 14)], Color("8fa3bd"))
			draw_line(c + Vector2(-12, -14), c + Vector2(12, -14), Color("e0ad45"), 4.0)
		"Bottes":
			for x: float in [-10.0, 10.0]:
				draw_rect(Rect2(c + Vector2(x - 5, -11), Vector2(10, 18)), Color("8fa3bd"))
				draw_rect(Rect2(c + Vector2(x - 8, 5), Vector2(14, 8)), Color("76899f"))
				draw_line(c + Vector2(x - 5, -11), c + Vector2(x + 5, -11), Color("e0ad45"), 3.0)
		Game.SKIS:
			for x: float in [-1.0, 1.0]:
				draw_line(c + Vector2(-14 * x, 16), c + Vector2(9 * x, -12), Color("1fc7b6"), 5.0, true)
				draw_line(c + Vector2(9 * x, -12), c + Vector2(15 * x, -17), Color("ff7a1a"), 5.0, true)
				draw_line(c + Vector2(-7 * x, 7), c + Vector2(-1 * x, 0), Color("20242c"), 7.0, true)
		Game.GRAVITY:
			draw_line(c + Vector2(-17, 12), c + Vector2(5, 1), Color("39424e"), 9.0, true)
			draw_line(c + Vector2(-9, 9), c + Vector2(-6, 18), Color("20242c"), 5.0, true)
			for y: float in [-1.0, 1.0]:
				draw_line(c + Vector2(4, 1), c + Vector2(10 + 3 * y, -4 + 7 * y), Color("cfd8e4"), 3.0, true)
			draw_circle(c + Vector2(11, -3), 9.0, Color(GravityGun.COLORS[0], 0.35))
			draw_circle(c + Vector2(11, -3), 5.0, GravityGun.COLORS[0])
			draw_circle(c + Vector2(11, -3), 2.4, GravityGun.PALE[0])
		Game.SNIPER:
			draw_line(c + Vector2(-22, 7), c + Vector2(22, -9), Color("c3ccd8"), 3.0, true)
			draw_line(c + Vector2(-22, 9), c + Vector2(-2, 2), Color("56606e"), 8.0, true)
			draw_line(c + Vector2(-6, 6), c + Vector2(-3, 14), Color("39424e"), 4.0, true)
			draw_line(c + Vector2(-8, -5), c + Vector2(6, -10), Color("20242c"), 6.0, true)
			draw_line(c + Vector2(-20, 5), c + Vector2(4, -4), Color("ffb02e"), 1.5, true)
		Game.JAR, Game.LIT_JAR:
			draw_rect(Rect2(c + Vector2(-11, -9), Vector2(22, 24)), Color("a9d6e8", 0.42))
			draw_rect(Rect2(c + Vector2(-11, -9), Vector2(22, 24)), Color("e4f5fc"), false, 1.6)
			draw_rect(Rect2(c + Vector2(-9, -16), Vector2(18, 7)), Color("c98d4a"))
			if item == Game.LIT_JAR:
				draw_circle(c + Vector2(0, 3), 11.0, Color(Fireflies.GLOW, 0.3))
				for spot: Vector2 in [Vector2(-5, 7), Vector2(4, 1), Vector2(-2, -3), Vector2(6, 10)]:
					draw_circle(c + spot, 2.4, Fireflies.GLOW)
		_ when Game.VEHICLES.has(item):
			_vehicle_icon(item, c)
		_:
			Fonts.write(self, get_theme_default_font(), box.position + Vector2(0, 38), item.left(3), HORIZONTAL_ALIGNMENT_CENTER, CELL, 18)


func _vehicle_icon(item: String, c: Vector2) -> void:
	var rims := func(spots: Array, radius: float) -> void:
		for x: float in spots:
			draw_circle(c + Vector2(x, 10), radius, Color("1a1d24"))
			draw_arc(c + Vector2(x, 10), radius, 0, TAU, 18, Color("b8c0ca"), 2.0, true)
	match item:
		"Moto", "Vélo":
			var tint := Color("d8342c") if item == "Moto" else Color("2f9e8f")
			var thick := 6.0 if item == "Moto" else 3.0
			draw_polyline([c + Vector2(-14, 10), c + Vector2(-8, -3), c + Vector2(8, -3), c + Vector2(1, 9), c + Vector2(-8, -3)], tint, thick, true)
			draw_polyline([c + Vector2(14, 10), c + Vector2(8, -8), c + Vector2(13, -12)], Color("9aa2ad"), 3.0, true)
			draw_line(c + Vector2(-13, -6), c + Vector2(-3, -6), Color("e7d8bd"), 4.0, true)
			rims.call([-14.0, 14.0], 7.5)
		"Tank":
			draw_line(c + Vector2(-2, -8), c + Vector2(22, -10), Color("39424e"), 4.0, true)
			draw_rect(Rect2(c + Vector2(-10, -13), Vector2(17, 10)), Color("6f7f4a"))
			draw_rect(Rect2(c + Vector2(-19, -4), Vector2(37, 8)), Color("7d8f55"))
			draw_line(c + Vector2(-14, 9), c + Vector2(14, 9), Color("1a1d24"), 14.0)
			for x: float in [-14.0, 14.0]:
				draw_circle(c + Vector2(x, 9), 7, Color("1a1d24"))
			for x: float in [-13.0, -4.5, 4.5, 13.0]:
				draw_circle(c + Vector2(x, 9), 3, Color("b8c0ca"))
		"Voiture":
			draw_colored_polygon([c + Vector2(-20, 8), c + Vector2(-19, -2), c + Vector2(-9, -4), c + Vector2(-4, -13), c + Vector2(8, -13), c + Vector2(13, -3), c + Vector2(20, 0), c + Vector2(20, 8)], Color("d8342c"))
			draw_colored_polygon([c + Vector2(-5, -4), c + Vector2(-2, -10), c + Vector2(6, -10), c + Vector2(9, -4)], Color("a9d9e8"))
			rims.call([-11.0, 11.0], 5.5)
		"Car":
			draw_rect(Rect2(c + Vector2(-21, -13), Vector2(42, 22)), Color("e8b52e"))
			for i in 4:
				draw_rect(Rect2(c + Vector2(-18 + i * 9.5, -9), Vector2(7, 8)), Color("a9d9e8"))
			rims.call([-12.0, 12.0], 5.0)
		"Cheval":
			var coat := Color("a5683e")
			draw_colored_polygon([c + Vector2(-14, -4), c + Vector2(6, -4), c + Vector2(11, -17), c + Vector2(20, -10), c + Vector2(18, -6), c + Vector2(13, -8), c + Vector2(10, 5), c + Vector2(-13, 5)], coat)
			for x: float in [-12.0, -7.0, 4.0, 9.0]:
				draw_line(c + Vector2(x, 4), c + Vector2(x, 17), coat.darkened(0.2), 3.0)
			draw_line(c + Vector2(-14, -3), c + Vector2(-19, 8), Color("3a2418"), 3.0, true)
		"Bateau":
			draw_colored_polygon([c + Vector2(-20, 2), c + Vector2(21, 2), c + Vector2(13, 14), c + Vector2(-15, 14)], Color("f4f7fb"))
			draw_line(c + Vector2(-20, 2), c + Vector2(21, 2), Color("9a5f38"), 3.0)
			draw_rect(Rect2(c + Vector2(-8, -9), Vector2(14, 10)), Color("a9d9e8"))
		"Dauphin":
			var skin := Color("6d9ac0")
			draw_colored_polygon([c + Vector2(-19, 10), c + Vector2(-9, -5), c + Vector2(5, -11), c + Vector2(15, -5), c + Vector2(22, 1), c + Vector2(12, 3), c + Vector2(0, 2), c + Vector2(-10, 9)], skin)
			draw_colored_polygon([c + Vector2(-4, -8), c + Vector2(-9, -17), c + Vector2(3, -10)], skin.darkened(0.15))
			draw_colored_polygon([c + Vector2(-19, 10), c + Vector2(-22, 3), c + Vector2(-12, 8), c + Vector2(-13, 17)], skin.darkened(0.15))
			draw_circle(c + Vector2(13, -3), 1.6, Color("10141a"))
		"Sous-marin":
			draw_circle(c + Vector2(-11, 3), 9, Color("f2c230"))
			draw_circle(c + Vector2(11, 3), 9, Color("f2c230"))
			draw_rect(Rect2(c + Vector2(-11, -6), Vector2(22, 18)), Color("f2c230"))
			draw_rect(Rect2(c + Vector2(-5, -13), Vector2(11, 8)), Color("d9a51f"))
			for x: float in [-9.0, 0.0, 9.0]:
				draw_circle(c + Vector2(x, 3), 3, Color("bfeaf5"))
		"Avion":
			draw_line(c + Vector2(-19, 0), c + Vector2(17, 0), Color("2f6fd0"), 8.0, true)
			draw_colored_polygon([c + Vector2(6, 0), c + Vector2(-3, 18), c + Vector2(-9, 18), c + Vector2(-5, 0), c + Vector2(-9, -18), c + Vector2(-3, -18)], Color("f2ead6"))
			draw_line(c + Vector2(-17, -8), c + Vector2(-17, 8), Color("d8342c"), 4.0)
			draw_line(c + Vector2(20, -7), c + Vector2(20, 7), Color("6b4a2e"), 2.5)
		"Hélicoptère":
			draw_circle(c + Vector2(6, 3), 10, Color("3d8f5a"))
			draw_line(c + Vector2(0, 0), c + Vector2(-20, -3), Color("3d8f5a"), 4.0, true)
			draw_circle(c + Vector2(10, 1), 5, Color("a9d9e8"))
			draw_line(c + Vector2(-14, -13), c + Vector2(22, -13), Color("dfe5ea"), 3.0)
			draw_line(c + Vector2(6, -13), c + Vector2(6, -6), Color("9aa2ad"), 3.0)
			draw_line(c + Vector2(-5, 17), c + Vector2(17, 17), Color("9aa2ad"), 2.5)
