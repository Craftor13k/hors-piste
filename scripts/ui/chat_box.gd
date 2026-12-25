class_name ChatBox
extends Control
## Chat de la partie. Un message qui commence par « / » est une commande.

const MAX_LINES := 60

var opened := false
var entry := LineEdit.new()
var _log := RichTextLabel.new()
var _quiet := 99.0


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
		Net.chat(text))
	add_child(entry)
	_log.position = Vector2(28, 150)
	_log.size = Vector2(470, 210)
	# Texte brut : personne ne peut injecter de mise en forme.
	_log.bbcode_enabled = false
	_log.scroll_following = true
	_log.mouse_filter = MOUSE_FILTER_IGNORE
	_log.add_theme_font_size_override("normal_font_size", 18)
	_log.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.1, 0.9))
	_log.add_theme_constant_override("outline_size", 6)
	add_child(_log)
	Net.chat_received.connect(add_line)
	visible = false


func add_line(author: String, text: String, color: Color) -> void:
	_quiet = 0.0
	if not author.is_empty():
		_log.push_color(color)
		_log.add_text(author + " : ")
		_log.pop()
		_log.add_text(text)
	else:
		_log.push_color(color)
		_log.add_text(text)
		_log.pop()
	_log.newline()
	while _log.get_paragraph_count() > MAX_LINES:
		_log.remove_paragraph(0)


func open(start := "") -> void:
	if WebText.needed():
		Game.ui_open = true
		WebText.ask("Message, ou /commande", start, false, Net.CHAT_LENGTH, func(text: Variant) -> void:
			Game.ui_open = false
			if text != null:
				Net.chat(str(text)))
		return
	opened = true
	Game.ui_open = true
	entry.text = start
	entry.visible = true
	entry.grab_focus()
	entry.caret_column = start.length()


func close() -> void:
	if not opened:
		return
	opened = false
	Game.ui_open = false
	entry.release_focus()
	entry.visible = false


func clear() -> void:
	_log.clear()
	_quiet = 99.0


func _process(dt: float) -> void:
	_quiet += dt
	_log.modulate.a = 1.0 if opened else clampf(10.0 - _quiet, 0.0, 1.0)
