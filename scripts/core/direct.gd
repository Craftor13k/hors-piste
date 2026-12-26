class_name Direct
extends Node
## Ligne directe avec un joueur d'une autre partie, pour /invsee et /screamer. Le
## serveur des comptes l'ouvre après avoir vérifié que l'appelant est admin, et
## seuls ces deux jeux en connaissent l'adresse (voir call dans relay/accounts.js).

signal linked ## L'autre est là.
signal heard(message: Array)
signal arrived(bytes: PackedByteArray) ## Un gros envoi est complet.
signal closed

const PING_EVERY := 5.0
const WAIT := 60.0 ## Secondes laissées à l'autre pour décrocher.

var on := false
var _ws := WebSocketPeer.new()
var _ping_in := PING_EVERY
var _left := WAIT
var _over := false
var _landed := 0 ## Morceaux bien arrivés, à l'envoi.
var _pieces: Array[PackedByteArray] = [] ## À la réception.


static func create(line: String) -> Direct:
	var it := Direct.new()
	it.process_mode = Node.PROCESS_MODE_ALWAYS
	it._ws.inbound_buffer_size = 1 << 18
	it._ws.outbound_buffer_size = 1 << 18
	if not valid(line) or Net.relay_url.is_empty() or it._ws.connect_to_url(Net.relay_url + "/line/" + line) != OK:
		it._over = true
	return it


## Le serveur donne 32 chiffres hexadécimaux : rien d'autre n'entre dans une adresse.
static func valid(line: String) -> bool:
	return line.length() == 32 and line.is_valid_hex_number() and not line.contains("-") and not line.contains("+")


func say(message: Array) -> void:
	if on:
		_ws.send(var_to_bytes(message))


## Vrai quand tout est arrivé. Même découpage que Parcels.
func send(bytes: PackedByteArray, progress := Callable()) -> bool:
	if bytes.is_empty() or bytes.size() > Parcels.MOST:
		return false
	while not on and not _over:
		await get_tree().process_frame
	_landed = 0
	var count := ceili(bytes.size() / float(Parcels.PIECE))
	var sent := 0
	var seen := 0
	var since := Time.get_ticks_msec()
	while _landed < count:
		if _over or Time.get_ticks_msec() - since > Parcels.PATIENCE:
			return false
		if _landed > seen:
			seen = _landed
			since = Time.get_ticks_msec()
			if progress.is_valid():
				progress.call(float(seen) / count)
		while sent < count and sent < _landed + Parcels.AHEAD:
			say(["piece", sent, bytes.size(), bytes.slice(sent * Parcels.PIECE, (sent + 1) * Parcels.PIECE)])
			sent += 1
		await get_tree().process_frame
	return true


func _take(message: Array) -> void:
	if message.size() != 4 or not message[1] is int or not message[2] is int or not message[3] is PackedByteArray:
		return
	var total: int = message[2]
	if message[1] == 0:
		_pieces.clear()
	if total < 1 or total > Parcels.MOST or message[1] != _pieces.size() or message[3].size() != mini(Parcels.PIECE, total - _pieces.size() * Parcels.PIECE):
		return
	_pieces.append(message[3])
	say(["got", _pieces.size()])
	if _pieces.size() * Parcels.PIECE < total:
		return
	var whole := PackedByteArray()
	for piece in _pieces:
		whole.append_array(piece)
	_pieces.clear()
	arrived.emit(whole)


func _process(dt: float) -> void:
	if not _over:
		_ws.poll()
		while not _over and _ws.get_ready_state() != WebSocketPeer.STATE_CONNECTING and _ws.get_available_packet_count() > 0:
			_read(_ws.get_packet(), _ws.was_string_packet())
		_ping_in -= dt
		_left -= dt
		if _ping_in <= 0.0 and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ping_in = PING_EVERY
			_ws.send_text("ping")
	if _over or _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED or (not on and _left <= 0.0):
		hang_up()


func _read(packet: PackedByteArray, text: bool) -> void:
	if text:
		if packet.get_string_from_utf8() == "ready" and not on:
			on = true
			linked.emit()
		return
	var message: Variant = bytes_to_var(packet)
	if not message is Array or message.is_empty() or not message[0] is String:
		return
	match message[0]:
		"piece":
			_take(message)
		"got":
			if message.size() == 2 and message[1] is int:
				_landed = maxi(_landed, message[1])
		_:
			heard.emit(message)


func hang_up() -> void:
	if is_queued_for_deletion():
		return
	_over = true
	on = false
	_ws.close()
	closed.emit()
	queue_free()
