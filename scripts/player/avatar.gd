class_name Avatar
extends Node3D
## Représentation d'un autre joueur, animée par les états reçus du réseau.
## Offre au Père Noël les mêmes informations que Player.

var peer := 0
var mode := Player.Mode.WALK
var crouching := false
var sliding := false
var disguised := false
var invisible := false
var carving := 0.0
var _goal := Vector3.ZERO
var _motion := Vector3.ZERO ## Vers où il va, pour l'allonger dans ce sens.
var _yaw := 0.0
var _pitch := 0.0
var _speed := 0.0
var _calm := 0.0 ## Sa vitesse, lissée.
var _known := false
var _figure: Figure
var _swallowed := 0.0
var _in: Vehicle ## Le véhicule où il est assis, et sa place.
var _place := 0
var _worn: Array[int] = [] ## Sa tenue, pour voir qu'il en a changé.
var tag := NameTag.new()
var dust := Dust.new()
var _leaping := false
var _bench: Seat ## Son siège, s'il avance.
var _bench_spot := Vector3.ZERO
var _tumble := Dash.NONE ## Roulade ou dash en cours, et depuis combien de temps.
var _tumbled := 0.0
var _breath: CPUParticles3D
var _breath_in := 1.0
var cold := false


static func create(id: int) -> Avatar:
	var a := Avatar.new()
	a.peer = id
	a._dress()
	return a


func _dress() -> void:
	_worn = Net.look(peer).duplicate()
	_figure = Figure.dressed(Net.look(peer), true)
	_figure.show_skis(false)
	# La position vient du réseau : la figure se relève sur place.
	_figure.anchor = func(_where: Vector3) -> void: _figure.transform = Transform3D.IDENTITY


## Son nom, ses droits, son rang ou sa tenue ont pu changer.
func _refresh() -> void:
	tag.say(Net.title(peer), Look.coat(Net.look(peer)).lightened(0.3), Net.is_admin(peer), Net.tier(peer))
	if _worn != Net.look(peer) and not _figure.down:
		_worn = Net.look(peer).duplicate()
		(_figure as Hero).dye(_worn)


## Assis dans ce véhicule, à cette place.
func aboard(what: Vehicle, seat: int) -> void:
	_in = what
	_place = seat
	if not _figure.down:
		if not what.boarding(seat):
			_figure.transform = Transform3D.IDENTITY
		what.welcome(_figure, seat)
		(_figure as Hero).square()
		(_figure as Hero).aside = clampf(angle_difference(what.rotation.y, _yaw), -1.1, 1.1)


func can_fall() -> bool:
	return visible and not Net.is_vanished(peer) and not _figure.down and mode in [Player.Mode.WALK, Player.Mode.SKI, Player.Mode.SIT]


## Debout quelque part, même sous la cape : on ne peut pas passer à travers.
func solid() -> bool:
	return _known and not _figure.down and mode in [Player.Mode.WALK, Player.Mode.SKI, Player.Mode.SIT] and not Net.is_vanished(peer)


func knock(impulse: Vector3) -> void:
	_figure.knock(impulse)


func punch() -> void:
	_figure.punch()


func redden() -> void:
	_figure.redden()


## Son corps s'il est renversé, sinon null.
func limp() -> Figure:
	return _figure if visible and _figure.limp() else null


func fallen() -> bool:
	return _figure.down


## Son personnage, tel qu'on le voit.
func shape() -> Figure:
	return _figure


## Le bout de ce qu'il tient, d'où part un rayon ou une balle.
func muzzle() -> Vector3:
	return _figure.tip()


func ahead() -> Vector3:
	return Basis.from_euler(Vector3(_pitch, rotation.y, 0)) * Vector3.FORWARD


func holds(item: String) -> bool:
	return _figure.holds(item)


func recoil() -> void:
	_figure.recoil()


func _ready() -> void:
	add_to_group("players")
	add_child(_figure)
	add_child(dust)
	_breath = Fx.breath(_figure.head(), Vector3(0, -0.06, -0.24))
	tag.position.y = 2.25
	add_child(tag)
	_refresh()
	Net.roster_changed.connect(_refresh)
	Net.state_received.connect(_apply)
	Net.paints.arrived.connect(func(id: int) -> void:
		if _worn[Look.PAINT] == id:
			(_figure as Hero).dye(_worn))
	Net.peer_left.connect(func(id: int) -> void:
		if id == peer:
			remove_from_group("players")
			queue_free())
	visible = false


func _apply(id: int, state: Array) -> void:
	if id != peer or state.size() not in [8, 9]:
		return
	_motion = (state[0] - _goal) * 20.0 if _known else Vector3.ZERO
	_goal = state[0]
	_yaw = state[1]
	_pitch = state[2]
	if mode == Player.Mode.DOWN and state[3] != Player.Mode.DOWN:
		_figure.get_up()
		_refresh.call_deferred()
	mode = state[3]
	crouching = state[4]
	_speed = state[5]
	# Un nombre : 1 pour invisible, puis un bit par pièce d'armure, puis la glissade.
	invisible = int(state[6]) & 1 == 1
	disguised = int(state[6]) >> 9 & 1 == 1
	_figure.wear((int(state[6]) >> 1 & 15) | (16 if disguised else 0))
	sliding = int(state[6]) >> 5 & 1 == 1
	var tumbling := int(state[6]) >> 6 & 3
	if tumbling != _tumble and tumbling <= Dash.DASH:
		_tumble = tumbling
		_tumbled = 0.0
		if tumbling != Dash.NONE:
			dust.puff(0.7)
		if tumbling == Dash.DASH and not invisible:
			var rush: Vector3 = (state[0] as Vector3) - global_position
			rush.y = 0.0
			Boom.create(get_parent(), self, rush if rush.length() > 0.1 else -global_basis.z)
	(_figure as Hero).hood(int(state[6]) >> 8 & 1 == 1, not _known)
	var held := int(state[7]) if mode in [Player.Mode.WALK, Player.Mode.SKI] else 0
	_figure.carry(_item(held % 256), _item(held / 256))
	_figure.aim = _pitch
	if mode != Player.Mode.RIDE:
		rotation = Vector3(0, rotation.y, 0)
	if not _known or global_position.distance_to(_goal) > 6.0:
		global_position = _goal
		rotation.y = _yaw
	_known = true


## Numéro reçu, un de plus que dans Game.ITEMS ; 0 pour rien.
func _item(number: int) -> String:
	return Game.ITEMS[number - 1] if number > 0 and number <= Game.ITEMS.size() else ""


func feet() -> Vector3:
	return _goal


func hurried() -> bool:
	return _speed > (Player.WALK_SPEED + Player.RUN_SPEED) / 2.0


func eye() -> Vector3:
	return _goal + Vector3.UP * (0.55 if sliding else (0.95 if crouching else 1.6))



## Sa poussière, déduite de ce qu'il envoie : monter si vite, c'est sauter.
func _kick_up() -> void:
	var walking := mode == Player.Mode.WALK and not _figure.down
	var leaping := walking and _motion.y > Player.JUMP_SPEED * 0.65
	if leaping and not _leaping:
		dust.puff(0.6)
		_figure.hop()
	_leaping = leaping
	dust.follow(walking and _speed > (Player.WALK_SPEED + Player.RUN_SPEED) / 2.0, walking and sliding, absf(_motion.y) < Player.JUMP_SPEED * 0.65)


## Sur le télésiège, sa position arrive toujours un peu tard : on le garde sur son siège.
func _hold_seat() -> void:
	if mode != Player.Mode.SIT:
		_bench = null
		return
	var where: Level = get_parent().get("level")
	var mine: Array = where.berth(peer) if is_instance_valid(where) and where.is_inside_tree() else []
	if not mine.is_empty() and (mine[0] as Seat).is_inside_tree():
		_bench = mine[0]
		_bench_spot = mine[1]
	if not is_instance_valid(_bench):
		var near := 14.0
		for node in get_tree().get_nodes_in_group("interactable"):
			if node is Seat and (node as Seat).moving:
				for spot: Vector3 in (node as Seat).places():
					var gap: float = (node as Seat).feet_at(spot).distance_to(_goal)
					if gap < near:
						near = gap
						_bench = node
						_bench_spot = spot
	if is_instance_valid(_bench):
		if not _bench.is_inside_tree():
			_bench = null
			return
		if mine.is_empty() and _bench.global_position.distance_to(_goal) > 22.0:
			_bench = null
			return
		global_position = _bench.feet_at(_bench_spot)
		rotation.y = _bench.global_rotation.y


## Englouti : on ne voit plus que ce que tient le Père Noël.
func swallow(seconds: float) -> void:
	_swallowed = seconds


func _process(dt: float) -> void:
	_swallowed -= dt
	if not _known:
		return
	visible = _swallowed <= 0.0 and mode not in [Player.Mode.HIDDEN, Player.Mode.DEAD] and (not invisible or Net.is_creative(Net.me())) and not Net.is_hidden(peer)
	(_figure as Hero).mouth = Net.voice.mouth(peer)
	_figure.fade(invisible or Net.is_vanished(peer))
	global_position = global_position.lerp(_goal, minf(1.0, 14.0 * dt))
	rotation.y = lerp_angle(rotation.y, _yaw, minf(1.0, 14.0 * dt))
	_hold_seat()
	if _tumble == Dash.NONE and mode != Player.Mode.SIT and not _figure.down:
		_figure.lie(dt, sliding, crouching, Figure.along(_motion, _yaw))
		if mode == Player.Mode.WALK and not sliding:
			var armed := _figure.holds(Game.PORTALS) or _figure.holds(Game.GRAVITY) or _figure.holds(Game.SNIPER) or _figure.holds(Game.LOTUS)
			(_figure as Hero).face(dt, rotation.y, _speed > 0.4 or armed)
		elif mode != Player.Mode.RIDE:
			(_figure as Hero).square(rotation.y)
	tag.visible = not crouching # Accroupi, on se cache : le pseudo aussi.
	_kick_up()
	if mode != Player.Mode.DOWN:
		_figure.show_skis(mode == Player.Mode.SKI)
	if mode != Player.Mode.RIDE:
		(_figure as Hero).show_wing(false)
		_figure.leave()
	if mode == Player.Mode.SKI:
		_calm = lerpf(_calm, _speed, minf(1.0, 3.0 * dt))
		_figure.ski(dt, _speed < _calm - 0.8) # Il ralentit : il freine.
	elif mode == Player.Mode.RIDE:
		if not is_instance_valid(_in):
			_figure.pose(1.2, 1.1)
		elif not _in.boarding(_place):
			_in.hold(_figure, dt)
	elif mode == Player.Mode.SIT:
		_figure.sit()
	elif _tumble != Dash.NONE:
		_tumbled += dt
		_figure.tumble(_tumble, _tumbled / Dash.length(_tumble))
	elif not sliding:
		_figure.walk(dt, _speed)
	_breath_in -= dt
	if cold and _breath_in <= 0.0:
		_breath_in = 3.0
		_breath.restart()
