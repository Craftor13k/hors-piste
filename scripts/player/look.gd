class_name Look
extends RefCounted
## Apparence d'un joueur : son skin, puis un 0 ou un 1 par accessoire. Elle voyage sur
## le réseau, donc clean() vérifie tout ce qui arrive.

enum { SKIN, BONNET, MOUFLES, DOUDOUNE, LUNETTES, BRINDILLE, BOTTES }

const SKINS := ["Normal", "Jean"]
## Chaque partie du corps, et l'accessoire qui s'y met.
const PLACES: Array[Array] = [["Tête", BONNET, "Bonnet"], ["Visage", LUNETTES, "Lunettes de soleil"], ["Bouche", BRINDILLE, "Brindille"],
	["Buste", DOUDOUNE, "Doudoune"], ["Main", MOUFLES, "Moufles"], ["Pied", BOTTES, "Bottes"]]
const RESERVED: Array[int] = [LUNETTES, BRINDILLE] ## Aux admins seulement.
const DEFAULT: Array[int] = [0, 1, 1, 1, 0, 0, 1]
const WOOL: Array[Color] = [Color("e8e6e0"), Color("3f69a8")]


static func clean(value: Variant) -> Array[int]:
	var look := DEFAULT.duplicate()
	if value is Array and value.size() == DEFAULT.size():
		for i in look.size():
			if value[i] is int and value[i] in [0, 1]:
				look[i] = value[i]
	return look


## Ce qu'il porte vraiment : sans être admin, ni lunettes ni brindille.
static func allowed(look: Array[int], admin: bool) -> Array[int]:
	var worn := look.duplicate()
	if not admin:
		for part in RESERVED:
			worn[part] = 0
	return worn


## La couleur qui le représente dans les listes et au-dessus de sa tête.
static func coat(look: Array[int]) -> Color:
	return Color("ff7a1a") if look[DOUDOUNE] else WOOL[look[SKIN]]


static func glove(look: Array[int]) -> Color:
	return Color("a3202c") if look[MOUFLES] else WOOL[look[SKIN]]
