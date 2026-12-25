extends SceneTree
## Relais local pour les tests : même protocole que relay/worker.js.
##   godot --headless --path . --script res://tests/relay.gd -- --port=8787

const MAX_PLAYERS := 4
const SILENCE_MS := 20000


class Client:
	var ws := WebSocketPeer.new()
	var id := 0
	var room := ""
	var version := ""
	var locked := false
	var greeted := false
	var seen := Time.get_ticks_msec()


var _server := TCPServer.new()
var _clients: Array[Client] = []


func _initialize() -> void:
	var port := 8787
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.trim_prefix("--port="))
	if _server.listen(port) != OK:
		printerr("ERROR: port occupé")
		quit(1)
	print("relais prêt sur ", port)


func _process(_dt: float) -> bool:
	while _server.is_connection_available():
		var client := Client.new()
		if client.ws.accept_stream(_server.take_connection()) == OK:
			_clients.append(client)
	for client: Client in _clients.duplicate():
		client.ws.poll()
		match client.ws.get_ready_state():
			WebSocketPeer.STATE_OPEN:
				if not client.greeted:
					client.greeted = true
					_welcome(client)
				while client.ws.get_available_packet_count() > 0:
					var packet := client.ws.get_packet()
					client.seen = Time.get_ticks_msec()
					if client.ws.was_string_packet():
						_text(client, packet.get_string_from_utf8())
					else:
						_forward(client, packet)
				if Time.get_ticks_msec() - client.seen > SILENCE_MS:
					_leave(client)
			WebSocketPeer.STATE_CLOSED:
				_leave(client)
				_clients.erase(client)
	OS.delay_msec(2)
	return false


func _room(name: String) -> Array[Client]:
	return _clients.filter(func(c: Client) -> bool: return c.id != 0 and c.room == name)


func _welcome(client: Client) -> void:
	var url := client.ws.get_requested_url()
	client.room = url.get_slice("/room/", 1).get_slice("?", 0)
	client.version = url.get_slice("v=", 1).get_slice("&", 0)
	var others := _room(client.room)
	var hosts := others.filter(func(c: Client) -> bool: return c.id == 1)
	var hosting := url.contains("host=1")
	var refusal := ""
	if hosting:
		refusal = "taken" if not others.is_empty() else ""
	elif hosts.is_empty():
		refusal = "none"
	elif hosts[0].version != client.version:
		refusal = "version"
	elif hosts[0].locked:
		refusal = "playing"
	elif others.size() >= MAX_PLAYERS:
		refusal = "full"
	if not refusal.is_empty():
		client.ws.close(4000, refusal)
		return
	client.id = 1 if hosting else randi_range(2, 2000000000)
	client.ws.send_text(JSON.stringify({"t": "hi", "id": client.id, "peers": others.map(func(c: Client) -> int: return c.id)}))
	for other in others:
		other.ws.send_text(JSON.stringify({"t": "join", "id": client.id}))


func _text(client: Client, text: String) -> void:
	if text == "ping":
		client.ws.send_text("pong")
	elif client.id == 1 and text in ["lock", "unlock"]:
		client.locked = text == "lock"


func _forward(client: Client, packet: PackedByteArray) -> void:
	if client.id == 0 or packet.size() < 5:
		return
	var target := packet.decode_s32(0)
	packet.encode_s32(0, client.id)
	for other in _room(client.room):
		if other != client and (target == 0 or target == other.id or (target < 0 and other.id != -target)):
			other.ws.send(packet)


func _leave(client: Client) -> void:
	if client.id == 0:
		return
	var was_host := client.id == 1
	var gone := client.id
	client.id = 0
	client.ws.close()
	for other in _room(client.room):
		if was_host:
			other.id = 0
			other.ws.close(4001, "host")
		else:
			other.ws.send_text(JSON.stringify({"t": "leave", "id": gone}))
