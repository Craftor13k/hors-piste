class_name TouchPad
extends TouchScreenButton
## Un bouton tactile, du même style que ceux des menus : une plaque bleu nuit au
## coin coupé, un filet clair, et du rouge quand on appuie.

var title := "": ## Le nom affiché, qui change selon ce qu'on fait.
	set(value):
		if value != title:
			title = value
			queue_redraw()
var chosen := false: ## Pendant le réglage des boutons.
	set(value):
		chosen = value
		queue_redraw()
var side := 110.0
var _hot := 0.0


static func create(label: String, wide: float) -> TouchPad:
	var button := TouchPad.new()
	button.title = label
	button.side = wide
	var zone := RectangleShape2D.new()
	zone.size = Vector2.ONE * wide
	button.shape = zone
	button.shape_centered = true
	# Transparente : elle donne sa taille à la zone où l'on appuie.
	button.texture_normal = ImageTexture.create_from_image(Image.create_empty(int(wide), int(wide), false, Image.FORMAT_RGBA8))
	button.self_modulate = Color.WHITE
	return button


func _process(dt: float) -> void:
	var goal := 1.0 if is_pressed() and not action.is_empty() else 0.0
	if _hot != goal:
		_hot = move_toward(_hot, goal, 9.0 * dt)
		queue_redraw()


func _draw() -> void:
	var warm := 1.0 if chosen else _hot
	plate(self, Rect2(Vector2.ZERO, Vector2.ONE * side), warm)
	var font := Fonts.title()
	var letters := 20
	while letters > 9 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > side - 14.0:
		letters -= 1
	var at := Vector2(0, side / 2.0 + (font.get_ascent(letters) - font.get_descent(letters)) / 2.0)
	Fonts.halo(self, font, at, title, HORIZONTAL_ALIGNMENT_CENTER, side, letters, Fonts.LIGHT.lerp(GlowButton.RED, warm), 0.6 + 1.2 * warm)
	Fonts.write(self, font, at, title, HORIZONTAL_ALIGNMENT_CENTER, side, letters, GlowButton.PALE.lerp(Color.WHITE, warm))


## La plaque des boutons, en deux coins coupés. warm : 1 quand on appuie.
static func plate(on: CanvasItem, box: Rect2, warm: float) -> void:
	var cut := box.size.x * 0.17
	var a := box.position
	var b := box.end
	var shape := PackedVector2Array([a, Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut), b, Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut)])
	on.draw_colored_polygon(shape, Color(GlowButton.NAVY.lerp(GlowButton.RED.darkened(0.35), warm), 0.62 + 0.2 * warm))
	shape.append(a)
	on.draw_polyline(shape, Color(GlowButton.PALE.lerp(GlowButton.RED, warm), 0.5 + 0.5 * warm), 1.8, true)
	# Un trait rouge au coin, comme au bord des plaques du menu.
	on.draw_polyline(PackedVector2Array([a + Vector2(0, cut), a, a + Vector2(cut, 0)]), GlowButton.RED, 3.0, true)
