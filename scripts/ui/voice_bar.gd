class_name VoiceBar
extends Control
## À gauche de l'écran : mon micro quand ma voix part, et les joueurs qu'on entend.

const TOP := 190.0
const LINE := 34.0

var names: Array[String] = [] ## Ceux qui parlent, dans l'ordre affiché.
var mine := false
var cut := false ## Mon micro est coupé, et il y a des gens à qui parler.
var _wave := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	Net.voice.changed.connect(refresh)


func refresh() -> void:
	mine = Net.voice.talking
	cut = _is_cut()
	names.clear()
	for peer in Net.voice.speaking():
		names.append(Net.title(peer))
	queue_redraw()


func _is_cut() -> bool:
	return Net.online and Net.playing and Game.muted


func _process(dt: float) -> void:
	if cut != _is_cut():
		refresh()
	if mine or not names.is_empty():
		_wave += dt
		queue_redraw()


func _draw() -> void:
	var y := TOP
	if cut:
		_line(y, "Micro coupé", GlowButton.PALE, 0.0)
		draw_line(Vector2(29, y - 14), Vector2(52, y + 14), GlowButton.RED, 3.0, true)
		y += LINE
	if mine:
		_line(y, "Toi", GlowButton.RED, Net.voice.level)
		y += LINE
	for title in names:
		_line(y, title, GlowButton.PALE, 0.5 + 0.4 * sin(_wave * 9.0 + y))
		y += LINE


## Un micro dessiné, trois barres qui suivent la voix, et le nom.
func _line(y: float, title: String, color: Color, power: float) -> void:
	var at := Vector2(40, y)
	draw_rect(Rect2(at + Vector2(-13, -15), Vector2(49, 32)), Color(GlowButton.NAVY, 0.75))
	draw_circle(at + Vector2(0, -7), 5.0, color)
	draw_rect(Rect2(at + Vector2(-5, -7), Vector2(10, 9)), color)
	draw_circle(at + Vector2(0, 2), 5.0, color)
	draw_arc(at + Vector2(0, 1), 9.0, 0.0, PI, 12, color, 2.0, true)
	draw_line(at + Vector2(0, 10), at + Vector2(0, 15), color, 2.0)
	for i in 3:
		var tall := 5.0 + 15.0 * clampf(power, 0.0, 1.0) * (0.55 + 0.45 * absf(sin(_wave * 11.0 + i * 1.7)))
		draw_rect(Rect2(at + Vector2(16 + i * 6, 2 - tall / 2.0), Vector2(3, tall)), color)
	var font := Fonts.title()
	var from := at + Vector2(40, 9)
	Fonts.halo(self, font, from, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Fonts.LIGHT, 0.7)
	Fonts.write(self, font, from, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color.WHITE)
