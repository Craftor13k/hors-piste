class_name RelayPeer
extends MultiplayerPeerExtension
## Transport par internet : tous les joueurs se connectent en WebSocket à un
## relais, qui fait suivre les messages. Rien à ouvrir sur la box, et cela
## marche aussi dans un navigateur (iPhone). Le reste du jeu ne voit pas la
## différence avec le réseau local.

signal rights_changed ## Le serveur vient de revoir qui est admin.
signal host_changed(id: int) ## L'hôte est parti, le relais en a désigné un autre.
signal called(line: String, what: String) ## Un admin d'une autre partie nous appelle.
signal granted(id: int) ## Hôte : un admin d'ailleurs ouvre l'inventaire de ce joueur.
signal joined ## Entré dans le salon d'un autre joueur.

const PING_EVERY := 5.0
const SILENCE := 16.0
const MAX_PACKET := 32000
const CROWDED := 24000 ## Octets en attente au-delà desquels on saute des positions.

var refusal := "" ## Motif donné par le relais : taken, none, version, playing, identity, twin.
var names: Dictionary[int, String] = {} ## Pseudos garantis par le serveur.
var admins: Dictionary[int, bool] = {}
var tiers: Dictionary[int, int] = {} ## Rang de chacun au classement.
var host := 1
var _room_url := ""
var _token := ""
var _asking := false ## On demande d'abord un billet, preuve d'identité à usage unique.
var _ws := WebSocketPeer.new()
var _hosting := false
var _id := 0
var _status := CONNECTION_DISCONNECTED
var _peers: Array[int] = []
var _incoming: Array[Dictionary] = []
var _target := 0
var _channel := 0
var _mode := TRANSFER_MODE_RELIABLE
var _refusing := false
var _last_poll := 0
var _ping_in := PING_EVERY
var _silent := 0.0


func open(relay: String, room: String, hosting: bool, version: String, token := "", listed := false) -> Error:
	_hosting = hosting
	_id = 1 if hosting else 0
	_ws.inbound_buffer_size = 1 << 18
	_ws.outbound_buffer_size = 1 << 18
	_room_url = "%s/room/%s?host=%d&heir=1&v=%s" % [relay, room, int(hosting), version.uri_encode()] + ("&open=1" if hosting and listed else "")
	_token = token
	_asking = not token.is_empty()
	var error := _ws.connect_to_url(relay + "/account" if _asking else _room_url)
	_status = CONNECTION_CONNECTING if error == OK else CONNECTION_DISCONNECTED
	_last_poll = Time.get_ticks_msec()
	return error


func _poll() -> void:
	if _status == CONNECTION_DISCONNECTED:
		return
	# Plafonné : une phase longue à charger ne doit pas passer pour une coupure.
	var dt := minf((Time.get_ticks_msec() - _last_poll) / 1000.0, 0.5)
	_last_poll = Time.get_ticks_msec()
	_ws.poll()
	if _asking:
		_ask_ticket()
		return
	while _ws.get_ready_state() != WebSocketPeer.STATE_CONNECTING and _ws.get_available_packet_count() > 0:
		_silent = 0.0
		var packet := _ws.get_packet()
		if _ws.was_string_packet():
			_control(packet.get_string_from_utf8())
		elif packet.size() > 5:
			_incoming.append({"from": packet.decode_s32(0), "mode": packet[4] & 3, "channel": packet[4] >> 2, "data": packet.slice(5)})
	if _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		# Le motif voyage dans la fermeture : un dernier message peut se perdre.
		if _ws.get_close_code() == 4000:
			refusal = _ws.get_close_reason()
		_shut()
	elif _status == CONNECTION_CONNECTED:
		_silent += dt
		_ping_in -= dt
		if _ping_in <= 0.0:
			_ping_in = PING_EVERY
			_ws.send_text("ping")
		if _silent > SILENCE:
			_ws.close()
			_shut()


func _ask_ticket() -> void:
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN and not _token.is_empty():
		_ws.send_text(JSON.stringify({"op": "ticket", "token": _token}))
		_token = ""
	if state != WebSocketPeer.STATE_CONNECTING and _ws.get_available_packet_count() > 0:
		var answer: Variant = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
		_ws.close()
		if not answer is Dictionary or not answer.has("ticket"):
			refusal = "identity"
			_shut()
			return
		_asking = false
		_ws = WebSocketPeer.new()
		_ws.inbound_buffer_size = 1 << 18
		_ws.outbound_buffer_size = 1 << 18
		if _ws.connect_to_url(_room_url + "&ticket=" + str(answer.ticket)) != OK:
			_shut()
	elif state == WebSocketPeer.STATE_CLOSED:
		_shut()


func _identify(id: int, who: Dictionary) -> void:
	names[id] = str(who.get("name", ""))
	admins[id] = who.get("admin") == true
	tiers[id] = Tiers.clean(who.get("tier"))


func _control(text: String) -> void:
	if text == "pong":
		return
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return
	match data.get("t"):
		"hi":
			_id = int(data.id)
			_status = CONNECTION_CONNECTED
			_identify(_id, data)
			for who: Dictionary in data.get("who", []):
				_identify(int(who.id), who)
			host = int(data.get("host", 1))
			for id: float in data.peers:
				_add(int(id))
			if not _hosting:
				joined.emit()
		"host":
			host = int(data.id)
			host_changed.emit(host)
		"join":
			_identify(int(data.id), data)
			_add(int(data.id))
		"rights":
			for who: Dictionary in data.get("who", []):
				admins[int(who.id)] = who.get("admin") == true
				tiers[int(who.id)] = Tiers.clean(who.get("tier"))
				if who.has("name"):
					names[int(who.id)] = str(who.name)
			rights_changed.emit()
		"call":
			called.emit(str(data.get("line")), str(data.get("what")))
		"grant":
			granted.emit(int(data.get("id", 0)))
		"leave":
			var gone := int(data.id)
			_peers.erase(gone)
			# Ses derniers messages, reçus en même temps, viendraient d'un inconnu.
			_incoming.assign(_incoming.filter(func(packet: Dictionary) -> bool: return packet.from != gone))
			peer_disconnected.emit(gone)


## Hôte : phase en cours, pour la liste des parties des admins.
func tell_phase(phase: String) -> void:
	if _status == CONNECTION_CONNECTED:
		_ws.send_text("phase:" + phase)


## Hôte : exclure un joueur, lui pardonner, ou n'accepter que les invités.
func ban(peer: int) -> void:
	_ws.send_text("ban:%d" % peer)


func unban(pseudo: String) -> void:
	_ws.send_text("unban:" + pseudo)


func only_invited(on: bool) -> void:
	_ws.send_text("white:1" if on else "white:0")


## Admin : ne plus apparaître dans les listes de parties.
func hide_me(on: bool) -> void:
	if _status == CONNECTION_CONNECTED:
		_ws.send_text("vanish:1" if on else "vanish:0")


## Des octets attendent encore de partir : un gros envoi doit patienter, pour que
## les positions passent avant lui.
func crowded() -> bool:
	return _ws.get_current_outbound_buffered_amount() > 4000


## Demande au relais de relire les droits de tous les joueurs du salon.
func refresh_rights() -> void:
	if _status == CONNECTION_CONNECTED:
		_ws.send_text("rights")


func _add(id: int) -> void:
	_peers.append(id)
	peer_connected.emit(id)


func _shut() -> void:
	_status = CONNECTION_DISCONNECTED
	_incoming.clear()
	_peers.clear()


func _close() -> void:
	_ws.close()
	_ws.poll()
	_shut()


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _status != CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return OK # Coupée à l'instant : le prochain poll() le dira.
	# Connexion lente : mieux vaut sauter une position que prendre du retard.
	if _mode != TRANSFER_MODE_RELIABLE and _ws.get_current_outbound_buffered_amount() > CROWDED:
		return OK
	var packet := PackedByteArray()
	packet.resize(5)
	packet.encode_s32(0, _target)
	packet[4] = int(_mode) | (_channel << 2)
	packet.append_array(buffer)
	return _ws.send(packet)


func _get_packet_script() -> PackedByteArray:
	return PackedByteArray() if _incoming.is_empty() else _incoming.pop_front().data


func _get_available_packet_count() -> int:
	return _incoming.size()


func _get_packet_peer() -> int:
	return _incoming[0].from if not _incoming.is_empty() else 0


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return _incoming[0].mode if not _incoming.is_empty() else TRANSFER_MODE_RELIABLE


func _get_packet_channel() -> int:
	return _incoming[0].channel if not _incoming.is_empty() else 0


func _get_max_packet_size() -> int:
	return MAX_PACKET


func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return _status


func _get_unique_id() -> int:
	return _id


func _is_server() -> bool:
	return _hosting


## Chacun voit déjà tous les autres : l'hôte n'a rien à relayer.
func _is_server_relay_supported() -> bool:
	return false


func _set_target_peer(peer: int) -> void:
	_target = peer


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(mode: MultiplayerPeer.TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode


func _set_refuse_new_connections(refuse: bool) -> void:
	_refusing = refuse


func _is_refusing_new_connections() -> bool:
	return _refusing


func _disconnect_peer(peer: int, _force: bool) -> void:
	if host == _id and _status == CONNECTION_CONNECTED:
		_ws.send_text("kick:%d" % peer)
