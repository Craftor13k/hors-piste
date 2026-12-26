class_name Loot
extends Node3D
## Les objets d'une phase : posés, portés, encore enfermés ou déjà utilisés.
## L'hôte décide ; chacun garde la même liste, dans le même ordre.
## On ramasse en passant à côté, et on lâche tout là où on meurt.

const LYING := 0 ## Un nombre positif est le joueur qui porte l'objet.
const USED := -1
const HIDDEN := -2 ## Enfermé : il apparaîtra quand on ouvrira sa cachette.
const REACH := 1.25
const MAX_CONJURED := 400
const MAX_THINGS := 500 ## Avec les objets laissés par les véhicules détruits.

const GUNS: Array[String] = [Game.PORTALS, Game.GRAVITY, Game.SNIPER] ## Leur canon va vers -X.
## Le bout du canon, dans le repère de l'objet.
const TIPS := {Game.PORTALS: Vector3(-0.33, 0, 0), Game.GRAVITY: Vector3(-0.42, 0, 0), Game.SNIPER: Vector3(-0.8, 0.03, 0)}

signal taken(index: int, peer: int)

var level: Level
var things: Array[Dictionary] = [] ## {item, holder, node, home}
var _asked: Dictionary[int, int] = {} ## Dernière demande, pour ne pas la répéter.
var _left: Dictionary[int, bool] = {} ## Jetés par moi : je dois m'en écarter avant de les reprendre en passant.
var _falling: Dictionary[int, Vector3] = {} ## Lâchés par un gravity gun : leur vitesse.
var _tick := 0


func add(item: String, home: Vector3, holder := LYING) -> int:
	var index := things.size()
	var it := Interactable.create(self, home, "", func() -> void: Net.request("take", [index]), 2.6, Vector3(0.95, 0.6, 0.8))
	things.append({"item": item, "holder": holder, "node": it, "home": home})
	_dress(index)
	_refresh(index)
	return index


## Donne à l'objet posé sa forme et son nom.
func _dress(index: int) -> void:
	var item: String = things[index].item
	var it: Interactable = things[index].node
	if things[index].has("shape"):
		things[index].shape.queue_free()
	var shape := prop(item)
	shape.position.y = -0.08
	if item == Game.SNIPER: # Couché sur le flanc, il attire l'œil de loin.
		shape.transform = Transform3D(Basis.from_euler(Vector3(1.3, 0.4, 0)), Vector3(0.12, -0.1, 0))
		shape.add_child(Gleam.create(Rifle.shape("Coque")))
	if shape is Orb:
		shape.position.y = -0.055
	it.prompt = "Prendre : " + item
	it.add_child(shape)
	things[index].shape = shape


## Cet objet en devient un autre, sans changer de main : un bocal se remplit.
func change(index: int, item: String) -> void:
	if things[index].holder == Net.me():
		Game.turn_into(things[index].item, item)
	things[index].item = item
	_dress(index)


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
		elif things[i].item != list[i][0]:
			change(i, list[i][0])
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


## Emporté par un gravity gun, il ne se ramasse plus en passant.
func tow(index: int, goal: Vector3, dt: float) -> Vector3:
	if things[index].holder != LYING:
		return Vector3.INF
	var it: Interactable = things[index].node
	_falling.erase(index)
	things[index].towed = Time.get_ticks_msec()
	it.position = it.position.lerp(goal, minf(1.0, 14.0 * dt))
	it.rotation.y += 1.4 * dt
	return it.position


func toss(index: int, at: Vector3, push: Vector3, by: int) -> void:
	if things[index].holder != LYING:
		return
	things[index].node.position = at
	_falling[index] = push
	if by == Net.me():
		_left[index] = true


## Chute et rebonds, les mêmes chez tous les joueurs : même départ, même élan.
func _fall(dt: float) -> void:
	for i: int in _falling.keys():
		var it: Interactable = things[i].node
		if things[i].holder != LYING:
			_falling.erase(i)
			things[i].erase("hurled")
			continue
		if things[i].has("hurled") and things[i].item == Game.EMPTY_ORB and Net.is_host():
			var pet := level.pets.near(it.global_position)
			if pet >= 0:
				Net.event("orb_in", [i, pet])
				continue
		_falling[i] += Vector3.DOWN * 16.0 * dt
		var step := _falling[i] * dt
		var ray := PhysicsRayQueryParameters3D.create(it.position, it.position + step + Vector3.DOWN * 0.16, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			it.position += step
			if it.position.y < -500.0:
				it.position = things[i].home # Tombé hors du décor.
				_falling.erase(i)
				things[i].erase("hurled")
		elif hit.normal.y > 0.5:
			it.position = hit.position + Vector3.UP * 0.16
			_falling.erase(i)
			_landed(i)
		else:
			_falling[i] = _falling[i].bounce(hit.normal) * 0.3


## Une orbe lancée vient de toucher le sol : la créature en sort là.
func _landed(index: int) -> void:
	if not things[index].has("hurled"):
		return
	var by: int = things[index].hurled
	things[index].erase("hurled")
	if things[index].item == Game.ORB and Net.is_host() and level.pets.list.size() < Pets.MOST:
		Net.event("orb_out", [index, level.pets.next_id(), by, things[index].node.position - Vector3.UP * 0.14])


func _open_orb(index: int) -> void:
	if things[index].shape is Orb:
		(things[index].shape as Orb).open()


## Les bocaux et les orbes portés, que chacun garde dans la phase suivante : [objet,
## joueur]. Une créature dehors rentre dans l'orbe vide de son ami, s'il en a une.
func jars() -> Array:
	var all := things.filter(func(thing: Dictionary) -> bool: return thing.holder > 0 and thing.item in Game.KEPT).map(func(thing: Dictionary) -> Array: return [thing.item, thing.holder])
	for id in (level.pets.list if level else {}):
		var peer: int = level.pets.list[id].owner_peer
		if level.body_of(peer) == null:
			continue
		var empty := all.find([Game.EMPTY_ORB, peer])
		if empty >= 0:
			all[empty][0] = Game.ORB
		else:
			all.append([Game.ORB, peer])
	return all


## Fait disparaître tous les exemplaires posés d'un objet.
func clear_away(item: String) -> void:
	for i in things.size():
		if things[i].item == item and things[i].holder == LYING:
			things[i].holder = USED
			_refresh(i)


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
			if index is int and index >= 0 and index < things.size() and things[index].holder == LYING and not things[index].has("hurled") and not level.downed.has(sender) and not Net.is_vanished(sender):
				Net.event("taken", [index, sender])
		"throw":
			if args.size() != 2 or not args[0] is int or not args[1] is Vector3 or not args[1].is_finite() or args[0] < 0 or args[0] >= things.size():
				return true
			var body := level.body_of(sender)
			if things[args[0]].holder == sender and not level.downed.has(sender) and body and body.global_position.distance_to(args[1]) < 7.0:
				Net.event("thrown", [args[0], args[1], body.global_position + Vector3.UP * 1.1])
		"hurl": # Lancer une orbe : [numéro, départ, élan].
			if args.size() != 3 or not args[0] is int or not Vehicles._fine(args[1]) or not Vehicles._fine(args[2]) or args[0] < 0 or args[0] >= things.size():
				return true
			var hand := level.body_of(sender)
			if things[args[0]].holder == sender and things[args[0]].item in [Game.ORB, Game.EMPTY_ORB] and not level.downed.has(sender) and hand and hand.global_position.distance_to(args[1]) < 4.0:
				Net.event("hurled", [args[0], args[1], (args[2] as Vector3).limit_length(Orb.HURL * 1.4)])
		"skis": # Au départ, chacun reçoit les siens.
			if (level.snowy or level.ski_shop) and held(sender, Game.SKIS) < 0 and things.size() < MAX_THINGS:
				Net.event("shod", [sender])
		"lose", "gain": # /invsee : voir Peek.
			var kind: Variant = args[0 if what == "gain" else 1] if args.size() == 2 else null
			var slot: Variant = args[1 if what == "gain" else 0] if args.size() == 2 else null
			if not (Net.may_edit(sender) or (what == "lose" and Net.is_creative(sender))) or not kind is int or not slot is int or kind < 0 or kind >= Game.ITEMS.size():
				return true
			if what == "gain" and things.size() < MAX_THINGS:
				Net.event("gained", [kind, sender, slot])
			elif what == "lose" and held(sender, Game.ITEMS[kind]) >= 0:
				Net.event("lost", [held(sender, Game.ITEMS[kind]), sender, slot])
		"conjure":
			var kind: Variant = args[0] if args.size() == 1 else null
			if Net.is_creative(sender) and kind is int and kind >= 0 and kind < Game.ITEMS.size() and things.size() < MAX_CONJURED:
				Net.event("conjured", [kind, sender])
		"stow", "unstow": # Le sac de conversion : [objet, combien]. Voir Pouch.
			if args.size() != 2 or not args[0] is int or not args[1] is int or args[0] < 0 or args[0] >= Game.ITEMS.size() or args[1] < 1 or args[1] > Game.STACK:
				return true
			if what == "unstow" and things.size() < MAX_THINGS:
				Net.event("unstowed", [args[0], sender, args[1]])
			elif what == "stow":
				Net.event("stowed", [args[0], sender, args[1]])
		_:
			return false
	return true


func event(what: String, args: Array) -> bool:
	match what:
		"taken":
			_taken(args[0], args[1])
		"conjured":
			# Celui qui l'a demandé l'a déjà au bout de la souris.
			add(Game.ITEMS[args[0]], Vector3.ZERO, args[1])
		"unstowed": # Déjà rangé chez celui qui l'a sorti de son sac de conversion.
			for i: int in args[2]:
				add(Game.ITEMS[args[0]], Vector3.ZERO, args[1])
		"stowed":
			for i: int in args[2]:
				var index := held(args[1], Game.ITEMS[args[0]])
				if index >= 0:
					things[index].holder = USED
					_refresh(index)
		"gained":
			add(Game.ITEMS[args[0]], Vector3.ZERO, args[1])
			if args[1] == Net.me():
				Game.put_item(Game.ITEMS[args[0]], args[2])
		"lost":
			var item: String = things[args[0]].item
			things[args[0]].holder = USED
			_refresh(args[0])
			if args[1] == Net.me():
				Game.use_item(item, args[2])
				Net.peek.lost(item)
		"shod":
			if args[0] == Net.me():
				Game.wear_skis() # Déjà fait, sauf si l'hôte les rend après une chute.
			add(Game.SKIS, Vector3.ZERO, args[0])
		"hurled":
			var thrower: int = things[args[0]].holder
			_lay(args[0], args[1], thrower)
			toss(args[0], args[1], args[2], thrower)
			things[args[0]].hurled = thrower
		"orb_out":
			change(args[0], Game.EMPTY_ORB)
			_open_orb(args[0])
			level.pets.release(args[1], args[2], args[3])
		"orb_in":
			things[args[0]].erase("hurled")
			_falling[args[0]] = Vector3.UP * 2.0
			change(args[0], Game.ORB)
			_open_orb(args[0])
			level.pets.take(args[1], things[args[0]].node.global_position)
			if _left.has(args[0]):
				Game.say("Tisonnet est dans l'orbe !")
		"packed": # Un bocal nous suit d'une phase à l'autre.
			if args[1] == Net.me():
				Game.add_item(args[0])
			add(args[0], Vector3.ZERO, args[1])
		"spilled": # Un véhicule détruit laisse son objet.
			add(Game.ITEMS[args[0]], args[1])
		"revealed":
			things[args[0]].holder = LYING
			_refresh(args[0])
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
		if not Net.is_vanished(peer):
			Game.say("%s a pris : %s" % [Net.title(peer), things[index].item])
		return
	Game.add_item(things[index].item)


## Passer à côté suffit, sauf à travers un mur.
func _physics_process(dt: float) -> void:
	_tick += 1
	_fall(dt)
	var player := level.player
	if _tick % 5 != 0 or player == null or player.mode not in [Player.Mode.WALK, Player.Mode.SKI] or Net.is_vanished(Net.me()):
		return
	for i in things.size():
		var it: Interactable = things[i].node
		if not it.enabled or not Game.has_room(things[i].item) or Time.get_ticks_msec() - _asked.get(i, -9999) < 700:
			continue
		if _falling.has(i) or Time.get_ticks_msec() - things[i].get("towed", -9999) < 300:
			continue
		var to := it.global_position - player.global_position
		if absf(to.y) > 1.6 or Vector2(to.x, to.z).length() > REACH:
			if to.length() > REACH + 0.35:
				_left.erase(i)
			continue
		if _left.has(i):
			continue
		# Un bocal par personne en passant ; pour les suivants, il faut le vouloir.
		if things[i].item == Game.JAR and (Game.items.has(Game.JAR) or Game.items.has(Game.LIT_JAR)):
			continue
		var ray := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * 1.0, it.global_position + Vector3.UP * 0.1, 1)
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			_asked[i] = Time.get_ticks_msec()
			it.use()


## L'objet complet : sa forme, et ce qui luit en lui.
static func prop(item: String) -> Node3D:
	if item == Game.SNIPER:
		return Rifle.new()
	if item in [Game.ORB, Game.EMPTY_ORB]:
		return Orb.create(item == Game.ORB)
	if item in [Game.JAR, Game.LIT_JAR]:
		return Jar.create(item == Game.LIT_JAR)
	var node := Node3D.new()
	model(item).node(node)
	var glow := LowPoly.new()
	match item:
		Game.GRAVITY:
			glow.ball(0.058, Vector3(-0.3, 0, 0), GravityGun.COLORS[0])
			glow.ball(0.035, Vector3(-0.33, 0, 0), GravityGun.PALE[0])
			for side: float in [-1.0, 1.0]:
				glow.box(Vector3(0.18, 0.014, 0.012), Vector3(0.09, 0.075, 0.064 * side), GravityGun.COLORS[0])
			glow.cyl(0.102, 0.102, 0.012, Vector3(-0.115, 0, 0), GravityGun.COLORS[0], 12, Vector3(0, 0, PI / 2))
	if not glow.verts.is_empty():
		glow.node(node, Vector3.ZERO, "glow")
	return node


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
		Game.GRAVITY:
			var steel := Color("39424e")
			var pale := Color("cfd8e4")
			var dark := Color("20242c")
			lp.cyl(0.07, 0.092, 0.34, Vector3(0.03, 0, 0), steel, 12, Vector3(0, 0, PI / 2))
			lp.cyl(0.098, 0.098, 0.04, Vector3(-0.15, 0, 0), pale, 12, Vector3(0, 0, PI / 2))
			lp.cyl(0.072, 0.055, 0.035, Vector3(0.215, 0, 0), pale, 12, Vector3(0, 0, PI / 2))
			lp.cyl(0.05, 0.03, 0.05, Vector3(0.255, 0, 0), dark, 12, Vector3(0, 0, PI / 2))
			lp.box(Vector3(0.24, 0.07, 0.12), Vector3(0.09, 0.075, 0), pale)
			lp.box(Vector3(0.05, 0.17, 0.055), Vector3(0.14, -0.13, 0), dark, Vector3(0, 0, 0.28))
			lp.box(Vector3(0.05, 0.1, 0.05), Vector3(-0.07, -0.12, 0), dark)
			for i in 3: # Trois griffes autour du cœur lumineux.
				var out := Vector3(0, sin(TAU * i / 3.0 + PI / 2), cos(TAU * i / 3.0 + PI / 2))
				lp.rod(Vector3(-0.15, 0, 0) + out * 0.085, Vector3(-0.29, 0, 0) + out * 0.14, 0.036, pale)
				lp.rod(Vector3(-0.28, 0, 0) + out * 0.14, Vector3(-0.42, 0, 0) + out * 0.075, 0.028, steel)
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
		Game.SKIS:
			for side: float in [-1.0, 1.0]:
				lp.at(Vector3(0, 0.02 + 0.015 * side, 0.07 * side), 0.11 * side)
				lp.box(Vector3(1.3, 0.03, 0.09), Vector3(0.05, 0, 0), Color("1fc7b6"))
				lp.box(Vector3(1.2, 0.034, 0.025), Vector3(0.05, 0, 0), Color("0e6e7a"))
				lp.box(Vector3(0.2, 0.03, 0.09), Vector3(-0.68, 0.045, 0), Color("ff7a1a"), Vector3(0, 0, -0.45))
				lp.box(Vector3(0.26, 0.06, 0.08), Vector3(0.12, 0.04, 0), Color("20242c"))
				lp.box(Vector3(0.05, 0.09, 0.09), Vector3(0.0, 0.05, 0), Color("ff7a1a"))
			lp.at(Vector3.ZERO)
		_ when Things.has(item):
			Things.build(item, lp)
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
	return {"Clé du grenier": Color("c46a3a"), "Clé du coffre": Color("6fb7d8"), "Clé principale": Color("d8453a"), "Clé de voiture": Color("aab3bd"), "Clé de la grille": Color("5f7fd8"), "Clé du toit": Color("58a65c"), "Clé des cellules": Color("e08a3c"), "Clé du directeur": Color("b06ad0")}.get(item, Color("e3bf4d"))
