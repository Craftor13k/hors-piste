class_name NameTag
extends Node3D
## Le nom au-dessus de la tête : badge ADMIN en dégradé, pseudo, puis rang.
##
## Une étiquette n'a qu'une couleur : il y en a une par morceau, toutes au même
## endroit et décalées dans leur propre plan. Elles restent donc alignées, d'où
## qu'on les regarde.

const LETTERS := 44

var _shown := []


func say(name: String, tint: Color, admin: bool, tier: int) -> void:
	if _shown == [name, tint, admin, tier]:
		return
	_shown = [name, tint, admin, tier]
	for old in get_children():
		remove_child(old)
		old.queue_free()
	var font := Fonts.body()
	var pieces := Tiers.pieces(name, tint, admin, tier)
	var widths := pieces.map(func(piece: Array) -> float: return font.get_string_size(piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS).x)
	var x := -(widths.reduce(func(sum: float, wide: float) -> float: return sum + wide, 0.0) as float) / 2.0
	for i in pieces.size():
		if not (pieces[i][0] as String).strip_edges().is_empty():
			var label := Label3D.new()
			label.text = pieces[i][0]
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.font_size = LETTERS
			label.pixel_size = 0.005
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			label.modulate = pieces[i][1]
			label.offset.x = x
			add_child(label)
			Fonts.raise(label)
		x += widths[i]


## Le texte affiché, sans les couleurs.
func text() -> String:
	return "".join(Tiers.pieces(_shown[0], _shown[1], _shown[2], _shown[3]).map(func(piece: Array) -> String: return piece[0])) if not _shown.is_empty() else ""
