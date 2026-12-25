class_name Commands
extends RefCounted
## Commandes du chat. L'hôte les exécute, et Net._command refuse d'abord tout
## joueur qui n'est pas admin : une commande ajoutée ici est donc protégée d'office.
##
## Ajouter une commande : une ligne _add() dans _init(), et une fonction
## (sender: int, args: PackedStringArray) -> String qui renvoie la réponse.
##
## /op et /deop font exception (OWN) : le serveur des comptes doit vérifier celui
## qui les tape, et son jeton ne doit jamais passer par la machine de l'hôte.

const PHASES := {"ski": "ski", "vestiaire": "locker", "nuit": "night", "chalet": "chalet", "descente": "descent"}
const ITEMS := {"pied": 0, "fusible": 1, "cle": 2, "clé": 2, "grenier": 3, "coffre": 4}
const OWN := ["op", "deop"]
const REFUSED := "Les commandes sont réservées aux admins."
const FORMER := Color("ff5148") ## Ceux qui ont été admins et ne le sont plus.
const NOT_HERE := "Impossible dans cette phase."

var main: Node
var list: Dictionary[String, Dictionary] = {}


func _init(owner: Node) -> void:
	main = owner
	_add("aide", "", "affiche cette liste", _help)
	_add("gm", "<0|1>", "te passe en survie (0) ou en créatif (1)", _gamemode)
	_add("op", "<pseudo> ou list", "donne les droits d'admin, ou liste les admins", Callable())
	_add("deop", "<pseudo>", "retire les droits d'admin", Callable())
	_add("tp", "<joueur> [vers]", "va vers un joueur, ou l'envoie vers un autre", _tp)
	_add("donner", "<pied|fusible|cle|grenier|coffre|tout> [joueur]", "donne un objet du chalet", _give)
	_add("phase", "<ski|vestiaire|nuit|chalet|descente>", "change de phase", _phase)
	_add("chances", "<1-9>", "règle le nombre de chances", _chances)
	_add("vitesse", "<0.2-4> [joueur]", "change la vitesse", _speed)
	_add("assommer", "<joueur>", "fait tomber un joueur", _stun)
	_add("tuer", "<joueur>", "met un joueur à terre", _kill)
	_add("noel", "<stop|go>", "arrête ou relance le Père Noël", _santa)
	_add("annonce", "<texte>", "affiche un message à tous", _announce)
	_add("expulser", "<joueur>", "retire un joueur de la partie", _kick)


func _add(name: String, usage: String, help: String, action: Callable) -> void:
	list[name] = {"usage": usage, "help": help, "action": action}


func run(sender: int, text: String) -> String:
	var words := text.trim_prefix("/").split(" ", false)
	if words.is_empty() or not list.has(words[0].to_lower()):
		return "Commande inconnue. Tape /aide."
	if words[0].to_lower() in OWN:
		return "Mets le jeu à jour pour utiliser cette commande."
	return list[words[0].to_lower()].action.call(sender, words.slice(1))


## Chez l'expéditeur, avant tout envoi à l'hôte.
func run_own(text: String) -> bool:
	var words := text.trim_prefix("/").split(" ", false)
	if words.is_empty() or words[0].to_lower() not in OWN:
		return false
	var name := words[0].to_lower()
	if not Account.admin:
		_tell(REFUSED)
	elif words.size() != 2:
		_tell(_usage(name))
	elif name == "op" and words[1].to_lower() == "list":
		_list_admins()
	else:
		_set_rights(name, words[1].lstrip("'\"").rstrip("'\""))
	return true


func _tell(text: String, color := Net.SYSTEM) -> void:
	Net.chat_received.emit("", text, color)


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
	if args.size() != 1 or args[0] not in ["0", "1"]:
		return _usage("gm")
	Net.effect("gm", [sender, args[0] == "1"])
	return "%s est en mode %s." % [Net.title(sender), "créatif" if args[0] == "1" else "survie"]


func _usage(name: String) -> String:
	return "Utilisation : /%s %s" % [name, list[name].usage]


## Un joueur par son pseudo (ou le début), « moi » pour soi. 0 si introuvable.
func _find(sender: int, args: PackedStringArray, at := 0) -> int:
	if at >= args.size() or args[at].to_lower() == "moi":
		return sender
	var close := 0
	for peer in Net.peers():
		var name := Net.title(peer).to_lower()
		if name == args[at].to_lower():
			return peer
		if name.begins_with(args[at].to_lower()):
			close = peer
	return close


func _help(_sender: int, _args: PackedStringArray) -> String:
	var lines: Array[String] = []
	for name in list:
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


func _kick(sender: int, args: PackedStringArray) -> String:
	if args.is_empty():
		return _usage("expulser")
	var who := _find(sender, args)
	if who == 0:
		return "Joueur introuvable."
	if who == sender or who == Net.host_id:
		return "On ne peut expulser ni soi-même, ni l'hôte."
	var name := Net.title(who)
	Net.kick(who)
	return name + " a été expulsé."
