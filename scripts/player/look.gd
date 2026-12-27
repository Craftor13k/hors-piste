class_name Look
extends RefCounted
## Apparence d'un joueur, en nombres : son skin, ce qu'il porte à chaque partie du corps,
## ses couleurs et sa peinture. Elle voyage sur le réseau, donc clean() vérifie tout ce
## qui arrive.

enum { SKIN, BONNET, MOUFLES, DOUDOUNE, LUNETTES, BRINDILLE, BOTTES, LEATHER, GLOVES, HOODIE, BOOTS, PAINT }

const WOOLEN := 0
const JEAN := 1
const HIDE := 2 ## Le skin en cuir.
const MITTS := 1 ## À la place MOUFLES…
const LEATHERS := 2
const COAT := 1 ## … et à la place DOUDOUNE.
const SWEAT := 2

const SKINS := ["Normal", "Jean", "Cuir"]
## Chaque partie du corps, et ce qui s'y met.
const PLACES: Array[Array] = [["Tête", BONNET, "Bonnet"], ["Visage", LUNETTES, "Lunettes de soleil"], ["Bouche", BRINDILLE, "Brindille"],
	["Buste", DOUDOUNE, "Doudoune", "Sweat à capuche"], ["Main", MOUFLES, "Moufles", "Gants en cuir"], ["Pied", BOTTES, "Bottes"]]
## Ce qui se teint : [où, ce qu'il faut porter pour le voir, son nom].
const DYES: Array[Array] = [[LEATHER, SKIN, HIDE, "Peau en cuir"], [HOODIE, DOUDOUNE, SWEAT, "Sweat"], [GLOVES, MOUFLES, LEATHERS, "Gants"], [BOOTS, BOTTES, 1, "Bottes"]]
const RESERVED: Array[int] = [LUNETTES, BRINDILLE] ## Aux admins seulement.
const OWNER := "Craftor" ## Le seul compte à porter le sweat.
const DEFAULT: Array[int] = [0, 1, 1, 1, 0, 0, 1, 0x1b191a, 0x8e5a3d, 0x6589c0, 0xcc9768, 0]
const MOST: Array[int] = [2, 1, 2, 2, 1, 1, 1, 0xffffff, 0xffffff, 0xffffff, 0xffffff, 0x7fffffff]
const WOOL: Array[Color] = [Color("e8e6e0"), Color("3f69a8")]


## Une tenue enregistrée avant la version 24 est plus courte : elle garde le reste par
## défaut. Celle de la 24 est plus longue : elle avait deux nombres pour ses fleurs.
static func clean(value: Variant) -> Array[int]:
	var look := DEFAULT.duplicate()
	if value is Array and value.size() == DEFAULT.size() + 2:
		value = value.slice(0, PAINT) + value.slice(PAINT + 2)
	if value is Array and value.size() in [BOTTES + 1, DEFAULT.size()]:
		for i in value.size():
			if value[i] is int and value[i] >= 0 and value[i] <= MOST[i]:
				look[i] = value[i]
	return look


## Ce qu'il porte vraiment : sans être admin, ni lunettes ni brindille ; sans être
## Craftor, pas de sweat.
static func allowed(look: Array[int], admin: bool, owner := false) -> Array[int]:
	var worn := look.duplicate()
	if not admin:
		for part in RESERVED:
			worn[part] = 0
	if worn[DOUDOUNE] == SWEAT and not owner:
		worn[DOUDOUNE] = COAT
	return worn


static func color(look: Array[int], part: int) -> Color:
	return Color.hex(look[part] << 8 | 0xff)


static func number(color: Color) -> int:
	return color.to_rgba32() >> 8


static func skin(look: Array[int]) -> Color:
	return color(look, LEATHER) if look[SKIN] == HIDE else WOOL[look[SKIN]]


## La couleur qui le représente dans les listes et au-dessus de sa tête.
static func coat(look: Array[int]) -> Color:
	return [skin(look), Color("ff7a1a"), color(look, HOODIE)][look[DOUDOUNE]]


static func glove(look: Array[int]) -> Color:
	return [skin(look), Color("a3202c"), color(look, GLOVES)][look[MOUFLES]]
