class_name Fonts
## Les polices du jeu : une pour les titres et les boutons, une pour les textes.
## Un fichier absent est remplacé par l'autre, puis par la police de Godot, qui
## sert aussi pour les caractères qu'elles n'ont pas.

const TITLE := "res://assets/fonts/LEMONMILK-Bold.otf"
const BODY := "res://assets/fonts/RUVA.ttf"

static var _plain: Font ## Celle de Godot, avant remplacement.


static func title() -> Font:
	return _pick([TITLE, BODY])


static func body() -> Font:
	return _pick([BODY, TITLE])


static func _pick(paths: Array[String]) -> Font:
	if _plain == null:
		_plain = ThemeDB.fallback_font
	for path in paths:
		if ResourceLoader.exists(path):
			var font := load(path) as FontFile
			font.fallbacks = [_plain]
			return font
	return _plain


## Toutes les étiquettes, en 2D comme en 3D, passent par le thème par défaut.
static func apply() -> void:
	var theme := ThemeDB.get_default_theme()
	theme.default_font = body()
	for kind: String in ["Button", "CheckBox", "OptionButton", "CheckButton"]:
		theme.set_font("font", kind, title())
	ThemeDB.fallback_font = body()
	# Champs et réglettes, assortis aux boutons du menu.
	for state: String in ["normal", "focus", "read_only"]:
		var field := StyleBoxFlat.new()
		field.bg_color = Color(GlowButton.NAVY, 0.86)
		field.border_color = GlowButton.RED if state == "focus" else Color(GlowButton.PALE, 0.4)
		field.border_width_bottom = 3 if state == "focus" else 2
		field.content_margin_left = 14
		field.content_margin_right = 14
		theme.set_stylebox(state, "LineEdit", field)
	for part: String in ["slider", "grabber_area", "grabber_area_highlight"]:
		var rail := StyleBoxFlat.new()
		rail.bg_color = Color(GlowButton.PALE, 0.25) if part == "slider" else GlowButton.RED
		rail.content_margin_top = 3
		rail.content_margin_bottom = 3
		theme.set_stylebox(part, "HSlider", rail)


## La police des textes pour les champs HTML du navigateur, en base64.
static func encoded() -> String:
	var font := body() as FontFile
	return Marshalls.raw_to_base64(font.data) if font else ""
