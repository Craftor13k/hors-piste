class_name Paints
extends Node
## Les peintures faites au pinceau sur les skins, et les fleurs posées dessus. Une tenue ne porte que le numéro de sa
## peinture ; qui ne la connaît pas la demande à son propriétaire, en petits morceaux.

signal arrived(id: int)

const SIDE := 512 ## Pixels de côté.
const MOST := 400_000 ## Octets d'une peinture.
const PIECE := 14000
const FILE := "user://peinture.webp"

static var _known: Dictionary[int, Texture2D] = {}
static var _flowers: Dictionary[int, Array] = {}
static var _mine := PackedByteArray() ## La mienne, telle qu'elle voyage.
static var _mine_id := 0

var _asked: Dictionary[int, int] = {} ## Numéro -> quand on l'a demandé.
var _coming: Dictionary[int, Dictionary] = {} ## Expéditeur -> {id, count, bytes}


static func texture(id: int) -> Texture2D:
	return _known.get(id)


## Le numéro d'une peinture vient de son contenu : on ne peut pas en recevoir une autre.
static func number(bytes: PackedByteArray) -> int:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return maxi(1, hash.finish().decode_u32(0) & 0x7fffffff)


## Les fleurs qui vont avec cette peinture.
static func blooms(id: int) -> Array[Array]:
	var list: Array[Array] = []
	list.assign(_flowers.get(id, []))
	return list


## Garde ma peinture et mes fleurs, et rend leur numéro ; 0 s'il n'y a rien.
static func keep(picture: Image, flowers: Array[Array] = []) -> int:
	if picture == null or (picture.is_invisible() and flowers.is_empty()):
		_mine = PackedByteArray()
		_mine_id = 0
		if not Game.fast: # Les tests ne touchent pas à celle du joueur.
			DirAccess.remove_absolute(FILE)
		return 0
	_mine = picture.save_webp_to_buffer(false) + Bouquet.pack(flowers) # Sans perte : les bords restent nets.
	if _mine.size() > MOST:
		_mine = picture.save_webp_to_buffer(true, 0.9) + Bouquet.pack(flowers)
	_mine_id = number(_mine)
	_known[_mine_id] = ImageTexture.create_from_image(picture)
	_flowers[_mine_id] = flowers.duplicate(true)
	var file := null if Game.fast else FileAccess.open(FILE, FileAccess.WRITE)
	if file:
		file.store_buffer(_mine)
	return _mine_id


## Retrouve celle de la dernière fois.
static func restore(id: int) -> int:
	if id == 0 or not FileAccess.file_exists(FILE):
		return 0
	var bytes := FileAccess.get_file_as_bytes(FILE)
	var picture := _open(bytes)
	if picture == null or number(bytes) != id:
		return 0
	_mine = bytes
	_mine_id = id
	_known[id] = ImageTexture.create_from_image(picture)
	_flowers[id] = Bouquet.unpack(bytes.slice(_ends(bytes)))
	return id


## Où finit l'image, et où commencent les fleurs.
static func _ends(bytes: PackedByteArray) -> int:
	return clampi(bytes.decode_u32(4) + 8, 0, bytes.size()) if bytes.size() > 8 else bytes.size()


static func _open(bytes: PackedByteArray) -> Image:
	if bytes.is_empty() or bytes.size() > MOST or bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	var picture := Image.new()
	if picture.load_webp_from_buffer(bytes.slice(0, _ends(bytes))) != OK or picture.get_size() != Vector2i(SIDE, SIDE):
		return null
	picture.convert(Image.FORMAT_RGBA8)
	return picture


## La tenue de ce joueur parle d'une peinture qu'on n'a jamais vue.
func want(peer: int, id: int) -> void:
	if id == 0 or _known.has(id) or peer == Net.me() or Time.get_ticks_msec() < _asked.get(id, -99999) + 15000:
		return
	var wire := Net._wire_of(peer)
	if wire in multiplayer.get_peers():
		_asked[id] = Time.get_ticks_msec()
		_ask.rpc_id(wire, id)


@rpc("any_peer", "call_remote", "reliable", 2)
func _ask(id: int) -> void:
	var wire := multiplayer.get_remote_sender_id()
	if id != _mine_id or _mine.is_empty():
		return
	var bytes := _mine
	var count := ceili(bytes.size() / float(PIECE))
	for i in count:
		while Net.crowded():
			await get_tree().process_frame
		if not Net.online or wire not in multiplayer.get_peers():
			return
		_piece.rpc_id(wire, id, i, count, bytes.slice(i * PIECE, (i + 1) * PIECE))
		await get_tree().process_frame


@rpc("any_peer", "call_remote", "reliable", 2)
func _piece(id: int, index: int, count: int, bytes: PackedByteArray) -> void:
	var sender := Net._sender()
	if not _asked.has(id) or _known.has(id) or count < 1 or count * PIECE > MOST + PIECE or bytes.size() > PIECE:
		return
	if index == 0:
		_coming[sender] = {"id": id, "next": 0, "bytes": PackedByteArray()}
	var parcel: Dictionary = _coming.get(sender, {})
	if parcel.is_empty() or parcel.id != id or parcel.next != index:
		return
	parcel.next += 1
	parcel.bytes.append_array(bytes)
	if parcel.next < count:
		return
	_coming.erase(sender)
	var picture := _open(parcel.bytes)
	if picture and number(parcel.bytes) == id:
		if _known.size() > 60:
			for old: int in _known.keys().slice(0, 30):
				if old != _mine_id:
					_known.erase(old)
					_flowers.erase(old)
		_known[id] = ImageTexture.create_from_image(picture)
		_flowers[id] = Bouquet.unpack(parcel.bytes.slice(_ends(parcel.bytes)))
		arrived.emit(id)
