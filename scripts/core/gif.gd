class_name Gif
extends RefCounted
## Lecteur de GIF animés, d'après la norme GIF89a, et de WebP animés, que le web
## appelle souvent « GIF » : Godot ne lit ni les uns ni les autres.
##
## Dans la compression LZW, chaque mot du dictionnaire est une suite de points déjà
## décodée. On en garde donc l'endroit et la longueur, et on la recopie d'un bloc.
## Les grandes images sont réduites en les dessinant, un point sur deux par exemple.

const FASTEST := 1.0 / 15.0 - 0.001 ## Durée minimale d'une image : les plus brèves sont sautées.
const LARGEST := 16_000_000 ## Points d'une image, au plus.

var frames: Array[Image] = []
var ends := PackedFloat32Array() ## Fin de chaque image, en secondes.
var _bytes := PackedByteArray()
var _at := 0
var _full := Vector2i.ZERO ## Taille d'origine.
var _size := Vector2i.ZERO ## Taille gardée.
var _canvas := PackedInt32Array() ## Un entier par point : rouge, vert, bleu, opacité.


## Les premières secondes d'un GIF, ou null s'il est illisible. S'arrête au bout de
## patience millisecondes, avec ce qui est déjà lu.
static func read(bytes: PackedByteArray, longest: float, widest: int, patience := 8000) -> Gif:
	if bytes.size() < 14 or bytes.slice(0, 4).get_string_from_ascii() != "GIF8":
		return null
	var gif := Gif.new()
	gif._bytes = bytes.duplicate()
	gif._bytes.resize(bytes.size() + 16) # Un fichier coupé ne fait pas lire au-delà.
	gif._decode(bytes.size(), longest, widest, Time.get_ticks_msec() + patience)
	return gif if not gif.frames.is_empty() else null


## Un WebP animé : chaque image y est un petit WebP, que Godot sait lire une fois
## remis dans son enveloppe. Null si ce n'en est pas un.
static func read_webp(bytes: PackedByteArray, longest: float, patience := 8000) -> Gif:
	if bytes.size() < 30 or bytes.slice(12, 16).get_string_from_ascii() != "VP8X" or bytes[20] & 2 == 0:
		return null
	var gif := Gif.new()
	gif._bytes = bytes
	gif._size = Vector2i(gif._three(24), gif._three(27)) + Vector2i.ONE
	if gif._size.x * gif._size.y > LARGEST:
		return null
	var limit := Time.get_ticks_msec() + patience
	var canvas := Image.create(gif._size.x, gif._size.y, false, Image.FORMAT_RGBA8)
	var at := 12
	var time := 0.0
	while at + 8 <= bytes.size() and time < longest and Time.get_ticks_msec() < limit:
		var size := bytes.decode_u32(at + 4)
		if bytes.slice(at, at + 4).get_string_from_ascii() == "ANMF" and size > 24 and at + 8 + size <= bytes.size():
			var spot := Rect2i(Vector2i(gif._three(at + 8), gif._three(at + 11)) * 2, Vector2i(gif._three(at + 14), gif._three(at + 17)) + Vector2i.ONE)
			var image := Image.new()
			if image.load_webp_from_buffer(_wrap(bytes.slice(at + 24, at + 8 + size), spot.size)) != OK:
				break
			image.convert(Image.FORMAT_RGBA8)
			if bytes[at + 23] & 2:
				canvas.blit_rect(image, Rect2i(Vector2i.ZERO, spot.size), spot.position)
			else:
				canvas.blend_rect(image, Rect2i(Vector2i.ZERO, spot.size), spot.position)
			time += maxf(0.01, gif._three(at + 20) / 1000.0)
			if time - (gif.ends[-1] if not gif.ends.is_empty() else 0.0) >= FASTEST:
				gif.frames.append(canvas.duplicate())
				gif.ends.append(time)
			if bytes[at + 23] & 1:
				canvas.fill_rect(spot, Color(0, 0, 0, 0))
		at += 8 + size + size % 2
	return gif if not gif.frames.is_empty() else null


## Une image d'un WebP animé, avec l'en-tête d'un WebP ordinaire.
static func _wrap(data: PackedByteArray, size: Vector2i) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	out.put_data("RIFF".to_ascii_buffer())
	out.put_u32(4 + 18 + data.size())
	out.put_data("WEBPVP8X".to_ascii_buffer())
	out.put_u32(10)
	out.put_u32(0x10) # Peut avoir des trous.
	for side: int in [size.x - 1, size.y - 1]:
		out.put_u16(side & 0xFFFF)
		out.put_u8(side >> 16)
	out.put_data(data)
	return out.data_array


func _three(at: int) -> int:
	return _bytes[at] | _bytes[at + 1] << 8 | _bytes[at + 2] << 16


func _decode(length: int, longest: float, widest: int, limit: int) -> void:
	_full = Vector2i(_bytes.decode_u16(6), _bytes.decode_u16(8))
	if _full.x * _full.y < 1 or _full.x * _full.y > LARGEST:
		return
	var zoom := minf(1.0, float(widest) / maxi(_full.x, _full.y))
	_size = Vector2i((Vector2(_full) * zoom).round()).max(Vector2i.ONE)
	_canvas.resize(_size.x * _size.y)
	_at = 13
	var shared := _palette(_bytes[10])
	var wait := 0.1
	var hidden := -1 ## Couleur transparente.
	var after := 0 ## Ce que devient l'image avant la suivante.
	var time := 0.0
	while _at < length and time < longest and Time.get_ticks_msec() < limit:
		var mark := _bytes[_at]
		_at += 1
		if mark == 0x21:
			if _bytes[_at] == 0xF9:
				var flags := _bytes[_at + 2]
				var cents := _bytes.decode_u16(_at + 3)
				after = (flags >> 2) & 7
				wait = 0.1 if cents < 2 else cents / 100.0 # Comme les navigateurs.
				hidden = _bytes[_at + 5] if flags & 1 else -1
			_at += 1
			_blocks()
		elif mark == 0x2C:
			var before := _canvas.duplicate() if after == 3 else PackedInt32Array()
			var spot := _draw(shared, hidden)
			if spot.size == Vector2i.ZERO:
				return
			time += wait
			if time - (ends[-1] if not ends.is_empty() else 0.0) >= FASTEST:
				frames.append(Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_RGBA8, _canvas.to_byte_array()))
				ends.append(time)
			if after == 3:
				_canvas = before
			elif after == 2:
				_erase(spot)
			hidden = -1
			after = 0
		else:
			return # 0x3B : fin du fichier.


## La palette annoncée par ces drapeaux, vide s'il n'y en a pas.
func _palette(flags: int) -> PackedInt32Array:
	var colors := PackedInt32Array()
	if flags & 0x80:
		colors.resize(256)
		for i in 2 << (flags & 7):
			if _at + 3 <= _bytes.size():
				colors[i] = _bytes[_at] | _bytes[_at + 1] << 8 | _bytes[_at + 2] << 16 | 0xFF000000
			_at += 3
	return colors


## Les données qui suivent, coupées en blocs de 255 octets au plus.
func _blocks() -> PackedByteArray:
	var all := PackedByteArray()
	while _at < _bytes.size() and _bytes[_at] > 0:
		all.append_array(_bytes.slice(_at + 1, _at + 1 + _bytes[_at]))
		_at += 1 + _bytes[_at]
	_at += 1
	return all


## Dessine l'image suivante par-dessus les autres. Renvoie sa place, vide si elle
## est illisible.
func _draw(shared: PackedInt32Array, hidden: int) -> Rect2i:
	var spot := Rect2i(_bytes.decode_u16(_at), _bytes.decode_u16(_at + 2), _bytes.decode_u16(_at + 4), _bytes.decode_u16(_at + 6))
	var flags := _bytes[_at + 8]
	_at += 9
	var colors := _palette(flags)
	if colors.is_empty():
		colors = shared
	var least := _bytes[_at] if _at < _bytes.size() else 0
	_at += 1
	var data := _blocks()
	if colors.is_empty() or least < 1 or least > 8 or spot.size.x * spot.size.y < 1 or spot.size.x * spot.size.y > LARGEST:
		return Rect2i()
	var pixels := unpack(data, least, spot.size.x * spot.size.y)
	var lines := _lines(spot.size.y, flags & 0x40 != 0)
	var first := _size.x
	var last := -1
	var columns := PackedInt32Array()
	columns.resize(_size.x)
	for x in _size.x:
		columns[x] = x * _full.x / _size.x - spot.position.x
		if columns[x] >= 0 and columns[x] < spot.size.x:
			first = mini(first, x)
			last = x
	for y in _size.y:
		var line := y * _full.y / _size.y - spot.position.y
		if line < 0 or line >= spot.size.y:
			continue
		var from := lines[line] * spot.size.x
		var row := y * _size.x
		for x in range(first, last + 1):
			var color := pixels[from + columns[x]]
			if color != hidden:
				_canvas[row + x] = colors[color]
	return spot


## Rang, dans le fichier, de chaque ligne de l'image : une image entrelacée donne
## d'abord une ligne sur huit.
func _lines(count: int, woven: bool) -> PackedInt32Array:
	var lines := PackedInt32Array()
	lines.resize(count)
	var rank := 0
	for step: Array in ([[0, 8], [4, 8], [2, 4], [1, 2]] if woven else [[0, 1]]):
		for y in range(step[0], count, step[1]):
			lines[y] = rank
			rank += 1
	return lines


func _erase(spot: Rect2i) -> void:
	for y in _size.y:
		if spot.has_point(Vector2i(spot.position.x, y * _full.y / _size.y)):
			for x in _size.x:
				if spot.has_point(Vector2i(x * _full.x / _size.x, spot.position.y)):
					_canvas[y * _size.x + x] = 0


## Décompresse wanted points. least : bits d'une couleur, avant les codes spéciaux.
static func unpack(data: PackedByteArray, least: int, wanted: int) -> PackedByteArray:
	var clear := 1 << least
	var width := least + 1
	var next := clear + 2 ## Prochain mot du dictionnaire.
	var starts := PackedInt32Array()
	starts.resize(4096)
	var sizes := PackedInt32Array()
	sizes.resize(4096)
	var out := PackedByteArray()
	var count := 0 ## out.size()
	var last_at := 0
	var last_size := 0
	var bits := 0
	var have := 0
	var at := 0
	var end := data.size()
	while count < wanted:
		while have < width and at < end:
			bits |= data[at] << have
			have += 8
			at += 1
		if have < width:
			break
		var code := bits & ((1 << width) - 1)
		bits >>= width
		have -= width
		if code == clear:
			width = least + 1
			next = clear + 2
			last_size = 0
			continue
		if code == clear + 1:
			break
		var here := count
		if code < clear:
			out.append(code)
			count += 1
		elif code < next:
			out.append_array(out.slice(starts[code], starts[code] + sizes[code]))
			count += sizes[code]
		elif code == next and last_size > 0:
			# Le mot qu'on est en train de définir : le précédent, plus son premier point.
			out.append_array(out.slice(last_at, last_at + last_size))
			out.append(out[last_at])
			count += last_size + 1
		else:
			break
		# Nouveau mot : le précédent, plus le premier point de celui-ci, qui le suit.
		if last_size > 0 and next < 4096:
			starts[next] = last_at
			sizes[next] = last_size + 1
			next += 1
			if next == 1 << width and width < 12:
				width += 1
		last_at = here
		last_size = count - here
	out.resize(wanted)
	return out
