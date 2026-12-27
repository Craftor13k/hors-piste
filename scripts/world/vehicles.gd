class_name Vehicles
extends Node3D
## Les véhicules posés dans une phase. L'hôte décide qui pose, monte, descend
## et range ; le conducteur envoie la position avec la sienne (Player).

const MAX := 24
const REACH := 9.0
const SHELL_SPEED := 90.0
const RELOAD := 1100 ## Millisecondes entre deux obus.
const HARSH := 5.0 ## m/s : plus vite, il renverse ; moins vite, il pousse.
const BLAST := 4.0 ## Rayon de l'explosion.

var level: Level
var all: Dictionary[int, Vehicle] = {}
var _next := 1
var _tick := 0
var _struck: Dictionary[int, int] = {} ## Dernier coup de chaque joueur.
var _fired: Dictionary[int, int] = {} ## Dernier obus de chaque tank.
var bursts: Dictionary[int, Array] = {} ## Dernière explosion de chaque tireur : [endroit, moment].
var _absent: Dictionary[int, int] = {} ## Passagers debout chez eux : on finit par les faire descendre.


func _ready() -> void:
	process_physics_priority = -1
	process_priority = 10
	Net.state_received.connect(_on_state)
	Net.peer_left.connect(func(peer: int) -> void: _drop(peer))


## Hôte. Renvoie vrai si la demande concernait les véhicules.
func request(sender: int, what: String, args: Array) -> bool:
	if what not in ["park", "ride", "leave", "strike", "fire", "beam", "fit", "wing"]:
		return false
	var body := level.body_of(sender)
	if what == "leave":
		var seat := seat_of(sender)
		if not seat.is_empty():
			var known: bool = args.size() == 2 and _fine(args[0]) and _fine(args[1]) and seat[1] == 0
			Net.event("left", [seat[0], sender] + (args if known else []))
		return true
	if body == null or level.downed.has(sender):
		return true
	if what == "wing": # Il ouvre l'aile qu'il porte. Une cheminée vient peut-être de le recracher : l'hôte le voit encore en bas.
		if args.size() == 2 and _fine(args[0]) and args[1] is float and level.flyable and seat_of(sender).is_empty() and body.global_position.distance_to(args[0]) < 320.0 and (level.lent or Net.is_creative(sender) or level.loot.held(sender, Game.GLIDER) >= 0):
			Net.event("parked", [_next, number(Vehicle.WING), args[0], args[1]])
			Net.event("ridden", [_next - 1, sender, 0])
		return true
	if what == "park":
		if args.size() != 3 or not args[0] is int or not _fine(args[1]) or not args[2] is float:
			return true
		if args[0] < 0 or args[0] >= Game.VEHICLES.size() or body.global_position.distance_to(args[1]) > 20.0:
			return true
		# En survie, le véhicule posé quitte l'inventaire ; détruit, il redevient un objet.
		var index := level.loot.held(sender, Game.VEHICLES[args[0]])
		if not Net.is_creative(sender):
			if index < 0:
				return true
			Net.event("spent", [index])
		if all.size() >= MAX:
			var free := all.values().filter(func(v: Vehicle) -> bool: return v.empty())
			if free.is_empty():
				return true
			Net.event("scrapped", [free[0].id])
		Net.event("parked", [_next, args[0], args[1], args[2]])
		return true
	if what == "fire":
		if args.size() == 2 and _fine(args[0]) and _fine(args[1]):
			_shoot(sender, args[0], args[1])
		return true
	var v: Vehicle = all.get(args[0]) if args.size() >= 1 and args[0] is int else null
	if v == null or body.global_position.distance_to(v.global_position) > REACH:
		return true
	if what == "beam": # Les phares, par celui qui conduit.
		if args.size() == 2 and args[1] is bool and v.driver() == sender and v.beams:
			Net.event("beamed", [v.id, args[1]])
	elif what == "fit": # Le kit neige, sur un jetski que personne ne monte.
		var kit := level.loot.held(sender, JetBody.KIT)
		if v.kind == JetBody.JET and v.empty() and (kit >= 0 or Net.is_creative(sender)):
			if kit >= 0 and not Net.is_creative(sender):
				Net.event("spent", [kit])
			Net.event("fitted", [v.id])
	elif what == "ride":
		var free := v.riders.find(0)
		if free >= 0 and seat_of(sender).is_empty():
			Net.event("ridden", [v.id, sender, free])
	else:
		var blow := Punch.read(args, 1)
		var most := Punch.most(Time.get_ticks_msec() - _struck.get(sender, -9999), blow[1])
		_struck[sender] = Time.get_ticks_msec()
		if blow[1]:
			Net.event("dented", [v.id])
		harm(v, minf(blow[0], most))
	return true


## Hôte : abîme un véhicule. À zéro, il disparaît et laisse son objet au sol.
func harm(v: Vehicle, amount: float) -> void:
	var left := maxf(0.0, v.health - amount)
	Net.event("struck", [v.id, left])
	if left > 0.0:
		return
	var at := level._floor_below(v.global_position + Vector3.UP * 0.3) + Vector3.UP * 0.16
	var item := Game.ITEMS.find(v.kind)
	Net.event("scrapped", [v.id])
	if level.loot.things.size() < Loot.MAX_THINGS:
		Net.event("spilled", [item, at])


## Hôte : un obus part du canon vers le point visé, et s'arrête au premier obstacle.
func _shoot(sender: int, from: Vector3, goal: Vector3) -> void:
	var seat := seat_of(sender)
	if seat.is_empty() or seat[1] != 0 or not all[seat[0]].armed():
		return
	var tank := all[seat[0]]
	if Time.get_ticks_msec() - _fired.get(tank.id, -9999) < RELOAD - 200 or from.distance_to(tank.global_position) > 9.0:
		return
	_fired[tank.id] = Time.get_ticks_msec()
	var way := (goal - from).limit_length(300.0)
	var query := PhysicsRayQueryParameters3D.create(from, from + way + way.normalized() * 1.5, 1, [tank.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = from + way if hit.is_empty() else hit.position
	Net.event("fired", [from, end])
	await get_tree().create_timer(from.distance_to(end) / SHELL_SPEED, false).timeout
	if not is_inside_tree() or not Net.is_host():
		return
	bursts[sender] = [end, Time.get_ticks_msec()]
	Net.event("burst", [end, sender])
	for v: Vehicle in all.values():
		if v == tank:
			continue
		# Touché de plein fouet, il est détruit ; à côté, il est abîmé.
		if not hit.is_empty() and hit.collider == v:
			harm(v, 100.0)
		elif v.global_position.distance_to(end) < BLAST + v.spec.size.z / 3.0:
			harm(v, 40.0)


## Les véhicules voyagent par leur numéro ; l'aile, qui n'est pas un objet, vient après.
static func number(kind: String) -> int:
	return Game.VEHICLES.size() if kind == Vehicle.WING else Game.VEHICLES.find(kind)


static func named(what: int) -> String:
	return Vehicle.WING if what == Game.VEHICLES.size() else Game.VEHICLES[what]


static func _fine(value: Variant) -> bool:
	return value is Vector3 and value.is_finite()


func event(what: String, args: Array) -> bool:
	match what:
		"dented":
			if all.has(args[0]):
				Fx.critical(level, all[args[0]].global_position + Vector3.UP * 1.1)
		"parked":
			_add(args[0], named(args[1]), args[2], Vector3(0, args[3], 0))
		"ridden":
			if all.has(args[0]):
				all[args[0]].set_rider(args[2], args[1])
				if all[args[0]].kind == Vehicle.WING:
					all[args[0]].speed = 14.0
				if args[1] == Net.me():
					level.player.ride(all[args[0]], args[2])
		"left":
			if all.has(args[0]):
				var v := all[args[0]]
				if args.size() == 4 and args[1] != Net.me():
					v.global_position = args[2]
					v.rotation = args[3]
				_drop(args[1])
		"beamed":
			if all.has(args[0]) and all[args[0]].beams:
				all[args[0]].beams.on = args[1]
		"fitted":
			if all.has(args[0]):
				_fit(all[args[0]])
		"struck":
			if all.has(args[0]):
				all[args[0]].health = args[1]
		"fired":
			_fly_shell(args[0], args[1])
			if level.player:
				level.player.shake_from(args[0], 0.5, 20.0)
		"burst":
			_explode(args[0])
			if args[1] == Net.me():
				level.blast(args[0])
		"scrapped":
			if all.has(args[0]):
				for peer: int in all[args[0]].riders.duplicate():
					if peer != 0:
						_drop(peer)
				Fx.burst(level, all[args[0]].global_position)
				all[args[0]].queue_free()
				all.erase(args[0])
		_:
			return false
	return true


func _fly_shell(from: Vector3, to: Vector3) -> void:
	var lp := LowPoly.new()
	lp.ball(0.16, Vector3.ZERO, Color("ffd27a"))
	var shell := lp.node(self, from, "glow")
	Fx.burst(level, from)
	var tween := shell.create_tween()
	tween.tween_property(shell, "position", to, maxf(0.02, from.distance_to(to) / SHELL_SPEED))
	tween.tween_callback(shell.queue_free)


## Chacun règle son propre sort ; les autres joueurs sont projetés à l'écran.
func _explode(at: Vector3) -> void:
	Fx.explosion(level, at)
	if level.player:
		level.player.shake_from(at, 1.0, 45.0)
	for node in get_tree().get_nodes_in_group("players"):
		var body := node as Node3D
		var away := body.global_position + Vector3.UP * 0.5 - at
		if away.length() > BLAST:
			continue
		var push := Vector3(away.x, 0, away.z).limit_length(1.0) * 6.0 + Vector3.UP * 5.0
		if body is Player:
			(body as Player).blow(push)
		elif (body as Avatar).can_fall():
			(body as Avatar).redden()
			(body as Avatar).knock(push)


func _add(id: int, kind: String, at: Vector3, turn: Vector3) -> Vehicle:
	_next = maxi(_next, id + 1)
	var v := Vehicle.create(id, kind, at, turn)
	all[id] = v
	add_child(v)
	return v


## Le jetski devient une motoneige, au même endroit.
func _fit(old: Vehicle) -> void:
	var at := old.global_position + Vector3.UP * 0.05
	var turn := old.rotation
	var hurt := old.health
	var lit := old.beams.on
	var number := old.id
	old.queue_free()
	var v := _add(number, JetBody.SLED, at, turn)
	v.health = hurt
	v.beams.on = lit
	Fx.burst(level, at + Vector3.UP * 0.5)


## [véhicule, place] de ce joueur, [] s'il est à pied.
func seat_of(peer: int) -> Array:
	for v: Vehicle in all.values():
		var seat := v.riders.find(peer)
		if seat >= 0:
			return [v.id, seat]
	return []


func _drop(peer: int) -> void:
	for v: Vehicle in all.values():
		var seat := v.riders.find(peer)
		if seat >= 0:
			v.set_rider(seat, 0)
			if v.kind == Vehicle.WING: # Repliée.
				all.erase(v.id)
				v.queue_free()
	if peer == Net.me() and level.player and level.player.vehicle:
		level.player.get_off()


func snapshot() -> Array:
	return all.values().map(func(v: Vehicle) -> Array: return [v.id, number(v.kind), v.global_position, v.rotation, v.riders.duplicate(), v.health, v.beams != null and v.beams.on])


func restore(list: Array) -> void:
	var kept: Array = list.map(func(one: Array) -> int: return one[0])
	for id: int in all.keys():
		if id not in kept:
			all[id].queue_free()
			all.erase(id)
	for one: Array in list:
		var v: Vehicle = all[one[0]] if all.has(one[0]) else _add(one[0], named(one[1]), one[2], one[3])
		if v.kind != named(one[1]):
			_fit(v)
			v = all[one[0]]
		v.health = one[5]
		if v.beams:
			v.beams.on = one[6]
		for seat in v.riders.size():
			if v.riders[seat] != one[4][seat]:
				v.set_rider(seat, one[4][seat])


## Le conducteur joint la position du véhicule à la sienne.
func _on_state(peer: int, state: Array) -> void:
	if state.size() != 9 or not state[8] is Array or state[8].size() not in [4, 5]:
		return
	var s: Array = state[8]
	if s[0] is int and all.has(s[0]) and all[s[0]].driver() == peer and _fine(s[1]) and _fine(s[2]) and s[3] is float:
		all[s[0]].follow(s[1], s[2], s[3])
		if s.size() == 5 and s[4] is Vector2 and s[4].is_finite():
			all[s[0]].aim = s[4]


## Les passagers des autres sont assis sur leur véhicule, sans décalage.
func _process(_dt: float) -> void:
	for v: Vehicle in all.values():
		for seat in v.riders.size():
			var peer := v.riders[seat]
			if peer != 0 and peer != Net.me():
				var body := level.body_of(peer) as Avatar
				if body and body.mode == Player.Mode.RIDE:
					body.global_transform = v.seat_at(seat)
					body.aboard(v, seat)


func _physics_process(_dt: float) -> void:
	_tick += 1
	if _tick % 60 != 0 or not Net.is_host():
		return
	for v: Vehicle in all.values():
		if v.global_position.y < -500.0:
			Net.event("scrapped", [v.id])
			return
		for peer in v.riders:
			if peer == 0 or peer == Net.me():
				continue
			var body := level.body_of(peer) as Avatar
			if body == null or body.mode != Player.Mode.RIDE:
				_absent[peer] = _absent.get(peer, 0) + 1
				if _absent[peer] > 3:
					_absent.erase(peer)
					Net.event("left", [v.id, peer])
					return
			else:
				_absent.erase(peer)
