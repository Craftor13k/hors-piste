class_name Loot
extends Node3D
## Les objets d'une phase : posés, portés, encore enfermés ou déjà utilisés.
## L'hôte décide ; chacun garde la même liste, dans le même ordre.
## On ramasse en passant à côté, et on lâche tout là où on meurt.

const LYING := 0 ## Un nombre positif est le joueur qui porte l'objet.
const USED := -1
const HIDDEN := -2 ## Enfermé : il apparaîtra quand on ouvrira sa cachette.
const REACH := 1.25
const MAX_CONJURED := 40
const MAX_THINGS := 150 ## Avec les objets laissés par les véhicules détruits.

signal taken(index: int, peer: int)

var level: Level
var things: Array[Dictionary] = [] ## {item, holder, node, home}
var _asked: Dictionary[int, int] = {} ## Dernière demande, pour ne pas la répéter.
var _left: Dictionary[int, bool] = {} ## Jetés par moi : je dois m'en écarter avant de les reprendre en passant.
var _tick := 0


func add(item: String, home: Vector3, holder := LYING) -> int:
	var index := things.size()
	var it := Interactable.create(self, home, "Prendre : " + item, func() -> void: Net.request("take", [index]), 2.6, Vector3(0.95, 0.6, 0.8))
	model(item).node(it, Vector3(0, -0.08, 0))
	things.append({"item": item, "holder": holder, "node": it, "home": home})
	_refresh(index)
	return index


func _refresh(index: int) -> void:
	var it: Interactable = things[index].node
	it.enabled = things[index].holder == LYING
	it.visible = it.enabled


func snapshot() -> Array:
	return things.map(func(thing: Dictionary) -> Array: return [thing.item, thing.holder, thing.node.position])


## Met la liste d'accord avec celle de l'hôte, y compris ce que je porte.
func restore(list: Array) -> void:
	for i in list.size():
		if i >= things.size():
			add(list[i][0], list[i][2], HIDDEN)
		var before: int = things[i].holder
		if before == list[i][1] and before != LYING:
			continue
		if before == Net.me() and list[i][1] != before:
			Game.use_item(things[i].item)
		elif list[i][1] == Net.me() and before != Net.me():
			Game.add_item(things[i].item)
		things[i].holder = list[i][1]
		(things[i].node as Interactable).position = list[i][2]
		_refresh(i)


func carried(peer: int) -> Array[int]:
	var out: Array[int] = []
	for i in things.size():
		if things[i].holder == peer:
			out.append(i)
	return out


## Numéro d'un objet porté par ce joueur, -1 s'il ne l'a pas.
func held(peer: int, item: String) -> int:
	for i in carried(peer):
		if things[i].item == item:
			return i
	return -1


## Hôte : un objet enfermé apparaît.
func reveal(index: int) -> void:
	if things[index].holder == HIDDEN:
		Net.event("revealed", [index])


## Hôte : consomme un objet.
func spend(index: int) -> void:
	Net.event("spent", [index])


## Hôte : le joueur meurt, ses objets tombent autour de lui.
func drop(peer: int, at: Vector3) -> void:
	if not carried(peer).is_empty():
		Net.event("dropped", [peer, at])


## Hôte. Renvoie vrai si la demande concernait les objets.
func request(sender: int, what: String, args: Array) -> bool:
	match what:
		"take":
			var index: Variant = args[0] if args.size() == 1 else null
			if index is int and index >= 0 and index < things.size() and things[index].holder == LYING and not level.downed.has(sender):
				Net.event("taken", [index, sender])
		"throw":
			if args.size() != 2 or not args[0] is int or not args[1] is Vector3 or not args[1].is_finite() or args[0] < 0 or args[0] >= things.size():
				return true
			var body := level.body_of(sender)
			if things[args[0]].holder == sender and not level.downed.has(sender) and body and body.global_position.distance_to(args[1]) < 7.0:
				Net.event("thrown", [args[0], args[1], body.global_position + Vector3.UP * 1.1])
		"conjure":
			var kind: Variant = args[0] if args.size() == 1 else null
			if Net.is_creative(sender) and kind is int and kind >= 0 and kind < Game.ITEMS.size() and things.size() < MAX_CONJURED:
				Net.event("conjured", [kind, sender])
		_:
			return false
	return true


func event(what: String, args: Array) -> bool:
	match what:
		"taken":
			_taken(args[0], args[1])
		"conjured":
			_taken(add(Game.ITEMS[args[0]], Vector3.ZERO, HIDDEN), args[1])
		"spilled": # Un véhicule détruit laisse son objet.
			add(Game.ITEMS[args[0]], args[1])
			Sfx.play("pickup", -6.0, 0.8)
		"revealed":
			things[args[0]].holder = LYING
			_refresh(args[0])
			Sfx.play("pickup", -6.0, 0.8)
		"spent":
			if things[args[0]].holder == Net.me():
				Game.use_item(things[args[0]].item)
			things[args[0]].holder = USED
			_refresh(args[0])
		"thrown":
			var by: int = things[args[0]].holder
			_lay(args[0], args[1], by)
			if by == Net.me():
				_left[args[0]] = true
			Sfx.play("thump", -14.0, 1.5)
			# L'objet vole de la main au sol.
			var it: Interactable = things[args[0]].node
			it.position = args[2]
			create_tween().tween_property(it, "position", args[1], 0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		"dropped":
			var fallen := carried(args[0])
			for k in fallen.size():
				var turn := TAU * k / fallen.size() + 0.6
				var spread := 0.0 if fallen.size() == 1 else 0.45
				_lay(fallen[k], args[1] + Vector3(cos(turn) * spread, 0.16, sin(turn) * spread), args[0])
		"returned":
			for index in carried(args[0]):
				_lay(index, things[index].home, args[0])
		_:
			return false
	return true


func _lay(index: int, at: Vector3, from: int) -> void:
	if from == Net.me():
		Game.use_item(things[index].item)
	things[index].holder = LYING
	(things[index].node as Interactable).position = at
	_refresh(index)


func _taken(index: int, peer: int) -> void:
	_left.erase(index)
	things[index].holder = peer
	_refresh(index)
	taken.emit(index, peer)
	if peer != Net.me():
		Game.say("%s a pris : %s" % [Net.title(peer), things[index].item])
		return
	Game.add_item(things[index].item)
	Sfx.play("pickup")


## Passer à côté suffit, sauf à travers un mur.
func _physics_process(_dt: float) -> void:
	_tick += 1
	var player := level.player
	if _tick % 5 != 0 or player == null or player.mode not in [Player.Mode.WALK, Player.Mode.SKI] or not Game.has_room():
		return
	for i in things.size():
		var it: Interactable = things[i].node
		if not it.enabled or Time.get_ticks_msec() - _asked.get(i, -9999) < 700:
			continue
		var to := it.global_position - player.global_position
		if absf(to.y) > 1.6 or Vector2(to.x, to.z).length() > REACH:
			if to.length() > REACH + 0.35:
				_left.erase(i)
			continue
		if _left.has(i):
			continue
		var ray := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * 1.0, it.global_position + Vector3.UP * 0.1, 1)
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			_asked[i] = Time.get_ticks_msec()
			it.use()


static func model(item: String) -> LowPoly:
	var lp := LowPoly.new()
	match item:
		"Pied-de-biche":
			lp.box(Vector3(0.7, 0.05, 0.05), Vector3.ZERO, Color("d2452f"))
			lp.box(Vector3(0.05, 0.05, 0.18), Vector3(0.35, 0, 0.08), Color("d2452f"))
			lp.box(Vector3(0.1, 0.03, 0.12), Vector3(-0.38, 0, 0), Color("9aa2ad"))
		"Fusible":
			lp.cyl(0.07, 0.07, 0.28, Vector3.ZERO, Color("dfe8ea"), 8, Vector3(0, 0, PI / 2))
			for x: float in [-0.14, 0.14]:
				lp.cyl(0.08, 0.08, 0.07, Vector3(x, 0, 0), Color("e0ad45"), 8, Vector3(0, 0, PI / 2))
		Game.CAPE:
			lp.box(Vector3(0.42, 0.05, 0.34), Vector3.ZERO, Color("7f6fe0"))
			lp.box(Vector3(0.36, 0.05, 0.28), Vector3(0.02, 0.05, 0), Color("9a8cf0"))
			lp.box(Vector3(0.1, 0.04, 0.1), Vector3(0.05, 0.09, 0), Color("e3e0ff"))
		Game.PORTALS:
			lp.cyl(0.07, 0.1, 0.36, Vector3.ZERO, Color("eef2f6"), 9, Vector3(0, 0, PI / 2))
			lp.cyl(0.05, 0.05, 0.2, Vector3(-0.22, 0, 0), Color("2a313c"), 9, Vector3(0, 0, PI / 2))
			lp.box(Vector3(0.05, 0.16, 0.06), Vector3(0.1, -0.1, 0), Color("2a313c"))
			for side: float in [-1.0, 1.0]:
				lp.box(Vector3(0.12, 0.03, 0.03), Vector3(-0.27, 0.08 * side, 0.03), Color("39424e"), Vector3(0, 0, 0.3 * side))
				lp.ball(0.035, Vector3(-0.02, 0.09, 0.04 * side), Portals.COLORS[0 if side < 0.0 else 1])
		"Casque":
			lp.ball(0.19, Vector3(0, 0.02, 0), Color("8fa3bd"), Vector3(1.0, 0.85, 1.05))
			lp.box(Vector3(0.04, 0.07, 0.36), Vector3(0, 0.17, 0), Color("e0ad45"))
		"Plastron":
			lp.cyl(0.2, 0.23, 0.34, Vector3(0, 0.08, 0), Color("8fa3bd"), 8)
			lp.box(Vector3(0.05, 0.3, 0.03), Vector3(0, 0.08, -0.22), Color("e0ad45"))
		"Pantalon":
			lp.box(Vector3(0.32, 0.1, 0.2), Vector3(0, 0.2, 0), Color("e0ad45"))
			for side: float in [-0.09, 0.09]:
				lp.cyl(0.09, 0.075, 0.32, Vector3(side, 0.02, 0), Color("8fa3bd"), 7)
		"Bottes":
			for side: float in [-0.11, 0.11]:
				lp.box(Vector3(0.14, 0.2, 0.15), Vector3(side, 0.05, 0.04), Color("8fa3bd"))
				lp.box(Vector3(0.14, 0.08, 0.26), Vector3(side, -0.04, -0.02), Color("76899f"))
		_ when Vehicle.KINDS.has(item):
			lp = Vehicle.toy(item)
		_:
			var metal := key_color(item)
			lp.box(Vector3(0.3, 0.05, 0.05), Vector3.ZERO, metal)
			lp.box(Vector3(0.05, 0.04, 0.12), Vector3(0.11, 0, 0.06), metal)
			lp.cyl(0.1, 0.1, 0.05, Vector3(-0.18, 0, 0), metal, 7)
	return lp


## Chaque clé a sa couleur, la même que sa serrure.
static func key_color(item: String) -> Color:
	return {"Clé du grenier": Color("c46a3a"), "Clé du coffre": Color("6fb7d8")}.get(item, Color("e3bf4d"))
