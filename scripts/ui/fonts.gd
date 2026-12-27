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
			# Une seule fois : chaque changement refait la mise en page de tout le
			# menu, sans fin s'il vient d'un dessin.
			if font.fallbacks != [_plain]:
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
	tint()


## Champs et réglettes, assortis aux boutons du menu.
static func tint() -> void:
	var theme := ThemeDB.get_default_theme()
	for state: String in ["normal", "focus", "read_only"]:
		var field := StyleBoxFlat.new()
		field.bg_color = Color(GlowButton.NAVY, 0.86)
		field.border_color = GlowButton.RED if state == "focus" else Color(GlowButton.PALE, 0.4)
		field.border_width_bottom = 3 if state == "focus" else 2
		field.content_margin_left = 14
		field.content_margin_right = 14
		theme.set_stylebox(state, "LineEdit", field)
	for part: String in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var bar := StyleBoxFlat.new()
		bar.bg_color = Color(GlowButton.PALE, 0.18) if part == "scroll" else Color(GlowButton.RED, 0.8 if part == "grabber" else 1.0)
		bar.set_corner_radius_all(4)
		bar.content_margin_left = 4
		bar.content_margin_right = 4
		theme.set_stylebox(part, "VScrollBar", bar)
	for part: String in ["slider", "grabber_area", "grabber_area_highlight"]:
		var rail := StyleBoxFlat.new()
		rail.bg_color = Color(GlowButton.PALE, 0.25) if part == "slider" else GlowButton.RED
		rail.content_margin_top = 3
		rail.content_margin_bottom = 3
		theme.set_stylebox(part, "HSlider", rail)


const LIGHT := Color("8fb8ff") ## Lueur des textes du menu.
const DARK := Color("050a18") ## En jeu : sur la neige, une lueur claire serait invisible.
## Halos superposés, du plus serré au plus large, pour des lettres de 32.
const HALO: Array[float] = [3.0, 6.0, 9.0, 12.0, 16.0, 20.0, 25.0, 30.0]


## Les lettres ont une épaisseur : leur tranche, plus sombre, dépasse en bas à
## droite, de tant de pixels.
static func depth(letters: int) -> int:
	return clampi(roundi(letters * 0.07), 1, 5)


static func side(color: Color) -> Color:
	return Color(color.darkened(0.62).lerp(DARK, 0.25), color.a)


static func step(i: int) -> Vector2:
	return Vector2(0.7 * i, i)


## Un texte en relief, dessiné à la main : comme draw_string.
static func write(on: CanvasItem, font: Font, at: Vector2, text: String, align: HorizontalAlignment, width: float, letters: int, color := Color.WHITE) -> void:
	for i in range(depth(letters), 0, -1):
		on.draw_string(font, at + step(i), text, align, width, letters, side(color))
	on.draw_string(font, at, text, align, width, letters, color)


## Le relief d'un texte posé dans le décor : des copies plus sombres derrière lui.
static func raise(label: Label3D) -> void:
	for i in range(1, 4):
		var copy := Label3D.new()
		for same: String in ["text", "font_size", "pixel_size", "billboard"]:
			copy.set(same, label.get(same))
		copy.modulate = side(label.modulate)
		copy.outline_size = 0
		copy.offset = Vector2(0.7, -1.0) * i * label.font_size * 0.028
		copy.render_priority = label.render_priority - i
		copy.outline_render_priority = copy.render_priority
		label.add_child(copy)
	label.outline_render_priority = label.render_priority - 4


## Change ce texte et son relief.
static func rewrite(label: Label3D, text: String) -> void:
	label.text = text
	for copy: Label3D in label.find_children("*", "Label3D", false, false):
		copy.text = text


## Lueur douce autour d'un texte dessiné à la main, à appeler avant lui.
static func halo(on: CanvasItem, font: Font, at: Vector2, text: String, align: HorizontalAlignment, width: float, letters: int, color: Color, strength := 1.0) -> void:
	for i in range(HALO.size() - 1, -1, -1):
		on.draw_string_outline(font, at, text, align, width, letters, _reach(i, letters), Color(color, _soft(i, strength)))


## La même autour d'une étiquette, dont la taille et la couleur sont déjà choisies.
static func glow(label: Label, dark := false) -> void:
	var look := LabelSettings.new()
	# Créée avant apply(), une étiquette garde en mémoire la police de Godot.
	look.font = label.get_theme_font("font") if label.has_theme_font_override("font") else body()
	look.font_size = label.get_theme_font_size("font_size")
	look.font_color = label.get_theme_color("font_color")
	look.stacked_shadow_count = depth(look.font_size)
	for i in look.stacked_shadow_count:
		look.set_stacked_shadow_offset(i, step(i + 1))
		look.set_stacked_shadow_color(i, side(look.font_color))
	look.stacked_outline_count = HALO.size()
	for i in HALO.size():
		look.set_stacked_outline_size(i, _reach(i, look.font_size))
		look.set_stacked_outline_color(i, Color(DARK, _soft(i, 1.3)) if dark else Color(LIGHT, _soft(i, 0.6)))
	label.label_settings = look


static func _soft(i: int, strength: float) -> float:
	return minf(1.0, 0.13 * strength * pow(1.0 - 0.1 * i, 2.0))


static func _reach(i: int, letters: int) -> int:
	return maxi(i + 1, roundi(HALO[i] * minf(letters / 32.0, 1.4)))


## La police des textes pour les champs HTML du navigateur, en base64.
static func encoded() -> String:
	var font := body() as FontFile
	return Marshalls.raw_to_base64(font.data) if font else ""
