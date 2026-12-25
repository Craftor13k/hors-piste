class_name Figure
extends Node3D
## Personnages low-poly articulés (visage vers -Z). Un personnage bousculé
## devient un ragdoll physique, puis se relève tout seul.

signal recovered

const SKIN := Color("e3b08c")
const PLAYER_COATS: Array[Color] = [Color("ff7a1a"), Color("3aa0e8"), Color("7bc043"), Color("d65bd0")]

enum { TORSO, HEAD, LEG_L, LEG_R, ARM_L, ARM_R }

var down := false
## ground.call(position) -> position posée au sol, pour se relever.
var ground: Callable
var _build: Array[LowPoly] = []
var _parts: Array[Node3D] = []
var _rest: Array[Transform3D] = []
var _boxes: Array[Vector3] = []
var _bodies: Array[RigidBody3D] = []
var _joints: Array[Joint3D] = []
var _from: Array[Transform3D] = []
var _time := 0.0
var _rising := false
var _lie := 2.5
var _scale := 1.0
var _phase := randf() * TAU


static func skier(coat: Color, pants: Color, hat: Color, with_skis := true) -> Figure:
	var f := Figure.new()
	f._body(coat, pants, hat, 1.0)
	if with_skis:
		f._build[HEAD].box(Vector3(0.34, 0.1, 0.08), Vector3(0, 0.06, -0.17), Color("18202e"))
		f._build[HEAD].box(Vector3(0.28, 0.07, 0.04), Vector3(0, 0.06, -0.21), Color("f2a53a"))
		f._add_skis(hat)
		f._add_poles()
	f._finish()
	return f


## Vidéaste-alpiniste original : sac à dos, corde et caméra sur perche.
static func climber(coat := PLAYER_COATS[0], skis := false) -> Figure:
	var f := Figure.new()
	f._body(coat, Color("26344d"), Color("1fc7b6"), 1.0)
	var gear := f._build[TORSO]
	gear.box(Vector3(0.42, 0.55, 0.22), Vector3(0, 0.36, 0.33), Color("d8f04a"))
	gear.box(Vector3(0.34, 0.2, 0.08), Vector3(0, 0.26, 0.47), Color("b4cc2e"))
	gear.cyl(0.09, 0.09, 0.5, Vector3(0, 0.7, 0.33), Color("5b3fa8"), 6, Vector3(0, 0, PI / 2))
	for side: float in [-0.15, 0.15]:
		gear.box(Vector3(0.06, 0.5, 0.03), Vector3(side, 0.36, -0.27), Color("2f3b18"))
	gear.cyl(0.02, 0.02, 0.8, Vector3(0.42, 0.42, -0.4), Color("303030"), 5, Vector3(-1.0, 0, 0))
	gear.box(Vector3(0.14, 0.1, 0.1), Vector3(0.42, 0.67, -0.74), Color("18181c"))
	gear.cyl(0.035, 0.035, 0.05, Vector3(0.42, 0.67, -0.81), Color("5fd6e8"), 6, Vector3(PI / 2, 0, 0))
	if skis:
		f._add_skis(Color("1fc7b6"))
	f._finish()
	return f


## Le Père Noël du jeu : voûté, houppelande bordeaux rapiécée, yeux luisants.
static func santa() -> Figure:
	var f := Figure.new()
	var red := Color("7d1420")
	var fur := Color("c9c6bd")
	f._body(red, Color("3a1016"), red, 1.18)
	var lp := f._build[TORSO]
	lp.ball(0.44, Vector3(0, 0.22, -0.08), red, Vector3(1.0, 0.95, 0.95))
	lp.cyl(0.42, 0.48, 0.13, Vector3(0, 0.02, -0.06), Color("1b1512"), 9)
	lp.box(Vector3(0.17, 0.15, 0.05), Vector3(0, 0.03, -0.53), Color("b8892f"))
	lp.cyl(0.36, 0.56, 0.42, Vector3(0, -0.25, 0), red.darkened(0.2), 9)
	for i in 9:
		var a := TAU * i / 9.0
		lp.rock(0.11, Vector3(sin(a) * 0.54, -0.46, cos(a) * 0.54), fur, i, Vector3.ONE, fur)
	lp.box(Vector3(0.2, 0.18, 0.04), Vector3(0.18, 0.32, -0.48), Color("4b5a3c"), Vector3(0, -0.3, 0.2))
	lp.box(Vector3(0.16, 0.2, 0.04), Vector3(-0.22, -0.2, -0.5), Color("5a4630"), Vector3(0.2, 0.3, -0.15))
	lp.rock(0.4, Vector3(0.12, 0.55, 0.42), Color("5a4630"), 3.0, Vector3(1, 1.2, 0.8), Color("6b553b"))
	for i in 3:
		lp.ball(0.05, Vector3(-0.3 + i * 0.3, 0.02, -0.5), Color("d8a93a"))
	var head := f._build[HEAD]
	head.cyl(0.25, 0.03, 0.62, Vector3(0, -0.22, -0.13), fur, 7)
	head.cyl(0.13, 0.02, 0.5, Vector3(0.12, -0.24, -0.2), fur.darkened(0.1), 5, Vector3(0, 0, 0.25))
	head.box(Vector3(0.3, 0.06, 0.08), Vector3(0, 0.02, -0.24), fur, Vector3(0, 0, 0.05))
	head.cyl(0.0, 0.2, 0.5, Vector3(0.12, 0.46, 0.08), red, 7, Vector3(0.3, 0, -0.5))
	head.ball(0.09, Vector3(0.27, 0.64, 0.15), fur)
	f._finish()
	var eyes := LowPoly.new()
	for side: float in [-0.09, 0.09]:
		eyes.box(Vector3(0.065, 0.04, 0.03), Vector3(side, 0.1, -0.25), Color("ffd23c"))
	eyes.node(f._parts[HEAD], Vector3.ZERO, "glow")
	return f


func _body(coat: Color, pants: Color, hat: Color, s: float) -> void:
	_scale = s
	for i in 6:
		_build.append(LowPoly.new())
	var hips := Vector3(0, 0.9, 0) * s
	_rest = [
		Transform3D(Basis.IDENTITY, hips),
		Transform3D(Basis.IDENTITY, Vector3(0, 1.66, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(-0.13, 0.88, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(0.13, 0.88, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(-0.33, 1.46, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(0.33, 1.46, 0) * s),
	]
	_boxes = [Vector3(0.5, 0.62, 0.34) * s, Vector3(0.34, 0.36, 0.34) * s,
		Vector3(0.2, 0.82, 0.22) * s, Vector3(0.2, 0.82, 0.22) * s,
		Vector3(0.15, 0.62, 0.17) * s, Vector3(0.15, 0.62, 0.17) * s]
	var torso := _build[TORSO]
	torso.cyl(0.25 * s, 0.3 * s, 0.56 * s, Vector3(0, 0.31, 0) * s, coat, 8)
	torso.cyl(0.31 * s, 0.32 * s, 0.09 * s, Vector3(0, 0.03, 0) * s, coat.darkened(0.35), 8)
	torso.cyl(0.14 * s, 0.25 * s, 0.1 * s, Vector3(0, 0.63, 0) * s, coat.lightened(0.12), 8)
	torso.box(Vector3(0.035, 0.52, 0.03) * s, Vector3(0, 0.32, -0.265) * s, coat.darkened(0.5))
	for side: float in [-0.14, 0.14]:
		torso.box(Vector3(0.12, 0.03, 0.03) * s, Vector3(side, 0.16, -0.27) * s, coat.darkened(0.45))
	torso.cyl(0.15 * s, 0.17 * s, 0.1 * s, Vector3(0, 0.68, 0) * s, hat.lightened(0.25), 7)
	var head := _build[HEAD]
	head.ball(0.19 * s, Vector3(0, 0.02, 0) * s, SKIN, Vector3(0.95, 1.1, 1.0))
	head.box(Vector3(0.05, 0.06, 0.07) * s, Vector3(0, 0, -0.19) * s, SKIN.darkened(0.1))
	for side: float in [-0.07, 0.07]:
		head.box(Vector3(0.035, 0.04, 0.02) * s, Vector3(side, 0.05, -0.18) * s, Color("1d1a1a"))
	head.box(Vector3(0.1, 0.018, 0.02) * s, Vector3(0, -0.08, -0.175) * s, Color("8a4a3c"))
	head.cyl(0.21 * s, 0.215 * s, 0.09 * s, Vector3(0, 0.13, 0) * s, hat.lightened(0.3), 9)
	head.cyl(0.07 * s, 0.2 * s, 0.16 * s, Vector3(0, 0.24, 0) * s, hat, 9)
	head.ball(0.06 * s, Vector3(0, 0.35, 0) * s, hat.lightened(0.45))
	for i in [LEG_L, LEG_R]:
		_build[i].cyl(0.115 * s, 0.09 * s, 0.68 * s, Vector3(0, -0.34, 0) * s, pants, 7)
		_build[i].box(Vector3(0.19, 0.24, 0.2) * s, Vector3(0, -0.7, 0) * s, pants.darkened(0.45))
		_build[i].box(Vector3(0.18, 0.1, 0.32) * s, Vector3(0, -0.82, -0.05) * s, Color("23262e"))
	for i in [ARM_L, ARM_R]:
		_build[i].cyl(0.095 * s, 0.075 * s, 0.54 * s, Vector3(0, -0.26, 0) * s, coat, 7)
		_build[i].cyl(0.09 * s, 0.09 * s, 0.05 * s, Vector3(0, -0.5, 0) * s, coat.darkened(0.4), 7)
		_build[i].ball(0.085 * s, Vector3(0, -0.59, 0) * s, hat.darkened(0.35))


func _add_skis(color: Color) -> void:
	for i in [LEG_L, LEG_R]:
		_build[i].box(Vector3(0.11, 0.035, 1.6), Vector3(0, -0.87, -0.1), color)
		_build[i].box(Vector3(0.11, 0.035, 0.26), Vector3(0, -0.81, -1.0), color.lightened(0.2), Vector3(0.5, 0, 0))


func _add_poles() -> void:
	for i in [ARM_L, ARM_R]:
		_build[i].cyl(0.014, 0.014, 1.05, Vector3(0, -0.7, 0.42), Color("3a4150"), 4, Vector3(-1.0, 0, 0))


func _finish() -> void:
	for i in _build.size():
		var part := _build[i].node(self)
		part.transform = _rest[i]
		part.visibility_range_end = 75.0 if Game.low_quality else 160.0
		_parts.append(part)
	_build.clear()


func head() -> Node3D:
	return _parts[HEAD]


func walk(dt: float, speed: float) -> void:
	if down:
		return
	_phase += dt * speed * 3.2
	var swing := sin(_phase) * clampf(speed * 0.3, 0.0, 0.8)
	_parts[LEG_L].rotation.x = swing
	_parts[LEG_R].rotation.x = -swing
	_parts[ARM_L].rotation.x = -swing
	_parts[ARM_R].rotation.x = swing
	_parts[TORSO].rotation.z = sin(_phase) * minf(speed, 3.0) * 0.012


## Position fixe : angles (jambes, bras) en radians.
func pose(legs: float, arms: float) -> void:
	if down:
		return
	for i in range(LEG_L, ARM_R + 1):
		_parts[i].rotation.x = legs if i <= LEG_R else arms


# --- Ragdoll --------------------------------------------------------------

## Projette le personnage. Sans effet s'il est déjà au sol.
func knock(impulse: Vector3) -> void:
	if down or not is_inside_tree():
		return
	down = true
	_rising = false
	_time = 0.0
	_lie = randf_range(2.0, 3.4)
	var masses := [30.0, 5.0, 9.0, 9.0, 4.0, 4.0]
	for i in _parts.size():
		var body := RigidBody3D.new()
		body.top_level = true
		body.collision_layer = 4
		body.collision_mask = 1
		body.mass = masses[i]
		body.angular_damp = 1.6
		body.linear_damp = 0.15
		body.continuous_cd = true
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = _boxes[i]
		shape.shape = box
		shape.position.y = _boxes[i].y * (0.5 if i == TORSO else (0.0 if i == HEAD else -0.5))
		body.add_child(shape)
		add_child(body)
		body.global_transform = _parts[i].global_transform.orthonormalized()
		body.linear_velocity = impulse * randf_range(0.85, 1.15) * (1.25 if i <= HEAD else 0.8)
		body.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-2, 2), randf_range(-3, 3))
		_bodies.append(body)
	for i in range(HEAD, _bodies.size()):
		var joint := ConeTwistJoint3D.new()
		add_child(joint)
		var anchor := _parts[i].global_position
		if i == HEAD:
			anchor -= global_basis.y * 0.18 * _scale
		joint.global_position = anchor
		joint.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, 0.45 if i == HEAD else 1.15)
		joint.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, 0.4)
		joint.node_a = joint.get_path_to(_bodies[TORSO])
		joint.node_b = joint.get_path_to(_bodies[i])
		_joints.append(joint)


func _physics_process(dt: float) -> void:
	if not down:
		return
	_time += dt
	if _rising:
		var f := smoothstep(0.0, 1.0, _time / 1.1)
		for i in _parts.size():
			_parts[i].transform = _from[i].interpolate_with(_rest[i], f)
		if _time >= 1.1:
			down = false
			recovered.emit()
		return
	for i in _parts.size():
		_parts[i].global_transform = _bodies[i].global_transform
	var calm := _bodies[TORSO].linear_velocity.length() < 1.2
	if (_time > _lie and calm) or _time > 6.0:
		_stand_up()


func _stand_up() -> void:
	var poses: Array[Transform3D] = []
	for body in _bodies:
		poses.append(body.global_transform)
	var where := poses[TORSO].origin
	if ground.is_valid():
		where = ground.call(where)
	var forward := -poses[TORSO].basis.z
	global_position = where
	rotation = Vector3(0, atan2(-forward.x, -forward.z), 0)
	_from.clear()
	for i in poses.size():
		_from.append(global_transform.affine_inverse() * poses[i])
	for joint in _joints:
		joint.queue_free()
	for body in _bodies:
		body.queue_free()
	_joints.clear()
	_bodies.clear()
	_rising = true
	_time = 0.0
