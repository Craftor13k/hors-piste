class_name GamesPanel
extends VBoxContainer
## Écran « Parties en cours », réservé aux admins : le serveur refuse la liste
## aux autres, même si leur jeu est truqué.

signal join_wanted(code: String)
signal note(text: String)

const PHASES := {"": "au salon", "ski": "sur les pistes", "locker": "au vestiaire", "night": "à la nuit tombée", "chalet": "dans le chalet", "descent": "en motoneige"}
const EVERY := 8.0

var list: Array = []
var _make: Callable
var _rows := VBoxContainer.new()
var _left := EVERY
var _busy := false


func setup(make_button: Callable) -> void:
	_make = make_button
	add_theme_constant_override("separation", 10)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 340)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 8)
	scroll.add_child(_rows)


func open() -> void:
	list = []
	_fill("Un instant…")
	refresh()


func _process(dt: float) -> void:
	_left -= dt
	if _left <= 0.0 and is_visible_in_tree():
		refresh()


func refresh() -> void:
	if _busy:
		return
	_busy = true
	_left = EVERY
	var answer := await Account.ask({"op": "rooms", "token": Account.token})
	_busy = false
	if not answer.has("ok"):
		note.emit(Account.ERRORS.get(answer.get("error"), Account.ERRORS.server))
		return
	list = answer.get("list", []).filter(func(game: Variant) -> bool: return game is Dictionary)
	_fill("Aucune partie en cours.")


func _fill(empty: String) -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	if list.is_empty():
		_rows.add_child(_text(empty))
	for game: Dictionary in list:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_rows.add_child(row)
		var players: Array = game.get("players", [])
		var names := ", ".join(players.map(func(name: Variant) -> String: return str(name) if not str(name).is_empty() else "sans pseudo"))
		var code := str(game.get("room", ""))
		var kind := {"solo": "seul", "wifi": "en Wi-Fi"}.get(game.get("kind"), "%d/%d joueurs" % [players.size(), Net.MAX_PLAYERS]) as String
		var label := _text("%s\n%s  ·  %s%s" % [names, kind, PHASES.get(game.get("phase", ""), "en jeu"), "" if code.is_empty() else "  ·  code " + Hud.spaced(code)])
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if not code.is_empty() and players.size() < Net.MAX_PLAYERS:
			var button: Button = _make.call("Rejoindre", 18)
			button.custom_minimum_size = Vector2(130, 48)
			button.pressed.connect(func() -> void: join_wanted.emit(code))
			row.add_child(button)


func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.1, 0.9))
	label.add_theme_constant_override("outline_size", 8)
	return label
