class_name Look
extends RefCounted
## Apparence d'un joueur : une liste d'indices dans les palettes ci-dessous.
## Elle voyage sur le réseau, donc clean() vérifie tout ce qui arrive.

enum { COAT, PANTS, HAT, BAG, SKIN, HEAD }

const PARTS := ["Veste", "Pantalon", "Bonnet / casque", "Sac à dos", "Peau", "Coiffe"]
const CLOTH: Array[Color] = [Color("ff7a1a"), Color("3aa0e8"), Color("7bc043"), Color("d65bd0"), Color("e2483d"),
	Color("f0c62e"), Color("1fc7b6"), Color("6a4fc4"), Color("26344d"), Color("e9edf2")]
const SKINS: Array[Color] = [Color("f4d0b0"), Color("e3b08c"), Color("c98d63"), Color("a56a43"), Color("7a4a2e"), Color("513021")]
const HEADS := ["Bonnet", "Casque", "Casquette", "Cheveux"]
const DEFAULT: Array[int] = [0, 8, 6, 5, 1, 0]


static func count(part: int) -> int:
	return SKINS.size() if part == SKIN else (HEADS.size() if part == HEAD else CLOTH.size())


static func clean(value: Variant) -> Array[int]:
	var look := DEFAULT.duplicate()
	if value is Array and value.size() == DEFAULT.size():
		for i in look.size():
			if value[i] is int and value[i] >= 0 and value[i] < count(i):
				look[i] = value[i]
	return look


static func coat(look: Array[int]) -> Color:
	return CLOTH[look[COAT]]
