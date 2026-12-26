class_name Pouch
extends Node
## Le sac de conversion : 27 cases qui suivent le joueur de partie en partie.
##
## Ranger un objet le retire de la partie en cours ; l'en sortir l'y ajoute (Loot, « stow »
## et « unstow »). Le contenu est gardé par le serveur avec le pseudo du joueur, et sur
## cet appareil pour jouer sans internet : la version au numéro le plus grand gagne.

const SIZE := 27
const FILE := "user://sac.cfg"

var slots: Array[String] = []
var counts: Array[int] = []
var rev := 0
var _owner := "" ## À qui est ce qu'on a en mémoire.
var _due := -1.0 ## Secondes avant d'envoyer la dernière version.


func _init() -> void:
	slots.resize(SIZE)
	counts.resize(SIZE)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Account.changed.connect(_follow)
	_follow()


func count_in(slot: int) -> int:
	return 0 if slots[slot].is_empty() else counts[slot]


func empty() -> bool:
	return slots.all(func(item: String) -> bool: return item.is_empty())


func _put(slot: int, item: String, many: int) -> void:
	slots[slot] = item if many > 0 else ""
	counts[slot] = many if not item.is_empty() else 0


## Échange une case d'ici et une de l'inventaire, ou y verse ce qui s'empile. `into` :
## de l'inventaire vers le sac.
func trade(mine: int, slot: int, into: bool, many := Game.STACK) -> void:
	var here := slots[slot]
	var there := Game.slots[mine]
	if (here if not into else there).is_empty() or (not into and not Game.fits(here, mine)):
		return
	var a := count_in(slot)
	var b := Game.count_in(mine)
	if here.is_empty() or there.is_empty() or (here == there and Game.most(here) > 1):
		var item := there if into else here
		var some := mini(mini(many, b if into else a), Game.most(item) - (a if into else b))
		if some <= 0:
			return
		_put(slot, item, a + (some if into else -some))
		Game.fill(mine, item, b + (-some if into else some))
		_tell(item, some, into)
	elif Game.fits(here, mine):
		_put(slot, there, b)
		Game.fill(mine, here, a)
		_tell(there, b, true)
		_tell(here, a, false)
	Game.inventory_changed.emit()
	_save()


## Maj + clic : vers le sac de conversion, puis vers l'inventaire.
func quick(mine: int) -> void:
	for pass_empty: bool in [false, true]:
		for slot in SIZE:
			var same := slots[slot] == Game.slots[mine] and count_in(slot) < Game.most(slots[slot])
			if not Game.slots[mine].is_empty() and (slots[slot].is_empty() if pass_empty else same):
				trade(mine, slot, true)


func quick_out(slot: int) -> void:
	for pass_empty: bool in [false, true]:
		for mine: int in range(9) + range(9, Game.GEAR):
			var same := Game.slots[mine] == slots[slot] and Game.count_in(mine) < Game.most(slots[slot])
			if not slots[slot].is_empty() and (Game.slots[mine].is_empty() if pass_empty else same):
				trade(mine, slot, false)


func move(from: int, to: int) -> void:
	if from == to or slots[from].is_empty():
		return
	var item := slots[to]
	var many := count_in(to)
	_put(to, slots[from], count_in(from))
	_put(from, item, many)
	_save()


## L'hôte tient la liste des objets de la partie.
func _tell(item: String, many: int, into: bool) -> void:
	Net.request("stow" if into else "unstow", [Game.ITEMS.find(item), many])


# --- Sauvegarde -------------------------------------------------------------------

func _key() -> String:
	return Account.token.sha256_text().left(16) if not Account.token.is_empty() else "local"


## Un autre joueur se connecte sur cet appareil : on montre le sien.
func _follow() -> void:
	if _key() == _owner:
		return
	_owner = _key()
	_due = -1.0
	rev = 0
	slots.fill("")
	counts.fill(0)
	if _kept():
		var saved := ConfigFile.new()
		if saved.load(FILE) == OK:
			_read(saved.get_value(_owner, "objets", []), saved.get_value(_owner, "version", 0))
	_sync(false)


## Les tests n'écrivent pas dans le sac du joueur.
func _kept() -> bool:
	return not Game.fast and DisplayServer.get_name() != "headless"


func _list() -> Array:
	return range(SIZE).map(func(i: int) -> Variant: return null if slots[i].is_empty() else [slots[i], counts[i]])


func _read(list: Variant, number: Variant) -> void:
	if not list is Array or list.size() != SIZE or not (number is int or number is float) or int(number) <= rev:
		return
	rev = int(number)
	for i in SIZE:
		var one: Variant = list[i]
		var fine: bool = one is Array and one.size() == 2 and one[0] is String and one[0] in Game.ITEMS and (one[1] is int or one[1] is float)
		_put(i, one[0] if fine else "", clampi(int(one[1]), 1, Game.most(one[0])) if fine else 0)


func _save() -> void:
	rev = maxi(rev + 1, int(Time.get_unix_time_from_system()))
	_due = 1.0
	if _kept():
		var saved := ConfigFile.new()
		saved.load(FILE)
		saved.set_value(_owner, "objets", _list())
		saved.set_value(_owner, "version", rev)
		saved.save(FILE)


func _process(dt: float) -> void:
	if _due > 0.0:
		_due -= dt
		if _due <= 0.0:
			_sync(true)


## Envoie ce sac au serveur, ou prend le sien s'il est plus récent.
func _sync(send: bool) -> void:
	if Account.token.is_empty() or Net.relay_url.is_empty() or (Game.fast and not has_meta("online")):
		return
	var asked := _owner
	var question := {"op": "bag", "token": Account.token}
	if send or rev > 0:
		question.merge({"rev": rev, "items": _list()})
	var answer := await Account.ask(question)
	if asked == _owner and answer.has("ok") and answer.has("items"):
		_read(answer.items, answer.get("rev"))
	elif answer.get("error") == "offline" and send:
		_due = 20.0 # On réessaie plus tard.
