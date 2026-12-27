class_name Bouquet
extends RefCounted
## Les fleurs que l'on se pose soi-même, une par une, sur la peau ou les habits. Chacune
## tient à un os et à un morceau du modèle : elle suit ses mouvements, et disparaît avec
## l'habit qui la porte. Elles voyagent à la suite de la peinture (Paints).

enum { PART, BONE, AT, OUT, SPIN, SIZE, KIND, COLOR }

## Où une fleur peut se poser ; son numéro voyage sur le réseau.
const PARTS: Array[String] = ["Corps", "Buste", "Mains", "Pieds", "Machoire", "Bonnet", "Moufles", "Gants", "Doudoune", "Sweat", "Bottes"]
const KINDS: Array[String] = ["Marguerite", "Tournesol", "Rose", "Étoile"]
const MOST := 80
const BYTES := 32
const SIZES := Vector2(0.03, 0.2) ## Rayon, en mètres sur le personnage.
const MARK := "FLRS"
const HEART := Color("ffb21f")


## Une fleur, dans le repère du modèle : [morceau, os, où, vers où, tour, taille, sorte, couleur].
static func one(part: int, bone: int, at: Vector3, out: Vector3, spin: float, size: float, kind: int, color: Color) -> Array:
	return [part, bone, at, out, spin, size, kind, color]


static func pack(flowers: Array[Array]) -> PackedByteArray:
	if flowers.is_empty():
		return PackedByteArray()
	var bytes := MARK.to_ascii_buffer()
	for flower in flowers.slice(0, MOST):
		var piece := PackedByteArray()
		piece.resize(BYTES)
		piece[0] = flower[PART]
		piece[1] = flower[BONE]
		piece[2] = flower[KIND]
		piece[3] = int(fposmod(flower[SPIN], TAU) / TAU * 255.0)
		for i in 3:
			piece.encode_float(4 + i * 4, flower[AT][i])
			piece.encode_float(16 + i * 4, flower[OUT][i])
		piece[28] = int(clampf(inverse_lerp(SIZES.x, SIZES.y, flower[SIZE]), 0.0, 1.0) * 255.0)
		piece[29] = (flower[COLOR] as Color).r8
		piece[30] = (flower[COLOR] as Color).g8
		piece[31] = (flower[COLOR] as Color).b8
		bytes.append_array(piece)
	return bytes


## Ce qui arrive du réseau est vérifié : une fleur bancale est laissée de côté.
static func unpack(bytes: PackedByteArray) -> Array[Array]:
	var flowers: Array[Array] = []
	if bytes.size() < 4 or bytes.slice(0, 4).get_string_from_ascii() != MARK:
		return flowers
	for i in mini(MOST, (bytes.size() - 4) / BYTES):
		var from := 4 + i * BYTES
		var at := Vector3(bytes.decode_float(from + 4), bytes.decode_float(from + 8), bytes.decode_float(from + 12))
		var out := Vector3(bytes.decode_float(from + 16), bytes.decode_float(from + 20), bytes.decode_float(from + 24))
		if bytes[from] >= PARTS.size() or bytes[from + 2] >= KINDS.size() or not at.is_finite() or at.length() > 3.0 or not out.is_finite() or absf(out.length() - 1.0) > 0.1:
			continue
		flowers.append(one(bytes[from], bytes[from + 1], at, out, bytes[from + 3] / 255.0 * TAU, lerpf(SIZES.x, SIZES.y, bytes[from + 28] / 255.0), bytes[from + 2], Color8(bytes[from + 29], bytes[from + 30], bytes[from + 31])))
	return flowers


## Ajoute cette fleur à une forme accrochée à un os. rest : cet os, au repos.
static func grow(lp: LowPoly, flower: Array, rest: Transform3D) -> void:
	var out: Vector3 = (flower[OUT] as Vector3).normalized()
	var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
	var size: float = flower[SIZE] / Hero.TALL
	var here := Transform3D(Basis(side, out, side.cross(out)).rotated(out, flower[SPIN]) * Basis.from_scale(Vector3.ONE * size), flower[AT] + out * size * 0.06)
	shape(lp, rest.affine_inverse() * here, flower[KIND], flower[COLOR])


## Une fleur d'un mètre de rayon, ouverte vers le haut.
static func shape(lp: LowPoly, where: Transform3D, kind: int, color: Color) -> void:
	var dark := color.darkened(0.22)
	match kind:
		0:
			_ring(lp, where, 9, 1.0, 0.24, 0.0, 0.14, color, dark)
			_heart(lp, where, 0.3, 0.2, HEART)
		1:
			_ring(lp, where, 13, 1.0, 0.17, 0.0, 0.1, dark, dark.darkened(0.15))
			_ring(lp, where.rotated_local(Vector3.UP, 0.24), 13, 0.86, 0.17, 0.05, 0.18, color, dark)
			_heart(lp, where, 0.46, 0.18, Color("5a3216"))
		2:
			for i in 4: # Des pétales serrés, de plus en plus droits.
				_ring(lp, where.rotated_local(Vector3.UP, i * 0.7), 5, 1.0 - i * 0.22, 0.5 - i * 0.09, i * 0.09, 0.14 + i * 0.16, color.lightened(0.06 * i), dark)
			_heart(lp, where, 0.14, 0.42, dark)
		3:
			_ring(lp, where, 5, 1.0, 0.36, 0.0, 0.2, color, dark)
			_heart(lp, where, 0.24, 0.24, HEART)


## Une couronne de pétales pointus, qui se creusent vers le milieu.
static func _ring(lp: LowPoly, where: Transform3D, count: int, far: float, wide: float, low: float, rise: float, color: Color, dark: Color) -> void:
	for i in count:
		var a := TAU * i / count
		var way := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a)) * wide
		var root := where * (Vector3.UP * low)
		var left := where * (way * far * 0.58 + side + Vector3.UP * (low + rise))
		var right := where * (way * far * 0.58 - side + Vector3.UP * (low + rise))
		var ridge := where * (way * far * 0.55 + Vector3.UP * (low + rise * 0.55))
		var tip := where * (way * far + Vector3.UP * (low + rise * 0.7))
		for face: Array in [[root, left, ridge, dark], [root, ridge, right, dark], [left, tip, ridge, color], [ridge, tip, right, color]]:
			lp.triangle(face[0], face[1], face[2], face[3])
			lp.triangle(face[0], face[2], face[1], face[3]) # Vu aussi par-dessous.


static func _heart(lp: LowPoly, where: Transform3D, wide: float, tall: float, color: Color) -> void:
	for i in 8:
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		var low := [where * Vector3(cos(a) * wide, 0.02, sin(a) * wide), where * Vector3(cos(b) * wide, 0.02, sin(b) * wide)]
		var high := [where * Vector3(cos(a) * wide * 0.7, tall, sin(a) * wide * 0.7), where * Vector3(cos(b) * wide * 0.7, tall, sin(b) * wide * 0.7)]
		lp.triangle(low[0], high[0], low[1], color)
		lp.triangle(low[1], high[0], high[1], color)
		lp.triangle(high[0], where * Vector3(0, tall * 1.15, 0), high[1], color.lightened(0.08))
