class_name ChatBox
extends Control
## Chat de la partie. Un message qui commence par « / » est une commande.
## near : chat de proximité, lu seulement par les joueurs proches (Net.near_chat).

const MAX_LINES := 60
const CLOSE := Color("8fe3b0") ## Couleur du chat de proximité.
const SHOWN := 6 ## Propositions de Tab affichées ensemble.

var opened := false
var near := false ## Ce qu'on écrit ne va qu'aux joueurs proches.
var entry := LineEdit.new()
var _log := RichTextLabel.new()
var _quiet := 99.0
var _sent: Array[String] = [] ## Ce qu'on a déjà écrit, retrouvé avec les flèches.
var _at := 0
var _draft := "" ## Texte en cours quand on est remonté dans l'historique.
var _names: Array[String] = [] ## Pseudos proposés par Tab.
var _pick := -1
var _before := "" ## Texte autour du pseudo proposé.
var _after := ""
var _hint := Label.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	# En haut : sur téléphone, le clavier recouvre le bas de l'écran.
	entry.position = Vector2(28, 104)
	entry.size = Vector2(470, 40)
	entry.max_length = Net.CHAT_LENGTH
	entry.placeholder_text = "Message, ou /commande"
	entry.virtual_keyboard_enabled = not Game.on_web
	entry.add_theme_font_size_override("font_size", 19)
	entry.visible = false
	entry.text_submitted.connect(func(text: String) -> void:
		close()
		send(text))
	entry.gui_input.connect(_browse)
	add_child(entry)
	_log.position = Vector2(28, 150)
	_log.size = Vector2(470, 210)
	# Texte brut : personne ne peut injecter de mise en forme.
	_log.bbcode_enabled = false
	_log.scroll_following = true
	_log.mouse_filter = MOUSE_FILTER_IGNORE
	_log.add_theme_font_size_override("normal_font_size", 18)
	_log.add_theme_color_override("font_outline_color", Color(Fonts.DARK, 0.3))
	_log.add_theme_constant_override("outline_size", 7)
	_log.add_theme_color_override("font_shadow_color", Fonts.side(Color.WHITE))
	_log.add_theme_constant_override("shadow_outline_size", 0)
	_log.add_theme_constant_override("shadow_offset_x", 1)
	_log.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_log)
	_hint.position = Vector2(510, 111)
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.add_theme_color_override("font_color", Color("ffc25c"))
	Fonts.glow(_hint, true)
	_hint.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_hint)
	Net.chat_received.connect(add_line)
	Net.near_received.connect(func(author: String, text: String, color: Color, admin: bool, tier: int) -> void:
		_log.push_color(CLOSE)
		_log.add_text("[Proche] ")
		_log.pop()
		add_line(author, text, color, admin, tier))
	visible = false


## Tab : complète une commande, ou le mot avec le pseudo d'un joueur connecté, puis
## passe au suivant.
func _complete() -> void:
	if _names.is_empty():
		var left := entry.text.left(entry.caret_column)
		var from := left.rfind(" ") + 1
		_before = left.left(from)
		_after = entry.text.substr(entry.caret_column)
		if left.begins_with("/"):
			_names.assign(Net.hints.call(left))
		var peers := Net.seen() if not left.begins_with("/") else [] as Array[int].filter(func(peer: int) -> bool: return peer != Net.me())
		if not left.begins_with("/"):
			peers.append(Net.me()) # Soi-même en dernier.
		for peer: int in peers:
			var name := Net.title(peer)
			if name.to_lower().begins_with(left.substr(from).to_lower()) and name not in _names:
				_names.append(name)
		if _names.is_empty():
			return
	_pick = (_pick + 1) % _names.size()
	entry.text = _before + _names[_pick] + _after
	entry.caret_column = _before.length() + _names[_pick].length()
	# Une ligne de propositions, autour de celle qui est choisie.
	var shown: Array[String] = []
	var first := clampi(_pick - 2, 0, maxi(0, _names.size() - SHOWN))
	for i in range(first, mini(_names.size(), first + SHOWN)):
		shown.append("[%s]" % _names[i] if i == _pick else _names[i])
	_hint.text = ("…  " if first > 0 else "") + "  ".join(shown) + ("  …" if first + SHOWN < _names.size() else "")
	if _names.size() == 1 and _before.is_empty() and _after.is_empty() and entry.text.begins_with("/"):
		_forget_names() # Une seule commande possible : Tab propose ensuite sa suite.
		entry.text += " "
		entry.caret_column = entry.text.length()


func _forget_names() -> void:
	_names.clear()
	_pick = -1
	_hint.text = ""


func send(text: String) -> void:
	text = text.strip_edges()
	if not text.is_empty() and (_sent.is_empty() or _sent[-1] != text):
		_sent.append(text)
		if _sent.size() > 50:
			_sent.pop_front()
	if near and not text.begins_with("/"):
		Net.near_chat(text)
	else:
		Net.chat(text)


## Flèche du haut : message précédent. Flèche du bas : suivant, puis le brouillon.
func _browse(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if key.keycode == KEY_TAB:
		entry.accept_event()
		if not key.echo:
			_complete()
		return
	_forget_names()
	if key.keycode not in [KEY_UP, KEY_DOWN]:
		return
	entry.accept_event()
	var next := clampi(_at + (-1 if key.keycode == KEY_UP else 1), 0, _sent.size())
	if next == _at:
		return
	if _at == _sent.size():
		_draft = entry.text
	_at = next
	entry.text = _draft if _at == _sent.size() else _sent[_at]
	entry.caret_column = entry.text.length()


func add_line(author: String, text: String, color: Color, admin := false, tier := Tiers.LOWEST) -> void:
	_quiet = 0.0
	if not author.is_empty():
		for piece in Tiers.pieces(author, color, admin, tier):
			_log.push_color(piece[1])
			_log.add_text(piece[0])
			_log.pop()
		_log.add_text(" : " + text)
	else:
		_log.push_color(color)
		_log.add_text(text)
		_log.pop()
	_log.newline()
	while _log.get_paragraph_count() > MAX_LINES:
		_log.remove_paragraph(0)


func open(start := "", close := false) -> void:
	near = close
	var title := "Message aux joueurs proches" if near else "Message, ou /commande"
	entry.placeholder_text = title
	entry.add_theme_color_override("font_color", CLOSE if near else Color.WHITE)
	if WebText.needed():
		Game.ui_open = true
		WebText.ask(title, start, false, Net.CHAT_LENGTH, func(text: Variant) -> void:
			Game.ui_open = false
			if text != null:
				send(str(text)))
		return
	opened = true
	Game.ui_open = true
	entry.text = start
	_at = _sent.size()
	entry.visible = true
	entry.grab_focus()
	entry.caret_column = start.length()


func close() -> void:
	if not opened:
		return
	opened = false
	Game.ui_open = false
	_forget_names()
	entry.release_focus()
	entry.visible = false


func clear() -> void:
	_log.clear()
	_quiet = 99.0


func _process(dt: float) -> void:
	_quiet += dt
	_log.modulate.a = 1.0 if opened else clampf(10.0 - _quiet, 0.0, 1.0)
