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

const PORT := 24565
const DISCOVERY_PORT := 24566
const MAX_PLAYERS := 4
const VERSION := "hors-piste-0.3"
const JOIN_TIMEOUT := 8.0
const REFUSALS := {
	"none": "Aucune partie avec ce code.",
	"version": "Les joueurs n'ont pas la même version du jeu.",
	"playing": "Cette partie a déjà commencé.",
	"full": "Cette partie est complète.",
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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--relay="):
			relay_url = arg.trim_prefix("--relay=")
	multiplayer.peer_connected.connect(func(_id: int) -> void: roster_changed.emit())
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
	return "Joueur %d" % (slot(peer) + 1)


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
	if relay_url.is_empty() or peer.open(relay_url, code, hosting, VERSION) != OK:
		return false
	multiplayer.multiplayer_peer = peer
	_relay = peer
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


func _fail(reason: String) -> void:
	if online:
		leave()
		lost.emit(reason)


func _on_connected() -> void:
	_joining = 0.0
	_hello.rpc_id(1, VERSION)
	roster_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _hello(version: String) -> void:
	if is_host() and version != VERSION:
		_refused.rpc_id(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func _refused() -> void:
	_fail("Les deux joueurs n'ont pas la même version du jeu.")


func _on_peer_left(peer: int) -> void:
	_ready_peers.erase(peer)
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
	# Sans cela, Android peut filtrer les annonces reçues par Wi-Fi.
	_udp.set_broadcast_enabled(true)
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
