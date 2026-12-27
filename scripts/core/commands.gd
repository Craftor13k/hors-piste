class_name Commands
extends RefCounted
## Commandes du chat. L'hôte les exécute, et Net._command refuse d'abord tout
## joueur qui n'est pas admin : une commande ajoutée ici est donc protégée d'office.
##
## Ajouter une commande : une ligne _add() dans _init(), et une fonction
## (sender: int, args: PackedStringArray) -> String qui renvoie la réponse.
##
## Les commandes de HOST servent aussi à l'hôte, qui gère sa partie.
##
## Celles de OWN font exception : le serveur des comptes doit vérifier celui
## qui les tape, et son jeton ne doit jamais passer par la machine de l'hôte.

const PHASES := {"ski": "ski", "vestiaire": "locker", "nuit": "night", "chalet": "chalet", "route": "route", "descente": "descent", "prison": "prison", "villa": "villa", "repaire": "den", "tournee": "tour", "tournée": "tour"}
const ITEMS := {"pied": 0, "fusible": 1, "cle": 2, "clé": 2, "grenier": 3, "coffre": 4}
const OWN := ["op", "deop", "pseudo", "reset", "invite", "code"]
## Valent aussi pour un joueur d'une autre partie : le serveur ouvre une ligne directe.
const FAR := ["invsee", "screamer"]
const HOST := ["aide", "invite", "kick", "ban", "unban", "whitelist"]
const ALIASES := {"expulser": "kick"}
const REFUSED := "Les commandes sont réservées aux admins."
const FORMER := Color("ff5148") ## Ceux qui ont été admins et ne le sont plus.
const NOT_HERE := "Impossible dans cette phase."

var main: Node
var _why := ""
var list: Dictionary[String, Dictionary] = {}


func _init(owner: Node) -> void:
	main = owner
	_add("aide", "", "affiche cette liste", _help)
	_add("gm", "<0|1> [joueur]", "passe en survie (0) ou en créatif (1), toi ou un autre joueur", _gamemode)
	_add("op", "<pseudo> ou list", "donne les droits d'admin, ou liste les admins", Callable())
	_add("deop", "<pseudo>", "retire les droits d'admin", Callable())
	_add("pseudo", "<pseudo>_<nouveau>, ou block <pseudo>", "change le pseudo d'un joueur, ou l'empêche d'en changer ; refait, block le débloque", Callable())
	_add("reset", "<pseudo>", "enlève le mot de passe d'un compte", Callable())
	_add("invite", "<pseudo>", "invite un joueur dans la partie", _allow)
	_add("kick", "<pseudo>", "retire un joueur de la partie", _kick)
	_add("ban", "<pseudo>", "retire un joueur et l'empêche de revenir", _ban)
	_add("unban", "<pseudo>", "laisse revenir un joueur banni", _unban)
	_add("whitelist", "[off]", "réserve la partie aux invités, ou l'ouvre à tous (off)", _whitelist)
	_add("tp", "<joueur> [vers]", "va vers un joueur, ou l'envoie vers un autre", _tp)
	_add("tphere", "<joueur>", "amène un joueur vers toi", _tphere)
	_add("tpall", "", "amène tous les joueurs vers toi", _tpall)
	_add("code", "", "affiche le code de la partie", Callable())
	_add("donner", "<pied|fusible|cle|grenier|coffre|tout> [joueur]", "donne un objet du chalet", _give)
	_add("phase", "<ski|vestiaire|nuit|chalet|route|descente|prison|villa|repaire|tournee>", "change de phase", _phase)
	_add("chances", "<1-9>", "règle le nombre de chances", _chances)
	_add("vitesse", "<0.2-4> [joueur]", "change la vitesse", _speed)
	_add("assommer", "<joueur>", "fait tomber un joueur", _stun)
	_add("tuer", "<joueur>", "met un joueur à terre", _kill)
	_add("noel", "<stop|go>", "arrête ou relance le Père Noël", _santa)
	_add("annonce", "<texte>", "affiche un message à tous", _announce)
	_add("screamer", "<joueur>", "choisis une image, un gif, une vidéo ou un son, qui surgit sur son écran", _screamer)
	_add("invsee", "<joueur>", "ouvre l'inventaire d'un joueur, pour y prendre ou y mettre des objets", _invsee)

func _add(name: String, usage: String, help: String, action: Callable) -> void:
	list[name] = {"usage": usage, "help": help, "action": action}


## Les mots de la commande, son nom en premier. On tolère les guillemets.
static func _words(text: String) -> PackedStringArray:
	var words := text.trim_prefix("/").replace("\"", "").replace("'", "").split(" ", false)
	if not words.is_empty():
		words[0] = ALIASES.get(words[0].to_lower(), words[0].to_lower())
	return words


static func for_host(text: String) -> bool:
	var words := _words(text)
	return not words.is_empty() and words[0] in HOST


func run(sender: int, text: String) -> String:
	var words := _words(text)
	if words.is_empty() or not list.has(words[0]):
		return "Commande inconnue. Tape /aide."
	if not list[words[0]].action.is_valid():
		return "Mets le jeu à jour pour utiliser cette commande."
	return list[words[0]].action.call(sender, words.slice(1))


## Chez l'expéditeur, avant tout envoi à l'hôte.
func run_own(text: String) -> bool:
	var words := _words(text)
	if not words.is_empty() and words[0] in FAR and words.size() == 2 and Account.admin and not _is_here(words[1]):
		_far(words[0], words[1], text)
		return true
	if words.is_empty() or words[0] not in OWN:
		return false
	var name := words[0]
	if name == "code": # Pour tout le monde.
		_tell("Code de la partie :   " + Hud.spaced(Net.room) if not Net.room.is_empty() else "Cette partie n'a pas de code : elle n'est pas en ligne.")
		return true
	if not (Net.is_boss(Net.me()) if name == "invite" else Account.admin):
		_tell(REFUSED)
	elif words.size() < 2:
		_tell(_usage(name))
	elif name == "invite":
		if not Net.online:
			_tell("Crée d'abord une partie à plusieurs.")
		elif Net.room.is_empty():
			return false # En Wi-Fi, c'est l'hôte qui tient la liste.
		else:
			_invite(words[1])
	elif name == "pseudo":
		_rename(words)
	elif words.size() > 2:
		_tell(_usage(name))
	elif name == "reset":
		_reset(words[1])
	elif name == "op" and words[1].to_lower() == "list":
		_list_admins()
	else:
		_set_rights(name, words[1])
	return true


func _is_here(pseudo: String) -> bool:
	return pseudo.to_lower() == "moi" or Net.seen().any(func(peer: int) -> bool: return Net.title(peer).to_lower() == pseudo.to_lower())


## Pas dans cette partie : le serveur le cherche dans les autres.
func _far(name: String, pseudo: String, text: String) -> void:
	var answer := {"error": "offline"}
	if not Account.token.is_empty():
		answer = await Account.ask({"op": "call", "name": pseudo, "what": name, "token": Account.token, "room": Net.room})
	if answer.has("ok") and name == "invsee":
		if answer.get("told") != true:
			_tell("%s joue seul ou est au menu : son jeu répond en moins d'une demi-minute." % answer.name)
		Net.peek.look_far(str(answer.name), str(answer.line))
	elif answer.has("ok"):
		main.screamer.aim_far(str(answer.name), str(answer.line))
	elif _find(Net.me(), [pseudo]) != 0: # Le début du pseudo d'un joueur d'ici.
		Net.order(text)
	else:
		_tell({"offline": "Joueur introuvable ici, et le serveur ne répond pas.", "away": "Ce joueur n'est pas connecté.", "self": "C'est toi."}.get(answer.get("error"), Account.ERRORS.get(answer.get("error"), Account.ERRORS.server)))


## Ce que Tab propose pour le dernier mot. Rien pour un joueur qui n'a pas le droit.
func hints(text: String) -> Array[String]:
	var words := text.split(" ")
	var last := words[-1].to_lower()
	var out: Array[String] = []
	var all: Array = []
	if words.size() == 1:
		all = list.keys().filter(func(name: String) -> bool: return Net.is_admin(Net.me()) or name == "code" or (name in HOST and Net.is_boss(Net.me())))
		all = all.map(func(name: String) -> String: return "/" + name)
	else:
		all = _values(words[0].trim_prefix("/").to_lower(), words.size() - 2)
	for word: String in all:
		if word.to_lower().begins_with(last) and word not in out:
			out.append(word)
	return out


func _values(name: String, at: int) -> Array:
	name = ALIASES.get(name, name)
	var peers := Net.seen()
	peers.sort_custom(func(a: int, b: int) -> bool: return b == Net.me() and a != b)
	var people := peers.map(Net.title)
	match [name, at]:
		["phase", 0]:
			return PHASES.keys()
		["donner", 0]:
			return ["pied", "fusible", "cle", "grenier", "coffre", "tout"]
		["gm", 0]:
			return ["0", "1"]
		["noel", 0]:
			return ["stop", "go"]
		["whitelist", 0]:
			return ["on", "off"]
		["unban", 0]:
			return Net.banned
		["pseudo", 0]:
			return people + ["block"]
		["op", 0]:
			return people + ["list"]
		["gm", 1], ["donner", 1], ["vitesse", 1], ["tp", 1], ["pseudo", 1]:
			return people
		["chances", _], ["vitesse", 0], ["annonce", _], ["aide", _], ["code", _], ["tpall", _]:
			return people if name == "annonce" else []
	if at > 0 or not list.has(name):
		return []
	if name in FAR + ["invite"]: # Les amis en ligne, même ailleurs.
		return people + Friends.list.filter(func(friend: Dictionary) -> bool: return friend.online).map(func(friend: Dictionary) -> String: return friend.name)
	return people


func _invite(pseudo: String) -> void:
	_tell(await Friends.invite(pseudo))


## Demande au serveur des comptes ; renvoie {} après avoir affiché l'erreur.
func _ask(question: Dictionary) -> Dictionary:
	var answer := await Account.ask(question.merged({"token": Account.token, "room": Net.room}))
	if answer.has("ok"):
		return answer
	_tell(Account.ERRORS.get(answer.get("error"), Account.ERRORS.server))
	return {}


func _rename(words: PackedStringArray) -> void:
	var what := words[1].to_lower()
	if what in ["block", "unblock"] and words.size() == 3:
		var done := await _ask({"op": "freeze", "name": words[2], "active": what == "block"})
		if done.has("ok"):
			_tell("%s ne peut plus changer de pseudo." % done.name if done.active else "%s peut de nouveau changer de pseudo." % done.name)
		return
	var answer := await _ask({"op": "pseudo", "name": " ".join(words.slice(1))})
	if answer.has("ok"):
		_tell("%s s'appelle maintenant %s." % [answer.old, answer.name])
		Net.refresh_rights()


func _reset(pseudo: String) -> void:
	_tell(await reset(pseudo))


## Aussi utilisé par le bouton de l'écran Profil.
static func reset(pseudo: String) -> String:
	var answer := await Account.ask({"op": "reset", "name": pseudo.strip_edges(), "token": Account.token})
	if not answer.has("ok"):
		return Account.ERRORS.get(answer.get("error"), Account.ERRORS.server)
	return "Mot de passe de %s enlevé. Code provisoire à lui donner : %s\nIl se connecte avec, puis choisit son nouveau mot de passe." % [answer.name, answer.code]


func _tell(text: String, color := Net.SYSTEM) -> void:
	Net.chat_received.emit("", text, color, false, Tiers.LOWEST)


func _set_rights(name: String, target: String) -> void:
	var answer := await Account.ask({"op": name, "name": target, "token": Account.token})
	if not answer.has("ok"):
		_tell(Account.ERRORS.get(answer.get("error"), Account.ERRORS.server))
		return
	_tell("%s est maintenant admin." % answer.name if name == "op" else "%s n'est plus admin." % answer.name)
	Net.refresh_rights()


func _list_admins() -> void:
	var answer := await Account.ask({"op": "ops", "token": Account.token})
	if not answer.has("list"):
		_tell(Account.ERRORS.get(answer.get("error"), Account.ERRORS.server))
		return
	_tell("Admins (en rouge, ceux qui l'ont été) :")
	for active: bool in [true, false]:
		for who: Dictionary in answer.list:
			if (who.active == true) == active:
				_tell("• " + str(who.name), Color.WHITE if active else FORMER)


func _gamemode(sender: int, args: PackedStringArray) -> String:
	if args.is_empty() or args.size() > 2 or args[0] not in ["0", "1"]:
		return _usage("gm")
	var peer := _find(sender, args, 1)
	if peer == 0:
		return "Joueur introuvable."
	Net.effect("gm", [peer, args[0] == "1"])
	return "%s est en mode %s." % [Net.title(peer), "créatif" if args[0] == "1" else "survie"]


func _usage(name: String) -> String:
	return "Utilisation : /%s %s" % [name, list[name].usage]


## Un joueur par son pseudo (ou le début), « moi » pour soi. 0 si introuvable.
func _find(sender: int, args: PackedStringArray, at := 0) -> int:
	if at >= args.size() or args[at].to_lower() == "moi":
		return sender
	var close := 0
	for peer in Net.peers():
		if peer != sender and Net.is_hidden(peer, sender):
			continue # Un admin caché n'est là que pour ceux qui le sont aussi.
		var name := Net.title(peer).to_lower()
		if name == args[at].to_lower():
			return peer
		if name.begins_with(args[at].to_lower()):
			close = peer
	return close


func _help(sender: int, _args: PackedStringArray) -> String:
	var lines: Array[String] = []
	for name in list:
		if Net.is_admin(sender) or name in HOST or name == "code":
			lines.append("/%s %s : %s" % [name, list[name].usage, list[name].help])
	return "\n".join(lines)


func _tp(sender: int, args: PackedStringArray) -> String:
	if args.is_empty():
		return _usage("tp")
	var who := sender if args.size() == 1 else _find(sender, args)
	var to := _find(sender, args, args.size() - 1)
	if who == 0 or to == 0:
		return "Joueur introuvable."
	if main.player == null:
		return NOT_HERE
	var body: Node3D = main.level.body_of(to)
	if body == null or who == to:
		return "Rien à faire."
	Net.effect("tp", [who, body.feet() + Vector3(0, 0.1, 0)])
	return "%s → %s" % [Net.title(who), Net.title(to)]


func _tphere(sender: int, args: PackedStringArray) -> String:
	return _usage("tphere") if args.is_empty() else _tp(sender, [args[0], "moi"])


func _tpall(sender: int, _args: PackedStringArray) -> String:
	var body: Node3D = main.level.body_of(sender) if main.player else null
	if body == null:
		return NOT_HERE
	var others := Net.peers().filter(func(peer: int) -> bool: return peer != sender and not Net.is_vanished(peer))
	for peer: int in others:
		Net.effect("tp", [peer, body.feet() + Vector3(0, 0.1, 0)])
	return "%d joueur(s) → %s" % [others.size(), Net.title(sender)]


func _give(sender: int, args: PackedStringArray) -> String:
	if args.is_empty() or not (ITEMS.has(args[0].to_lower()) or args[0].to_lower() == "tout"):
		return _usage("donner")
	var who := _find(sender, args, 1)
	if who == 0:
		return "Joueur introuvable."
	if main.phase != "chalet":
		return "Les objets n'existent que dans le chalet."
	var given := 0
	for index: int in ([0, 1, 2, 3, 4] if args[0].to_lower() == "tout" else [ITEMS[args[0].to_lower()]]):
		if main.level.loot.things[index].holder in [Loot.LYING, Loot.HIDDEN]:
			Net.event("taken", [index, who])
			given += 1
	return "%d objet(s) donné(s) à %s." % [given, Net.title(who)] if given > 0 else "Déjà ramassé."


func _phase(_sender: int, args: PackedStringArray) -> String:
	if args.is_empty() or not PHASES.has(args[0].to_lower()):
		return _usage("phase")
	Net.travel(PHASES[args[0].to_lower()])
	return "En route : " + args[0].to_lower()


func _chances(_sender: int, args: PackedStringArray) -> String:
	if args.is_empty() or not args[0].is_valid_int():
		return _usage("chances")
	Net.effect("chances", [clampi(int(args[0]), 1, 9)])
	return "Chances : %d" % clampi(int(args[0]), 1, 9)


func _speed(sender: int, args: PackedStringArray) -> String:
	if args.is_empty() or not args[0].is_valid_float():
		return _usage("vitesse")
	var who := _find(sender, args, 1)
	if who == 0:
		return "Joueur introuvable."
	var factor := clampf(float(args[0]), 0.2, 4.0)
	Net.effect("speed", [who, factor])
	return "Vitesse de %s : ×%s" % [Net.title(who), factor]


func _stun(sender: int, args: PackedStringArray) -> String:
	return _harm("assommer", "knock", sender, args)


func _kill(sender: int, args: PackedStringArray) -> String:
	return _harm("tuer", "kill", sender, args)


func _harm(name: String, what: String, sender: int, args: PackedStringArray) -> String:
	if args.is_empty():
		return _usage(name)
	var who := _find(sender, args)
	if who == 0:
		return "Joueur introuvable."
	if main.player == null:
		return NOT_HERE
	Net.effect(what, [who])
	return "/%s %s" % [name, Net.title(who)]


func _santa(_sender: int, args: PackedStringArray) -> String:
	if args.is_empty() or args[0].to_lower() not in ["stop", "go"]:
		return _usage("noel")
	if main.phase != "chalet":
		return NOT_HERE
	main.level.santa.active = args[0].to_lower() == "go"
	return "Le Père Noël " + ("repart." if main.level.santa.active else "ne bouge plus.")


func _announce(_sender: int, args: PackedStringArray) -> String:
	if args.is_empty():
		return _usage("annonce")
	Net.effect("say", [" ".join(args)])
	return ""


## L'expéditeur choisit alors un fichier, et son jeu l'envoie droit au joueur visé.
func _screamer(sender: int, args: PackedStringArray) -> String:
	if args.is_empty():
		return _usage("screamer")
	var who := _find(sender, args)
	if who == 0:
		return "Joueur introuvable."
	Net.effect("scream", [sender, who])
	return ""


## L'hôte prévient les deux : l'un peut regarder, l'autre se laisse faire.
func _invsee(sender: int, args: PackedStringArray) -> String:
	if args.is_empty():
		return _usage("invsee")
	var who := _find(sender, args)
	if who == 0:
		return "Joueur introuvable."
	if who == sender:
		return "C'est ton inventaire : ouvre-le avec sa touche."
	Net.effect("invsee", [sender, who])
	return ""


## Le joueur à retirer, ou 0 après avoir mis l'explication dans _why.
func _target(name: String, sender: int, args: PackedStringArray) -> int:
	var who := 0
	if args.is_empty():
		_why = _usage(name)
	else:
		who = _find(sender, args)
		_why = "Joueur introuvable."
	if who != 0 and (who == sender or who == Net.host_id):
		_why = "Impossible sur soi-même ou sur l'hôte."
	elif who != 0 and Net.is_admin(who):
		_why = Account.ERRORS.op
	else:
		return who
	return 0


func _kick(sender: int, args: PackedStringArray) -> String:
	var who := _target("kick", sender, args)
	if who == 0:
		return _why
	var name := Net.title(who)
	Net.kick(who)
	return name + " a été retiré de la partie."


func _ban(sender: int, args: PackedStringArray) -> String:
	var who := _target("ban", sender, args)
	if who == 0:
		return _why
	var name := Net.title(who)
	Net.ban(who)
	return name + " est banni de la partie."


func _unban(_sender: int, args: PackedStringArray) -> String:
	if args.is_empty():
		return _usage("unban") + ("\nBannis : " + ", ".join(Net.banned) if not Net.banned.is_empty() else "")
	if args[0].to_lower() not in Net.banned:
		return "Ce joueur n'est pas banni."
	Net.unban(args[0])
	return args[0] + " peut revenir."


func _whitelist(_sender: int, args: PackedStringArray) -> String:
	if not args.is_empty() and args[0].to_lower() not in ["on", "off"]:
		return _usage("whitelist")
	if not Net.online:
		return "Tu joues seul."
	var on := args.is_empty() or args[0].to_lower() == "on"
	Net.set_whitelist(on)
	return "Partie réservée aux joueurs invités avec /invite." if on else "N'importe qui peut rejoindre la partie."


## En Wi-Fi seulement : l'invité cherche la partie lui-même, l'hôte retient son pseudo.
func _allow(_sender: int, args: PackedStringArray) -> String:
	if args.is_empty():
		return _usage("invite")
	Net.allow(args[0])
	return args[0] + " peut entrer. Il trouvera la partie avec « Chercher sur mon Wi-Fi »."
