class_name Adventures
extends Control
## Le menu de la planète jaune : une carte par aventure, avec son titre et son image.

signal chosen(name: String)
signal left

## Titre affiché, image, et ce que Main lance.
const CARDS: Array[Array] = [["HORS-PISTE", "res://assets/aventure_hors_piste.jpg", "hors-piste"]]
const CARD := Vector2(440, 306)

var cards: Array[Button] = []
var back: GlowButton


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.09, 0.04, 0.01, 0.55)
	shade.set_anchors_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	var all := VBoxContainer.new()
	all.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 48)
	all.add_theme_constant_override("separation", 22)
	add_child(all)
	var title := Label.new()
	title.text = "PLANÈTE AVENTURE"
	title.add_theme_font_override("font", Fonts.title())
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color("ffd96b"))
	Fonts.glow(title)
	all.add_child(title)
	var sheet := ScrollContainer.new()
	sheet.size_flags_vertical = SIZE_EXPAND_FILL
	sheet.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	all.add_child(sheet)
	var row := HFlowContainer.new()
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 28)
	row.add_theme_constant_override("v_separation", 28)
	sheet.add_child(row)
	for card in CARDS:
		var button := _card(card)
		row.add_child(button)
		cards.append(button)
	back = GlowButton.create("Retour au POD", 26, GlowButton.Kind.ITEM)
	back.pressed.connect(func() -> void: left.emit())
	all.add_child(back)


func _card(card: Array) -> Button:
	var button := Button.new()
	button.custom_minimum_size = CARD
	button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	button.tooltip_text = card[0]
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var picture: Texture2D = load(card[1])
	var warm := {"much": 0.0}
	button.draw.connect(func() -> void:
		var much: float = warm.much
		var box := Rect2(Vector2.ZERO, button.size)
		button.draw_rect(box.grow(4.0 + 5.0 * much), Color(GlowButton.RED, 0.18 + 0.3 * much))
		button.draw_rect(box, Color("14121c"))
		var seen := Rect2(6, 6, box.size.x - 12, box.size.y - 70)
		# La même image, un peu plus près quand on la vise.
		var whole := picture.get_size()
		var part := whole * (1.0 - 0.09 * much)
		part.x = minf(part.x, part.y * seen.size.x / seen.size.y)
		part.y = part.x * seen.size.y / seen.size.x
		button.draw_texture_rect_region(picture, seen, Rect2((whole - part) / 2.0, part), Color(1, 1, 1).lerp(Color(1.15, 1.12, 1.05), much))
		button.draw_rect(box, Color.WHITE if much > 0.5 else GlowButton.RED, false, 3.0)
		var font := Fonts.title()
		var base := Vector2(20, box.size.y - 20)
		Fonts.halo(button, font, base, card[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 34, GlowButton.RED, 0.6 + much)
		Fonts.write(button, font, base, card[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color.WHITE))
	var heat := func(to: float) -> void:
		var tween := button.create_tween()
		tween.tween_method(func(much: float) -> void:
			warm.much = much
			button.queue_redraw(), float(warm.much), to, 0.16)
	button.mouse_entered.connect(heat.bind(1.0))
	button.mouse_exited.connect(heat.bind(0.0))
	button.focus_entered.connect(heat.bind(1.0))
	button.focus_exited.connect(heat.bind(0.0))
	button.pressed.connect(func() -> void: chosen.emit(card[2]))
	return button
