extends Node
## Amis : la liste est gardée par le serveur, et relue régulièrement. Le même
## message dit aux amis qu'on est là, et dans quel salon ils peuvent venir.

signal changed
signal invited(from: String, room: String)

const EVERY := 20.0
const EVERY_FREE := 10.0 ## Hors d'une partie, pour voir vite une invitation.
const ERRORS := {
	"self": "C'est ton propre pseudo.",
	"unknown": "Aucun joueur n'a ce pseudo.",
	"friend": "Vous êtes déjà amis.",
	"asked": "Demande déjà envoyée. Il faut attendre sa réponse.",
	"many": "Ta liste d'amis est pleine.",
	"busy": "Trop de demandes. Réessaie dans une heure.",
	"room": "La partie n'est pas encore prête. Réessaie dans un instant.",
	"host": "Seuls l'hôte et les admins peuvent inviter.",
}

## {name, state: "friend" | "received" | "sent", online, room}
var list: Array[Dictionary] = []
var _left := 1.0
var _busy := false
var _room := ""
var _doing := ""
var _known: Dictionary[String, bool] = {}
var _seen: Dictionary[String, bool] = {} ## Invitations déjà montrées.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Account.changed.connect(func() -> void:
		if Account.token.is_empty():
			list.clear()
			_known.clear()
			changed.emit()
		_left = 0.0)


func waiting() -> int:
	return list.filter(func(friend: Dictionary) -> bool: return friend.state == "received").size()


## On peut entrer dans un salon même quand la partie est commencée.
func open_room() -> String:
	return Net.room if Net.online and Net._joining <= 0.0 and not Net.vanishing else ""


## Partie sans salon sur le serveur, pour la liste des admins.
func doing() -> String:
	if not Net.playing or not Net.room.is_empty() or not Net.is_host():
		return ""
	return ("wifi:" if Net.online else "solo:") + Net.phase


func _process(dt: float) -> void:
	_left -= dt
	if _left <= 0.0 or open_room() != _room or doing() != _doing:
		refresh()


func refresh() -> void:
	if _busy or Account.token.is_empty():
		_left = maxf(_left, 1.0)
		return
	_busy = true
	_left = EVERY if Net.online or Net.playing else EVERY_FREE
	_room = open_room()
	_doing = doing()
	var token := Account.token
	var answer := await Account.ask({"op": "friends", "token": token, "room": _room, "doing": _doing})
	_busy = false
	if token == Account.token and answer.has("ok"):
		_accept(answer)


## Renvoie "" si tout va bien, sinon l'explication.
func add(pseudo: String) -> String:
	return await _ask("friend", pseudo)


func remove(pseudo: String) -> String:
	return await _ask("unfriend", pseudo)


## Invite un joueur dans la partie en ligne en cours. Renvoie ce qu'il faut afficher.
func invite(pseudo: String) -> String:
	if Account.token.is_empty():
		return "Choisis d'abord un pseudo dans Profil."
	var answer := await Account.ask({"op": "invite", "token": Account.token, "name": pseudo.strip_edges(), "room": Net.room})
	if not answer.has("ok"):
		var error := str(answer.get("error", "server"))
		return ERRORS.get(error, Account.ERRORS.get(error, Account.ERRORS.server))
	return "%s est invité." % answer.name if answer.get("online") == true else "%s est invité, mais n'a pas l'air connecté." % answer.name


func _ask(op: String, pseudo: String) -> String:
	if Account.token.is_empty():
		return "Choisis d'abord un pseudo dans Profil."
	var answer := await Account.ask({"op": op, "token": Account.token, "name": pseudo.strip_edges(), "room": open_room()})
	if not answer.has("ok"):
		var error := str(answer.get("error", "server"))
		return ERRORS.get(error, Account.ERRORS.get(error, Account.ERRORS.server))
	_accept(answer)
	return ""


func _accept(answer: Dictionary) -> void:
	if answer.has("admin"):
		Account.set_admin(answer.admin == true)
		Account.set_tier(answer.get("tier"))
	if str(answer.get("me", Account.title)) != Account.title:
		Account.refresh() # Un admin a changé notre pseudo.
	for call: Variant in answer.get("invites", []):
		if call is Dictionary and not _seen.has(str(call.get("id"))):
			_seen[str(call.get("id"))] = true
			if str(call.get("room")) != Net.room:
				invited.emit(Net.clean_text(str(call.get("from"))).left(20), str(call.get("room")))
	for call: Variant in answer.get("calls", []):
		if call is Dictionary:
			Net.peek.called(str(call.get("line")), str(call.get("what")))
	list.clear()
	for entry: Variant in answer.get("list", []):
		if entry is Dictionary and entry.get("state") in ["friend", "received", "sent"]:
			list.append({"name": str(entry.name), "state": entry.state, "online": entry.get("online") == true, "room": str(entry.get("room", ""))})
	for friend in list:
		if friend.state == "received" and not _known.has(friend.name):
			Game.say("%s veut être ton ami : menu Amis." % friend.name)
	_known.clear()
	for friend in list:
		if friend.state == "received":
			_known[friend.name] = true
	changed.emit()