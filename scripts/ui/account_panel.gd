class_name AccountPanel
extends VBoxContainer
## Écran « Profil » : pseudo d'invité, création de compte, connexion.

signal done ## Le joueur a maintenant une identité.
signal note(text: String)

var pseudo := LineEdit.new()
var password := LineEdit.new()
var old := LineEdit.new() ## Mot de passe actuel, pour en changer.
var other := LineEdit.new() ## Admin : pseudo du joueur dont on enlève le mot de passe.
var _rename: Button
var _change: Button
var _reset: Button
var _reset_row := HBoxContainer.new()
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
	_rename = make_button.call("Changer de pseudo", 21)
	for spec: Array in [[pseudo, "Pseudo (3 à 16 caractères)", 16], [old, "Mot de passe actuel", 128], [password, "Mot de passe (8 minimum)", 128], [other, "Pseudo du joueur", 16]]:
		var field: LineEdit = spec[0]
		field.placeholder_text = spec[1]
		field.max_length = spec[2]
		field.secret = field in [old, password]
		field.custom_minimum_size = Vector2(420, 46)
		field.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		field.virtual_keyboard_enabled = not Game.on_web
		field.add_theme_font_size_override("font_size", 21)
		WebText.attach(field)
		if field != other:
			add_child(field)
		if field == pseudo:
			add_child(_rename)
	_change = make_button.call("Changer de mot de passe", 21)
	_reset = make_button.call("Enlever son mot de passe", 19)
	_rename.pressed.connect(func() -> void: _send(func() -> String: return await Account.rename(pseudo.text.strip_edges()), "Pseudo changé."))
	_change.pressed.connect(func() -> void: _send(func() -> String: return await Account.change_password(old.text, password.text), "Mot de passe changé. Tes autres appareils sont déconnectés."))
	_reset.pressed.connect(_take_password)
	_guest = make_button.call("Jouer en invité", 21)
	_register = make_button.call("Créer un compte", 21)
	_login = make_button.call("Se connecter", 21)
	_logout = make_button.call("Se déconnecter", 21)
	_guest.pressed.connect(func() -> void: _send(func() -> String: return await Account.guest(pseudo.text.strip_edges())))
	_register.pressed.connect(func() -> void: _send(func() -> String: return await Account.register(pseudo.text.strip_edges(), password.text)))
	_login.pressed.connect(func() -> void: _send(func() -> String: return await Account.login(pseudo.text.strip_edges(), password.text)))
	_logout.pressed.connect(Account.logout)
	for button: Button in [_rename, _change, _reset, _guest, _register, _login, _logout]:
		button.custom_minimum_size.y = 46
		if button not in [_rename, _reset]:
			add_child(button)
	_reset_row.add_theme_constant_override("separation", 10)
	other.custom_minimum_size.x = 250
	_reset_row.add_child(other)
	_reset_row.add_child(_reset)
	add_child(_reset_row)
	Account.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var member := Account.kind == "account"
	if member and Account.renew:
		_info.text = "%s, un admin a enlevé ton mot de passe. Écris le code qu'il t'a donné, puis ton nouveau mot de passe." % Account.title
	elif member:
		_info.text = "Connecté : %s%s" % [Account.title, "  (admin)" if Account.admin else ("" if Account.confirmed else ".  Serveur injoignable : tes droits seront vérifiés dès qu'il répond")]
	elif Account.kind == "guest":
		_info.text = "Invité : %s. Ce pseudo n'est pas réservé : crée un compte pour que personne d'autre ne puisse l'avoir." % Account.title
	else:
		_info.text = "Choisis ton pseudo. Avec un compte, il est à toi seul. En invité, sans mot de passe, il n'est pas réservé."
	old.placeholder_text = "Code donné par l'admin" if Account.renew else "Mot de passe actuel"
	password.placeholder_text = "Nouveau (8 minimum)" if member else "Mot de passe (8 minimum)"
	if not pseudo.has_focus() and not Account.title.is_empty():
		pseudo.text = Account.title
	_guest.text = "Changer de pseudo d'invité" if Account.kind == "guest" else "Jouer en invité"
	for node: Control in [_guest, _register, _login]:
		node.visible = not member
	for node: Control in [_rename, old, _change, _logout]:
		node.visible = member
	_reset_row.visible = member and Account.admin


## Bouton réservé aux admins ; le serveur revérifie leurs droits.
func _take_password() -> void:
	if _busy or other.text.strip_edges().is_empty():
		return
	_busy = true
	note.emit("Un instant…")
	note.emit(await Commands.reset(other.text))
	_busy = false


## success : message affiché en restant sur cet écran, sinon on le quitte.
func _send(action: Callable, success := "") -> void:
	if _busy:
		return
	_busy = true
	note.emit("Un instant…")
	var error: String = await action.call()
	_busy = false
	if error.is_empty():
		password.text = ""
		old.text = ""
		note.emit(success)
		if Account.renew:
			note.emit("Choisis maintenant un nouveau mot de passe.")
		elif success.is_empty():
			done.emit()
		return
	note.emit(Account.ERRORS.get(error, Account.ERRORS.server))
	if error == "offline":
		Account.set_meta("skip", true)
		note.emit(Account.ERRORS.offline + " Tu peux jouer sans pseudo en attendant.")
