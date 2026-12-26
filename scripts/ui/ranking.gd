class_name Ranking
extends VBoxContainer
## Le classement de tous les joueurs, un étage par rang (Tiers). Un admin y range
## les joueurs en les faisant glisser d'un étage à l'autre, à la souris ou au doigt.
## Le serveur vérifie qu'il est admin : lui seul reçoit les numéros des joueurs.

signal note(text: String)

const HIGH := 38.0
const EDGE := 46.0 ## Près du haut ou du bas, la liste défile pendant qu'on glisse.

var list: Array = []
var rows: Array[Row] = []
var _scroll := ScrollContainer.new()
var _moves := 0 ## Une réponse partie avant un déplacement montrerait l'ancien rang.
var _said := ""


func _init() -> void:
	add_theme_constant_override("separation", 8)
	_scroll.custom_minimum_size = Vector2(920, 500)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	var all := VBoxContainer.new()
	all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	all.add_theme_constant_override("separation", 5)
	_scroll.add_child(all)
	for tier in Tiers.NAMES.size():
		var row := Row.new()
		row.tier = tier
		row.dropped.connect(place)
		all.add_child(row)
		rows.append(row)


func open() -> void:
	list = []
	fill()
	_scroll.scroll_vertical = 0
	if Account.token.is_empty():
		_tell("Choisis d'abord un pseudo dans Profil pour voir le classement.")
		return
	_tell("Un instant…")
	refresh()


func refresh() -> void:
	var moves := _moves
	var answer := await Account.ask({"op": "ranking", "token": Account.token})
	if moves != _moves:
		return
	if not answer.has("ok"):
		_tell(Account.ERRORS.get(answer.get("error"), Account.ERRORS.server))
		return
	list = answer.get("list", []).filter(func(who: Variant) -> bool: return who is Dictionary)
	fill()
	var total := int(answer.get("total", list.size()))
	var text := "%d joueur%s." % [total, "s" if total > 1 else ""]
	if total > list.size():
		text = "%d joueurs, dont %d affichés." % [total, list.size()]
	_tell(text + ("  Glisse un joueur pour changer son rang." if Account.admin else ""))


func fill() -> void:
	for row in rows:
		row.fill(list.filter(func(who: Dictionary) -> bool: return Tiers.clean(who.get("tier")) == row.tier))


## Un admin a lâché ce joueur sur cet étage. On le montre tout de suite ; si le
## serveur refuse, la liste revient comme elle était.
func place(id: String, tier: int) -> void:
	var who: Dictionary = {}
	for one: Dictionary in list:
		if one.get("id") == id:
			who = one
	if who.is_empty() or Tiers.clean(who.get("tier")) == tier:
		return
	_moves += 1
	var old := Tiers.clean(who.get("tier"))
	who.tier = tier
	fill()
	var answer := await Account.ask({"op": "tier", "token": Account.token, "id": id, "tier": tier})
	if answer.has("ok"):
		_tell("%s passe en %s." % [who.get("name", ""), Tiers.title(tier)])
		Net.refresh_rights() # Son rang change aussi dans les parties.
		return
	who.tier = old
	fill()
	_tell(Account.ERRORS.get(answer.get("error"), Account.ERRORS.server))


func _tell(text: String) -> void:
	_said = text
	if is_visible_in_tree():
		note.emit(text)


func _process(dt: float) -> void:
	if not is_visible_in_tree() or not get_viewport().gui_is_dragging():
		return
	var y := _scroll.get_local_mouse_position().y
	var push := 1.0 if y > _scroll.size.y - EDGE else (-1.0 if y < EDGE else 0.0)
	_scroll.scroll_vertical += roundi(push * 620.0 * dt)


## Un étage : son nom en couleur, puis ses joueurs à la suite.
class Row:
	extends HBoxContainer

	signal dropped(id: String, tier: int)

	var tier := 0
	var chips := HFlowContainer.new()
	var _hot := false

	func _init() -> void:
		custom_minimum_size.y = HIGH + 6.0
		mouse_filter = MOUSE_FILTER_PASS
		size_flags_horizontal = SIZE_EXPAND_FILL
		var gap := Control.new()
		gap.custom_minimum_size.x = 86
		gap.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(gap)
		chips.size_flags_horizontal = SIZE_EXPAND_FILL
		chips.size_flags_vertical = SIZE_SHRINK_CENTER
		chips.mouse_filter = MOUSE_FILTER_IGNORE
		chips.add_theme_constant_override("h_separation", 6)
		chips.add_theme_constant_override("v_separation", 6)
		add_child(chips)

	func fill(players: Array) -> void:
		for old in chips.get_children():
			chips.remove_child(old)
			old.queue_free()
		for who: Dictionary in players:
			chips.add_child(Chip.create(who, self))
		queue_redraw()

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return Account.admin and data is Dictionary and data.has("ranked")

	func _drop_data(_at: Vector2, data: Variant) -> void:
		dropped.emit(data.ranked, tier)

	func _process(_dt: float) -> void:
		var hot := is_visible_in_tree() and get_viewport().gui_is_dragging() and Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position())
		if hot != _hot:
			_hot = hot
			queue_redraw()

	func _draw() -> void:
		var tint := Tiers.color(tier)
		draw_rect(Rect2(Vector2.ZERO, size), Color(GlowButton.NAVY.lerp(tint, 0.35 if _hot else 0.08), 0.86))
		draw_rect(Rect2(0, 0, 76, size.y), Color(tint.darkened(0.55), 0.95))
		draw_rect(Rect2(0, 0, 5, size.y), tint)
		Fonts.write(self, Fonts.title(), Vector2(5, minf(size.y, HIGH + 6.0) / 2.0 + 8), Tiers.NAMES[tier], HORIZONTAL_ALIGNMENT_CENTER, 71, 22, tint)


## Un joueur. Seuls les admins peuvent l'attraper.
class Chip:
	extends Control

	const LETTERS := 17

	var who: Dictionary
	var _row: Row

	static func create(player: Dictionary, row: Row) -> Chip:
		var chip := Chip.new()
		chip.who = player
		chip._row = row
		var wide := 0.0
		for piece in chip._pieces():
			wide += Fonts.title().get_string_size(piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS).x
		chip.custom_minimum_size = Vector2(wide + 22, HIGH - 6)
		if chip.held():
			chip.mouse_filter = MOUSE_FILTER_STOP
			chip.mouse_default_cursor_shape = CURSOR_DRAG
			chip.mouse_entered.connect(chip.queue_redraw)
			chip.mouse_exited.connect(chip.queue_redraw)
		else:
			chip.mouse_filter = MOUSE_FILTER_IGNORE # Le doigt fait défiler la liste.
		return chip

	func held() -> bool:
		return Account.admin and who.has("id")

	func _pieces() -> Array[Array]:
		return Tiers.pieces(str(who.get("name", "")), Color("ffc25c") if who.get("me") == true else Color.WHITE, who.get("admin") == true)

	func _get_drag_data(_at: Vector2) -> Variant:
		if not held():
			return null
		var ghost := Control.new()
		var copy := Chip.create(who, _row)
		copy.size = copy.custom_minimum_size
		copy.position = -copy.size / 2.0
		ghost.add_child(copy)
		set_drag_preview(ghost)
		return {"ranked": str(who.id)}

	func _can_drop_data(at: Vector2, data: Variant) -> bool:
		return _row._can_drop_data(at, data)

	func _drop_data(at: Vector2, data: Variant) -> void:
		_row._drop_data(at, data)

	func _draw() -> void:
		var hot := held() and Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position())
		draw_rect(Rect2(Vector2.ZERO, size), Color(GlowButton.PALE, 0.26 if hot else 0.12))
		draw_rect(Rect2(0, size.y - 2, size.x, 2), GlowButton.RED if hot else Color(GlowButton.PALE, 0.3))
		var x := 11.0
		for piece in _pieces():
			Fonts.write(self, Fonts.title(), Vector2(x, size.y / 2.0 + 6), piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, piece[1])
			x += Fonts.title().get_string_size(piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS).x
