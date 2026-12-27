class_name Wardrobe
extends VBoxContainer
## La personnalisation : la tenue, ses couleurs, l'atelier de peinture, et le style du jeu.

signal look_changed
signal paint_wanted

const OFF := Color(1, 1, 1, 0.55)
const PAGES := ["Tenue", "Couleurs", "Style"]

var wheel := ColorWheel.create(230)
var shade := ColorWheel.create(230) ## Celle des boutons.
var _tabs: Array[Button] = []
var _pages: Array[Control] = []
var _skins: Array[Button] = []
var _switches: Dictionary[int, Button] = {}
var _flowers: Button
var _toon: Button
var _dyes: Array[Button] = [] ## Une par ligne de Look.DYES.
var _dyeing := 0
var _nothing := Label.new()
var _late := false ## Une couleur choisie n'est pas encore envoyée.


func setup(make_button: Callable) -> void:
	add_theme_constant_override("separation", 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	for i in PAGES.size():
		var tab: Button = make_button.call(PAGES[i], 20)
		tab.custom_minimum_size = Vector2(152, 46)
		tab.pressed.connect(func() -> void: turn_to(i))
		row.add_child(tab)
		_tabs.append(tab)
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 7)
		add_child(page)
		_pages.append(page)
	_build_outfit(_pages[0], make_button)
	_build_colors(_pages[1], make_button)
	_build_style(_pages[2], make_button)
	Account.changed.connect(_refresh)
	turn_to(0)


func turn_to(page: int) -> void:
	for i in _pages.size():
		_pages[i].visible = i == page
		_tabs[i].modulate = Color.WHITE if i == page else OFF
	_refresh()


func _build_outfit(page: Control, make_button: Callable) -> void:
	_title(page, "Skin", 22)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	page.add_child(row)
	for i in Look.SKINS.size():
		var button: Button = make_button.call(Look.SKINS[i], 19)
		button.custom_minimum_size = Vector2(152, 44)
		button.pressed.connect(func() -> void: choose(Look.SKIN, i))
		row.add_child(button)
		_skins.append(button)
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 10)
	page.add_child(pair)
	_flowers = GlowButton.create("Fleurs", 19, GlowButton.Kind.SWITCH)
	_flowers.custom_minimum_size = Vector2(233, 44)
	_flowers.toggled.connect(func(on: bool) -> void: choose(Look.FLOWERS, int(on)))
	pair.add_child(_flowers)
	var paint: Button = make_button.call("Peindre…", 19)
	paint.custom_minimum_size = Vector2(233, 44)
	paint.pressed.connect(func() -> void: paint_wanted.emit())
	pair.add_child(paint)
	_title(page, "Accessoires", 22)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 7)
	page.add_child(grid)
	for place: Array in Look.PLACES:
		var part: int = place[1]
		var name := Label.new()
		name.text = place[0]
		name.custom_minimum_size = Vector2(120, 0)
		name.add_theme_font_size_override("font_size", 19)
		Fonts.glow(name)
		grid.add_child(name)
		var button: Button = make_button.call("", 17)
		button.custom_minimum_size = Vector2(338, 42)
		button.pressed.connect(func() -> void: choose(part, _next(place)))
		grid.add_child(button)
		_switches[part] = button


func _build_colors(page: Control, make_button: Callable) -> void:
	var row := HFlowContainer.new()
	row.custom_minimum_size.x = 476
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 8)
	page.add_child(row)
	for i in Look.DYES.size():
		var button: Button = make_button.call(Look.DYES[i][3], 18)
		button.custom_minimum_size = Vector2(152, 44)
		button.pressed.connect(func() -> void:
			_dyeing = i
			_refresh())
		var spot := Control.new() # Une pastille de la couleur choisie.
		spot.mouse_filter = MOUSE_FILTER_IGNORE
		spot.draw.connect(func() -> void:
			spot.draw_rect(Rect2(8, 32, 136, 6), Look.color(Game.look, Look.DYES[i][0])))
		button.add_child(spot)
		row.add_child(button)
		_dyes.append(button)
	page.add_child(wheel)
	wheel.picked.connect(func(color: Color) -> void:
		Game.look[Look.DYES[_dyeing][0]] = Look.number(color)
		_late = true
		_refresh())
	wheel.settled.connect(func(_color: Color) -> void:
		Game.save_settings()
		_late = false
		look_changed.emit())
	_nothing.text = "Le cuir, les fleurs, les gants et les bottes ont leur couleur : porte-les d'abord."
	_nothing.autowrap_mode = TextServer.AUTOWRAP_WORD
	_nothing.custom_minimum_size.x = 470
	_nothing.add_theme_font_size_override("font_size", 19)
	Fonts.glow(_nothing)
	page.add_child(_nothing)


func _build_style(page: Control, make_button: Callable) -> void:
	_toon = GlowButton.create("Style cartoon", 20, GlowButton.Kind.SWITCH)
	_toon.custom_minimum_size = Vector2(476, 48)
	_toon.toggled.connect(func(on: bool) -> void:
		if Game.cartoon != on:
			Game.cartoon = on
			Game.save_settings())
	page.add_child(_toon)
	_title(page, "Couleur des boutons", 22)
	page.add_child(shade)
	shade.picked.connect(func(color: Color) -> void: Game.accent = color)
	shade.settled.connect(func(_color: Color) -> void: Game.save_settings())
	var first: Button = make_button.call("Couleur d'origine", 19)
	first.custom_minimum_size = Vector2(300, 44)
	first.pressed.connect(func() -> void:
		Game.accent = GlowButton.FIRST
		Game.save_settings()
		_refresh())
	page.add_child(first)


func _title(page: Control, text: String, size: int) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color("ffc25c"))
	Fonts.glow(label)
	page.add_child(label)


## Le choix suivant pour cette partie du corps ; 0, ne rien y mettre, vient en dernier.
func _next(place: Array) -> int:
	var now := Net.look(Net.me())[place[1]]
	for step in range(1, place.size() - 1):
		var next := (now + step) % (place.size() - 1)
		if _open(place[1], next):
			return next
	return 0


func _open(part: int, value: int) -> bool:
	if part == Look.DOUDOUNE and value == Look.SWEAT:
		return Net.is_owner(Net.me())
	return part not in Look.RESERVED or Net.is_admin(Net.me())


func choose(part: int, value: int) -> void:
	if value == Game.look[part] or not _open(part, value):
		return
	Game.look[part] = value
	Game.save_settings()
	_refresh()
	look_changed.emit()


## Pendant qu'on tourne la roue, le personnage change déjà.
func _process(_dt: float) -> void:
	if _late and is_visible_in_tree() and Engine.get_process_frames() % 4 == 0:
		_late = false
		look_changed.emit()


func _refresh() -> void:
	var worn := Net.look(Net.me())
	for i in _skins.size():
		_skins[i].modulate = Color.WHITE if worn[Look.SKIN] == i else OFF
	_flowers.set_pressed_no_signal(worn[Look.FLOWERS] == 1)
	_toon.set_pressed_no_signal(Game.cartoon)
	shade.color = Game.accent
	for place: Array in Look.PLACES:
		var button := _switches[place[1]]
		var closed := not _open(place[1], 1)
		var on: int = 0 if closed else worn[place[1]]
		button.text = "%s : %s" % [place[2], "admins"] if closed else (place[1 + on] if on > 0 and place.size() > 3 else ("Rien" if place.size() > 3 else "%s : %s" % [place[2], "oui" if on else "non"]))
		button.disabled = closed
		button.modulate = Color.WHITE if on else OFF
	var some := false
	for i in _dyes.size():
		var dye := Look.DYES[i]
		_dyes[i].visible = worn[dye[1]] == dye[2]
		some = some or _dyes[i].visible
	if some and not _dyes[_dyeing].visible:
		_dyeing = _dyes.find_custom(func(one: Button) -> bool: return one.visible)
	for i in _dyes.size():
		_dyes[i].modulate = Color.WHITE if i == _dyeing else Color(1, 1, 1, 0.7)
		_dyes[i].get_child(0).queue_redraw()
	wheel.visible = some
	_nothing.visible = not some
	if some:
		wheel.color = Look.color(Game.look, Look.DYES[_dyeing][0])
