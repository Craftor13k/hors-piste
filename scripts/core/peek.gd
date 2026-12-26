class_name Peek
extends Node
## /invsee : un admin ouvre l'inventaire d'un joueur, de sa partie ou d'une autre, et
## y prend, y range ou y supprime des objets.
##
## Chacun ne touche qu'à son propre inventaire : l'admin demande, le jeu de l'autre
## s'exécute et renvoie le résultat. Dans chaque partie, c'est l'hôte qui retire ou
## ajoute l'objet de sa liste (Loot, « lose » et « gain »), et seulement pour un admin
## ou pour un joueur dont l'inventaire est ouvert par un admin (Net.may_edit).

signal opened(name: String)
signal changed
signal closed

var theirs: Array[String] = [] ## Ses cases, vides tant qu'il n'a pas répondu.
var counts: Array[int] = [] ## Combien il y en a dans chacune.
var title := ""
var active := false
var _to_peer := 0 ## Joueur regardé, s'il est dans ma partie…
var _line: Direct ## … sinon, la ligne vers lui.
var _coming := -1 ## Case où ranger ce qu'on m'envoie.
var _sending := {} ## Ce que je retire de mon sac pour lui : {item, slot}
var _guests: Dictionary[int, bool] = {} ## Admins de ma partie qui regardent mon inventaire.
var _lines: Array[Direct] = [] ## Et ceux d'ailleurs.
var _owed: Array = [] ## Objets promis : [réponse, objet, faut-il l'envoyer]


func _ready() -> void:
	Game.inventory_changed.connect(_tell_all)


# --- Chez l'admin -----------------------------------------------------------------

func look(peer: int) -> void:
	stop()
	_to_peer = peer
	_start(Net.title(peer))
	_say(["look"])


func look_far(name: String, line: String) -> void:
	stop()
	_line = Direct.create(line)
	add_child(_line)
	_line.linked.connect(_say.bind(["look"]))
	_line.heard.connect(_answer)
	_line.closed.connect(stop)
	_start(name)


func _start(name: String) -> void:
	theirs.clear()
	counts.clear()
	title = name
	active = true
	opened.emit(name)


func stop() -> void:
	if not active:
		return
	active = false
	_say(["bye"])
	if _line:
		_line.closed.disconnect(stop)
		_line.hang_up()
	_line = null
	_to_peer = 0
	theirs.clear()
	closed.emit()


func _say(message: Array) -> void:
	if _line:
		_line.say(message)
	elif _to_peer != 0 and Net._linked() and _to_peer in Net.peers():
		_hear.rpc_id(Net._wire_of(_to_peer), message)


## Son objet vient dans ma case.
func take(slot: int, to: int) -> void:
	if theirs[slot].is_empty() or not Game.has_room(theirs[slot]):
		return
	_coming = to
	_say(["take", slot, theirs[slot]])


## Mon objet va dans la sienne.
func give(slot: int, to: int) -> void:
	if Game.slots[slot].is_empty() or (not theirs[to].is_empty() and (theirs[to] != Game.slots[slot] or Game.most(theirs[to]) == 1)) or not Game.fits(Game.slots[slot], to):
		return
	_sending = {"item": Game.slots[slot], "slot": to}
	Net.request("lose", [slot, Game.ITEMS.find(Game.slots[slot])])


func move(a: int, b: int) -> void:
	_say(["swap", a, b])


func destroy(slot: int) -> void:
	_say(["drop", slot, theirs[slot]])


func _answer(message: Array) -> void:
	match message[0]:
		"slots":
			if message.size() == 3 and message[1] is Array and message[1].size() == Game.slots.size() and message[2] is Array and message[2].size() == Game.slots.size():
				counts.assign(message[2].map(func(many: Variant) -> int: return clampi(many, 0, Game.STACK) if many is int else 0))
				theirs.assign(message[1].map(func(item: Variant) -> String: return item if item is String and item in Game.ITEMS else ""))
				changed.emit()
		"gave", "back":
			if message.size() == 2 and message[1] is String and message[1] in Game.ITEMS:
				Net.request("gain", [Game.ITEMS.find(message[1]), _coming if message[0] == "gave" else -1])
				_coming = -1


# --- Chez le joueur regardé -------------------------------------------------------

## L'hôte annonce que cet admin peut ouvrir mon inventaire.
func allow(peer: int) -> void:
	_guests[peer] = true


func forget() -> void:
	_guests.clear()
	_owed.clear()
	if _to_peer != 0:
		stop()


## Le serveur annonce un admin d'une autre partie, qui attend au bout de la ligne.
func called(line: String, what: String) -> void:
	if not Direct.valid(line) or what not in ["invsee", "screamer"]:
		return
	var link := Direct.create(line)
	add_child(link)
	if what == "screamer":
		link.arrived.connect(func(bytes: PackedByteArray) -> void:
			Net.parcels.arrived.emit(0, bytes)
			# Le dernier accusé de réception doit partir avant de raccrocher.
			await get_tree().create_timer(1.0).timeout
			if is_instance_valid(link):
				link.hang_up())
		return
	_lines.append(link)
	link.linked.connect(func() -> void: link.say(["slots", Game.slots, Game.counts]))
	link.heard.connect(func(message: Array) -> void: _obey(message, link.say))
	link.closed.connect(func() -> void: _lines.erase(link))


@rpc("any_peer", "call_local", "reliable")
func _hear(message: Array) -> void:
	var sender := Net._sender()
	if message.is_empty() or not message[0] is String:
		return
	if message[0] in ["slots", "gave", "back"]:
		if active and sender == _to_peer:
			_answer(message)
	elif _guests.get(sender, false):
		if message[0] == "bye":
			_guests.erase(sender)
		else:
			_obey(message, _reply.bind(sender))


func _reply(message: Array, peer: int) -> void:
	if Net._linked() and peer in Net.peers():
		_hear.rpc_id(Net._wire_of(peer), message)


func _tell_all() -> void:
	for link in _lines:
		link.say(["slots", Game.slots, Game.counts])
	for peer in _guests:
		_reply(["slots", Game.slots, Game.counts], peer)


func _is_slot(value: Variant) -> bool:
	return value is int and value >= 0 and value < Game.slots.size()


func _obey(message: Array, reply: Callable) -> void:
	match message[0]:
		"look":
			reply.call(["slots", Game.slots, Game.counts])
		"swap":
			if message.size() == 3 and _is_slot(message[1]) and _is_slot(message[2]):
				Game.swap_slots(message[1], message[2])
		"take", "drop":
			if message.size() == 3 and _is_slot(message[1]) and message[2] is String and not message[2].is_empty() and Game.slots[message[1]] == message[2]:
				_owed.append([reply, message[2], message[0] == "take"])
				Net.request("lose", [message[1], Game.ITEMS.find(message[2])])
		"put":
			if message.size() != 3 or not _is_slot(message[1]) or not message[2] is String or message[2] not in Game.ITEMS:
				return
			if Net._level == null or not Game.has_room():
				reply.call(["back", message[2]])
			else:
				Net.request("gain", [Game.ITEMS.find(message[2]), message[1]])


## L'hôte a retiré cet objet de mon inventaire.
func lost(item: String) -> void:
	for debt: Array in _owed:
		if debt[1] == item:
			_owed.erase(debt)
			if debt[2]:
				debt[0].call(["gave", item])
			return
	if _sending.get("item") == item:
		_say(["put", _sending.slot, item])
		_sending = {}
