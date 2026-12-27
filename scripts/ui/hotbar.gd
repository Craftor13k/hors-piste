class_name Hotbar
extends Control
## Les neuf cases en bas de l'écran, la barre de sprint et l'inventaire.
## Les objets sont dans Game.slots : 0 à 8 la barre, 9 à 35 le sac. Ce que tient la
## souris est dans la case Game.CURSOR.
##
## Tab y ouvre une seconde page : tous les objets en créatif, le sac de conversion en
## survie (Pouch). Leurs cases sont numérotées à partir de POUCH et de CATALOG.
##
## Ouvert, un grand cadre de la couleur du rang entoure le personnage, qui en dépasse :
## le rang en haut à gauche, le pseudo et le grade en haut à droite.

const CELL := 58.0
const AIMED := Color(1, 1, 1, 0.25) ## Le fond de la case sous la souris, dans tous les rangements.
const GAP := 6.0
const SPACE := 18.0 ## Entre l'armure et la seconde main, et entre elle et la barre.
const PER_ROW := 15 ## Objets par rangée de l'inventaire créatif.
const POUCH := 1000
const CATALOG := 2000
const YELLOW := Color("ffd52e") ## Barre de sprint.

var player: Player
var alone := false ## Un inventaire sans personnage à pied : la descente.
var opened := false
var catalog := false ## Page des objets du mode créatif, à la place du sac.
var second := false ## Sac de conversion ouvert, au-dessus du sac.
var _from := -1 ## Case où l'on vient de prendre, tant que le bouton reste enfoncé.
var _swept: Array[int] = [] ## Cases déjà traitées en balayant avec Maj.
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
		hero.near = 26.0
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
		at.y -= SPACE + (4 - index / 9) * (CELL + GAP)
	return Rect2(at, Vector2.ONE * CELL)


## Début d'une rangée, inventaire ouvert : 0 la barre, tout en bas, puis le sac.
func _row(number: int) -> Vector2:
	var width := 9 * CELL + 8 * GAP
	var low := frame().end.y - EDGE - 16.0 - CELL
	return Vector2((size.x - width) / 2.0, low if number == 0 else low - SPACE - (4 - number) * (CELL + GAP) + GAP)


## Ouvre la seconde page : « Créatif », ou le sac de conversion.
func creative_button() -> Rect2:
	return Rect2(Vector2(frame().end.x - INSET - 178, frame().position.y + 214), Vector2(178, 42))


func catalog_open() -> bool:
	return opened and catalog and Net.is_creative(Net.me())


## Une case du sac de conversion.
func pouch_box(index: int) -> Rect2:
	return Rect2(_row(1) + Vector2((index % 9) * (CELL + GAP), (index / 9 - 3) * (CELL + GAP) - 40.0), Vector2.ONE * CELL)


func pouch_open() -> bool:
	return opened and second and not Net.is_creative(Net.me())


## Les objets créatifs : toujours quatre rangées, sous les boutons. Plus il y en a, plus
## leurs cases rétrécissent.
func catalog_box(index: int) -> Rect2:
	var across := maxi(PER_ROW, ceili(Game.ITEMS.size() / 4.0))
	var step := PER_ROW * (CELL + GAP) / across
	var left := (size.x - PER_ROW * (CELL + GAP) + GAP) / 2.0
	return Rect2(Vector2(left + (index % across) * step, _row(0).y - SPACE - (4 - index / across) * step + GAP), Vector2.ONE * (step - GAP))


func cell_at(point: Vector2) -> int:
	if catalog_open():
		for i in Game.ITEMS.size():
			if catalog_box(i).grow(GAP / 2).has_point(point):
				return CATALOG + i
	elif pouch_open():
		for i in Pouch.SIZE:
			if pouch_box(i).grow(GAP / 2).has_point(point):
				return POUCH + i
	for i in Game.CURSOR if opened else 9:
		if (i < 9 or i >= Game.GEAR or not catalog_open()) and cell(i).grow(GAP / 2).has_point(point):
			return i
	return -1


func usable() -> bool:
	return alone or (player != null and is_instance_valid(player) and not (player.level and player.level.bare))


func item_in(index: int) -> String:
	if index >= CATALOG:
		return Game.ITEMS[index - CATALOG]
	if index >= POUCH:
		return Account.pouch.slots[index - POUCH]
	return Game.slots[index] if index >= 0 else ""


## Ce que tient la souris.
func held() -> String:
	return Game.slots[Game.CURSOR]


## Lâcher un objet, ou cliquer en le tenant, ailleurs que sur une case le jette.
func outside(point: Vector2) -> bool:
	return cell_at(point) < 0 and not creative_button().has_point(point)


func select(index: int) -> void:
	Game.selected = posmod(index, 9)
	_name_left = 1.6


func open() -> void:
	opened = true
	catalog = false
	second = false
	_from = -1
	Game.ui_open = true
	mouse_filter = MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Sans reprendre la souris si c'est Échap, dans un navigateur : il la relâcherait aussitôt.
func close(grab := true) -> void:
	if not opened:
		return
	opened = false
	_from = -1
	if not Game.let_go():
		Game.item_thrown.emit(Game.CURSOR)
	Game.ui_open = false
	mouse_filter = MOUSE_FILTER_IGNORE
	if not Game.touch and grab:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Tab : la page créative ou le sac de conversion, puis retour à son inventaire.
func turn_page() -> void:
	if Net.is_creative(Net.me()):
		catalog = not catalog
	else:
		second = not second


## Glisser-déposer, ou un clic pour prendre puis un clic pour poser. Clic droit : la
## moitié d'une pile, puis un seul à la fois. Double-clic : réunit les piles. Maj + clic, même en balayant : range vite.
func _gui_input(event: InputEvent) -> void:
	if not opened:
		return
	var move := event as InputEventMouseMotion
	if move:
		if move.shift_pressed and move.button_mask & MOUSE_BUTTON_MASK_LEFT and held().is_empty():
			_sweep(cell_at(move.position))
		return
	var click := event as InputEventMouseButton
	if click == null:
		return
	if click.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		by_button(click, send_to)
		return
	accept_event()
	var index := cell_at(click.position)
	if click.button_index == MOUSE_BUTTON_RIGHT:
		if click.pressed:
			_right(index)
		return
	if click.pressed:
		_swept.clear()
		_from = -1
		if creative_button().has_point(click.position):
			turn_page()
		elif click.shift_pressed and held().is_empty():
			_sweep(index)
		elif index >= CATALOG:
			_conjure(item_in(index))
		elif click.double_click and _gather(index):
			pass
		elif held().is_empty():
			if index >= 0 and not item_in(index).is_empty():
				_put(index, Game.CURSOR)
				_from = index
		elif index >= 0:
			_put(Game.CURSOR, index)
		elif outside(click.position):
			Game.item_thrown.emit(Game.CURSOR)
	elif _from >= 0 and not held().is_empty():
		# Relâché ailleurs, c'était un glisser ; sur place, l'objet reste à la souris.
		if index >= 0 and index < CATALOG and index != _from:
			_put(Game.CURSOR, index)
			if not held().is_empty(): # Échangé, ou refusé : l'autre objet va d'où l'on vient.
				_put(Game.CURSOR, _from)
		elif outside(click.position):
			Game.item_thrown.emit(Game.CURSOR)
		elif index != _from: # La page créative, ou le bouton qui y mène.
			_put(Game.CURSOR, _from)
		_from = -1


## Les cases 1 et 9 sont par défaut sur les boutons du côté de la souris, que ce panneau
## reçoit à la place du jeu : on les traite ici.
static func by_button(click: InputEventMouseButton, send: Callable) -> void:
	for i in 9:
		if click.is_action_pressed("slot_%d" % (i + 1)):
			send.call(i, click.position)


## Double-clic : tout ce qui est pareil rejoint la souris, les plus petites piles d'abord.
func _gather(index: int) -> bool:
	var item := held()
	if item.is_empty() or Game.most(item) < 2 or (index >= 0 and item_in(index) not in ["", item]):
		return false
	var from: Array = range(Game.GEAR) + [Game.OFFHAND]
	if pouch_open():
		from += range(POUCH, POUCH + Pouch.SIZE)
	from = from.filter(func(slot: int) -> bool: return item_in(slot) == item)
	from.sort_custom(func(a: int, b: int) -> bool: return _many(a) < _many(b))
	for slot: int in from:
		_put(slot, Game.CURSOR)
	return true


func _many(index: int) -> int:
	return Account.pouch.count_in(index - POUCH) if index >= POUCH else Game.count_in(index)


## Déplace une case vers une autre, sac de conversion compris.
func _put(from: int, to: int, many := Game.STACK) -> void:
	if from >= POUCH and to >= POUCH:
		Account.pouch.move(from - POUCH, to - POUCH)
	elif from >= POUCH:
		Account.pouch.trade(to, from - POUCH, false, many)
	elif to >= POUCH:
		Account.pouch.trade(from, to - POUCH, true, many)
	else:
		Game.pour(from, to, many)


func _right(index: int) -> void:
	if index >= CATALOG or index < 0:
		return
	if not held().is_empty():
		_put(Game.CURSOR, index, 1)
		return
	var many := _many(index)
	if many > 1:
		_put(index, Game.CURSOR, ceili(many / 2.0))
	elif index < POUCH:
		Game.equip(index)


## Un clic sur la page créative met l'objet au bout de la souris.
func _conjure(item: String) -> void:
	if held() == item and Game.count_in(Game.CURSOR) >= Game.most(item):
		return
	if not held().is_empty() and held() != item:
		_destroy(Game.CURSOR)
	Game.fill(Game.CURSOR, item, Game.count_in(Game.CURSOR) + 1)
	Game.item_wanted.emit(item)
	Game.inventory_changed.emit()


## De la page créative à cette case : s'ajoute à ce qui est pareil, remplace le reste.
func _send(item: String, slot: int) -> void:
	if not Game.fits(item, slot) or (Game.slots[slot] == item and Game.count_in(slot) >= Game.most(item)):
		return
	if Game.slots[slot] != item:
		_destroy(slot)
	Game.fill(slot, item, Game.count_in(slot) + 1)
	Game.item_wanted.emit(item)
	Game.inventory_changed.emit()


## Maj + clic sur la page créative : l'objet file dans la barre, sinon dans le sac.
func _quick_out(item: String) -> void:
	for place: Array in [range(9), range(9, Game.GEAR)]:
		for slot: int in place:
			if Game.slots[slot] == item and Game.count_in(slot) < Game.most(item):
				_send(item, slot)
				return
	for slot in Game.GEAR:
		if Game.slots[slot].is_empty():
			_send(item, slot)
			return


## Supprime toute une case : page créative ouverte seulement.
func _destroy(slot: int) -> void:
	var item := Game.slots[slot]
	if item.is_empty():
		return
	Net.request("stow", [Game.ITEMS.find(item), Game.count_in(slot)])
	Game.fill(slot, "", 0)
	Game.inventory_changed.emit()


## Maj + clic, ou Maj et le bouton enfoncé en passant dessus.
func _sweep(index: int) -> void:
	if index < 0 or index in _swept:
		return
	_swept.append(index)
	if item_in(index).is_empty():
		return
	if index >= CATALOG:
		_quick_out(item_in(index))
	elif index >= POUCH:
		Account.pouch.quick_out(index - POUCH)
	elif catalog_open():
		_destroy(index)
	elif pouch_open():
		Account.pouch.quick(index)
	else:
		var before := Game.slots.duplicate()
		Game.quick(index)
		# Il ne repart pas de là où il vient d'arriver.
		for slot in Game.CURSOR:
			if Game.slots[slot] != before[slot] and slot not in _swept:
				_swept.append(slot)


## Une touche de case, inventaire ouvert : échange la case visée et celle-là.
func send_to(slot: int, point := get_local_mouse_position()) -> void:
	var index := cell_at(point)
	if index >= CATALOG:
		_send(item_in(index), slot)
	elif index >= POUCH:
		Account.pouch.trade(slot, index - POUCH, Account.pouch.slots[index - POUCH].is_empty())
	elif index >= 0 and index < CATALOG and index != slot:
		Game.swap_slots(index, slot)


func _process(dt: float) -> void:
	_name_left -= dt
	if _back.visible != opened:
		_back.visible = opened
	hero.visible = opened and not pouch_open()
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
		var button := creative_button()
		var page := "Mon sac" if catalog_open() or pouch_open() else ("Créatif" if Net.is_creative(Net.me()) else "Sac de conversion")
		if not Game.touch:
			page += " (%s)" % Controls.name_of("second_bag")
		var letters := 17
		while letters > 9 and font.get_string_size(page, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > button.size.x - 14.0:
			letters -= 1
		_plate(button, Color("1b1826", 0.92), Tiers.color(tier()))
		Fonts.write(self, font, button.position + Vector2(0, 28), page, HORIZONTAL_ALIGNMENT_CENTER, button.size.x, letters)
		if catalog_open():
			_draw_catalog(font)
		elif pouch_open():
			_draw_pouch(font)
		elif Game.items.is_empty():
			var empty := cell(9).position + Vector2(0, -12)
			Fonts.halo(self, font, empty, "Ton sac est vide pour l'instant.", HORIZONTAL_ALIGNMENT_CENTER, 9 * CELL + 8 * GAP, 15, Fonts.DARK, 1.6)
			Fonts.write(self, font, empty, "Ton sac est vide pour l'instant.", HORIZONTAL_ALIGNMENT_CENTER, 9 * CELL + 8 * GAP, 15, Color("ffc25c"))
		var side := cell(Game.GEAR)
		Fonts.halo(self, font, side.position + Vector2(0, -10), "Armure", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Fonts.DARK, 1.6)
		Fonts.write(self, font, side.position + Vector2(0, -10), "Armure", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("c9d8f4"))
		var other := cell(Game.OFFHAND)
		var name := "2e main" if Game.touch else "2e main (%s)" % Controls.name_of("swap")
		Fonts.halo(self, font, other.position + Vector2(-70, -10), name, HORIZONTAL_ALIGNMENT_RIGHT, CELL + 70, 13, Fonts.DARK, 1.6)
		Fonts.write(self, font, other.position + Vector2(-70, -10), name, HORIZONTAL_ALIGNMENT_RIGHT, CELL + 70, 13, Color("c9d8f4"))
	for i in Game.CURSOR:
		# Fermé, l'armure et la seconde main ne se montrent qu'occupées.
		if i >= 9 and (not opened or (i < Game.GEAR and catalog_open())) and not (i >= Game.GEAR and not Game.slots[i].is_empty()):
			continue
		var box := cell(i)
		var chosen := i == Game.selected
		var aimed := opened and not Game.touch and box.has_point(get_local_mouse_position())
		draw_rect(box, AIMED if aimed else (Color(0.11, 0.1, 0.16, 0.74) if opened else Color(0.07, 0.11, 0.23, 0.72)))
		var line := Color("8d86a3", 0.65) if opened else Color("8fb4f0", 0.55)
		draw_rect(box, Color.WHITE if chosen else line, false, 3.0 if chosen else 1.5)
		_pile(font, Game.slots[i], Game.count_in(i), box)
		if i >= Game.GEAR and i < Game.OFFHAND and Game.slots[i].is_empty():
			_icon(Game.ARMOR[i - Game.GEAR], box)
			draw_rect(box.grow(-2), Color(0.07, 0.11, 0.23, 0.78))

	if opened:
		var over := cell_at(get_local_mouse_position())
		if held().is_empty() and over >= 0 and not item_in(over).is_empty() and not Game.touch:
			var spot := get_local_mouse_position() + Vector2(16, -12)
			spot.x = minf(spot.x, size.x - font.get_string_size(item_in(over), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x - 20.0)
			Fonts.halo(self, font, spot, item_in(over), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Fonts.DARK, 2.0)
			Fonts.write(self, font, spot, item_in(over), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
		_pile(font, held(), Game.count_in(Game.CURSOR), Rect2(get_local_mouse_position() - Vector2.ONE * CELL / 2, Vector2.ONE * CELL))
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
	var room := box.size.x / 2.0 - INSET - (165.0 if not pouch_open() else 300.0)
	var letters := 48
	while letters > 16 and font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > room:
		letters -= 1
	var at := Vector2(right - room, badge.end.y + 14 + font.get_ascent(letters))
	Fonts.halo(self, font, at, name, HORIZONTAL_ALIGNMENT_RIGHT, room, letters, Fonts.LIGHT, 0.7)
	Fonts.write(self, font, at, name, HORIZONTAL_ALIGNMENT_RIGHT, room, letters, Color("f3eee2"))
	var help := ["Maj + clic, ou 1 à 9 : l'envoyer", "dans la barre. Maj + clic dans", "la barre : supprimer."] if catalog_open() else (["Ce sac te suit", "de partie en partie."] if pouch_open() else ["Glisse tes objets.", "Hors d'une case, ils sont jetés."])
	for i in help.size():
		Fonts.write(self, font, Vector2(right - room, badge.end.y + 98 + i * 21), help[i], HORIZONTAL_ALIGNMENT_RIGHT, room, 15, Color("b5aeca"))


func _draw_catalog(_font: Font) -> void:
	for i in Game.ITEMS.size():
		_box(catalog_box(i))
		_icon(Game.ITEMS[i], catalog_box(i))


func _draw_pouch(font: Font) -> void:
	var at := pouch_box(0).position + Vector2(0, -14)
	Fonts.halo(self, font, at, "Sac de conversion", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Fonts.DARK, 1.6)
	Fonts.write(self, font, at, "Sac de conversion", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("ffc25c"))
	for i in Pouch.SIZE:
		_box(pouch_box(i))
		_pile(font, Account.pouch.slots[i], Account.pouch.count_in(i), pouch_box(i))


func _box(box: Rect2) -> void:
	var over := not Game.touch and box.has_point(get_local_mouse_position())
	draw_rect(box, AIMED if over else Color(0.07, 0.11, 0.23, 0.85))
	draw_rect(box, Color.WHITE if over else Color("8fb4f0", 0.55), false, 1.5)


## Un objet, et combien il y en a.
func _pile(font: Font, item: String, many: int, box: Rect2) -> void:
	_icon(item, box)
	if many > 1:
		var at := Vector2(box.position.x, box.end.y - 6)
		Fonts.halo(self, font, at, str(many), HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 5, 18, Fonts.DARK, 1.6)
		Fonts.write(self, font, at, str(many), HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 5, 18, Color.WHITE)


func _icon(item: String, box: Rect2) -> void:
	Icons.paint(self, item, box)
