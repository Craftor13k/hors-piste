class_name Tiers
extends RefCounted
## Les rangs du classement, du meilleur au dernier, et le badge des admins. Un rang
## est un nombre de 0 (HT1) à 9 (LT5) ; le serveur les garde.

const NAMES: Array[String] = ["HT1", "LT1", "HT2", "LT2", "HT3", "LT3", "HT4", "LT4", "HT5", "LT5"]
const LOWEST := 9 ## Tout le monde commence en LT5.
const COLORS: Array[Color] = [Color("ffd23f"), Color("ff9f43"), Color("5fd4ff"), Color("59e08a"), Color("b7c3dc")] ## Un par numéro.
const BADGE := "ADMIN"
const REDS: Array[Color] = [Color("ffa58f"), Color("ff3030"), Color("c8101c")] ## Son dégradé.


static func clean(value: Variant) -> int:
	return clampi(int(value), 0, LOWEST) if (value is int or value is float) and is_finite(value) else LOWEST


static func title(tier: int) -> String:
	return NAMES[clean(tier)]


## HT, le haut du rang, est plus vif que LT.
static func color(tier: int) -> Color:
	tier = clean(tier)
	return COLORS[tier / 2] if tier % 2 == 0 else COLORS[tier / 2].lerp(Color("66718c"), 0.38)


## Couleur d'une lettre du badge, de 0 (la première) à 1.
static func red(part: float) -> Color:
	return REDS[0].lerp(REDS[1], part * 2.0) if part < 0.5 else REDS[1].lerp(REDS[2], part * 2.0 - 1.0)


## Les morceaux d'un nom : [texte, couleur], lettre par lettre pour le badge.
## Sans rang, on ne l'écrit pas.
static func pieces(name: String, tint: Color, admin: bool, tier := -1) -> Array[Array]:
	var all: Array[Array] = []
	if admin:
		for i in BADGE.length():
			all.append([BADGE[i], red(i / (BADGE.length() - 1.0))])
		all.append([" ", tint])
	all.append([name, tint])
	if tier >= 0:
		all.append([" " + title(tier), color(tier)])
	return all


## Écrit un nom complet, comme Fonts.write. Renvoie sa largeur.
static func write(on: CanvasItem, font: Font, at: Vector2, letters: int, name: String, tint: Color, admin: bool, tier: int) -> float:
	var x := 0.0
	for piece in pieces(name, tint, admin, tier):
		Fonts.write(on, font, at + Vector2(x, 0), piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, letters, piece[1])
		x += font.get_string_size(piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	return x
