extends Node
## Identité du joueur : invité ou compte. Le serveur garantit que le pseudo est
## unique et dit qui est admin. Seul un jeton est gardé ici, jamais le mot de passe.

signal changed

const FILE := "user://compte.cfg"
const ERRORS := {
	"offline": "Serveur injoignable. Vérifie ta connexion internet.",
	"taken": "Ce pseudo est déjà pris.",
	"name": "Pseudo : 3 à 16 lettres, chiffres, - ou _ (sans espace).",
	"password": "Le mot de passe doit faire au moins 8 caractères.",
	"reserved": "Ce pseudo est réservé.",
	"login": "Pseudo ou mot de passe incorrect.",
	"busy": "Trop d'essais. Réessaie dans une heure.",
	"wait": "Plusieurs essais en même temps. Attends quelques secondes.",
	"admin": "Les commandes sont réservées aux admins.",
	"unknown": "Aucun joueur n'a ce pseudo.",
	"guest": "C'est un invité : il doit d'abord créer un compte dans Profil.",
	"protected": "Scorpion et Craftor restent toujours admins.",
	"already": "Ce joueur est déjà admin.",
	"never": "Ce joueur n'est pas admin.",
	"op": "Impossible sur un admin.",
	"frozen": "Un admin a bloqué ton pseudo : tu ne peux pas en changer.",
	"session": "Ta session a expiré. Reconnecte-toi.",
	"server": "Le serveur a eu un problème. Réessaie.",
}

var title := "" ## Pseudo, vide si le joueur n'en a pas encore.
var kind := "" ## "guest" ou "account".
var admin := false ## Confirmé par le serveur depuis le lancement, jamais enregistré.
var tier := Tiers.LOWEST ## Rang au classement, décidé par le serveur.
var token := ""
var confirmed := false ## Le serveur a répondu depuis le lancement : admin est sûr.
var pouch := Pouch.new() ## Le sac de conversion du joueur.
var renew := false ## Un admin a enlevé le mot de passe : il faut en choisir un autre.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child.call_deferred(pouch)
	var saved := ConfigFile.new()
	# Les tests et leurs captures d'écran ne se servent jamais du compte du joueur.
	var testing := Array(OS.get_cmdline_user_args()).any(func(arg: String) -> bool: return arg.begins_with("--shots="))
	if testing or DisplayServer.get_name() == "headless" or saved.load(FILE) != OK:
		return
	title = str(saved.get_value("compte", "pseudo", ""))
	kind = str(saved.get_value("compte", "type", ""))
	token = str(saved.get_value("compte", "jeton", ""))
	confirm()


## Une coupure au lancement ne doit pas enlever ses droits à un admin jusqu'à la
## prochaine partie : on redemande jusqu'à obtenir une réponse.
func confirm(pause := 5.0) -> void:
	await refresh()
	while not confirmed and not token.is_empty():
		changed.emit()
		await get_tree().create_timer(pause).timeout
		await refresh()


## Droits à jour, reçus avec la liste d'amis.
func set_admin(on: bool) -> void:
	confirmed = true
	if admin != on:
		admin = on
		changed.emit()


func set_tier(value: Variant) -> void:
	var now := Tiers.clean(value)
	if tier != now:
		tier = now
		changed.emit()


## Vérifie la session. Sans internet, on garde le pseudo déjà obtenu.
func refresh() -> void:
	if token.is_empty():
		return
	var asked := token
	var answer := await ask({"op": "check", "token": token})
	if token != asked:
		return
	if answer.get("error") == "session":
		_forget()
	elif answer.has("ok"):
		_accept(answer)


func guest(name_wanted: String) -> String:
	return _enter(await ask({"op": "guest", "name": name_wanted, "token": token}))


func register(name_wanted: String, password: String) -> String:
	return _enter(await ask({"op": "register", "name": name_wanted, "password": password, "token": token}))


func login(name_wanted: String, password: String) -> String:
	return _enter(await ask({"op": "login", "name": name_wanted, "password": password}))


## Le jeton reste valable : seuls le pseudo ou le mot de passe changent.
func rename(name_wanted: String) -> String:
	return _changed(await ask({"op": "rename", "name": name_wanted, "token": token}))


func change_password(old: String, password: String) -> String:
	return _changed(await ask({"op": "password", "old": old, "password": password, "token": token}))


func _changed(answer: Dictionary) -> String:
	if not answer.has("ok"):
		return str(answer.get("error", "server"))
	_accept(answer)
	return ""


func logout() -> void:
	ask({"op": "logout", "token": token})
	_forget()


## Preuve d'identité à usage unique, à montrer à l'hôte d'une partie en Wi-Fi.
func ticket() -> String:
	if token.is_empty():
		return ""
	return str((await ask({"op": "ticket", "token": token})).get("ticket", ""))


## Renvoie "" si tout va bien, sinon le code de l'erreur.
func _enter(answer: Dictionary) -> String:
	if not answer.has("ok"):
		return str(answer.get("error", "server"))
	token = str(answer.token)
	_accept(answer)
	return ""


func _accept(answer: Dictionary) -> void:
	title = str(answer.name)
	kind = str(answer.kind)
	admin = answer.admin == true
	tier = Tiers.clean(answer.get("tier"))
	confirmed = true
	renew = answer.get("renew") == true
	_save()
	changed.emit()


func _forget() -> void:
	title = ""
	kind = ""
	token = ""
	admin = false
	tier = Tiers.LOWEST
	renew = false
	_save()
	changed.emit()


func _save() -> void:
	if Game.fast or DisplayServer.get_name() == "headless":
		return
	var saved := ConfigFile.new()
	saved.set_value("compte", "pseudo", title)
	saved.set_value("compte", "type", kind)
	saved.set_value("compte", "jeton", token)
	saved.save(FILE)


## Une question, une réponse.
func ask(request: Dictionary) -> Dictionary:
	var ws := WebSocketPeer.new()
	if Net.relay_url.is_empty() or ws.connect_to_url(Net.relay_url + "/account") != OK:
		return {"error": "offline"}
	# Après plusieurs mauvais mots de passe, le serveur fait attendre sa réponse.
	var limit := Time.get_ticks_msec() + (19000 if request.op in ["login", "password"] else 10000)
	var sent := false
	while Time.get_ticks_msec() < limit:
		ws.poll()
		var state := ws.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN and not sent:
			sent = true
			ws.send_text(JSON.stringify(request))
		if state != WebSocketPeer.STATE_CONNECTING and ws.get_available_packet_count() > 0:
			var answer: Variant = JSON.parse_string(ws.get_packet().get_string_from_utf8())
			ws.close()
			return answer if answer is Dictionary else {"error": "server"}
		if state == WebSocketPeer.STATE_CLOSED:
			break
		await get_tree().process_frame
	ws.close()
	return {"error": "offline"}
