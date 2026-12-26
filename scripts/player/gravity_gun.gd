class_name GravityGun
extends Node3D
## Gravity gun du mode créatif : un rayon prend ce qu'il touche et l'emmène où
## l'on vise. Clic droit maintenu : rayon bleu. Clic gauche : rayon orange, qui
## tient tout seul jusqu'au clic suivant. La molette éloigne ou rapproche.
##
## Celui qui tient envoie la destination ; chacun y amène son exemplaire de la
## prise. Un joueur, ou un véhicule conduit, se déplace chez celui qui le dirige.

enum { NOTHING, THING, VEHICLE, PLAYER, CORPSE, NPC, SANTA }

const COLORS: Array[Color] = [Color("2f8bff"), Color("ff8a1e")] ## Maintenu, puis à bascule.
const PALE: Array[Color] = [Color("86d2ff"), Color("ffe14a")] ## Le rayon enroulé autour.
const REACH := 45.0
const NEAR := 1.7 ## Distance la plus courte entre les yeux et la prise.
const NOTCH := 0.4 ## Mètres par cran de molette, au moins.
const SEND_EVERY := 5 ## Images physiques entre deux messages.
const SILENCE := 900 ## Millisecondes sans nouvelles avant de croire la prise lâchée.
const FLING := 18.0 ## Élan le plus fort, en m/s.

var level: Level
## Joueur -> {kind, key, goal, color, heard, beam}. La mienne a aussi far, slip et push.
var holds: Dictionary[int, Dictionary] = {}
var _tick := 0


func _ready() -> void:
	Net.peer_left.connect(func(peer: int) -> void: _end(peer))


func on() -> bool:
	return holds.has(Net.me())


## Allume mon rayon, ou change sa couleur sans lâcher la prise.
func start(color: int) -> void:
	if not Net.is_creative(Net.me()):
		Game.say("Le gravity gun ne marche qu'en mode créatif.")
		return
	if on():
		holds[Net.me()].color = color
		return
	_begin(Net.me(), color)
	holds[Net.me()].merge({"far": 6.0, "slip": Vector3.ZERO, "push": Vector3.ZERO})


## Clic gauche : allume le rayon orange, ou l'éteint.
func toggle() -> void:
	if on() and holds[Net.me()].color == 1:
		stop()
	else:
		start(1)


func stop() -> void:
	if not on():
		return
	var mine := holds[Net.me()]
	var at: Vector3 = mine.get("end", mine.goal)
	Net.share("release", [mine.kind, mine.key, at, (mine.push as Vector3).limit_length(FLING)], true)


## La molette éloigne ou rapproche la prise. Faux si le rayon est éteint : allumé,
## même dans le vide, un cran de trop rangerait l'arme.
func wheel(up: bool) -> bool:
	if not on():
		return false
	var mine := holds[Net.me()]
	if mine.kind != NOTHING:
		var notch := maxf(NOTCH, mine.far * 0.12)
		mine.far = clampf(mine.far + (notch if up else -notch), NEAR, REACH)
	return true


func _begin(peer: int, color: int) -> void:
	var beam := Beam.new()
	add_child(beam)
	beam.visible = false # Il s'allume à sa place, à l'image suivante.
	holds[peer] = {"kind": NOTHING, "key": 0, "goal": Vector3.ZERO, "color": color, "heard": Time.get_ticks_msec(), "beam": beam}


func _end(peer: int) -> void:
	if holds.has(peer):
		_ring(holds[peer], null)
		holds[peer].beam.queue_free()
		holds.erase(peer)


## Messages des joueurs : où ils emmènent leur prise, et quand ils la lâchent.
func hear(sender: int, what: String, args: Array) -> void:
	if what == "release":
		_end(sender)
		if args.size() == 4 and _known(args[0], args[1]) and _near(sender, args[2]) and Vehicles._fine(args[3]) and Net.is_creative(sender):
			_toss(args[0], args[1], args[2], (args[3] as Vector3).limit_length(FLING), sender)
		return
	if args.size() != 4 or not args[0] is int or not _near(sender, args[3]) or not Net.is_creative(sender):
		return
	if args[1] is int and args[1] == NOTHING or _known(args[1], args[2]):
		if not holds.has(sender):
			_begin(sender, 0)
		holds[sender].merge({"color": clampi(args[0], 0, 1), "kind": args[1], "key": args[2], "goal": args[3], "heard": Time.get_ticks_msec()}, true)


func _near(sender: int, at: Variant) -> bool:
	var body := level.body_of(sender)
	return body != null and Vehicles._fine(at) and body.global_position.distance_to(at) < REACH + 15.0


## Une prise qui existe ici, décrite comme il faut.
func _known(kind: Variant, key: Variant) -> bool:
	if not kind is int:
		return false
	match kind:
		THING:
			return key is int and key >= 0 and key < level.loot.things.size()
		VEHICLE:
			return key is int and level.vehicles.all.has(key)
		PLAYER:
			return key is int and level.body_of(key) != null and not Net.is_vanished(key)
		CORPSE:
			return key is String and level.corpses.has(key)
		NPC:
			return key is Vector2i
		SANTA:
			return key is int
	return false


func _physics_process(dt: float) -> void:
	_tick += 1
	if on():
		_steer(dt)
	for peer: int in holds.keys():
		var hold := holds[peer]
		if peer != Net.me() and Time.get_ticks_msec() - hold.heard > SILENCE:
			_end(peer)
			continue
		var end := _tow(hold, dt) if hold.kind != NOTHING else Vector3.INF
		if end == Vector3.INF:
			hold.kind = NOTHING # Prise par quelqu'un d'autre, ou disparue.
			hold.erase("end")
		else:
			hold.end = end


## Dessiné à chaque image, après les joueurs.
func _process(_dt: float) -> void:
	for peer in holds:
		var hold := holds[peer]
		var beam: Beam = hold.beam
		var body := level.body_of(peer)
		# Un admin caché ne doit pas être trahi par son rayon.
		beam.visible = body != null and (peer == Net.me() or body.visible)
		_ring(hold, _node_of(hold) if beam.visible else null)
		if beam.visible:
			var from: Vector3 = body.call("muzzle")
			var to: Vector3 = hold.get("end", hold.goal)
			beam.paint(hold.color)
			beam.stretch(from, body.call("ahead"), to.move_toward(from, minf(_thickness(hold), from.distance_to(to) * 0.5)))
			beam.grip(hold.kind != NOTHING)


## Entoure la prise d'un trait épais, de la couleur du rayon ; null l'enlève.
func _ring(hold: Dictionary, what: Node3D) -> void:
	var aura: Aura = hold.get("aura")
	if aura and (what == null or not is_instance_valid(aura.target) or aura.target != what):
		aura.drop()
		hold.erase("aura")
		aura = null
	if what and aura == null:
		aura = Aura.around(what, COLORS[hold.color])
		hold.aura = aura
	if aura:
		aura.paint(COLORS[hold.color])


## Ce qu'on voit de la prise.
func _node_of(hold: Dictionary) -> Node3D:
	match hold.kind:
		NOTHING:
			return null
		THING:
			return level.loot.things[hold.key].node
		VEHICLE:
			return level.vehicles.all.get(hold.key)
		PLAYER:
			var body := level.body_of(hold.key)
			return body.call("shape") if body else null
		CORPSE:
			var corpse: Corpse = level.corpses.get(hold.key)
			return corpse.figure if corpse else null
	return level.held(hold.kind, hold.key)


## Le rayon s'arrête sur la prise, pas en son centre où on ne le verrait plus.
func _thickness(hold: Dictionary) -> float:
	match hold.kind:
		NOTHING:
			return 0.0
		VEHICLE:
			var v: Vehicle = level.vehicles.all.get(hold.key)
			return v.spec.size.x * 0.55 if v else 0.0
		SANTA:
			return 0.5
	return 0.26


## Ma prise : je la cherche au bout du rayon, puis je l'emmène où je vise.
func _steer(dt: float) -> void:
	var mine := holds[Net.me()]
	var line := level.player.sight_line()
	var from: Vector3 = line[0]
	var ahead: Vector3 = line[1]
	if mine.kind == NOTHING:
		var found := seek(from, ahead, REACH, 0.12, 0.012, true)
		if found.is_empty():
			var hit := _ray(from, from + ahead * 14.0)
			mine.goal = from + ahead * 14.0 if hit.is_empty() else hit.position
		else:
			mine.kind = found[0]
			mine.key = found[1]
			mine.far = clampf((found[2] - from).dot(ahead), NEAR, REACH)
			mine.slip = found[2] - from - ahead * mine.far
			mine.goal = found[2]
			mine.push = Vector3.ZERO
			Game.rumble(0.3, 0.1)
	else:
		# Pris par le bord, l'objet vient doucement au centre du viseur.
		mine.slip = (mine.slip as Vector3).lerp(Vector3.ZERO, minf(1.0, 5.0 * dt))
		var goal: Vector3 = from + ahead * mine.far + mine.slip
		if mine.kind not in [VEHICLE, PLAYER]: # Eux se cognent aux murs tout seuls.
			var hit := _ray(from, goal + ahead * 0.3)
			if not hit.is_empty():
				goal = hit.position - ahead * 0.3 + hit.normal * 0.25
		mine.push = (mine.push as Vector3).lerp((goal - mine.goal) / dt, minf(1.0, 10.0 * dt))
		mine.goal = goal
	if _tick % (SEND_EVERY if mine.kind != NOTHING else SEND_EVERY * 2) == 0:
		Net.share("hold", [mine.color, mine.kind, mine.key, mine.goal])


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


## La première chose devant soi : [sorte, clé, centre, point touché], [] s'il n'y a
## rien. margin élargit les cibles, spread davantage avec la distance ; free ignore
## ce qu'un rayon tient déjà. Sert aussi aux balles (Shots).
func seek(from: Vector3, ahead: Vector3, reach: float, margin: float, spread: float, free := false) -> Array:
	var wall := _ray(from, from + ahead * reach)
	var limit := reach if wall.is_empty() else from.distance_to(wall.position)
	var best := []
	var nearest := INF
	for one: Array in _around(free) + level.grabbable(free):
		var xf: Transform3D = one[2]
		var box: AABB = one[3]
		var center := xf * box.get_center()
		# Un petit objet lointain s'attrape sans viser au pixel près.
		var grown := box.grow(margin + spread * from.distance_to(center))
		var inside := xf.affine_inverse()
		var hit: Variant = grown.intersects_ray(inside * from, inside.basis * ahead)
		if hit == null:
			continue
		var far := from.distance_to(xf * (hit as Vector3))
		# Posé contre le sol ou un mur, il dépasse à peine : on tolère son épaisseur.
		if far > limit + 0.3 or far >= nearest or (free and _taken(one[0], one[1])):
			continue
		nearest = far
		best = [one[0], one[1], center, from + ahead * far]
	return best


func _taken(kind: int, key: Variant) -> bool:
	return holds.values().any(func(hold: Dictionary) -> bool: return hold.kind == kind and hold.key == key)


## Un corps mou se prend par n'importe quel membre.
static func limbs(kind: int, key: Variant, figure: Figure) -> Array:
	return figure.bodies().map(func(part: RigidBody3D) -> Array: return [kind, key, Transform3D(Basis.IDENTITY, part.global_position), AABB(Vector3.ONE * -0.3, Vector3.ONE * 0.6)])


## Ce qui se prend dans toutes les phases : [sorte, clé, repère, boîte]. limp :
## aussi les joueurs renversés, et les corps par leurs membres.
func _around(limp := false) -> Array:
	var list := []
	for i in level.loot.things.size():
		if level.loot.things[i].holder == Loot.LYING:
			list.append([THING, i, level.loot.things[i].node.global_transform, AABB(Vector3(-0.35, -0.2, -0.35), Vector3(0.7, 0.4, 0.7))])
	for v: Vehicle in level.vehicles.all.values():
		if not (level.player.vehicle == v):
			list.append([VEHICLE, v.id, v.global_transform, v.bounds()])
	for node in get_tree().get_nodes_in_group("avatars"):
		var other := node as Avatar
		if other.can_fall():
			list.append([PLAYER, other.peer, other.global_transform, AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 1.8, 0.8))])
		elif limp and other.limp():
			list.append_array(limbs(PLAYER, other.peer, other.limp()))
	for id in level.corpses:
		var torso := level.corpses[id].torso()
		if torso:
			list.append([CORPSE, id, Transform3D(Basis.IDENTITY, torso.global_position), AABB(Vector3.ONE * -0.55, Vector3.ONE * 1.1)])
			if limp:
				list.append_array(limbs(CORPSE, id, level.corpses[id].figure))
	return list


## Rapproche une prise de sa destination. Renvoie son centre, INF si elle n'est plus là.
func _tow(hold: Dictionary, dt: float) -> Vector3:
	var goal: Vector3 = hold.goal
	match hold.kind:
		THING:
			return level.loot.tow(hold.key, goal, dt)
		VEHICLE:
			return level.vehicles.all[hold.key].tow(goal, dt) if level.vehicles.all.has(hold.key) else Vector3.INF
		PLAYER:
			var body := level.body_of(hold.key)
			if body == null or body.mode not in [Player.Mode.WALK, Player.Mode.SKI, Player.Mode.DOWN, Player.Mode.SIT]:
				return Vector3.INF
			var figure: Figure = body.call("limp")
			if figure:
				figure.haul(goal, FLING)
				return figure.body().global_position
			if body is Player and body.mode == Player.Mode.DOWN:
				return Vector3.INF # Il se relève.
			if body is Player:
				(body as Player).tow(goal - Vector3.UP * 0.9)
			return body.global_position + Vector3.UP * 0.9
		CORPSE:
			var corpse: Corpse = level.corpses.get(hold.key)
			if corpse == null or corpse.torso() == null:
				return Vector3.INF
			corpse.pull(goal, FLING)
			return corpse.torso().global_position
	return level.tow(hold.kind, hold.key, goal, dt)


## Lâchée : elle garde son élan et retombe.
func _toss(kind: int, key: Variant, at: Vector3, push: Vector3, by: int) -> void:
	match kind:
		THING:
			level.loot.toss(key, at, push, by)
		VEHICLE:
			level.vehicles.all[key].toss(at, push)
		PLAYER:
			var body := level.body_of(key)
			var figure: Figure = body.call("limp")
			if figure:
				figure.fling(push)
			elif body is Player:
				(body as Player).toss(push)
			elif push.length() > Player.HURLED and (body as Avatar).can_fall():
				(body as Avatar).knock(push)
		CORPSE:
			pass # Un corps tombe tout seul.
		_:
			level.toss(kind, key, at, push)
