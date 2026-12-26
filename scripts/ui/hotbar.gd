class_name Hotbar
extends Control
## Les neuf cases en bas de l'écran, la barre de sprint et l'inventaire.
## Les objets sont dans Game.slots : 0 à 8 la barre, 9 à 26 le sac.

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


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	Game.inventory_changed.connect(func() -> void: _name_left = 1.6)


func cell(index: int) -> Rect2:
	if index >= Game.GEAR:
		# À gauche de la barre : casque, plastron, pantalon, bottes, seconde main.
		var second := cell(0).position - Vector2(SPACE + CELL, 0)
		if index == Game.OFFHAND:
			return Rect2(second, Vector2.ONE * CELL)
		# Fermé, les pièces portées se serrent contre celle de droite, sans trou.
		var after := Game.OFFHAND - 1 - index
		if not opened:
			after = 0
			for other in range(index + 1, Game.OFFHAND):
				after += int(not Game.slots[other].is_empty())
		return Rect2(second - Vector2(SPACE + CELL + after * (CELL + GAP), 0), Vector2.ONE * CELL)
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


## Les objets créatifs, avec leur nom.
func catalog_box(index: int) -> Rect2:
	var width := 140.0
	var left := (size.x - PER_ROW * width - (PER_ROW - 1) * GAP) / 2
	return Rect2(Vector2(left + (index % PER_ROW) * (width + GAP), cell(9).position.y + (index / PER_ROW) * (CELL + GAP)), Vector2(width, CELL))


func cell_at(point: Vector2) -> int:
	for i in Game.slots.size() if opened else 9:
		if (i < 9 or i >= Game.GEAR or not catalog_open()) and cell(i).grow(GAP / 2).has_point(point):
			return i
	return -1


## Le cadre du sac et la barre. Lâcher un objet ailleurs le jette.
func panel() -> Rect2:
	var inside := cell(9).merge(cell(26))
	if catalog_open():
		inside = inside.merge(catalog_box(Game.ITEMS.size() - 1)).merge(catalog_box(0)).merge(catalog_box(PER_ROW - 1))
	return inside.grow(16).merge(Rect2(cell(9).position + Vector2(-16, -86), Vector2.ONE))


func outside(point: Vector2) -> bool:
	return not panel().has_point(point) and not cell(Game.GEAR).merge(cell(8)).grow(10).has_point(point)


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
	if visible:
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	if opened:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.08, 0.6))
		draw_rect(panel(), Color(0.05, 0.08, 0.18, 0.75))
		draw_rect(panel(), Color("8fb4f0", 0.5), false, 1.5)
		var top := cell(9).position
		Fonts.write(self, font, top + Vector2(0, -44), "Créatif" if catalog_open() else "Inventaire", HORIZONTAL_ALIGNMENT_LEFT, -1, 30)
		var help := "Touche un objet pour le recevoir." if catalog_open() else "Glisse tes objets. Hors du cadre, ils sont jetés."
		var small := 17
		while small > 10 and font.get_string_size(help, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x > 9 * CELL + 8 * GAP:
			small -= 1
		Fonts.write(self, font, top + Vector2(0, -16), help, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color("c9d8f4"))
		if Net.is_creative(Net.me()):
			var button := creative_button()
			draw_rect(button, Color("2f6fd0"))
			draw_rect(button, Color.WHITE, false, 1.5)
			Fonts.write(self, font, button.position + Vector2(0, 28), "Mon sac" if catalog_open() else "Créatif", HORIZONTAL_ALIGNMENT_CENTER, button.size.x, 20)
		if catalog_open():
			_draw_catalog(font)
		elif Game.items.is_empty():
			Fonts.write(self, font, top + Vector2(0, 2 * (CELL + GAP) + 24), "Ton sac est vide pour l'instant.", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("ffc25c"))
		var side := cell(Game.GEAR)
		Fonts.halo(self, font, side.position + Vector2(0, -10), "Armure", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Fonts.DARK, 1.6)
		Fonts.write(self, font, side.position + Vector2(0, -10), "Armure", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("c9d8f4"))
		var second := cell(Game.OFFHAND)
		var name := "2e main" if Game.touch else "2e main (%s)" % Controls.name_of("swap")
		Fonts.halo(self, font, second.position + Vector2(-60, -10), name, HORIZONTAL_ALIGNMENT_CENTER, CELL + 70, 13, Fonts.DARK, 1.6)
		Fonts.write(self, font, second.position + Vector2(-60, -10), name, HORIZONTAL_ALIGNMENT_CENTER, CELL + 70, 13, Color("c9d8f4"))
	for i in Game.slots.size():
		# Fermé, l'armure et la seconde main ne se montrent qu'occupées.
		if i >= 9 and (not opened or (i < Game.GEAR and catalog_open())) and not (i >= Game.GEAR and not Game.slots[i].is_empty()):
			continue
		var box := cell(i)
		var chosen := i == Game.selected
		draw_rect(box, Color(0.07, 0.11, 0.23, 0.72))
		draw_rect(box, Color.WHITE if chosen else Color("8fb4f0", 0.55), false, 3.0 if chosen else 1.5)
		if i != _held:
			_icon(Game.slots[i], box)
		if i >= Game.GEAR and i < Game.OFFHAND and (Game.slots[i].is_empty() or i == _held):
			_icon(Game.ARMOR[i - Game.GEAR], box)
			draw_rect(box.grow(-2), Color(0.07, 0.11, 0.23, 0.78))

	if _held >= 0:
		_icon(Game.slots[_held], Rect2(get_local_mouse_position() - Vector2.ONE * CELL / 2, Vector2.ONE * CELL))
	var bar := Rect2(cell(0).position + Vector2(0, -20), Vector2(9 * CELL + 8 * GAP, 10))
	if player and is_instance_valid(player):
		if not Net.is_creative(Net.me()):
			draw_rect(bar.grow(2), Color(0.03, 0.05, 0.1, 0.75))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * player.stamina, bar.size.y)), YELLOW)
		if player.unseen() and not opened:
			var spot := bar.position + Vector2(0, -36)
			var state := "Vanish : personne ne te voit" if Net.is_vanished(Net.me()) else "Invisible"
			Fonts.halo(self, font, spot, state, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 18, Fonts.DARK, 1.6)
			Fonts.write(self, font, spot, state, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 18, Color("b9aeff"))
	var item: String = Game.slots[Game.selected]
	if _name_left > 0.0 and not item.is_empty() and not opened:
		var at := bar.position + Vector2(0, -12)
		Fonts.halo(self, font, at, item, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 20, Fonts.DARK, 1.6 * clampf(_name_left, 0, 1))
		Fonts.write(self, font, at, item, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 20, Color(1, 1, 1, clampf(_name_left, 0, 1)))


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
