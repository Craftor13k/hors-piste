class_name Flame
extends RefCounted
## Le curseur des menus : une petite flamme qui danse. Sa pointe est l'endroit où
## l'on clique. Chaque image est calculée ici une fois, puis réemployée.

const SIZE := Vector2i(34, 46)
const TIP := Vector2(9, 3)
const FRAMES := 10
const RATE := 14.0 ## Images par seconde.
const SHAPES: Array[Input.CursorShape] = [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND, Input.CURSOR_IBEAM]

static var _pictures: Array[ImageTexture] = []
static var _shown := -1


## La fait danser, à appeler à chaque image. Sans souris, il n'y a rien à montrer.
static func dance() -> void:
	if Game.touch or DisplayServer.get_name() == "headless":
		return
	var now := int(Time.get_ticks_msec() * 0.001 * RATE) % FRAMES
	if now == _shown:
		return
	_shown = now
	if _pictures.is_empty():
		for i in FRAMES:
			_pictures.append(ImageTexture.create_from_image(picture(i / float(FRAMES))))
	for shape in SHAPES:
		Input.set_custom_mouse_cursor(_pictures[now], shape, TIP)


## Une image de la flamme ; part : où elle en est de sa danse, de 0 à 1.
static func picture(part: float) -> Image:
	var image := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	for y in SIZE.y:
		for x in SIZE.x:
			var color := Color(0, 0, 0, 0)
			# Une grande langue, et une petite qui lèche le côté.
			var outer := maxf(_inside(Vector2(x, y), part, 1.0), _inside((Vector2(x, y) - Vector2(16.5, 16.0)) / 0.66, part + 0.4, 0.85))
			if outer > 0.0:
				color = Color("8a1206").lerp(Color("ff3a12"), smoothstep(0.0, 0.3, outer))
				color = color.lerp(Color("ff8c1a"), smoothstep(0.25, 0.5, outer))
				color = color.lerp(Color("ffd23f"), smoothstep(0.48, 0.68, outer))
				color = color.lerp(Color("fff6d0"), smoothstep(0.72, 0.92, outer))
				color.a = smoothstep(0.0, 0.14, outer)
			image.set_pixel(x, y, color)
	return image


## 0 au bord de la flamme, 1 en son cœur.
static func _inside(at: Vector2, part: float, wide: float) -> float:
	var up := inverse_lerp(SIZE.y - 2.0, TIP.y, at.y) # 0 en bas, 1 à la pointe.
	if up <= 0.0 or up >= 1.0:
		return 0.0
	var beat := TAU * part
	# Le bas ne bouge pas ; plus on monte, plus elle ondule, sauf la pointe même.
	var middle := lerpf(18.0, TIP.x, pow(up, 1.7)) + 2.6 * sin(beat - up * 5.0) * up * (1.0 - up) * 2.0
	var half := 12.5 * wide * pow(sin(PI * pow(up, 0.62)), 0.85) * (1.0 - 0.35 * up)
	half += 0.9 * sin(beat * 2.0 + up * 9.0) * up * (1.0 - up) * 2.0
	if half <= 0.2:
		return 0.0
	var side := 1.0 - absf(at.x - middle) / half
	return clampf(minf(side, up * 5.0) * lerpf(1.25, 0.75, up), 0.0, 1.0)
