class_name Wardrobe
extends VBoxContainer
## Le vestiaire du menu : le skin, puis un interrupteur par accessoire, rangés par
## partie du corps.

signal look_changed

const OFF := Color(1, 1, 1, 0.55)

var _skins: Array[Button] = []
var _switches: Dictionary[int, Button] = {}
var _notes: Dictionary[int, Label] = {}


func setup(make_button: Callable) -> void:
	add_theme_constant_override("separation", 7)
	_title("Skin", 22)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	for i in Look.SKINS.size():
		var button: Button = make_button.call(Look.SKINS[i], 19)
		button.custom_minimum_size = Vector2(150, 44)
		button.pressed.connect(func() -> void: choose(Look.SKIN, i))
		row.add_child(button)
		_skins.append(button)
	_title("Accessoires", 22)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 7)
	add_child(grid)
	for place: Array in Look.PLACES:
		var part: int = place[1]
		var name := Label.new()
		name.text = place[0]
		name.custom_minimum_size = Vector2(120, 0)
		name.add_theme_font_size_override("font_size", 19)
		Fonts.glow(name)
		grid.add_child(name)
		var button: Button = make_button.call("", 17)
		button.custom_minimum_size = Vector2(330, 42)
		button.pressed.connect(func() -> void: choose(part, 1 - Game.look[part]))
		grid.add_child(button)
		_switches[part] = button
		_notes[part] = name
	Account.changed.connect(_refresh)
	_refresh()


func _title(text: String, size: int) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color("ffc25c"))
	Fonts.glow(label)
	add_child(label)


func choose(part: int, value: int) -> void:
	if part in Look.RESERVED and not Net.is_admin(Net.me()):
		return
	Game.look[part] = value
	Game.save_settings()
	_refresh()
	look_changed.emit()


func _refresh() -> void:
	for i in _skins.size():
		_skins[i].modulate = Color.WHITE if Game.look[Look.SKIN] == i else OFF
	var admin := Net.is_admin(Net.me())
	for place: Array in Look.PLACES:
		var button := _switches[place[1]]
		var closed: bool = place[1] in Look.RESERVED and not admin
		var on: bool = Game.look[place[1]] == 1 and not closed
		button.text = "%s : %s" % [place[2], "réservé aux admins" if closed else ("oui" if on else "non")]
		button.disabled = closed
		button.modulate = Color.WHITE if on else OFF
