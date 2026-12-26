class_name Avatar
extends Node3D
## Représentation d'un autre joueur, animée par les états reçus du réseau.
## Offre au Père Noël les mêmes informations que Player.

var peer := 0
var mode := Player.Mode.WALK
var crouching := false
var sliding := false
var invisible := false
var carving := 0.0
var _lit := false
var _goal := Vector3.ZERO
var _motion := Vector3.ZERO ## Vers où il va, pour l'allonger dans ce sens.
var _yaw := 0.0
var _pitch := 0.0
var _speed := 0.0
var _known := false
var _figure: Figure
var _lamp := SpotLight3D.new()
var _breath: CPUParticles3D
var _breath_in := 1.0
var cold := false


static func create(id: int) -> Avatar:
	var a := Avatar.new()
	a.peer = id
	a._dress()
	return a


func _dress() -> void:
	_figure = Figure.dressed(Net.look(peer), true)
	_figure.show_skis(false)
	# La position vient du réseau : la figure se relève sur place.
	_figure.anchor = func(_where: Vector3) -> void: _figure.transform = Transform3D.IDENTITY


func can_fall() -> bool:
	return visible and not _figure.down and mode in [Player.Mode.WALK, Player.Mode.SKI]


func knock(impulse: Vector3) -> void:
	_figure.knock(impulse)


func punch() -> void:
	_figure.punch()


func redden() -> void:
	_figure.redden()


func fallen() -> bool:
	return _figure.down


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
	_lamp.position = Vector3(0, 1.6, -0.2)
	_lamp.spot_range = 14
	_lamp.spot_angle = 32
	_lamp.light_energy = 1.8
	_lamp.light_color = Color("fff0d0")
	_lamp.visible = false
	add_child(_lamp)
	_breath = Fx.breath(_figure.head(), Vector3(0, -0.06, -0.24))
	var label := Label3D.new()
	label.text = Net.title(peer)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 44
	label.pixel_size = 0.005
	label.position.y = 2.25
	label.modulate = Look.coat(Net.look(peer)).lightened(0.3)
	add_child(label)
	Fonts.raise(label)
	Net.state_received.connect(_apply)
	Net.peer_left.connect(func(id: int) -> void:
		if id == peer:
			remove_from_group("players")
			queue_free())
	visible = false


func _apply(id: int, state: Array) -> void:
	if id != peer or state.size() not in [9, 10]:
		return
	_motion = (state[0] - _goal) * 20.0 if _known else Vector3.ZERO
	_goal = state[0]
	_yaw = state[1]
	_pitch = state[2]
	if mode == Player.Mode.DOWN and state[3] != Player.Mode.DOWN:
		_figure.get_up()
	mode = state[3]
	crouching = state[4]
	_lit = state[5]
	_speed = state[6]
	# Un nombre : 1 pour invisible, puis un bit par pièce d'armure, puis la glissade.
	invisible = int(state[7]) & 1 == 1
	_figure.wear(int(state[7]) >> 1 & 15)
	sliding = int(state[7]) >> 5 & 1 == 1
	var held := int(state[8]) if mode in [Player.Mode.WALK, Player.Mode.SKI] else 0
	_figure.carry(_item(held % 64), _item(held / 64))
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


func eye() -> Vector3:
	return _goal + Vector3.UP * (0.55 if sliding else (0.95 if crouching else 1.6))


func lit() -> bool:
	return _lit


func _process(dt: float) -> void:
	if not _known:
		return
	visible = mode not in [Player.Mode.HIDDEN, Player.Mode.DEAD] and not invisible and not Net.is_vanished(peer)
	global_position = global_position.lerp(_goal, minf(1.0, 14.0 * dt))
	rotation.y = lerp_angle(rotation.y, _yaw, minf(1.0, 14.0 * dt))
	if not _figure.down:
		_figure.lie(dt, sliding, crouching, Figure.along(_motion, _yaw))
	_lamp.visible = _lit
	_lamp.rotation.x = _pitch
	if mode != Player.Mode.DOWN:
		_figure.show_skis(mode == Player.Mode.SKI)
	if mode == Player.Mode.SKI:
		_figure.pose(0.0, -0.5)
	elif mode == Player.Mode.RIDE:
		_figure.pose(1.2, 1.1)
	elif not sliding:
		_figure.walk(dt, _speed)
	_breath_in -= dt
	if cold and _breath_in <= 0.0:
		_breath_in = 3.0
		_breath.restart()
