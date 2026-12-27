extends Node
## Multijoueur, en réseau local (ENet) ou par internet (RelayPeer). L'hôte fait autorité sur les phases,
## le Père Noël, les objets et les captures. En solo, tout passe par le même
## chemin : l'unique joueur est son propre hôte.
##
## N'importe qui peut devenir l'hôte : si celui-ci part, un autre joueur prend sa
## place (host_id) et la partie continue. Par internet, le relais le désigne. En
## Wi-Fi, le plus ancien invité rouvre la partie et les autres s'y reconnectent ;
## Godot leur donne alors de nouveaux numéros, que _alias traduit pour que chacun
## garde le sien dans le jeu.

signal roster_changed
signal hosts_changed
signal travelling(next: String, level_seed: int)
signal lost(reason: String)
signal state_received(peer: int, state: Array)
signal peer_left(peer: int)
## author vide : le jeu lui-même. admin et tier (rang) accompagnent un joueur.
signal chat_received(author: String, text: String, color: Color, admin: bool, tier: int)
signal near_received(author: String, text: String, color: Color, admin: bool, tier: int) ## Chat de proximité.
signal shared(sender: int, what: String, args: Array) ## Coups, corps traînés.
signal effected(what: String, args: Array) ## Résultat d'une commande d'admin.

const PORT := 24565
const DISCOVERY_PORT := 24566
const LINKS := 4095 ## Wi-Fi : le plus que Godot accepte. Le jeu, lui, ne limite rien.
const PROBE_PORT := 24567 ## L'hôte y écoute ceux qui cherchent une partie.
const VERSION := "hors-piste-24"
const JOIN_TIMEOUT := 10.0
const MOVE_TIMEOUT := 15.0 ## Temps laissé pour retrouver le nouvel hôte en Wi-Fi.
const CHAT_LENGTH := 160
const NEAR := 20.0 ## Mètres : portée du chat de proximité.
const RETURN_TIME := 90.0 ## En ligne : temps passé à retrouver une partie après une coupure.
const SHY_TIME := 8000 ## Millisecondes laissées à l'hôte pour vérifier un admin caché.
const SYSTEM := Color("ffc25c")
const REFUSALS := {
	"none": "Aucune partie avec ce code.",
	"version": "Les joueurs n'ont pas la même version du jeu.",
	"playing": "Cette partie a déjà commencé, avec une ancienne version du jeu.",
	"identity": "Ton pseudo n'est plus reconnu. Reconnecte-toi dans Profil.",
	"twin": "Tu es déjà dans cette partie, sur un autre appareil.",
	"kicked": "Tu as été retiré de la partie.",
	"banned": "Tu as été banni de cette partie.",
	"white": "Cette partie est réservée aux joueurs invités.",
}

var online := false
var playing := false
var epoch := 0 ## Numéro de phase : les messages d'une phase passée sont ignorés.
var level_seed := 0
var room := "" ## Code de la partie par internet, vide en réseau local.
var listed := false ## La partie en ligne que je crée est publique.
var relay_url: String = ProjectSettings.get_setting("hors_piste/relais", "")
var hosts: Dictionary[String, Dictionary] = {} ## Adresse -> {seen, name, count, playing}
var host_id := 1
var phase := "" ## Phase en cours, vide au salon.
var _my_id := 0 ## Mon numéro dans le jeu s'il n'est plus celui de Godot.
var _alias: Dictionary[int, int] = {} ## Numéro de Godot -> numéro dans le jeu.
var _heirs: Array = [] ## Wi-Fi : [numéro, adresse] des prochains hôtes, dans l'ordre.
var _awaiting: Array[int] = [] ## Joueurs qui rejoignent le nouvel hôte.
var _moving := 0.0
var _retry := 0.0
var _kept := {} ## Partie en ligne à retrouver après une coupure.
var _back_left := 0.0
var _back_in := 0.0
var _heir: Array = []
var _port := PORT
var _greeted := false ## L'hôte nous a dit où en est la partie.
var _my_ready := "" ## Phase demandée, à redire à un nouvel hôte.
var banned: Array = [] ## Pseudos bannis de cette partie, connus de tous : l'hôte peut changer.
var whitelist := false ## Seuls les invités et les admins peuvent entrer.
var _invited: Array = [] ## Wi-Fi : pseudos invités. En ligne, le serveur les garde.
var _last_title := ""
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
var vanishing := false ## Mon interrupteur : il reste mis d'une partie à l'autre.
var vanished: Dictionary[int, bool] = {} ## Admins cachés, vérifiés par l'hôte.
var _wishes: Dictionary[int, bool] = {} ## Hôte : qui a demandé à se cacher.
var _shy: Dictionary[int, int] = {} ## Arrivé en se disant caché : cru le temps que l'hôte vérifie.
var _rights_time := -9999
var _rights_waiting := false
var _looks: Dictionary[int, Array] = {}
var _names: Dictionary[int, String] = {} ## Wi-Fi : pseudos annoncés par les joueurs.
var _admins: Dictionary[int, bool] = {} ## Wi-Fi : admins vérifiés auprès du serveur, par l'hôte.
var _tiers: Dictionary[int, int] = {} ## Wi-Fi : leur rang, vérifié de même.
var _chat_times: Dictionary[int, int] = {}
var paints := Paints.new() ## Les peintures des skins des autres.
var parcels := Parcels.new() ## Gros envois d'un joueur à un autre.
var peek := Peek.new() ## /invsee.
var voice := Voice.new()
var granted: Dictionary[int, bool] = {} ## Joueurs dont un admin a ouvert l'inventaire.
var hints: Callable ## hints.call(texte) -> ce que Tab propose pour le dernier mot d'une commande.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	parcels.name = "Parcels" # Le même chemin chez tous, pour les appels à distance.
	add_child(parcels)
	paints.name = "Paints"
	add_child(paints)
	peek.name = "Peek"
	add_child(peek)
	voice.name = "Voice"
	add_child(voice)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--relay="):
			relay_url = arg.trim_prefix("--relay=")
	multiplayer.peer_connected.connect(func(id: int) -> void:
		_watch(id)
		_profile.rpc_id(id, Game.look, Account.title, vanishing)
		roster_changed.emit())
	multiplayer.peer_disconnected.connect(_on_wire_left)
	multiplayer.connected_to_server.connect(func() -> void:
		if _relay == null:
			_on_connected())
	Account.changed.connect(_on_account_changed)
	Account.changed.connect(func() -> void:
		if vanishing and not Account.admin:
			vanish(false))
	multiplayer.connection_failed.connect(_on_refused)
	multiplayer.server_disconnected.connect(_on_server_lost)


## Wi-Fi : un joueur coupé net est remarqué en une dizaine de secondes, au lieu
## de trente. Moins, et un téléphone lent à charger une phase serait éjecté.
func _watch(wire: int) -> void:
	var lan := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if lan and (is_host() or wire == 1):
		var link := lan.get_peer(wire)
		if link:
			link.set_timeout(32, 8000, 12000)


## Fermer le jeu prévient les autres tout de suite, au lieu d'une longue attente.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and online:
		leave()


func me() -> int:
	return _my_id if _my_id != 0 else multiplayer.get_unique_id()


func is_host() -> bool:
	return me() == host_id


func _id_of(wire: int) -> int:
	return _alias.get(wire, wire)


func _wire_of(id: int) -> int:
	var wire: Variant = _alias.find_key(id)
	return wire if wire != null else id


## Auteur du message en cours de lecture.
func _sender() -> int:
	return _id_of(multiplayer.get_remote_sender_id())


func _from_host() -> bool:
	return _sender() == host_id


func _connected() -> bool:
	return multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## La connexion a déjà des octets en attente.
func crowded() -> bool:
	return _relay != null and _relay.crowded()


## Faux pendant un changement d'hôte : rien ne peut lui être envoyé.
func _linked() -> bool:
	return not online or (_connected() and (is_host() or _wire_of(host_id) in multiplayer.get_peers()))


func peers() -> Array[int]:
	var ids: Array[int] = [me()]
	if online:
		for wire in multiplayer.get_peers():
			ids.append(_id_of(wire))
		for id in _awaiting:
			if id not in ids:
				ids.append(id)
	ids.sort()
	return ids


## Ceux qui comptent dans la partie : tout le monde, sauf les admins cachés.
func crew() -> Array[int]:
	var ids: Array[int] = []
	for id in peers():
		if not is_vanished(id):
			ids.append(id)
	return ids if not ids.is_empty() else peers()


## Ceux que je peux connaître : moi, et les joueurs présentés que je peux voir.
func seen() -> Array[int]:
	var ids: Array[int] = []
	for id in peers():
		if id == me() or (known(id) and not is_hidden(id)):
			ids.append(id)
	return ids


## Le jeu a reçu la tenue et le pseudo de ce joueur.
func known(peer: int) -> bool:
	return _looks.has(peer)


## Numéro de joueur stable, à partir de 0 (place de départ et nom).
func slot(peer: int) -> int:
	return maxi(0, peers().find(peer))


func title(peer: int) -> String:
	var name := _name(peer)
	return "Joueur %d" % (slot(peer) + 1) if name.is_empty() else name


func _name(peer: int) -> String:
	if _relay:
		return _relay.names.get(peer, "")
	return Account.title if peer == me() else _names.get(peer, "")


func look(peer: int) -> Array[int]:
	return Look.allowed(Game.look if peer == me() else Look.clean(_looks.get(peer)), is_admin(peer), is_owner(peer))


## Le compte du propriétaire du jeu : c'est le serveur qui connaît ses droits et son nom.
func is_owner(peer: int) -> bool:
	return is_admin(peer) and _name(peer) == Look.OWNER


## Un pseudo peut changer en pleine partie : les autres doivent le savoir.
func _on_account_changed() -> void:
	if Account.title == _last_title:
		return
	_last_title = Account.title
	if not online or not _connected():
		return
	_profile.rpc(Game.look, Account.title, vanishing)
	if _relay:
		_relay.refresh_rights()
	roster_changed.emit()


## J'ai changé de tenue en pleine partie.
func tell_look() -> void:
	if online and _connected():
		_profile.rpc(Game.look, Account.title, vanishing)
	roster_changed.emit()


## Seul le serveur décide : jamais sur la parole d'un joueur.
func is_admin(peer: int) -> bool:
	if peer == me():
		return Account.admin
	return _relay.admins.get(peer, false) if _relay else _admins.get(peer, false)


## Rang au classement, de 0 (HT1) à 9 (LT5). Donné par le serveur, comme les droits.
func tier(peer: int) -> int:
	if peer == me():
		return Account.tier
	return _relay.tiers.get(peer, Tiers.LOWEST) if _relay else _tiers.get(peer, Tiers.LOWEST)


## Wi-Fi : l'hôte dit à tous ce que le serveur lui a répondu, pour l'affichage.
func _tell_ranks() -> void:
	if not online or not is_host() or _relay:
		return
	for peer in peers():
		if known(peer) or peer == me():
			_rank.rpc(peer, is_admin(peer), tier(peer))


@rpc("any_peer", "call_remote", "reliable")
func _rank(peer: int, admin: bool, rank: int) -> void:
	if _from_host() and not _relay and peer != me():
		_admins[peer] = admin
		_tiers[peer] = Tiers.clean(rank)
		roster_changed.emit()


## Il gère sa partie : invitations, exclusions, liste blanche.
func is_boss(peer: int) -> bool:
	return peer == host_id or is_admin(peer)


func is_creative(peer: int) -> bool:
	return creative.get(peer, false)


## Un admin caché : personne ne le voit, et rien ne doit parler de lui aux autres.
func is_vanished(peer: int) -> bool:
	return vanished.get(peer, false) or Time.get_ticks_msec() < _shy.get(peer, 0)


## Caché pour moi. Les admins cachés se voient entre eux.
func is_hidden(peer: int, from := 0) -> bool:
	return is_vanished(peer) and not is_vanished(from if from != 0 else me())


## Ce joueur peut-il perdre ou recevoir un objet sur simple demande ? Voir Peek.
func may_edit(peer: int) -> bool:
	return peer == host_id or is_admin(peer) or granted.get(peer, false)


## L'interrupteur des admins.
func vanish(on: bool) -> void:
	vanishing = on and Account.admin
	if _relay:
		_relay.hide_me(vanishing)
	if _linked():
		_vanish.rpc_id(_wire_of(host_id), vanishing)


## Rejoué à chaque partie rejointe et à chaque phase, si ce n'est pas déjà fait.
func _vanish_again() -> void:
	if vanishing and not vanished.get(me(), false):
		vanish(true)


@rpc("any_peer", "call_local", "reliable")
func _vanish(on: bool) -> void:
	if is_host():
		_wishes[_sender()] = on
		_grant_vanish(_sender())


## Hôte : seul un admin vérifié se cache ; il réapparaît s'il ne l'est plus.
func _grant_vanish(peer: int) -> void:
	var on: bool = _wishes.get(peer, false) and is_admin(peer)
	if on != vanished.get(peer, false):
		_vanished.rpc(peer, on)


@rpc("any_peer", "call_local", "reliable")
func _vanished(peer: int, on: bool) -> void:
	if not _from_host():
		return
	vanished[peer] = on
	_shy.erase(peer)
	roster_changed.emit()
	_check_ready()


## Après /op ou /deop : tout le monde redemande ses droits au serveur.
func refresh_rights() -> void:
	if _relay:
		_relay.refresh_rights()
	elif online and _linked():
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
		_tiers.clear()
		Account.refresh()
	else:
		await Account.refresh()
		_send_proof()


func _send_proof() -> void:
	var proof := await Account.ticket()
	if online and not is_host() and room.is_empty() and not proof.is_empty() and _linked():
		_prove.rpc_id(_wire_of(host_id), proof)


@rpc("any_peer", "call_remote", "reliable")
func _profile(new_look: Array, name: String, shy: bool) -> void:
	var sender := _sender()
	_looks[sender] = Look.clean(new_look)
	paints.want(sender, _looks[sender][Look.PAINT])
	_names[sender] = clean_text(name).left(16)
	if shy and not _shy.has(sender) and not vanished.has(sender):
		_shy[sender] = Time.get_ticks_msec() + SHY_TIME
	_tell_ranks() # Il vient peut-être d'arriver.
	roster_changed.emit()


## Wi-Fi : un joueur prouve son identité à l'hôte, qui la vérifie sur le serveur.
@rpc("any_peer", "call_remote", "reliable")
func _prove(ticket: String) -> void:
	var sender := _sender()
	if not is_host() or _relay or ticket.length() > 128:
		return
	var who := await Account.ask({"op": "redeem", "ticket": ticket})
	if online and sender in peers() and who.has("ok"):
		_names[sender] = str(who.name)
		_admins[sender] = who.get("admin") == true
		_tiers[sender] = Tiers.clean(who.get("tier"))
		_tell_ranks()
		_grant_vanish(sender)
		roster_changed.emit()


# --- Connexion --------------------------------------------------------------

func host(port := PORT) -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(port, LINKS) != OK:
		return false
	multiplayer.multiplayer_peer = peer
	online = true
	_port = port
	_greeted = true
	_vanish_again()
	_announce()
	roster_changed.emit()
	return true


func _announce() -> void:
	stop_search()
	_udp = PacketPeerUDP.new()
	if _udp.bind(PROBE_PORT) != OK:
		_udp = PacketPeerUDP.new() # Une autre partie sur le même ordinateur.
	_udp.set_broadcast_enabled(true)
	_announcing = true


func join(address: String, port := PORT) -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address.strip_edges(), port) != OK:
		return false
	multiplayer.multiplayer_peer = peer
	online = true
	_port = port
	_joining = JOIN_TIMEOUT
	return true


## Par internet : crée un salon et renvoie vrai si la connexion démarre.
## open : la partie est montrée à tous dans « Chercher une partie ».
func host_online(open := false) -> bool:
	_room_tries = 0
	listed = open
	return _open_room("%06d" % randi_range(0, 999999), true)


func join_online(code: String) -> bool:
	return code.length() == 6 and code.is_valid_int() and _open_room(code, false)


func is_relay_host() -> bool:
	return _relay != null and is_host()


func _open_room(code: String, hosting: bool) -> bool:
	leave()
	var peer := RelayPeer.new()
	if relay_url.is_empty() or peer.open(relay_url, code, hosting, VERSION, Account.token, listed) != OK:
		return false
	multiplayer.multiplayer_peer = peer
	_relay = peer
	peer.rights_changed.connect(func() -> void:
		Account.refresh()
		if is_host():
			for id: int in _wishes.keys():
				_grant_vanish(id)
		roster_changed.emit())
	peer.host_changed.connect(_change_host)
	peer.called.connect(peek.called, CONNECT_DEFERRED)
	peer.granted.connect(func(id: int) -> void: granted[id] = true)
	# Différé : pendant la lecture, Godot ne connaît pas encore les autres joueurs.
	peer.joined.connect(func() -> void:
		if _relay == peer:
			_my_id = 0
			host_id = peer.host
			_on_connected(), CONNECT_DEFERRED)
	online = true
	_greeted = hosting
	room = code
	_joining = JOIN_TIMEOUT
	return true


func _on_refused() -> void:
	if _moving > 0.0:
		return # Le nouvel hôte n'est pas encore prêt : on réessaie.
	var refusal := _relay.refusal if _relay else ""
	if not _kept.is_empty():
		_not_back.call_deferred(refusal)
		return
	if refusal == "taken" and _room_tries < 5:
		_room_tries += 1
		# Le pair actuel est en cours de lecture : on le remplace juste après.
		_open_room.call_deferred("%06d" % randi_range(0, 999999), true)
		return
	_fail(REFUSALS.get(refusal, "Connexion impossible."))


func leave() -> void:
	stop_search()
	_kept = {}
	_back_left = 0.0
	if online:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	online = false
	playing = false
	phase = ""
	epoch = 0
	host_id = 1
	_my_id = 0
	_alias.clear()
	_heirs.clear()
	_awaiting.clear()
	banned = []
	whitelist = false
	_invited = []
	_moving = 0.0
	_greeted = false
	_my_ready = ""
	room = ""
	_relay = null
	_joining = 0.0
	_ready_peers.clear()
	_looks.clear()
	_names.clear()
	_admins.clear()
	_tiers.clear()
	creative.clear()
	vanished.clear()
	_wishes.clear()
	_shy.clear()
	granted.clear()
	parcels.forget()
	peek.forget()


func _fail(reason: String) -> void:
	if online:
		leave()
		lost.emit(reason)


# --- Coupure en ligne ---------------------------------------------------------

## Un onglet resté longtemps en arrière-plan, un tunnel : la connexion est tombée
## sans que personne ne nous ait renvoyé. On continue seul, sans quitter la phase, et
## on retrouve les autres dès que possible.
func _drop_out() -> void:
	if not online:
		return
	var kept := {"room": room, "me": me(), "host": is_host(), "playing": playing, "phase": phase, "epoch": epoch, "seed": level_seed, "listed": listed, "creative": is_creative(me())}
	var others := peers().filter(func(id: int) -> bool: return id != me())
	_go_on(kept)
	for id: int in others:
		_on_peer_left(id)
	if not kept.host and _level and _level.has_method("take_over"):
		_level.call("take_over")
	_kept = kept
	_back_left = RETURN_TIME
	_back_in = 1.0
	_notice_here("Connexion perdue. Je te reconnecte…")


## Hors ligne, dans la même phase et sous le même numéro.
func _go_on(kept: Dictionary) -> void:
	leave()
	_alias = {1: kept.me}
	_remember(kept)


func _remember(kept: Dictionary) -> void:
	_my_id = kept.me
	host_id = kept.me
	_greeted = true
	playing = kept.playing
	phase = kept.phase
	epoch = kept.epoch
	level_seed = kept.seed
	creative[kept.me] = kept.creative


func _try_return() -> void:
	_back_in = 5.0
	var kept := _kept
	if (await Account.ask({"op": "public", "token": Account.token})).get("error") == "offline" or kept != _kept or _kept.is_empty() or online:
		return
	_reopen(false)


func _reopen(hosting: bool) -> void:
	var kept := _kept
	var left := _back_left
	listed = kept.listed
	if _open_room(kept.room, hosting):
		_remember(kept)
		_greeted = hosting
	_kept = kept
	_back_left = left


## Le salon ne nous a pas repris. S'il n'existe plus, son ancien hôte le rouvre.
func _not_back(refusal: String) -> void:
	if _kept.is_empty():
		return
	if refusal == "none" and _kept.host and _kept.me == 1:
		_reopen(true)
		return
	var kept := _kept
	var left := _back_left
	_go_on(kept)
	if refusal in ["", "twin", "taken"]:
		_kept = kept
		_back_left = maxf(left, 0.1)
		_back_in = 4.0
	else:
		_give_up("Les autres ne sont plus là." if refusal == "none" else REFUSALS.get(refusal, "Connexion impossible."))


func _give_up(why: String) -> void:
	_kept = {}
	_back_left = 0.0
	if playing:
		_notice_here(why + " Tu continues seul.")
	else:
		leave()
		lost.emit(why)


func _on_connected() -> void:
	if _moving > 0.0:
		# Le nouvel hôte a répondu : il reprend là où était l'ancien.
		_moving = 0.0
		_joining = JOIN_TIMEOUT
		_alias = {1: int(_heir[0]), multiplayer.get_unique_id(): _my_id}
		var old := host_id
		_change_host(_heir[0])
		_on_peer_left(old)
	elif _relay == null:
		_my_id = multiplayer.get_unique_id() # Illisible une fois l'hôte parti.
	_say_hello()
	if is_host():
		_vanish_again()
	roster_changed.emit()
	if room.is_empty():
		_send_proof()


func _say_hello() -> void:
	if _linked():
		_hello.rpc_id(_wire_of(host_id), VERSION, _my_id, epoch)


## Un joueur arrive, ou revient chez le nouvel hôte avec son ancien numéro.
@rpc("any_peer", "call_remote", "reliable")
func _hello(version: String, old_id: int, _their_epoch: int) -> void:
	if not is_host():
		return
	var wire := multiplayer.get_remote_sender_id()
	if version != VERSION:
		_refused.rpc_id(wire)
		return
	var back := old_id in _awaiting
	if _relay == null:
		if back:
			_alias[wire] = old_id
			_awaiting.erase(old_id)
		_aliases.rpc(_alias, host_id)
		_share_heirs()
	var id := _id_of(wire)
	if _relay == null and not back and not await _may_enter(id):
		return
	var now := {"playing": playing, "phase": phase, "seed": level_seed, "epoch": epoch, "creative": creative, "vanished": vanished, "snap": {}, "door": [banned, whitelist, _invited]}
	if playing and _level and _level.has_method("snapshot"):
		now.snap = _level.call("snapshot")
	_welcome.rpc_id(wire, now)


## Wi-Fi : bannis et liste blanche. Un admin entre toujours, le temps de le prouver.
func _may_enter(id: int) -> bool:
	var pseudo := _name(id).to_lower()
	var out := pseudo in banned
	if not out and (not whitelist or pseudo in _invited):
		return true
	for i in 25:
		if is_admin(id):
			return true
		await get_tree().create_timer(0.2).timeout
		if not is_host() or id not in peers():
			return false
	kick(id, "banned" if out else "white")
	return false


## Hôte : prévient tout le monde, pour que la règle survive à son départ.
func _share_door() -> void:
	_door.rpc(banned, whitelist, _invited)


@rpc("any_peer", "call_remote", "reliable")
func _door(now_banned: Array, now_white: bool, now_invited: Array) -> void:
	if _from_host():
		banned = now_banned
		whitelist = now_white
		_invited = now_invited


func ban(peer: int) -> void:
	if not is_host() or peer == me():
		return
	var pseudo := _name(peer).to_lower()
	if not pseudo.is_empty() and pseudo not in banned:
		banned.append(pseudo)
		_share_door()
	if _relay:
		_relay.ban(peer)
	else:
		kick(peer, "banned")


func unban(pseudo: String) -> void:
	banned.erase(pseudo.to_lower())
	_share_door()
	if _relay:
		_relay.unban(pseudo)


func set_whitelist(on: bool) -> void:
	whitelist = on
	_share_door()
	if _relay:
		_relay.only_invited(on)


func allow(pseudo: String) -> void:
	if pseudo.to_lower() not in _invited:
		_invited.append(pseudo.to_lower())
		_share_door()


## Réponse de l'hôte : où en est la partie. On rejoint la phase en cours, ou,
## si on y est déjà, on se met d'accord avec le nouvel hôte.
@rpc("any_peer", "call_remote", "reliable")
func _welcome(now: Dictionary) -> void:
	if not _from_host():
		return
	_joining = 0.0
	_greeted = true
	if not _kept.is_empty():
		_kept = {}
		_back_left = 0.0
		playing = false # La phase est relue en entier.
		_notice_here("Te revoilà dans la partie.")
	banned = now.door[0]
	whitelist = now.door[1]
	_invited = now.door[2]
	creative.clear()
	for id: int in now.creative:
		creative[id] = now.creative[id] == true
	for id: int in now.vanished:
		vanished[id] = now.vanished[id] == true
	_vanish_again()
	if now.playing:
		var restore := ["restore", host_id, "", [now.snap]]
		if now.epoch != epoch or not playing:
			_move_to(now.phase, now.seed, now.epoch, [restore])
		else:
			_deliver(restore[0], restore[1], restore[2], restore[3])
	roster_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _refused() -> void:
	if _from_host():
		_fail("Les deux joueurs n'ont pas la même version du jeu.")


# --- Changement d'hôte ------------------------------------------------------------

## Appelé chez tous : ce joueur fait maintenant autorité.
func _change_host(id: int) -> void:
	if id == host_id:
		return
	host_id = id
	_ready_peers.clear()
	_ready_next = ""
	if is_host():
		_greeted = true
		_joining = 0.0
		_wishes = vanished.duplicate()
		_tell_relay()
		if _level and _level.has_method("take_over"):
			_level.call("take_over")
	elif not _greeted and _relay:
		_say_hello() # L'ancien hôte est parti avant de nous répondre.
	if is_host() or not is_vanished(id):
		_notice_here("Tu es maintenant l'hôte de la partie." if is_host() else "%s est maintenant l'hôte de la partie." % title(id))
	roster_changed.emit()
	if not _my_ready.is_empty():
		ready_for(_my_ready)


## Wi-Fi : la correspondance des numéros, donnée par l'hôte.
@rpc("any_peer", "call_remote", "reliable")
func _aliases(all: Dictionary, host: int) -> void:
	if _relay or multiplayer.get_remote_sender_id() != 1:
		return
	host_id = host
	for wire: int in all:
		_alias[wire] = all[wire]
		_awaiting.erase(all[wire])
		if wire != all[wire] and _looks.has(wire):
			_looks[all[wire]] = _looks[wire]
			_names[all[wire]] = _names.get(wire, "")
			_looks.erase(wire)
			_names.erase(wire)
	roster_changed.emit()


## Hôte en Wi-Fi : qui prendra la suite, et à quelle adresse.
func _share_heirs() -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null or not is_host():
		return
	var list := []
	for wire in multiplayer.get_peers():
		var link := peer.get_peer(wire)
		if link:
			list.append([_id_of(wire), link.get_remote_address()])
	_heirs_are.rpc(list)


@rpc("any_peer", "call_remote", "reliable")
func _heirs_are(list: Array) -> void:
	if _from_host() and _relay == null:
		_heirs = list


func _on_server_lost() -> void:
	if _relay:
		if _relay.refusal.is_empty() and (_greeted or not _kept.is_empty()):
			_drop_out.call_deferred()
		else: # Expulsé pendant un chargement : le message de l'hôte n'a pas pu être lu.
			_fail(REFUSALS.get(_relay.refusal, "Connexion perdue."))
	elif _moving > 0.0:
		return
	elif _heirs.is_empty() or not _greeted:
		_fail("L'hôte a quitté la partie.")
	else:
		_next_heir.call_deferred()


## Wi-Fi : le premier de la liste rouvre la partie, les autres le rejoignent.
func _next_heir() -> void:
	if not online:
		return
	if _heirs.is_empty():
		_fail("L'hôte a quitté la partie.")
		return
	_heir = _heirs.pop_front()
	_awaiting.clear()
	for other: Array in [_heir] + _heirs:
		if other[0] != _my_id:
			_awaiting.append(int(other[0]))
	_moving = MOVE_TIMEOUT
	_retry = 0.0
	Game.say("L'hôte est parti. Un autre joueur prend sa place…")


func _try_move() -> void:
	_retry = 0.8
	multiplayer.multiplayer_peer.close()
	_alias.clear()
	var peer := ENetMultiplayerPeer.new()
	if _heir[0] != _my_id:
		if peer.create_client(_heir[1], _port) == OK:
			_retry = 4.0
			multiplayer.multiplayer_peer = peer
		return
	if peer.create_server(_port, LINKS) != OK:
		return
	multiplayer.multiplayer_peer = peer
	_alias = {1: _my_id}
	_moving = 0.0
	_admins.clear()
	_tiers.clear()
	var old := host_id
	_change_host(_my_id)
	_on_peer_left(old)
	_announce()
	# Ceux qui ne reviennent pas ont vraiment quitté la partie.
	await get_tree().create_timer(MOVE_TIMEOUT).timeout
	if online and multiplayer.multiplayer_peer == peer:
		for id: int in _awaiting.duplicate():
			_gone.rpc(id)


@rpc("any_peer", "call_local", "reliable")
func _gone(id: int) -> void:
	if _from_host():
		_awaiting.erase(id)
		_on_peer_left(id)


func _on_wire_left(wire: int) -> void:
	# Wi-Fi : le départ de l'hôte est traité par _on_server_lost().
	if _relay == null and (_moving > 0.0 or (wire == 1 and not is_host())):
		return
	var id := _id_of(wire)
	_alias.erase(wire)
	_on_peer_left(id)
	if _relay == null:
		_share_heirs()


func _on_peer_left(peer: int) -> void:
	_ready_peers.erase(peer)
	creative.erase(peer)
	roster_changed.emit()
	peer_left.emit(peer)
	if _level and _level.has_method("on_peer_left"):
		_level.call("on_peer_left", peer)
	for list: Dictionary in [vanished, _wishes, _shy]:
		list.erase(peer)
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
	_beat = 0.0
	_udp = PacketPeerUDP.new()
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
		if not _kept.is_empty():
			_kept = {}
			_back_left = 0.0
			_tell_relay()
			_notice_here("Connexion rétablie : les autres peuvent revenir avec le même code.")
		roster_changed.emit()
	if _back_left > 0.0 and not online:
		_back_left -= dt
		_back_in -= dt
		if _back_left <= 0.0:
			_give_up("Connexion impossible.")
		elif _back_in <= 0.0:
			_try_return()
	if _moving > 0.0:
		_moving -= dt
		_retry -= dt
		if _moving <= 0.0:
			_next_heir()
		elif _retry <= 0.0:
			_try_move()
	if _joining > 0.0:
		_joining -= dt
		if _joining <= 0.0 and not _kept.is_empty():
			_not_back("")
		elif _joining <= 0.0:
			_fail("Aucune réponse. Vérifiez que vous êtes sur le même Wi-Fi." if room.is_empty() else "Le serveur ne répond pas. Vérifiez votre connexion internet.")
	if _udp == null:
		return
	# L'hôte se signale à tous, et répond à ceux qui cherchent : certaines box ne
	# laissent passer que l'un des deux.
	_beat -= dt
	if _announcing:
		if _beat <= 0.0:
			_beat = 1.0
			_shout(_card(), DISCOVERY_PORT)
		while _udp.get_available_packet_count() > 0:
			var asked := _udp.get_packet().get_string_from_utf8()
			if asked == VERSION + "?":
				_udp.set_dest_address(_udp.get_packet_ip(), DISCOVERY_PORT)
				_udp.put_packet(_card().to_utf8_buffer())
		return
	if _beat <= 0.0:
		_beat = 1.0
		_shout(VERSION + "?", PROBE_PORT)
	var changed := false
	while _udp.get_available_packet_count() > 0:
		var text := _udp.get_packet().get_string_from_utf8()
		if not text.begins_with(VERSION + "\n") or text.length() > 400:
			continue
		var card: Variant = JSON.parse_string(text.get_slice("\n", 1))
		if not card is Dictionary:
			continue
		var entry := {"name": clean_text(str(card.get("name", ""))).left(16), "count": clampi(int(str(card.get("count", 1))), 1, 9999), "playing": card.get("playing") == true}
		var before: Dictionary = hosts.get(_udp.get_packet_ip(), {})
		changed = changed or entry.keys().any(func(key: String) -> bool: return before.get(key) != entry[key])
		entry.seen = Time.get_ticks_msec()
		hosts[_udp.get_packet_ip()] = entry
	for address: String in hosts.keys():
		if Time.get_ticks_msec() - hosts[address].seen > 4000:
			hosts.erase(address)
			changed = true
	if changed:
		hosts_changed.emit()


## Ce que voient ceux qui cherchent une partie sur le Wi-Fi.
func _card() -> String:
	return VERSION + "\n" + JSON.stringify({"name": title(crew()[0] if is_vanished(me()) else me()), "count": crew().size(), "playing": playing})


func _shout(text: String, port: int) -> void:
	var targets := ["255.255.255.255"]
	for address in addresses():
		targets.append(address.get_slice(".", 0) + "." + address.get_slice(".", 1) + "." + address.get_slice(".", 2) + ".255")
	for target: String in targets:
		_udp.set_dest_address(target, port)
		_udp.put_packet(text.to_utf8_buffer())


# --- Phases -----------------------------------------------------------------

## Hôte : emmène tout le monde dans une phase.
func travel(next: String) -> void:
	if is_host():
		_travel.rpc(next, randi(), epoch + 1)


@rpc("any_peer", "call_local", "reliable")
func _travel(next: String, new_seed: int, id: int) -> void:
	if _from_host():
		_move_to(next, new_seed, id)


## first : messages à livrer dès que le niveau est construit.
func _move_to(next: String, new_seed: int, id: int, first: Array[Array] = []) -> void:
	epoch = id
	level_seed = new_seed
	playing = next not in ["win", "lose"]
	phase = next if playing else ""
	_level = null
	_queue = first
	_ready_peers.clear()
	_ready_next = ""
	_my_ready = ""
	_tell_relay()
	travelling.emit(next, new_seed)


## La liste des parties montrée aux admins indique la phase.
func _tell_relay() -> void:
	if is_relay_host():
		_relay.tell_phase(phase)


## Appelé quand le niveau est construit : rejoue les messages arrivés avant.
func attach(level: Node) -> void:
	_level = level
	_vanish_again()
	var pending := _queue
	_queue = []
	for entry in pending:
		_deliver(entry[0], entry[1], entry[2], entry[3])


func detach() -> void:
	_level = null


## Chacun se déclare prêt ; la phase change quand tout le monde l'est.
func ready_for(next: String) -> void:
	_my_ready = next
	if _linked():
		_ready_up.rpc_id(_wire_of(host_id), next, epoch)


@rpc("any_peer", "call_local", "reliable")
func _ready_up(next: String, id: int) -> void:
	if not is_host() or id != epoch:
		return
	if _ready_next != next:
		_ready_next = next
		_ready_peers.clear()
	var peer := _sender()
	if not _ready_peers.has(peer):
		_ready_peers.append(peer)
	_check_ready()


func _check_ready() -> void:
	if not is_host() or _ready_next.is_empty() or _ready_peers.is_empty():
		return
	# On n'attend pas un admin caché, et on ne dit pas qu'il est là.
	var needed := crew()
	var count := _ready_peers.filter(func(peer: int) -> bool: return peer in needed).size()
	if count >= needed.size():
		travel(_ready_next)
	elif count > 0:
		_waiting.rpc(count, needed.size())


@rpc("any_peer", "call_local", "reliable")
func _waiting(count: int, total: int) -> void:
	if _from_host():
		Game.say("En attente des autres joueurs (%d/%d)" % [count, total])


# --- Messages de jeu --------------------------------------------------------

## Hôte vers tous, hôte compris.
func event(what: String, args := []) -> void:
	if is_host():
		_event.rpc(epoch, what, args)


## N'importe qui vers l'hôte.
func request(what: String, args := []) -> void:
	if _linked():
		_request.rpc_id(_wire_of(host_id), epoch, what, args)


## N'importe qui vers les autres (effets sans enjeu : bousculades).
func tell(what: String, args := []) -> void:
	if online and _linked():
		_tell.rpc(epoch, what, args)


## Vers les autres joueurs, dans toutes les phases : coups, corps traînés.
func share(what: String, args := [], here := false) -> void:
	if online and _linked():
		_share.rpc(epoch, what, args)
	if here:
		shared.emit(me(), what, args)


@rpc("any_peer", "call_remote", "reliable")
func _share(id: int, what: String, args: Array) -> void:
	if id == epoch:
		shared.emit(_sender(), what, args)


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
		if not own_commands.call(text) and _linked():
			order(text)
	elif _linked():
		_chat.rpc(text)


## Où est un joueur, INF si on ne le sait pas.
func where(peer: int) -> Vector3:
	return _level.spot(peer) if _level and _level.has_method("spot") else Vector3.INF


## Distance d'un joueur, INF si on ne sait pas où il est.
func distance_to(peer: int) -> float:
	var here := where(me())
	var there := where(peer)
	return here.distance_to(there) if here.is_finite() and there.is_finite() else INF


func nearby(reach := NEAR) -> Array[int]:
	return peers().filter(func(peer: int) -> bool: return peer != me() and distance_to(peer) <= reach)


## Écrit seulement aux joueurs proches : les autres ne reçoivent rien du tout.
func near_chat(text: String) -> void:
	text = clean_text(text)
	if text.is_empty() or _too_fast(me()):
		return
	var close := nearby()
	_show_near(me(), text)
	if online and _linked():
		for peer in close:
			_near_chat.rpc_id(_wire_of(peer), epoch, text)
	# Un admin caché reçoit le message, mais on ne dit pas qu'il est là.
	if not close.any(func(peer: int) -> bool: return not is_hidden(peer)):
		_notice_here("Personne n'est assez près pour te lire.")


@rpc("any_peer", "call_remote", "reliable")
func _near_chat(id: int, text: String) -> void:
	var sender := _sender()
	text = clean_text(text)
	if id == epoch and not text.is_empty() and not _too_fast(sender):
		_show_near(sender, text)


func _show_near(sender: int, text: String) -> void:
	near_received.emit(title(sender), text, Look.coat(look(sender)).lightened(0.35), is_admin(sender), tier(sender))


## Un paquet de ma voix, pour ces joueurs seulement.
func speak(listeners: Array[int], data: PackedByteArray) -> void:
	if online and _linked():
		for peer in listeners:
			_voice.rpc_id(_wire_of(peer), epoch, data)


## Sur son propre canal : un paquet perdu ne retarde pas les positions.
@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _voice(id: int, data: PackedByteArray) -> void:
	if id == epoch:
		voice.hear(_sender(), data)


## Envoie une commande à l'hôte.
func order(text: String) -> void:
	_command.rpc_id(_wire_of(host_id), text)


func _too_fast(sender: int) -> bool:
	var now := Time.get_ticks_msec()
	if now - _chat_times.get(sender, -9999) < 300:
		return true
	_chat_times[sender] = now
	return false


@rpc("any_peer", "call_local", "reliable")
func _chat(text: String) -> void:
	var sender := _sender()
	text = clean_text(text)
	if not text.is_empty() and not _too_fast(sender):
		chat_received.emit(title(sender), text, Look.coat(look(sender)).lightened(0.35), is_admin(sender), tier(sender))


## Reçu par l'hôte. Toutes les commandes, présentes et futures, passent ici.
@rpc("any_peer", "call_local", "reliable")
func _command(text: String) -> void:
	var sender := _sender()
	if not is_host():
		return
	if not is_admin(sender) and not (sender == host_id and Commands.for_host(text)):
		_notice.rpc_id(_wire_of(sender), Commands.REFUSED)
		return
	var reply: String = commands.call(sender, clean_text(text))
	if not reply.is_empty():
		_notice.rpc_id(_wire_of(sender), reply)


@rpc("any_peer", "call_local", "reliable")
func _notice(text: String) -> void:
	if _from_host():
		_notice_here(text)


func _notice_here(text: String) -> void:
	chat_received.emit("", text, SYSTEM, false, Tiers.LOWEST)


## Hôte : applique chez tous l'effet d'une commande.
func effect(what: String, args := []) -> void:
	if is_host():
		_effect.rpc(epoch, what, args)


@rpc("any_peer", "call_local", "reliable")
func _effect(id: int, what: String, args: Array) -> void:
	if id == epoch and _from_host():
		effected.emit(what, args)


func kick(peer: int, why := "kicked") -> void:
	if not is_host() or peer == me():
		return
	var wire := _wire_of(peer)
	_kicked.rpc_id(wire, why)
	# S'il ne part pas de lui-même, on coupe sa connexion.
	await get_tree().create_timer(1.0).timeout
	if online and wire in multiplayer.get_peers():
		multiplayer.multiplayer_peer.disconnect_peer(wire)


@rpc("any_peer", "call_remote", "reliable")
func _kicked(why: String) -> void:
	if not _from_host():
		return
	# Pas pendant la lecture du message : la connexion serait détruite en pleine lecture.
	_fail.call_deferred(REFUSALS.get(why, REFUSALS.kicked))


## Par internet, une position sur deux suffit : moins de données mobiles.
func _thin(key: String) -> bool:
	if room.is_empty():
		return false
	_skip[key] = not _skip.get(key, false)
	return _skip[key]


## Hôte vers les autres, sans garantie : positions fréquentes.
func stream(what: String, args := []) -> void:
	if online and is_host() and _connected() and not _thin(what):
		_stream.rpc(epoch, what, args)


func send_state(state: Array) -> void:
	if online and _connected() and not _thin("state"):
		_state.rpc(epoch, state)


@rpc("any_peer", "call_local", "reliable")
func _event(id: int, what: String, args: Array) -> void:
	if id == epoch and _from_host():
		_deliver("on_event", host_id, what, args)


@rpc("any_peer", "call_local", "reliable")
func _request(id: int, what: String, args: Array) -> void:
	if id == epoch and is_host():
		_deliver("on_request", _sender(), what, args)


@rpc("any_peer", "call_remote", "reliable")
func _tell(id: int, what: String, args: Array) -> void:
	if id == epoch:
		_deliver("on_told", _sender(), what, args)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _stream(id: int, what: String, args: Array) -> void:
	if id == epoch and _level and _from_host():
		_deliver("on_event", host_id, what, args)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _state(id: int, state: Array) -> void:
	if id == epoch:
		state_received.emit(_sender(), state)


func _deliver(method: String, sender: int, what: String, args: Array) -> void:
	if _level == null:
		_queue.append([method, sender, what, args])
	elif _level.has_method(method):
		_level.call(method, sender, what, args)
