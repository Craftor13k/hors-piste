class_name PlayerList
extends Control
## Joueurs de la partie, affichés tant qu'on garde la touche enfoncée.

const WIDTH := 520.0
const ROW := 46.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false


func _process(_dt: float) -> void:
	if visible:
		queue_redraw()


## [pseudo, précisions, couleur] de chaque joueur, l'hôte en premier.
func rows() -> Array[Array]:
	var all: Array[Array] = []
	var peers := Net.seen()
	peers.sort_custom(func(a: int, b: int) -> bool: return a == Net.host_id and b != Net.host_id)
	for peer in peers:
		var more: Array[String] = []
		if peer == Net.me():
			more.append("toi")
		if Net.is_vanished(peer):
			more.append("caché")
		if Net.online and peer == Net.host_id:
			more.append("hôte")
		if Net.is_admin(peer):
			more.append("admin")
		if Net.is_creative(peer):
			more.append("créatif")
		all.append([Net.title(peer), "  ·  ".join(more), Look.coat(Net.look(peer))])
	return all


func _draw() -> void:
	var font := Fonts.title()
	var list := rows()
	var box := Rect2((size.x - WIDTH) / 2, 130, WIDTH, 62 + list.size() * ROW + 12)
	draw_rect(box, Color(GlowButton.NAVY, 0.88))
	draw_rect(Rect2(box.position, Vector2(WIDTH, 4)), GlowButton.RED)
	var top := box.position + Vector2(22, 40)
	Fonts.write(self, font, top, "Joueurs", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, GlowButton.PALE)
	var count := "%d/%d" % [list.size(), Net.MAX_PLAYERS] if Net.online else "seul"
	if not Net.room.is_empty():
		count += "   ·   code " + Hud.spaced(Net.room)
	Fonts.write(self, font, top, count, HORIZONTAL_ALIGNMENT_RIGHT, WIDTH - 44, 17, Color("a9b8da"))
	for i in list.size():
		var row := Rect2(box.position + Vector2(12, 60 + i * ROW), Vector2(WIDTH - 24, ROW - 6))
		draw_rect(row, Color(1, 1, 1, 0.06))
		draw_rect(Rect2(row.position, Vector2(5, row.size.y)), list[i][2])
		Fonts.write(self, font, row.position + Vector2(20, 27), list[i][0], HORIZONTAL_ALIGNMENT_LEFT, 260, 20, Color.WHITE)
		Fonts.write(self, font, row.position + Vector2(0, 26), list[i][1], HORIZONTAL_ALIGNMENT_RIGHT, row.size.x - 14, 15, Color("ffc25c"))
