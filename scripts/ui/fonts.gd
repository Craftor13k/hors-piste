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


## La police des textes pour les champs HTML du navigateur, en base64.
static func encoded() -> String:
	var font := body() as FontFile
	return Marshalls.raw_to_base64(font.data) if font else ""
