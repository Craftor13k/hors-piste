class_name FriendsPanel
extends VBoxContainer
## Écran « Amis » : ajouter par pseudo, accepter, rejoindre, retirer.

signal join_wanted(code: String)
signal note(text: String)

var pseudo := LineEdit.new()
var _make: Callable
var _rows := VBoxContainer.new()
var _busy := false
var _removing := "" ## Retirer un ami demande un second appui.
var inviting := false ## Écran « Inviter des amis », ouvert depuis une partie.
var _invited: Dictionary[String, bool] = {}
var _top: Button


func setup(make_button: Callable) -> void:
	_make = make_button
	add_theme_constant_override("separation", 10)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	add_child(top)
	pseudo.placeholder_text = "Pseudo d'un joueur"
	pseudo.max_length = 16
	pseudo.custom_minimum_size = Vector2(320, 48)
	pseudo.virtual_keyboard_enabled = not Game.on_web
	pseudo.add_theme_font_size_override("font_size", 21)
	pseudo.text_submitted.connect(func(_text: String) -> void: _submit())
	WebText.attach(pseudo)
	top.add_child(pseudo)
	_top = _small("Ajouter", 150, _submit)
	top.add_child(_top)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(640, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows)
	Friends.changed.connect(_fill)
	_fill()


func open(to_invite := false) -> void:
	_removing = ""
	inviting = to_invite
	_invited.clear()
	_top.text = "Inviter" if inviting else "Ajouter"
	_fill()
	Friends.refresh()
	if Account.title.is_empty():
		note.emit("Choisis d'abord un pseudo dans Profil.")


func _small(text: String, width: float, action: Callable) -> Button:
	var button: Button = _make.call(text, 18)
	button.custom_minimum_size = Vector2(width, 44)
	button.pressed.connect(action)
	return button


func _submit() -> void:
	if inviting:
		_invite(pseudo.text)
	else:
		_add()


func _invite(name: String) -> void:
	if _busy or name.strip_edges().is_empty():
		return
	_busy = true
	note.emit("Un instant…")
	var answer := await Friends.invite(name)
	_busy = false
	note.emit(answer)
	if answer.contains("est invité"):
		_invited[name] = true
		pseudo.text = ""
		_fill()


func _add() -> void:
	if not pseudo.text.strip_edges().is_empty():
		_send(func() -> String: return await Friends.add(pseudo.text), func() -> void: pseudo.text = "")


func _send(action: Callable, success := Callable()) -> void:
	if _busy:
		return
	_busy = true
	note.emit("Un instant…")
	var error: String = await action.call()
	_busy = false
	note.emit(error)
	if error.is_empty() and success.is_valid():
		success.call()


func _remove(friend: Dictionary) -> void:
	if friend.state == "friend" and _removing != friend.name:
		_removing = friend.name
		_fill()
		return
	_removing = ""
	_send(func() -> String: return await Friends.remove(friend.name))


func _fill() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var shown := Friends.list.filter(func(friend: Dictionary) -> bool: return not inviting or friend.state == "friend")
	if inviting:
		# Ceux qui peuvent venir tout de suite d'abord.
		shown.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.online and not b.online)
	if shown.is_empty():
		_rows.add_child(_text("Aucun ami pour l'instant. Écris le pseudo d'un joueur pour %s." % ("l'inviter" if inviting else "l'ajouter"), Color("c9d8f4")))
	for friend: Dictionary in shown:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_rows.add_child(row)
		var state := "demande reçue"
		var color := Color("ffc25c")
		if friend.state == "sent":
			state = "demande envoyée"
			color = Color("9fb0d0")
		elif friend.state == "friend":
			state = "dans un salon" if not friend.room.is_empty() else ("en ligne" if friend.online else "hors ligne")
			color = Color("6fdc7f") if friend.online else Color("9fb0d0")
		var label := _text("%s  ·  %s" % [friend.name, state], color)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if inviting:
			if _invited.has(friend.name):
				row.add_child(_text("invité", Color("6fdc7f")))
			else:
				row.add_child(_small("Inviter", 120, func() -> void: _invite(friend.name)))
			continue
		if friend.state == "received":
			row.add_child(_small("Accepter", 110, func() -> void: _send(func() -> String: return await Friends.add(friend.name))))
		elif friend.state == "friend" and not friend.room.is_empty():
			row.add_child(_small("Rejoindre", 120, func() -> void: join_wanted.emit(friend.room)))
		var out := "Refuser" if friend.state == "received" else ("Annuler" if friend.state == "sent" else ("Sûr ?" if _removing == friend.name else "Retirer"))
		row.add_child(_small(out, 105, func() -> void: _remove(friend)))


func _text(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.1, 0.9))
	label.add_theme_constant_override("outline_size", 8)
	return label