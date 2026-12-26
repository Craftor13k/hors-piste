class_name Reel
extends RefCounted
## Ce que montre un /screamer, quel que soit le fichier choisi : des images qui se
## suivent, un son, ou les deux. Une image est toujours réencodée : elle part légère,
## et sans ce que la photo disait d'autre, comme l'endroit où elle a été prise.

const LONGEST := 10.0 ## Secondes, au plus.
const STILL := 4.0 ## Durée d'une image fixe.
const LOOPED := 3.0 ## Un GIF plus court recommence jusque-là.
const RATE := 15.0 ## Images par seconde d'une vidéo.
const WIDE := 640 ## Plus grand côté d'une image animée, puis d'une image fixe.
const PICTURE := 1600
const HEAVY := 80_000_000 ## Octets d'un fichier lu en entier.

var frames: Array[PackedByteArray] = [] ## En JPEG, ou en WebP si elles ont des trous.
var ends := PackedFloat32Array() ## Fin de chaque image, en secondes.
var clear := false ## Des parties transparentes laissent voir le jeu.
var sound := PackedByteArray() ## Son compressé (QOA), son débit et ses voies.
var pitch := 44100
var stereo := true


# --- Lire un fichier ----------------------------------------------------------

## Null si le fichier est illisible. Bloque : à lancer hors du fil principal.
static func from_file(path: String) -> Reel:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var known := _kind(file.get_buffer(64))
	if not known.is_empty() and file.get_length() <= HEAVY:
		file.seek(0)
		var reel := from_bytes(file.get_buffer(file.get_length()))
		if reel:
			return reel
	file.close()
	if not WindowsFilm.possible():
		return null
	var film := WindowsFilm.convert(path, RATE, LONGEST, WIDE)
	return from_film(film.frames, RATE, film.sound)


## Images, GIF et sons que Godot sait lire.
static func from_bytes(bytes: PackedByteArray) -> Reel:
	var reel := Reel.new()
	match _kind(bytes):
		"gif":
			if not reel._animate(Gif.read(bytes, LONGEST, WIDE)):
				return null
		"image":
			if not reel._animate(Gif.read_webp(bytes, LONGEST)):
				var image := _picture(bytes)
				if image == null:
					return null
				reel.clear = image.detect_alpha() != Image.ALPHA_NONE
				reel.frames.append(_encode(image, PICTURE, reel.clear))
				reel.ends.append(STILL)
		"sound":
			reel._record(_stream(bytes))
			if reel.sound.is_empty():
				return null
		_:
			return null
	return reel if reel._lighten() else null


func _animate(gif: Gif) -> bool:
	if gif == null:
		return false
	for image in gif.frames:
		clear = clear or image.detect_alpha() != Image.ALPHA_NONE
	for image in gif.frames:
		frames.append(_encode(image, WIDE, clear))
	ends = gif.ends
	return true


## Une vidéo déjà découpée en images, avec son son s'il y en a un.
static func from_film(pictures: Array, rate: float, voice: PackedByteArray) -> Reel:
	var reel := Reel.new()
	for picture: PackedByteArray in pictures:
		reel.frames.append(picture)
		reel.ends.append(reel.frames.size() / rate)
	if not voice.is_empty():
		reel._record(_stream(voice))
	if reel.frames.is_empty() and reel.sound.is_empty():
		return null
	return reel if reel._lighten() else null


## Reconnu à ses premiers octets : l'extension peut mentir.
static func _kind(bytes: PackedByteArray) -> String:
	if bytes.size() < 16:
		return ""
	var head := bytes.slice(0, 12).hex_encode()
	if head.begins_with("47494638"):
		return "gif"
	if head.begins_with("89504e47") or head.begins_with("ffd8ff") or head.begins_with("424d") or (head.begins_with("52494646") and head.ends_with("57454250")):
		return "image"
	if head.begins_with("4f676753"): # Ogg : du Vorbis, mais ni Opus ni vidéo.
		return "sound" if bytes.slice(0, 64).hex_encode().contains("01766f72626973") else ""
	if head.begins_with("494433") or (bytes[0] == 0xFF and bytes[1] & 0xE6 == 0xE2) or (head.begins_with("52494646") and head.ends_with("57415645")):
		return "sound"
	return ""


static func _picture(bytes: PackedByteArray) -> Image:
	var image := Image.new()
	var error := ERR_FILE_UNRECOGNIZED
	match bytes[0]:
		0x89:
			error = image.load_png_from_buffer(bytes)
		0xFF:
			error = image.load_jpg_from_buffer(bytes)
		0x42:
			error = image.load_bmp_from_buffer(bytes)
		0x52:
			error = image.load_webp_from_buffer(bytes)
	if error != OK or image.is_empty():
		return null
	image.convert(Image.FORMAT_RGBA8)
	# Un téléphone tenu debout note seulement qu'il faudra tourner la photo.
	match _turned(bytes):
		3:
			image.rotate_180()
		6:
			image.rotate_90(CLOCKWISE)
		8:
			image.rotate_90(COUNTERCLOCKWISE)
	return image


## Sens dans lequel une photo JPEG a été prise (EXIF), 1 si elle est droite.
static func _turned(bytes: PackedByteArray) -> int:
	var at := 2
	while bytes[0] == 0xFF and at + 12 < bytes.size() and bytes[at] == 0xFF and bytes[at + 1] != 0xDA:
		var size := bytes[at + 2] << 8 | bytes[at + 3]
		if bytes[at + 1] == 0xE1 and bytes.slice(at + 4, at + 8).get_string_from_ascii() == "Exif":
			var part := bytes.slice(at + 10, at + 2 + size)
			if part.size() < 14:
				return 1
			var stream := StreamPeerBuffer.new()
			stream.data_array = part
			stream.big_endian = part[0] == 0x4D
			stream.seek(4)
			var first := stream.get_u32()
			if first + 2 > part.size():
				return 1
			stream.seek(first)
			for i in stream.get_u16():
				var entry := first + 2 + i * 12
				if entry + 12 > part.size():
					return 1
				stream.seek(entry)
				if stream.get_u16() == 0x0112:
					stream.seek(entry + 8)
					return stream.get_u16()
			return 1
		at += 2 + size
	return 1


static func _encode(image: Image, widest: int, with_holes: bool) -> PackedByteArray:
	while maxi(image.get_width(), image.get_height()) >= widest * 2:
		image.shrink_x2()
	var zoom := float(widest) / maxi(image.get_width(), image.get_height())
	if zoom < 1.0:
		image.resize(maxi(1, roundi(image.get_width() * zoom)), maxi(1, roundi(image.get_height() * zoom)))
	if with_holes:
		return image.save_webp_to_buffer(true, 0.8)
	image.convert(Image.FORMAT_RGB8)
	return image.save_jpg_to_buffer(0.85 if widest == PICTURE else 0.75)


static func _stream(bytes: PackedByteArray) -> AudioStream:
	match bytes.slice(0, 4).get_string_from_ascii():
		"OggS":
			return AudioStreamOggVorbis.load_from_buffer(bytes)
		"RIFF":
			return AudioStreamWAV.load_from_buffer(bytes)
	return AudioStreamMP3.load_from_buffer(bytes)


## Garde les premières secondes d'un son, dans le même format quel que soit le sien.
func _record(stream: AudioStream) -> void:
	if stream == null or stream.get_length() <= 0.0:
		return
	var playback := stream.instantiate_playback()
	if playback == null:
		return
	pitch = int(AudioServer.get_mix_rate())
	playback.start()
	var heard := playback.mix_audio(1.0, int(minf(LONGEST, stream.get_length()) * pitch))
	playback.stop()
	if heard.is_empty():
		return
	var data := heard.to_byte_array()
	var wav := StreamPeerBuffer.new()
	wav.put_data("RIFF".to_ascii_buffer())
	wav.put_u32(36 + data.size())
	wav.put_data("WAVEfmt ".to_ascii_buffer())
	wav.put_u32(16)
	wav.put_u16(3) # Nombres à virgule.
	wav.put_u16(2)
	wav.put_u32(pitch)
	wav.put_u32(pitch * 8)
	wav.put_u16(8)
	wav.put_u16(32)
	wav.put_data("data".to_ascii_buffer())
	wav.put_u32(data.size())
	wav.put_data(data)
	var small := AudioStreamWAV.load_from_buffer(wav.data_array, {"compress/mode": 2})
	if small and small.format == AudioStreamWAV.FORMAT_QOA:
		sound = small.data
		pitch = small.mix_rate
		stereo = small.stereo


## Trop lourd pour être envoyé : on garde une image sur deux, autant de fois qu'il
## le faut. Faux si cela ne suffit pas.
func _lighten() -> bool:
	while weight() > Parcels.MOST - 4000:
		if frames.size() < 2:
			return false
		var fewer: Array[PackedByteArray] = []
		var later := PackedFloat32Array()
		for i in range(0, frames.size(), 2):
			fewer.append(frames[i])
			later.append(ends[mini(i + 1, frames.size() - 1)])
		frames = fewer
		ends = later
	return true


func weight() -> int:
	var total := sound.size()
	for frame in frames:
		total += frame.size() + 16
	return total


# --- Envoyer et recevoir ------------------------------------------------------

func pack() -> PackedByteArray:
	return var_to_bytes([frames, ends, clear, sound, pitch, stereo])


## Null si ce qui est arrivé n'est pas une bobine.
static func unpack(bytes: PackedByteArray) -> Reel:
	var parts: Variant = bytes_to_var(bytes) if bytes.size() > 8 else null
	if not parts is Array or parts.size() != 6:
		return null
	if not (parts[0] is Array and parts[1] is PackedFloat32Array and parts[2] is bool and parts[3] is PackedByteArray and parts[4] is int and parts[5] is bool):
		return null
	if parts[0].size() != parts[1].size() or parts[0].size() > 400 or (parts[0].is_empty() and parts[3].is_empty()):
		return null
	var reel := Reel.new()
	var before := 0.0
	for i: int in parts[0].size():
		if not parts[0][i] is PackedByteArray or not parts[1][i] > before or parts[1][i] > LONGEST * 2.0:
			return null
		before = parts[1][i]
		reel.frames.append(parts[0][i])
	reel.ends = parts[1]
	reel.clear = parts[2]
	reel.sound = parts[3]
	reel.pitch = clampi(parts[4], 8000, 96000)
	reel.stereo = parts[5]
	return reel


# --- Montrer ------------------------------------------------------------------

func voice() -> AudioStreamWAV:
	if sound.is_empty():
		return null
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_QOA
	stream.mix_rate = pitch
	stream.stereo = stereo
	stream.data = sound
	return stream


func seconds() -> float:
	var heard := minf(LONGEST, voice().get_length()) if not sound.is_empty() else 0.0
	if frames.is_empty():
		return heard
	if frames.size() == 1:
		return maxf(STILL, heard)
	var cycle := ends[-1]
	return minf(LONGEST, maxf(heard, cycle * maxf(1.0, ceilf(LOOPED / cycle))))


## Rang de l'image à montrer à cet instant ; une courte animation recommence.
func at(time: float) -> int:
	return mini(ends.bsearch(fmod(time, ends[-1]), false), frames.size() - 1) if not frames.is_empty() else -1


func picture(index: int) -> Image:
	return _shown(frames[index])


static func _shown(bytes: PackedByteArray) -> Image:
	if bytes.size() < 16:
		return null
	var image := Image.new()
	var error := image.load_webp_from_buffer(bytes) if bytes[0] == 0x52 else image.load_jpg_from_buffer(bytes)
	return image if error == OK and not image.is_empty() else null
