extends SceneTree
## Relais local pour les tests : même protocole que relay/worker.js.
##   godot --headless --path . --script res://tests/relay.gd -- --port=8787

const MAX_MESSAGE := 32 * 1024
const SILENCE_MS := 20000
const ADMINS := ["scorpion", "craftor"]


class Client:
	var ws := WebSocketPeer.new()
	var id := 0
	var room := ""
	var version := ""
	var locked := false
	var host := false
	var heir := false
	var open := false
	var phase := ""
	var uid := ""
	var base := "" ## Pseudo choisi ; name peut devenir « Bob_2 ».
	var name := ""
	var admin := false
	var tier := 9
	var kind := ""
	var account := false
	var line := "" ## Ligne directe entre deux parties.
	var greeted := false
	var vanish := false
	var seen := Time.get_ticks_msec()


var _server := TCPServer.new()
var _clients: Array[Client] = []
var _players := {} ## uid -> {name, kind, password, frozen, renew}
var _founders := {} ## « scorpion », « craftor » -> uid
var _sessions := {} ## jeton -> uid
var _tickets := {}
var _ops := {} ## uid -> encore admin ?
var _tiers := {} ## uid -> rang, de 0 (HT1) à 9 (LT5)
var _bonds := {} ## [demandeur, invité] -> accepté ?
var _presence := {} ## uid -> [salon, instant]
var _doing := {} ## uid -> « solo:ski », « wifi:chalet »
var _invites: Array = [] ## {to, room, author, id}
var _calls: Array = [] ## {to, line, what}
var _doors := {} ## salon -> {banned: {uid: pseudo}, white}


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
		# Les 64 Ko habituels de Godot ne tiendraient pas un envoi de /screamer.
		client.ws.inbound_buffer_size = 1 << 20
		client.ws.outbound_buffer_size = 1 << 20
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
				if client.line.is_empty() and Time.get_ticks_msec() - client.seen > SILENCE_MS:
					_leave(client)
			WebSocketPeer.STATE_CLOSED:
				_leave(client)
				_clients.erase(client)
				for other in _ends(client.line):
					other.ws.close()
					other.line = ""
	OS.delay_msec(2)
	return false


func _room(name: String) -> Array[Client]:
	return _clients.filter(func(c: Client) -> bool: return c.id != 0 and c.room == name)


## Deux invités du même nom : le second devient « Bob_2 ». Les comptes d'abord.
func _sort_names(room: String) -> bool:
	var used := {}
	var changed := false
	var all := _room(room)
	for kind: String in ["account", "guest", ""]:
		for client in all:
			if client.kind != kind:
				continue
			var name := client.base
			var i := 2
			while not name.is_empty() and used.has(name.to_lower()):
				name = "%s_%d" % [client.base, i]
				i += 1
			used[name.to_lower()] = true
			changed = changed or name != client.name
			client.name = name
	return changed


func _ends(line: String) -> Array[Client]:
	return _clients.filter(func(c: Client) -> bool: return not line.is_empty() and c.line == line)


func _tell_names(room: String) -> void:
	var players := _room(room)
	for other in players:
		other.ws.send_text(JSON.stringify({"t": "rights", "who": players.map(func(c: Client) -> Dictionary: return {"id": c.id, "admin": c.admin, "name": c.name, "tier": c.tier})}))


func _welcome(client: Client) -> void:
	var url := client.ws.get_requested_url()
	if url.ends_with("/account"):
		client.account = true
		return
	if url.contains("/line/"):
		var ends := _ends(url.get_slice("/line/", 1))
		if ends.size() >= 2:
			client.ws.close(4000, "full")
			return
		client.line = url.get_slice("/line/", 1)
		for end: Client in ends + [client] if ends.size() == 1 else []:
			end.ws.send_text("ready")
		return
	if url.contains("ticket="):
		var who := _redeem(url.get_slice("ticket=", 1).get_slice("&", 0))
		client.uid = who.get("uid", "")
		client.base = who.get("name", "")
		client.name = client.base
		client.admin = who.get("admin", false)
		client.kind = who.get("kind", "")
		client.tier = who.get("tier", 9)
		if who.has("error"):
			client.ws.close(4000, "identity")
			return
	client.room = url.get_slice("/room/", 1).get_slice("?", 0)
	client.version = url.get_slice("v=", 1).get_slice("&", 0)
	var others := _room(client.room)
	var hosts := others.filter(func(c: Client) -> bool: return c.host)
	var hosting := url.contains("host=1")
	var refusal := ""
	var door: Dictionary = _doors.get(client.room, {"banned": {}, "white": false})
	if hosting:
		refusal = "taken" if not others.is_empty() else ""
	elif hosts.is_empty():
		refusal = "none"
	elif hosts[0].version != client.version:
		refusal = "version"
	elif hosts[0].locked:
		refusal = "playing"
	elif not client.admin and door.banned.has(client.uid):
		refusal = "banned"
	elif not client.admin and door.white and not _invites.any(func(i: Dictionary) -> bool: return i.to == client.uid and i.room == client.room):
		refusal = "white"
	elif not client.uid.is_empty() and others.any(func(c: Client) -> bool: return c.uid == client.uid):
		refusal = "twin"
	if not refusal.is_empty():
		client.ws.close(4000, refusal)
		return
	client.id = 1 if hosting else randi_range(2, 2000000000)
	client.host = hosting
	client.heir = url.contains("heir=1")
	client.open = hosting and url.contains("open=1")
	if hosting:
		_doors[client.room] = {"banned": {}, "white": false}
	var renamed := _sort_names(client.room)
	client.ws.send_text(JSON.stringify({"t": "hi", "id": client.id, "host": client.id if hosting else hosts[0].id, "name": client.name, "admin": client.admin, "tier": client.tier, "peers": others.map(func(c: Client) -> int: return c.id),
		"who": others.map(func(c: Client) -> Dictionary: return {"id": c.id, "name": c.name, "admin": c.admin, "tier": c.tier})}))
	for other in others:
		other.ws.send_text(JSON.stringify({"t": "join", "id": client.id, "name": client.name, "admin": client.admin, "tier": client.tier}))
	if renamed:
		_tell_names(client.room)


func _text(client: Client, text: String) -> void:
	if client.account:
		client.ws.send_text(JSON.stringify(_answer(JSON.parse_string(text))))
	elif text == "rights":
		for other in _room(client.room):
			if _players.has(other.uid):
				other.admin = _is_admin(other.uid)
				other.tier = _tiers.get(other.uid, 9)
				other.kind = _players[other.uid].kind
				other.base = _players[other.uid].name
		_sort_names(client.room)
		_tell_names(client.room)
	elif client.host and text.begins_with("kick:"):
		for other in _room(client.room):
			if other.id == int(text.trim_prefix("kick:")) and other != client:
				_leave(other, 4000, "kicked")
	elif client.host and text.begins_with("ban:"):
		for other in _room(client.room):
			if other.id == int(text.trim_prefix("ban:")) and other != client and not other.admin:
				if not other.uid.is_empty():
					_doors[client.room].banned[other.uid] = other.name
				_leave(other, 4000, "banned")
	elif client.host and text.begins_with("unban:"):
		var banned: Dictionary = _doors[client.room].banned
		for uid: String in banned.keys():
			if banned[uid].to_lower() == text.trim_prefix("unban:").to_lower():
				banned.erase(uid)
	elif client.admin and text.begins_with("vanish:"):
		client.vanish = text == "vanish:1"
	elif client.host and text.begins_with("white:"):
		_doors[client.room].white = text == "white:1"
	elif text == "ping":
		client.ws.send_text("pong")
	elif client.host and text in ["lock", "unlock"]:
		client.locked = text == "lock"
	elif client.host and text.begins_with("phase:"):
		client.phase = text.trim_prefix("phase:")


func _forward(client: Client, packet: PackedByteArray) -> void:
	if not client.line.is_empty():
		for other in _ends(client.line):
			if other != client:
				other.ws.send(packet)
		return
	if client.id == 0 or packet.size() < 5:
		return
	if packet.size() > MAX_MESSAGE:
		printerr("ERROR: message de %d octets" % packet.size())
		_leave(client)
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
		heir.open = client.open
	for other in others:
		if was_host and heir == null:
			other.id = 0
			other.ws.close(4001, "host")
		else:
			if heir:
				other.ws.send_text(JSON.stringify({"t": "host", "id": heir.id}))
			other.ws.send_text(JSON.stringify({"t": "leave", "id": gone}))


# --- Comptes, en mémoire : mêmes réponses que relay/accounts.js -------------------
# Ici, un joueur est désigné par son numéro (uid), qui ne change jamais.

func _describe(uid: String) -> Dictionary:
	var player: Dictionary = _players[uid]
	return {"ok": true, "name": player.name, "kind": player.kind, "admin": _is_admin(uid), "tier": _tiers.get(uid, 9), "renew": player.get("renew", false)}


func _is_admin(uid: String) -> bool:
	return _players.has(uid) and _players[uid].kind == "account" and (uid in _founders.values() or _ops.get(uid, false))


func _account(name: String) -> String:
	for uid: String in _players:
		if _players[uid].kind == "account" and _players[uid].name.to_lower() == name.to_lower():
			return uid
	return ""


## Un compte, sinon un invité connecté, s'il n'y a pas d'hésitation.
func _find(name: String, room := "") -> String:
	if not _account(name).is_empty():
		return _account(name)
	var here := _players.keys().filter(func(uid: String) -> bool: return _players[uid].name.to_lower() == name.to_lower() and _presence.has(uid))
	var close := here.filter(func(uid: String) -> bool: return not room.is_empty() and _presence[uid][0] == room)
	return close[0] if close.size() == 1 else (here[0] if here.size() == 1 else "")


func _bond(mine: String, name: String) -> String:
	for bond: Array in _bonds:
		if mine in bond:
			var other: String = bond[1] if bond[0] == mine else bond[0]
			if _players[other].name.to_lower() == name.to_lower():
				return other
	return ""


func _reserved(name: String, mine: String) -> bool:
	return name.to_lower() in ADMINS and _founders.get(name.to_lower(), "") != mine


func _set_rights(mine: String, name: String, active: bool) -> Dictionary:
	if not _is_admin(mine):
		return {"error": "admin"}
	var uid := _find(name)
	if uid in _founders.values() or name.to_lower() in ADMINS:
		return {"error": "already" if active else "protected"}
	if uid.is_empty():
		return {"error": "unknown"}
	if _players[uid].kind != "account":
		return {"error": "guest"}
	if _is_admin(uid) == active:
		return {"error": "already" if active else "never"}
	_ops[uid] = active
	return {"ok": true, "name": _players[uid].name}


func _valid(name: String) -> bool:
	return name.length() >= 3 and name.length() <= 16 and not name.contains(" ")


func _set_name(uid: String, name: String) -> Dictionary:
	if not _valid(name):
		return {"error": "name"}
	if _reserved(name, uid):
		return {"error": "reserved"}
	if _account(name) not in ["", uid]:
		return {"error": "taken"}
	_players[uid].name = name
	return _describe(uid)


func _rename_other(mine: String, pair: String, room: String) -> Dictionary:
	if not _is_admin(mine):
		return {"error": "admin"}
	for i in range(pair.length() - 1, 0, -1):
		if pair[i] not in ["_", " "]:
			continue
		var uid := _find(pair.left(i), room)
		if uid.is_empty():
			continue
		if _is_admin(uid) and uid != mine:
			return {"error": "op"}
		var old: String = _players[uid].name
		var answer := _set_name(uid, pair.substr(i + 1).strip_edges())
		return {"ok": true, "old": old, "name": answer.name} if answer.has("ok") else answer
	return {"error": "unknown"}


func _invite(mine: String, name: String, room: String) -> Dictionary:
	var host := _clients.filter(func(c: Client) -> bool: return c.host and c.room == room)
	if host.is_empty():
		return {"error": "room"}
	if host[0].uid != mine and not _is_admin(mine):
		return {"error": "host"}
	var uid := _bond(mine, name)
	if uid.is_empty():
		uid = _find(name)
	if uid.is_empty():
		return {"error": "unknown"}
	if uid == mine:
		return {"error": "self"}
	_invites = _invites.filter(func(i: Dictionary) -> bool: return i.to != uid or i.room != room)
	_invites.append({"to": uid, "room": room, "author": mine, "id": "%s-%d" % [room, Time.get_ticks_usec()]})
	return {"ok": true, "name": _players[uid].name, "online": Time.get_ticks_msec() - _presence.get(uid, ["", -999999])[1] < 75000}


## /invsee et /screamer dans une autre partie.
func _call_player(mine: String, name: String, what: String, room: String) -> Dictionary:
	if not _is_admin(mine):
		return {"error": "admin"}
	var uid := _find(name, room)
	if uid.is_empty():
		return {"error": "unknown"}
	if uid == mine:
		return {"error": "self"}
	if Time.get_ticks_msec() - _presence.get(uid, ["", -999999])[1] > 75000:
		return {"error": "away"}
	var line := "%08x%08x%08x%08x" % [randi(), randi(), randi(), randi()]
	var told := false
	for client in _clients:
		if client.id != 0 and client.uid == uid:
			told = true
			client.ws.send_text(JSON.stringify({"t": "call", "line": line, "what": what}))
			for host in _room(client.room):
				if host.host and what == "invsee":
					host.ws.send_text(JSON.stringify({"t": "grant", "id": client.id}))
	if not told:
		_calls.append({"to": uid, "line": line, "what": what})
	return {"ok": true, "name": _players[uid].name, "line": line, "told": told}


func _friends(mine: String, room: String) -> Dictionary:
	_presence[mine] = [room, Time.get_ticks_msec()]
	var list := []
	for bond: Array in _bonds:
		if mine in bond:
			var other: String = bond[1] if bond[0] == mine else bond[0]
			var state := "friend" if _bonds[bond] else ("sent" if bond[0] == mine else "received")
			var seen: Array = _presence.get(other, ["", -999999])
			var online: bool = state == "friend" and Time.get_ticks_msec() - seen[1] < 75000
			list.append({"name": _players[other].name, "state": state, "online": online, "room": seen[0] if online else ""})
	var open := _invites.filter(func(i: Dictionary) -> bool: return i.to == mine and not _room(i.room).is_empty())
	var calls := _calls.filter(func(c: Dictionary) -> bool: return c.to == mine)
	_calls = _calls.filter(func(c: Dictionary) -> bool: return c.to != mine)
	return {"ok": true, "me": _players[mine].name, "admin": _is_admin(mine), "tier": _tiers.get(mine, 9), "list": list, "calls": calls, "invites": open.map(func(i: Dictionary) -> Dictionary: return {"room": i.room, "from": _players[i.author].name, "id": i.id})}


func _games(mine: String) -> Dictionary:
	if not _is_admin(mine):
		return {"error": "admin"}
	var list := []
	for client in _clients:
		if client.host:
			list.append({"kind": "net", "room": client.room, "players": _shown(client.room), "phase": client.phase})
	for uid: String in _doing:
		if _players.has(uid) and _doing[uid].contains(":"):
			list.append({"kind": _doing[uid].get_slice(":", 0), "room": "", "players": [_players[uid].name], "phase": _doing[uid].get_slice(":", 1)})
	return {"ok": true, "list": list}


## Pseudos des joueurs d'un salon, sans les admins cachés.
func _shown(room: String) -> Array:
	return _room(room).filter(func(c: Client) -> bool: return not (c.vanish and c.admin)).map(func(c: Client) -> String: return c.name)


func _publics() -> Dictionary:
	var list := []
	for client in _clients:
		if client.host and client.id != 0 and client.open and not _doors[client.room].white and not _shown(client.room).is_empty():
			list.append({"kind": "net", "room": client.room, "players": _shown(client.room), "phase": client.phase})
	return {"ok": true, "list": list}


func _everyone(mine: String) -> Dictionary:
	if not _is_admin(mine):
		return {"error": "admin"}
	var list := []
	for uid: String in _players:
		list.append({"name": _players[uid].name, "kind": _players[uid].kind, "admin": _is_admin(uid), "online": Time.get_ticks_msec() - _presence.get(uid, ["", -999999])[1] < 75000})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.online and not b.online)
	return {"ok": true, "total": list.size(), "list": list}


func _ranking(mine: String) -> Dictionary:
	var list := []
	for uid: String in _players:
		var row := {"name": _players[uid].name, "tier": _tiers.get(uid, 9), "admin": _is_admin(uid), "me": uid == mine}
		if _is_admin(mine):
			row.id = uid
		list.append(row)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.tier < b.tier)
	return {"ok": true, "total": list.size(), "list": list}


func _set_tier(mine: String, uid: String, tier: Variant) -> Dictionary:
	if not _is_admin(mine):
		return {"error": "admin"}
	if not tier is float or tier != floorf(tier) or tier < 0 or tier > 9:
		return {"error": "server"}
	if not _players.has(uid):
		return {"error": "unknown"}
	_tiers[uid] = int(tier)
	return {"ok": true, "name": _players[uid].name, "tier": int(tier)}


func _befriend(mine: String, name: String, room: String) -> Dictionary:
	var other := _bond(mine, name)
	if other.is_empty():
		other = _find(name)
	if other.is_empty():
		return {"error": "unknown"}
	if other == mine:
		return {"error": "self"}
	if _bonds.get([other, mine], false) or _bonds.get([mine, other], false):
		return {"error": "friend"}
	if _bonds.has([mine, other]):
		return {"error": "asked"}
	if _bonds.has([other, mine]):
		_bonds[[other, mine]] = true
	else:
		_bonds[[mine, other]] = false
	return _friends(mine, room)


func _redeem(ticket: String) -> Dictionary:
	if not _tickets.has(ticket):
		return {"error": "session"}
	var uid: String = _tickets[ticket]
	_tickets.erase(ticket)
	return _describe(uid).merged({"uid": uid})


func _answer(ask: Dictionary) -> Dictionary:
	var name: String = ask.get("name", "")
	var mine: String = _sessions.get(ask.get("token", ""), "")
	match ask.op:
		"guest", "register":
			return _enter(ask, name, mine)
		"login":
			var uid := _account(name)
			if uid.is_empty() or _players[uid].password != ask.password:
				return {"error": "login"}
			return _session(uid)
		"redeem":
			var who := _redeem(ask.ticket)
			who.erase("uid")
			return who
	if not _players.has(mine):
		return {"error": "session"}
	var room: String = ask.get("room", "")
	match ask.op:
		"check":
			return _describe(mine)
		"logout":
			_sessions.erase(ask.token)
			return {"ok": true}
		"ticket":
			var ticket := "t%d" % randi()
			_tickets[ticket] = mine
			return {"ok": true, "ticket": ticket}
		"op", "deop":
			return _set_rights(mine, name, ask.op == "op")
		"ops":
			if not _is_admin(mine):
				return {"error": "admin"}
			var all := ADMINS.map(func(origin: String) -> Dictionary: return {"name": _players[_founders[origin]].name if _founders.has(origin) else origin.capitalize(), "active": true})
			for op: String in _ops:
				all.append({"name": _players[op].name, "active": _ops[op]})
			return {"ok": true, "list": all}
		"call":
			return _call_player(mine, name, str(ask.get("what", "")), room)
		"rename":
			if _players[mine].get("frozen", false) and _players[mine].name.to_lower() != name.to_lower():
				return {"error": "frozen"}
			return _set_name(mine, name)
		"pseudo":
			return _rename_other(mine, name, room)
		"freeze", "reset":
			if not _is_admin(mine):
				return {"error": "admin"}
			var uid := _find(name, room) if ask.op == "freeze" else _account(name)
			if uid.is_empty():
				return {"error": "unknown"}
			if _is_admin(uid):
				return {"error": "op"}
			if ask.op == "freeze":
				# Bloquer deux fois débloque.
				_players[uid].frozen = ask.active and not _players[uid].get("frozen", false)
				return {"ok": true, "name": _players[uid].name, "active": _players[uid].frozen}
			_players[uid].password = "CODE%d" % randi_range(100000, 999999)
			_players[uid].renew = true
			_close_sessions(uid)
			return {"ok": true, "name": _players[uid].name, "code": _players[uid].password}
		"password":
			if ask.password.length() < 8:
				return {"error": "password"}
			if _players[mine].kind != "account":
				return {"error": "guest"}
			if _players[mine].password != ask.old:
				return {"error": "login"}
			_players[mine].password = ask.password
			_players[mine].renew = false
			_close_sessions(mine)
			_sessions[ask.token] = mine
			return _describe(mine)
		"invite":
			return _invite(mine, name, room)
		"rooms":
			return _games(mine)
		"public":
			return _publics()
		"players":
			return _everyone(mine)
		"ranking":
			return _ranking(mine)
		"tier":
			return _set_tier(mine, str(ask.get("id", "")), ask.get("tier"))
		"friends":
			_doing[mine] = ask.get("doing", "")
			return _friends(mine, room)
		"friend":
			return _befriend(mine, name, room)
		"unfriend":
			var other := _bond(mine, name)
			_bonds.erase([mine, other])
			_bonds.erase([other, mine])
			return _friends(mine, room)
	return {"error": "server"}


## Un invité ne réserve pas son pseudo ; s'il crée un compte, il garde ses amis.
func _enter(ask: Dictionary, name: String, mine: String) -> Dictionary:
	var guest: bool = ask.op == "guest"
	if not _valid(name):
		return {"error": "name"}
	if not guest and ask.password.length() < 8:
		return {"error": "password"}
	if name.to_lower() in ADMINS and (guest or _founders.has(name.to_lower())):
		return {"error": "reserved" if _account(name).is_empty() else "taken"}
	var uid := mine if _players.has(mine) and _players[mine].kind == "guest" else "u%d" % randi()
	if _players.has(uid) and _players[uid].get("frozen", false) and _players[uid].name.to_lower() != name.to_lower():
		return {"error": "frozen"}
	if not _account(name).is_empty():
		return {"error": "taken"}
	_close_sessions(uid)
	_players[uid] = {"name": name, "kind": "guest" if guest else "account", "password": ask.get("password", ""), "frozen": _players.get(uid, {}).get("frozen", false)}
	if name.to_lower() in ADMINS:
		_founders[name.to_lower()] = uid
	return _session(uid)


func _close_sessions(uid: String) -> void:
	for token: String in _sessions.keys():
		if _sessions[token] == uid:
			_sessions.erase(token)


func _session(uid: String) -> Dictionary:
	var token := "s%d%d" % [randi(), randi()]
	_sessions[token] = uid
	return _describe(uid).merged({"token": token})
