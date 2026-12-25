class_name Avatar
extends Node3D
## Représentation d'un autre joueur, animée par les états reçus du réseau.
## Offre au Père Noël les mêmes informations que Player.

var peer := 0
var mode := Player.Mode.WALK
var crouching := false
var invisible := false
var carving := 0.0
var _lit := false
var _goal := Vector3.ZERO
var _yaw := 0.0
var _pitch := 0.0
var _speed := 0.0
var _known := false
var _figure: Figure
var _skis := false
var _lamp := SpotLight3D.new()
var _breath: CPUParticles3D
var _breath_in := 1.0
var cold := false


static func create(id: int, skis: bool) -> Avatar:
	var a := Avatar.new()
	a.peer = id
	a._skis = skis
	a._dress()
	return a


func _dress() -> void:
	_figure = Figure.dressed(Net.look(peer), _skis)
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
	Net.state_received.connect(_apply)
	Net.peer_left.connect(func(id: int) -> void:
		if id == peer:
			remove_from_group("players")
			queue_free())
	visible = false


func _apply(id: int, state: Array) -> void:
	if id != peer or state.size() not in [8, 9]:
		return
	_goal = state[0]
	_yaw = state[1]
	_pitch = state[2]
	if mode == Player.Mode.DOWN and state[3] != Player.Mode.DOWN:
		_figure.get_up()
	mode = state[3]
	crouching = state[4]
	_lit = state[5]
	_speed = state[6]
	# Un nombre : 1 pour invisible, puis un bit par pièce d'armure.
	invisible = int(state[7]) & 1 == 1
	_figure.wear(int(state[7]) >> 1)
	if mode != Player.Mode.RIDE:
		rotation = Vector3(0, rotation.y, 0)
	if not _known or global_position.distance_to(_goal) > 6.0:
		global_position = _goal
		rotation.y = _yaw
	_known = true


func feet() -> Vector3:
	return _goal


func eye() -> Vector3:
	return _goal + Vector3.UP * (0.95 if crouching else 1.6)


func lit() -> bool:
	return _lit


func _process(dt: float) -> void:
	if not _known:
		return
	visible = mode not in [Player.Mode.HIDDEN, Player.Mode.DEAD] and not invisible
	global_position = global_position.lerp(_goal, minf(1.0, 14.0 * dt))
	rotation.y = lerp_angle(rotation.y, _yaw, minf(1.0, 14.0 * dt))
	if not _figure.down:
		_figure.scale.y = lerpf(_figure.scale.y, 0.72 if crouching else 1.0, 10.0 * dt)
	_lamp.visible = _lit
	_lamp.rotation.x = _pitch
	_figure.show_skis(mode != Player.Mode.RIDE)
	if mode == Player.Mode.SKI:
		_figure.pose(0.0, -0.5)
	elif mode == Player.Mode.RIDE:
		_figure.pose(1.2, 1.1)
	else:
		_figure.walk(dt, _speed)
	_breath_in -= dt
	if cold and _breath_in <= 0.0:
		_breath_in = 3.0
		_breath.restart()
