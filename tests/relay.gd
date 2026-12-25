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
	var host := false
	var heir := false
	var phase := ""
	var name := ""
	var admin := false
	var kind := ""
	var account := false
	var greeted := false
	var seen := Time.get_ticks_msec()


var _server := TCPServer.new()
var _clients: Array[Client] = []
var _players := {} ## pseudo en minuscules -> {name, kind, password}
var _sessions := {} ## jeton -> pseudo en minuscules
var _tickets := {}
var _ops := {} ## pseudo en minuscules -> encore admin ?
var _bonds := {} ## [demandeur, invité] -> accepté ?
var _presence := {} ## pseudo en minuscules -> [salon, instant]
var _doing := {} ## pseudo en minuscules -> « solo:ski », « wifi:chalet »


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
	if url.ends_with("/account"):
		client.account = true
		return
	if url.contains("ticket="):
		var who := _redeem(url.get_slice("ticket=", 1).get_slice("&", 0))
		client.name = who.get("name", "")
		client.admin = who.get("admin", false)
		client.kind = who.get("kind", "")
		if who.has("error"):
			client.ws.close(4000, "identity")
			return
	client.room = url.get_slice("/room/", 1).get_slice("?", 0)
	client.version = url.get_slice("v=", 1).get_slice("&", 0)
	var others := _room(client.room)
	var hosts := others.filter(func(c: Client) -> bool: return c.host)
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
	elif not client.name.is_empty() and others.any(func(c: Client) -> bool: return c.name == client.name):
		refusal = "twin"
	if not refusal.is_empty():
		client.ws.close(4000, refusal)
		return
	client.id = 1 if hosting else randi_range(2, 2000000000)
	client.host = hosting
	client.heir = url.contains("heir=1")
	client.ws.send_text(JSON.stringify({"t": "hi", "id": client.id, "host": client.id if hosting else hosts[0].id, "name": client.name, "admin": client.admin, "peers": others.map(func(c: Client) -> int: return c.id),
		"who": others.map(func(c: Client) -> Dictionary: return {"id": c.id, "name": c.name, "admin": c.admin})}))
	for other in others:
		other.ws.send_text(JSON.stringify({"t": "join", "id": client.id, "name": client.name, "admin": client.admin}))


func _text(client: Client, text: String) -> void:
	if client.account:
		client.ws.send_text(JSON.stringify(_answer(JSON.parse_string(text))))
	elif text == "rights":
		var players := _room(client.room)
		for other in players:
			other.admin = other.kind == "account" and _is_admin(other.name.to_lower())
		for other in players:
			other.ws.send_text(JSON.stringify({"t": "rights", "who": players.map(func(c: Client) -> Dictionary: return {"id": c.id, "admin": c.admin})}))
	elif client.host and text.begins_with("kick:"):
		for other in _room(client.room):
			if other.id == int(text.trim_prefix("kick:")) and other != client:
				_leave(other, 4000, "kicked")
	elif text == "ping":
		client.ws.send_text("pong")
	elif client.host and text in ["lock", "unlock"]:
		client.locked = text == "lock"
	elif client.host and text.begins_with("phase:"):
		client.phase = text.trim_prefix("phase:")


func _forward(client: Client, packet: PackedByteArray) -> void:
	if client.id == 0 or packet.size() < 5:
		return
	var target := packet.decode_s32(0)
	packet.encode_s32(0, client.id)
	for other in _room(client.room):
		if other != client and (target == 0 or target == other.id or (target < 0 and other.id != -target)):
			other.ws.send(packet)


func _leave(client: Client, code := 1000, reason := "") -> void:
	if client.id == 0:
		return
	var was_host := client.host
	var gone := client.id
	client.id = 0
	client.host = false
	client.ws.close(code, reason)
	var others := _room(client.room) # Dans l'ordre d'arrivée.
	var heir: Client = others[0] if was_host and not others.is_empty() and others[0].heir else null
	if heir:
		heir.host = true
		heir.phase = client.phase
	for other in others:
		if was_host and heir == null:
			other.id = 0
			other.ws.close(4001, "host")
		else:
			if heir:
				other.ws.send_text(JSON.stringify({"t": "host", "id": heir.id}))
			other.ws.send_text(JSON.stringify({"t": "leave", "id": gone}))


# --- Comptes, en mémoire : mêmes réponses que relay/accounts.js -------------------

func _describe(key: String) -> Dictionary:
	var player: Dictionary = _players[key]
	return {"ok": true, "name": player.name, "kind": player.kind, "admin": _is_admin(key)}


func _is_admin(key: String) -> bool:
	return _players.has(key) and _players[key].kind == "account" and (key in ["scorpion", "craftor"] or _ops.get(key, false))


func _set_rights(mine: String, key: String, active: bool) -> Dictionary:
	if not _is_admin(mine):
		return {"error": "admin"}
	if key in ["scorpion", "craftor"]:
		return {"error": "already" if active else "protected"}
	if not _players.has(key):
		return {"error": "unknown"}
	if _players[key].kind != "account":
		return {"error": "guest"}
	if _is_admin(key) == active:
		return {"error": "already" if active else "never"}
	_ops[key] = active
	return {"ok": true, "name": _players[key].name}


func _friends(mine: String, room: String) -> Dictionary:
	if not _players.has(mine):
		return {"error": "session"}
	_presence[mine] = [room, Time.get_ticks_msec()]
	var list := []
	for bond: Array in _bonds:
		if mine in bond:
			var other: String = bond[1] if bond[0] == mine else bond[0]
			var state := "friend" if _bonds[bond] else ("sent" if bond[0] == mine else "received")
			var seen: Array = _presence.get(other, ["", -999999])
			var online: bool = state == "friend" and Time.get_ticks_msec() - seen[1] < 75000
			list.append({"name": _players[other].name, "state": state, "online": online, "room": seen[0] if online else ""})
	return {"ok": true, "list": list}


func _games(mine: String) -> Dictionary:
	if not _players.has(mine):
		return {"error": "session"}
	if not _is_admin(mine):
		return {"error": "admin"}
	var list := []
	for client in _clients:
		if client.host:
			list.append({"kind": "net", "room": client.room, "players": _room(client.room).map(func(c: Client) -> String: return c.name), "phase": client.phase})
	for key: String in _doing:
		if _players.has(key) and _doing[key].contains(":"):
			list.append({"kind": _doing[key].get_slice(":", 0), "room": "", "players": [_players[key].name], "phase": _doing[key].get_slice(":", 1)})
	return {"ok": true, "list": list}


func _befriend(mine: String, key: String, room: String) -> Dictionary:
	if not _players.has(mine):
		return {"error": "session"}
	if key == mine:
		return {"error": "self"}
	if _bonds.get([key, mine], false) or _bonds.get([mine, key], false):
		return {"error": "friend"}
	if _bonds.has([mine, key]):
		return {"error": "asked"}
	if _bonds.has([key, mine]):
		_bonds[[key, mine]] = true
	elif not _players.has(key):
		return {"error": "unknown"}
	else:
		_bonds[[mine, key]] = false
	return _friends(mine, room)


func _follow(old: String, key: String) -> void:
	for bond: Array in _bonds.keys():
		if old in bond:
			var accepted: bool = _bonds[bond]
			_bonds.erase(bond)
			_bonds[bond.map(func(name: String) -> String: return key if name == old else name)] = accepted


func _redeem(ticket: String) -> Dictionary:
	if not _tickets.has(ticket):
		return {"error": "session"}
	var key: String = _tickets[ticket]
	_tickets.erase(ticket)
	return _describe(key)


func _answer(ask: Dictionary) -> Dictionary:
	var name: String = ask.get("name", "")
	var key := name.to_lower()
	var mine: String = _sessions.get(ask.get("token", ""), "")
	match ask.op:
		"guest", "register":
			var guest: bool = ask.op == "guest"
			if name.length() < 3 or name.length() > 16 or name.contains(" "):
				return {"error": "name"}
			if not guest and ask.password.length() < 8:
				return {"error": "password"}
			if key in ["scorpion", "craftor"] and guest:
				return {"error": "reserved"}
			var from_guest: bool = _players.has(mine) and _players[mine].kind == "guest"
			if _players.has(key) and not (from_guest and mine == key):
				return {"error": "taken"}
			if from_guest:
				_players.erase(mine)
				_follow(mine, key)
			_players[key] = {"name": name, "kind": "guest" if guest else "account", "password": ask.get("password", "")}
			return _session(key)
		"login":
			if not _players.has(key) or _players[key].kind != "account" or _players[key].password != ask.password:
				return {"error": "login"}
			return _session(key)
		"check":
			return _describe(mine) if _players.has(mine) else {"error": "session"}
		"logout":
			_sessions.erase(ask.token)
			return {"ok": true}
		"ticket":
			if not _players.has(mine):
				return {"error": "session"}
			var ticket := "t%d" % randi()
			_tickets[ticket] = mine
			return {"ok": true, "ticket": ticket}
		"op", "deop":
			return _set_rights(mine, key, ask.op == "op")
		"ops":
			if not _is_admin(mine):
				return {"error": "admin"}
			var all := [{"name": "Scorpion", "active": true}, {"name": "Craftor", "active": true}]
			for op: String in _ops:
				all.append({"name": _players[op].name, "active": _ops[op]})
			return {"ok": true, "list": all}
		"rooms":
			return _games(mine)
		"friends":
			if _players.has(mine):
				_doing[mine] = ask.get("doing", "")
			return _friends(mine, ask.get("room", ""))
		"friend":
			return _befriend(mine, key, ask.get("room", ""))
		"unfriend":
			_bonds.erase([mine, key])
			_bonds.erase([key, mine])
			return _friends(mine, ask.get("room", ""))
		"redeem":
			return _redeem(ask.ticket)
	return {"error": "server"}


func _session(key: String) -> Dictionary:
	var token := "s%d%d" % [randi(), randi()]
	_sessions[token] = key
	return _describe(key).merged({"token": token})