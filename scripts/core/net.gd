extends Node
## Multijoueur, en réseau local (ENet) ou par internet (RelayPeer). L'hôte fait autorité sur les phases,
## le Père Noël, les objets et les captures. En solo, tout passe par le même
## chemin : l'unique joueur est son propre hôte.

signal roster_changed
signal hosts_changed
signal travelling(next: String, level_seed: int)
signal lost(reason: String)
signal state_received(peer: int, state: Array)
signal peer_left(peer: int)
signal chat_received(author: String, text: String, color: Color)
signal shared(sender: int, what: String, args: Array) ## Coups, corps traînés.
signal effected(what: String, args: Array) ## Résultat d'une commande d'admin.

const PORT := 24565
const DISCOVERY_PORT := 24566
const MAX_PLAYERS := 4
const VERSION := "hors-piste-0.6"
const JOIN_TIMEOUT := 10.0
const CHAT_LENGTH := 160
const SYSTEM := Color("ffc25c")
const REFUSALS := {
	"none": "Aucune partie avec ce code.",
	"version": "Les joueurs n'ont pas la même version du jeu.",
	"playing": "Cette partie a déjà commencé.",
	"full": "Cette partie est complète.",
	"identity": "Ton pseudo n'est plus reconnu. Reconnecte-toi dans Profil.",
	"twin": "Ce pseudo est déjà dans la partie.",
}

var online := false
var playing := false
var epoch := 0 ## Numéro de phase : les messages d'une phase passée sont ignorés.
var level_seed := 0
var room := "" ## Code de la partie par internet, vide en réseau local.
var relay_url: String = ProjectSettings.get_setting("hors_piste/relais", "")
var hosts: Dictionary[String, int] = {}
var _level: Node
var _queue: Array[Array] = []
var _ready_peers: Array[int] = []
var _ready_next := ""
var _udp: PacketPeerUDP
var _announcing := false
var _beat := 0.0
var _joining := 0.0
var _room_tries := 0
var _relay: RelayPeer ## Gardé ici : Godot oublie le pair avant de signaler l'échec.
var _skip: Dictionary[String, bool] = {}
var commands: Callable ## commands.call(joueur, texte) -> réponse ; défini par main.
## own_commands.call(texte) -> bool : vrai si la commande se traite chez l'expéditeur.
var own_commands: Callable
var creative: Dictionary[int, bool] = {} ## Joueurs en mode créatif.
var _rights_time := -9999
var _rights_waiting := false
var _looks: Dictionary[int, Array] = {}
var _names: Dictionary[int, String] = {} ## Wi-Fi : pseudos annoncés par les joueurs.
var _admins: Dictionary[int, bool] = {} ## Wi-Fi : admins vérifiés auprès du serveur.
var _chat_times: Dictionary[int, int] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--relay="):
			relay_url = arg.trim_prefix("--relay=")
	multiplayer.peer_connected.connect(func(id: int) -> void:
		_profile.rpc_id(id, Game.look, Account.title)
		roster_changed.emit())
	multiplayer.peer_disconnected.connect(_on_peer_left)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_refused)
	multiplayer.server_disconnected.connect(func() -> void: _fail("Connexion perdue." if is_relay_host() else "L'hôte a quitté la partie."))


func me() -> int:
	return multiplayer.get_unique_id()


func is_host() -> bool:
	return multiplayer.is_server()


func peers() -> Array[int]:
	var ids: Array[int] = [me()]
	if online:
		for id in multiplayer.get_peers():
			ids.append(id)
	ids.sort()
	return ids


## Numéro de joueur stable, de 0 à 3 (couleur et nom).
func slot(peer: int) -> int:
	return maxi(0, peers().find(peer)) % MAX_PLAYERS


func title(peer: int) -> String:
	var name := ""
	if _relay:
		name = _relay.names.get(peer, "")
	elif peer == me():
		name = Account.title
	else:
		name = _names.get(peer, "")
	return "Joueur %d" % (slot(peer) + 1) if name.is_empty() else name


func look(peer: int) -> Array[int]:
	return Game.look if peer == me() else Look.clean(_looks.get(peer))


## Seul le serveur décide : jamais sur la parole d'un joueur.
func is_admin(peer: int) -> bool:
	if peer == me():
		return Account.admin
	return _relay.admins.get(peer, false) if _relay else _admins.get(peer, false)


func is_creative(peer: int) -> bool:
	return creative.get(peer, false)


## Après /op ou /deop : tout le monde redemande ses droits au serveur.
func refresh_rights() -> void:
	if _relay:
		_relay.refresh_rights()
	elif online:
		_rights.rpc()
	Account.refresh()


## Wi-Fi : l'hôte oublie les droits connus, et chacun doit les prouver de nouveau.
@rpc("any_peer", "call_local", "reliable")
func _rights() -> void:
	if _relay or _rights_waiting:
		return
	var early := 1000 - (Time.get_ticks_msec() - _rights_time)
	if early > 0:
		# Trop tôt après la précédente : retardée, jamais perdue.
		_rights_waiting = true
		await get_tree().create_timer(early / 1000.0).timeout
		_rights_waiting = false
		if not online:
			return
	_rights_time = Time.get_ticks_msec()
	if is_host():
		_admins.clear()
		Account.refresh()
	else:
		await Account.refresh()
		_send_proof()


func _send_proof() -> void:
	var proof := await Account.ticket()
	if online and not is_host() and room.is_empty() and not proof.is_empty():
		_prove.rpc_id(1, proof)


@rpc("any_peer", "call_remote", "reliable")
func _profile(new_look: Array, name: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	_looks[sender] = Look.clean(new_look)
	_names[sender] = clean_text(name).left(16)
	roster_changed.emit()


## Wi-Fi : un joueur prouve son identité à l'hôte, qui la vérifie sur le serveur.
@rpc("any_peer", "call_remote", "reliable")
func _prove(ticket: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not is_host() or _relay or ticket.length() > 128:
		return
	var who := await Account.ask({"op": "redeem", "ticket": ticket})
	if online and sender in peers() and who.has("ok"):
		_names[sender] = str(who.name)
		_admins[sender] = who.get("admin") == true
		roster_changed.emit()


# --- Connexion --------------------------------------------------------------

func host(port := PORT) -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(port, MAX_PLAYERS - 1) != OK:
		return false
	multiplayer.multiplayer_peer = peer
	online = true
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	_announcing = true
	roster_changed.emit()
	return true


func join(address: String, port := PORT) -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address.strip_edges(), port) != OK:
		return false
	multiplayer.multiplayer_peer = peer
	online = true
	_joining = JOIN_TIMEOUT
	return true


## Par internet : crée un salon et renvoie vrai si la connexion démarre.
func host_online() -> bool:
	_room_tries = 0
	return _open_room("%06d" % randi_range(0, 999999), true)


func join_online(code: String) -> bool:
	return code.length() == 6 and code.is_valid_int() and _open_room(code, false)


func is_relay_host() -> bool:
	return _relay != null and _relay._is_server()


func _open_room(code: String, hosting: bool) -> bool:
	leave()
	var peer := RelayPeer.new()
	if relay_url.is_empty() or peer.open(relay_url, code, hosting, VERSION, Account.token) != OK:
		return false
	multiplayer.multiplayer_peer = peer
	_relay = peer
	peer.rights_changed.connect(Account.refresh)
	online = true
	room = code
	_joining = JOIN_TIMEOUT
	return true


func _on_refused() -> void:
	var refusal := _relay.refusal if _relay else ""
	if refusal == "taken" and _room_tries < 5:
		_room_tries += 1
		# Le pair actuel est en cours de lecture : on le remplace juste après.
		_open_room.call_deferred("%06d" % randi_range(0, 999999), true)
		return
	_fail(REFUSALS.get(refusal, "Connexion impossible."))


func leave() -> void:
	stop_search()
	if online:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	online = false
	playing = false
	room = ""
	_relay = null
	_joining = 0.0
	_ready_peers.clear()
	_looks.clear()
	_names.clear()
	_admins.clear()
	creative.clear()


func _fail(reason: String) -> void:
	if online:
		leave()
		lost.emit(reason)


func _on_connected() -> void:
	_joining = 0.0
	_hello.rpc_id(1, VERSION)
	roster_changed.emit()
	if room.is_empty():
		_send_proof()


@rpc("any_peer", "call_remote", "reliable")
func _hello(version: String) -> void:
	if is_host() and version != VERSION:
		_refused.rpc_id(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func _refused() -> void:
	_fail("Les deux joueurs n'ont pas la même version du jeu.")


func _on_peer_left(peer: int) -> void:
	_ready_peers.erase(peer)
	creative.erase(peer)
	roster_changed.emit()
	peer_left.emit(peer)
	if _level and _level.has_method("on_peer_left"):
		_level.call("on_peer_left", peer)
	_check_ready()


## Adresses locales à communiquer aux autres joueurs.
func addresses() -> Array[String]:
	var found: Array[String] = []
	for address in IP.get_local_addresses():
		if address.begins_with("192.168.") or address.begins_with("10.") or (address.begins_with("172.") and int(address.get_slice(".", 1)) in range(16, 32)):
			found.append(address)
	return found


func search() -> void:
	stop_search()
	hosts.clear()
	_udp = PacketPeerUDP.new()
	if _udp.bind(DISCOVERY_PORT) != OK:
		_udp = null


func stop_search() -> void:
	if _udp:
		_udp.close()
	_udp = null
	_announcing = false


func _process(dt: float) -> void:
	if _joining > 0.0 and is_relay_host() and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_joining = 0.0
		roster_changed.emit()
	if _joining > 0.0:
		_joining -= dt
		if _joining <= 0.0:
			_fail("Aucune réponse. Vérifiez que vous êtes sur le même Wi-Fi." if room.is_empty() else "Le serveur ne répond pas. Vérifiez votre connexion internet.")
	if _udp == null:
		return
	if _announcing:
		_beat -= dt
		if _beat <= 0.0 and not playing:
			_beat = 1.0
			var targets := ["255.255.255.255"]
			for address in addresses():
				targets.append(address.get_slice(".", 0) + "." + address.get_slice(".", 1) + "." + address.get_slice(".", 2) + ".255")
			for target: String in targets:
				_udp.set_dest_address(target, DISCOVERY_PORT)
				_udp.put_packet(VERSION.to_utf8_buffer())
		return
	var changed := false
	while _udp.get_available_packet_count() > 0:
		var text := _udp.get_packet().get_string_from_utf8()
		if text == VERSION:
			changed = changed or not hosts.has(_udp.get_packet_ip())
			hosts[_udp.get_packet_ip()] = Time.get_ticks_msec()
	for address: String in hosts.keys():
		if Time.get_ticks_msec() - hosts[address] > 4000:
			hosts.erase(address)
			changed = true
	if changed:
		hosts_changed.emit()


# --- Phases -----------------------------------------------------------------

## Hôte : emmène tout le monde dans une phase.
func travel(next: String) -> void:
	if not is_host():
		return
	playing = next not in ["win", "lose"]
	if online:
		multiplayer.multiplayer_peer.refuse_new_connections = playing
	_travel.rpc(next, randi(), epoch + 1)


@rpc("authority", "call_local", "reliable")
func _travel(next: String, new_seed: int, id: int) -> void:
	epoch = id
	level_seed = new_seed
	playing = next not in ["win", "lose"]
	_level = null
	_queue.clear()
	_ready_peers.clear()
	_ready_next = ""
	travelling.emit(next, new_seed)


## Appelé quand le niveau est construit : rejoue les messages arrivés avant.
func attach(level: Node) -> void:
	_level = level
	var pending := _queue
	_queue = []
	for entry in pending:
		_deliver(entry[0], entry[1], entry[2], entry[3])


func detach() -> void:
	_level = null


## Chacun se déclare prêt ; la phase change quand tout le monde l'est.
func ready_for(next: String) -> void:
	_ready_up.rpc_id(1, next, epoch)


@rpc("any_peer", "call_local", "reliable")
func _ready_up(next: String, id: int) -> void:
	if not is_host() or id != epoch:
		return
	if _ready_next != next:
		_ready_next = next
		_ready_peers.clear()
	var peer := multiplayer.get_remote_sender_id()
	if not _ready_peers.has(peer):
		_ready_peers.append(peer)
	_check_ready()


func _check_ready() -> void:
	if not is_host() or _ready_next.is_empty() or _ready_peers.is_empty():
		return
	if _ready_peers.size() >= peers().size():
		travel(_ready_next)
	else:
		_waiting.rpc(_ready_peers.size(), peers().size())


@rpc("authority", "call_local", "reliable")
func _waiting(count: int, total: int) -> void:
	Game.say("En attente des autres joueurs (%d/%d)" % [count, total])


# --- Messages de jeu --------------------------------------------------------

## Hôte vers tous, hôte compris.
func event(what: String, args := []) -> void:
	if is_host():
		_event.rpc(epoch, what, args)


## N'importe qui vers l'hôte.
func request(what: String, args := []) -> void:
	_request.rpc_id(1, epoch, what, args)


## N'importe qui vers les autres (effets sans enjeu : bousculades).
func tell(what: String, args := []) -> void:
	if online:
		_tell.rpc(epoch, what, args)


## Vers les autres joueurs, dans toutes les phases : coups, corps traînés.
func share(what: String, args := [], here := false) -> void:
	if online:
		_share.rpc(epoch, what, args)
	if here:
		shared.emit(me(), what, args)


@rpc("any_peer", "call_remote", "reliable")
func _share(id: int, what: String, args: Array) -> void:
	if id == epoch:
		shared.emit(multiplayer.get_remote_sender_id(), what, args)


# --- Chat et commandes --------------------------------------------------------

## Sur une ligne, sans caractères invisibles ni retour à la ligne.
static func clean_text(text: String) -> String:
	var out := ""
	for letter in text.left(CHAT_LENGTH):
		var code := letter.unicode_at(0)
		if code >= 32 and code != 127 and not (code >= 0x200B and code <= 0x200F) and not (code >= 0x202A and code <= 0x202E):
			out += letter
	return out.strip_edges()


func chat(text: String) -> void:
	text = clean_text(text)
	if text.is_empty():
		return
	if text.begins_with("/"):
		if own_commands.call(text):
			return
		_command.rpc_id(1, text)
	else:
		_chat.rpc(text)


func _too_fast(sender: int) -> bool:
	var now := Time.get_ticks_msec()
	if now - _chat_times.get(sender, -9999) < 300:
		return true
	_chat_times[sender] = now
	return false


@rpc("any_peer", "call_local", "reliable")
func _chat(text: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	text = clean_text(text)
	if not text.is_empty() and not _too_fast(sender):
		chat_received.emit(title(sender), text, Look.coat(look(sender)).lightened(0.35))


## Reçu par l'hôte. Toutes les commandes, présentes et futures, passent ici.
@rpc("any_peer", "call_local", "reliable")
func _command(text: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not is_host():
		return
	if not is_admin(sender):
		_notice.rpc_id(sender, Commands.REFUSED)
		return
	var reply: String = commands.call(sender, clean_text(text))
	if not reply.is_empty():
		_notice.rpc_id(sender, reply)


@rpc("authority", "call_local", "reliable")
func _notice(text: String) -> void:
	chat_received.emit("", text, SYSTEM)


## Hôte : applique chez tous l'effet d'une commande.
func effect(what: String, args := []) -> void:
	if is_host():
		_effect.rpc(epoch, what, args)


@rpc("authority", "call_local", "reliable")
func _effect(id: int, what: String, args: Array) -> void:
	if id == epoch:
		effected.emit(what, args)


func kick(peer: int) -> void:
	if not is_host() or peer == me():
		return
	_kicked.rpc_id(peer)
	# S'il ne part pas de lui-même, on coupe sa connexion.
	await get_tree().create_timer(1.0).timeout
	if online and peer in peers():
		multiplayer.multiplayer_peer.disconnect_peer(peer)


@rpc("authority", "call_remote", "reliable")
func _kicked() -> void:
	# Pas pendant la lecture du message : la connexion serait détruite en pleine lecture.
	_fail.call_deferred("Un admin t'a retiré de la partie.")


## Par internet, une position sur deux suffit : moins de données mobiles.
func _thin(key: String) -> bool:
	if room.is_empty():
		return false
	_skip[key] = not _skip.get(key, false)
	return _skip[key]


## Hôte vers les autres, sans garantie : positions fréquentes.
func stream(what: String, args := []) -> void:
	if online and is_host() and not _thin(what):
		_stream.rpc(epoch, what, args)


func send_state(state: Array) -> void:
	if online and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and not _thin("state"):
		_state.rpc(epoch, state)


@rpc("authority", "call_local", "reliable")
func _event(id: int, what: String, args: Array) -> void:
	if id == epoch:
		_deliver("on_event", 1, what, args)


@rpc("any_peer", "call_local", "reliable")
func _request(id: int, what: String, args: Array) -> void:
	if id == epoch and is_host():
		_deliver("on_request", multiplayer.get_remote_sender_id(), what, args)


@rpc("any_peer", "call_remote", "reliable")
func _tell(id: int, what: String, args: Array) -> void:
	if id == epoch:
		_deliver("on_told", multiplayer.get_remote_sender_id(), what, args)


@rpc("authority", "call_remote", "unreliable_ordered")
func _stream(id: int, what: String, args: Array) -> void:
	if id == epoch and _level:
		_deliver("on_event", 1, what, args)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _state(id: int, state: Array) -> void:
	if id == epoch:
		state_received.emit(multiplayer.get_remote_sender_id(), state)


func _deliver(method: String, sender: int, what: String, args: Array) -> void:
	if _level == null:
		_queue.append([method, sender, what, args])
	elif _level.has_method(method):
		_level.call(method, sender, what, args)
