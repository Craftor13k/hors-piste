class_name GamesPanel
extends VBoxContainer
## Une liste demandée au serveur. Trois écrans s'en servent :
##   rooms    « Parties en cours », toutes, réservé aux admins
##   players  « Joueurs », tous les joueurs du jeu, réservé aux admins
##   public   « Chercher une partie », les parties publiques et celles du Wi-Fi
## Le serveur refuse les deux premières aux autres, même si leur jeu est truqué.

signal join_wanted(code: String)
signal wifi_wanted(address: String)
signal note(text: String)

const PHASES := {"": "au salon", "ski": "sur les pistes", "locker": "au vestiaire", "night": "à la nuit tombée", "chalet": "dans le chalet", "route": "en fuite dans le village", "descent": "en motoneige", "prison": "en prison", "villa": "en cavale près de la villa", "den": "chez le père Fouettard", "tour": "en tournée avec le Père Noël"}
const EVERY := 8.0

const EMPTY := {"rooms": "Aucune partie en cours.", "players": "Aucun joueur.", "public": "Aucune partie publique pour l'instant. Crée la tienne !"}

var op := "rooms"
var hosts := {} ## Parties trouvées sur le Wi-Fi.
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
	hosts = {}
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
	var answer := await Account.ask({"op": op, "token": Account.token})
	_busy = false
	if not answer.has("ok"):
		if is_visible_in_tree():
			note.emit(Account.ERRORS.get(answer.get("error"), Account.ERRORS.server))
		if op == "public":
			list = []
			_fill("Impossible de voir les parties par internet.")
		return
	list = answer.get("list", []).filter(func(game: Variant) -> bool: return game is Dictionary)
	_fill(EMPTY[op])
	if op == "players":
		var here := list.filter(func(who: Dictionary) -> bool: return who.get("online") == true).size()
		note.emit("%d en ligne, %d inscrits et invités en tout." % [here, int(answer.get("total", list.size()))])


func _fill(empty: String) -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	if list.is_empty() and hosts.is_empty():
		_rows.add_child(_text(empty))
	for address: String in hosts:
		var near: Dictionary = hosts[address]
		_row("%s\nsur ton Wi-Fi  ·  %s  ·  %s" % [near.name, _count(near.count), "en cours" if near.playing else "au salon"],
			func() -> void: wifi_wanted.emit(address))
	if op == "players":
		for who: Dictionary in list:
			_player(who)
		return
	for game: Dictionary in list:
		var players: Array = game.get("players", [])
		var names := ", ".join(players.map(func(name: Variant) -> String: return str(name) if not str(name).is_empty() else "sans pseudo"))
		var code := str(game.get("room", ""))
		var kind := {"solo": "seul", "wifi": "en Wi-Fi"}.get(game.get("kind"), _count(players.size())) as String
		var shown := "" if code.is_empty() or op == "public" else "  ·  code " + Hud.spaced(code)
		var open := not code.is_empty()
		_row("%s\n%s  ·  %s%s" % [names, kind, PHASES.get(game.get("phase", ""), "en jeu"), shown], (func() -> void: join_wanted.emit(code)) if open else Callable())


static func _count(players: int) -> String:
	return "%d joueur%s" % [players, "s" if players > 1 else ""]


func _row(text: String, join: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_rows.add_child(row)
	var label := _text(text)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if join.is_valid():
		var button: Button = _make.call("Rejoindre", 18)
		button.custom_minimum_size = Vector2(130, 48)
		button.pressed.connect(join)
		row.add_child(button)


func _player(who: Dictionary) -> void:
	var online: bool = who.get("online") == true
	var kind := "  (admin)" if who.get("admin") == true else ("  (invité)" if who.get("kind") == "guest" else "")
	var label := _text("●  %s%s  ·  %s" % [who.get("name", ""), kind, "en ligne" if online else "hors ligne"])
	label.label_settings.font_color = Color("7be08c") if online else Color("a9b4c8")
	_rows.add_child(label)


func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.add_theme_font_size_override("font_size", 19)
	Fonts.glow(label)
	return label
