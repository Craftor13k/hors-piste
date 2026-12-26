class_name LobbyNames
extends Control
## Au salon, les joueurs de la partie : badge des admins, pseudo et rang.

const ROW := 32.0
const LETTERS := 22


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	Net.roster_changed.connect(_fit)
	visibility_changed.connect(_fit)


func _fit() -> void:
	custom_minimum_size = Vector2(440, Net.seen().size() * ROW)
	queue_redraw()


func _draw() -> void:
	var y := 24.0
	for peer in Net.seen():
		var x := 14.0 + Tiers.write(self, Fonts.body(), Vector2(14, y), LETTERS, Net.title(peer), Color.WHITE, Net.is_admin(peer), Net.tier(peer))
		draw_rect(Rect2(0, y - 14, 5, 16), Look.coat(Net.look(peer)))
		if peer == Net.me():
			Fonts.write(self, Fonts.body(), Vector2(x + 10, y), "(toi, caché)" if Net.vanishing else "(toi)", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("a9b8da"))
		y += ROW
