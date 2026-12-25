class_name TouchEditor
extends Control
## Réglage des commandes tactiles : glisser un bouton le déplace, − et + changent
## sa taille. Les places sont gardées dans Game.pads, en part d'écran.

signal closed

const SMALLEST := 0.6
const LARGEST := 2.0

var opened := false
var chosen := "" ## Nom du bouton choisi.
var _hud: Hud
var _finger := -1
var _grip := Vector2.ZERO
var _panel := PanelContainer.new()
var _name := Label.new()


func setup(hud: Hud) -> void:
	_hud = hud
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color("101a36ee")
	style.set_corner_radius_all(8)
	style.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", 20)
	column.add_child(_name)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	for spec: Array in [["−", 58, func() -> void: resize(-0.1)], ["+", 58, func() -> void: resize(0.1)], ["Par défaut", 130, reset], ["Terminé", 130, close]]:
		var button := hud._button(spec[0], 20)
		button.custom_minimum_size = Vector2(spec[1], 52)
		button.focus_mode = FOCUS_NONE
		button.pressed.connect(spec[2])
		row.add_child(button)


func open() -> void:
	opened = true
	visible = true
	_choose("")


func close() -> void:
	if not opened:
		return
	opened = false
	visible = false
	_finger = -1
	_choose("")
	Game.save_settings()
	closed.emit()


func reset() -> void:
	Game.pads.clear()
	_choose("")
	_hud._layout_touch()


func resize(by: float) -> void:
	if chosen.is_empty():
		_name.text = "Touche d'abord le bouton à agrandir ou à réduire."
		return
	var pad := _hud.pad(chosen)
	_store(pad.center, clampf(pad.scale + by, SMALLEST, LARGEST))


func _store(center: Vector2, factor: float) -> void:
	var screen := get_viewport().get_visible_rect().size
	Game.pads[chosen] = [center.x / screen.x, center.y / screen.y, snappedf(factor, 0.05)]
	_hud._layout_touch()


func _choose(id: String) -> void:
	chosen = id
	_name.text = "Glisse un bouton pour le déplacer." if id.is_empty() else "%s : − et + changent sa taille." % _hud.pad(id).title
	_hud.highlight(id)


func _process(_dt: float) -> void:
	if opened:
		_panel.position = ((size - _panel.size) / 2).round()


func _input(event: InputEvent) -> void:
	if not opened:
		return
	if event is InputEventScreenTouch:
		if not event.pressed:
			if event.index == _finger:
				_finger = -1
		elif _finger < 0 and not _panel.get_global_rect().has_point(event.position):
			var id := _hud.pad_at(event.position)
			if not id.is_empty():
				_finger = event.index
				_grip = _hud.pad(id).center - event.position
				_choose(id)
	elif event is InputEventScreenDrag and event.index == _finger:
		_store(event.position + _grip, _hud.pad(chosen).scale)


## Réglages lus dans un fichier : rien d'aberrant ne doit rendre le jeu injouable.
static func clean(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for id: Variant in value:
			var spot: Variant = value[id]
			if id is String and spot is Array and spot.size() == 3 and spot.all(func(n: Variant) -> bool: return (n is float or n is int) and is_finite(n)):
				out[id] = [clampf(spot[0], 0, 1), clampf(spot[1], 0, 1), clampf(spot[2], SMALLEST, LARGEST)]
	return out