class_name AccountPanel
extends VBoxContainer
## Écran « Profil » : pseudo d'invité, création de compte, connexion.

signal done ## Le joueur a maintenant une identité.
signal note(text: String)

var pseudo := LineEdit.new()
var password := LineEdit.new()
var code := LineEdit.new()
var _info := Label.new()
var _guest: Button
var _register: Button
var _login: Button
var _logout: Button
var _busy := false


func setup(make_button: Callable) -> void:
	add_theme_constant_override("separation", 10)
	_info.add_theme_font_size_override("font_size", 20)
	_info.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.1, 0.9))
	_info.add_theme_constant_override("outline_size", 10)
	_info.custom_minimum_size.x = 560
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD
	add_child(_info)
	for spec: Array in [[pseudo, "Pseudo (3 à 16 caractères)", 16], [password, "Mot de passe (8 caractères ou plus)", 128], [code, "Code secret d'admin", 200]]:
		var field: LineEdit = spec[0]
		field.placeholder_text = spec[1]
		field.max_length = spec[2]
		field.secret = field != pseudo
		field.custom_minimum_size = Vector2(420, 46)
		field.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		field.virtual_keyboard_enabled = not Game.on_web
		field.add_theme_font_size_override("font_size", 21)
		WebText.attach(field)
		add_child(field)
	_guest = make_button.call("Jouer en invité", 21)
	_register = make_button.call("Créer un compte", 21)
	_login = make_button.call("Se connecter", 21)
	_logout = make_button.call("Se déconnecter", 21)
	_guest.pressed.connect(func() -> void: _send(func() -> String: return await Account.guest(pseudo.text.strip_edges())))
	_register.pressed.connect(func() -> void: _send(func() -> String: return await Account.register(pseudo.text.strip_edges(), password.text, code.text)))
	_login.pressed.connect(func() -> void: _send(func() -> String: return await Account.login(pseudo.text.strip_edges(), password.text)))
	_logout.pressed.connect(Account.logout)
	for button: Button in [_guest, _register, _login, _logout]:
		button.custom_minimum_size.y = 46
		add_child(button)
	Account.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var member := Account.kind == "account"
	if member:
		_info.text = "Connecté : %s%s" % [Account.title, "  (admin)" if Account.admin else ""]
	elif Account.kind == "guest":
		_info.text = "Invité : %s. Tu peux changer de pseudo, ou créer un compte pour le garder sur tous tes appareils." % Account.title
	else:
		_info.text = "Choisis ton pseudo : personne d'autre ne pourra l'avoir. Le mot de passe n'est utile que pour un compte."
	if not pseudo.has_focus() and not Account.title.is_empty():
		pseudo.text = Account.title
	_guest.text = "Changer de pseudo d'invité" if Account.kind == "guest" else "Jouer en invité"
	for node: Control in [pseudo, password, _guest, _register, _login]:
		node.visible = not member
	_logout.visible = member
	code.visible = false
	code.text = ""


func _send(action: Callable) -> void:
	if _busy:
		return
	_busy = true
	note.emit("Un instant…")
	var error: String = await action.call()
	_busy = false
	if error.is_empty():
		password.text = ""
		note.emit("")
		done.emit()
		return
	if error == "code":
		code.visible = true
	note.emit(Account.ERRORS.get(error, Account.ERRORS.server))
	if error == "offline":
		Account.set_meta("skip", true)
		note.emit(Account.ERRORS.offline + " Tu peux jouer sans pseudo en attendant.")
