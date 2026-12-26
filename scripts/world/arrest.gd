class_name Arrest
extends Node3D
## En bas de la montagne : la police attend derrière ses voitures. Une scène sans jeu, que
## chacun regarde en arrivant ; « Sauter » passe à la réplique suivante.

## [secondes, ce qu'on lit, plan de caméra]
const SCRIPT: Array[Array] = [
	[3.6, "« Police ! Plus un geste ! »", "face"],
	[4.4, "« Le barbu aussi ! Les mains dans le dos. »", "santa"],
	[5.0, "Le Père Noël se penche vers le chef, et lui parle tout bas…", "secret"],
	[4.2, "« … Je vois. Retirez-lui les menottes. »", "secret"],
	[4.4, "« Et passez-les plutôt à ceux-là. »", "nous"],
	[6.4, "« Vous dites peut-être vrai. Mais je préfère croire le Père Noël :\nmoi, je veux continuer d'avoir des cadeaux. »", "chef"],
	[5.6, "« Emmenez-les. En prison. »", "depart"],
]
## Plans de caméra, dans le repère de la scène : [de, vers, ce qu'on regarde].
const SHOTS := {
	"face": [Vector3(6.5, 2.6, -7.5), Vector3(4.5, 2.4, -7.0), Vector3(0, 2.6, 12)],
	"santa": [Vector3(-1.5, 1.9, 4.5), Vector3(-2.2, 1.9, 5.4), Vector3(-6.5, 1.4, 9)],
	"secret": [Vector3(-3.6, 1.8, 6.2), Vector3(-4.3, 1.75, 6.9), Vector3(-6.3, 1.6, 9)],
	"nous": [Vector3(3.4, 2.0, 6.5), Vector3(2.4, 1.9, 7.2), Vector3(0, 1.2, 12)],
	"chef": [Vector3(0.9, 1.75, 11.4), Vector3(0.7, 1.7, 11.0), Vector3(-0.1, 1.55, 8)],
	"depart": [Vector3(5.0, 2.4, 6.0), Vector3(5.0, 3.6, 7.0), Vector3(8, 1.2, -12)],
}
const NAVY := Color("1c2947")

var level: Node3D
var at_line := -1 ## Réplique en cours dans SCRIPT, -1 avant et après.
var _time := 0.0
var _cops: Array[Figure] = []
var _chief: Figure
var _santa: Figure
var _us: Array[Figure] = []
var _van: Node3D
var _lamps: Array[MeshInstance3D] = []
var _lights: Array[OmniLight3D] = []
var _cuffed: Array[Figure] = []
var _clock := 0.0


func _ready() -> void:
	var z := Slope.FLAT - 32.0
	position = Vector3(0, Slope.height(0, z) + 0.05, z)
	var road := LowPoly.new()
	road.box(Vector3(9, 0.1, 330), Vector3(6, -0.03, -160), Color("3b4150"))
	for i in 40:
		road.box(Vector3(0.2, 0.12, 3.0), Vector3(6, -0.02, -4.0 - i * 8.0), Color("d9dee8"))
	road.node(self)
	_car(Vector3(-4.6, 0, 0), PI / 2 + 0.12)
	_car(Vector3(3.6, 0, 0.4), PI / 2 - 0.15)
	_van = _car(Vector3(8.5, 0, -5), 0.0)
	for spot: Vector3 in [Vector3(-6.0, 0, -1.7), Vector3(-3.2, 0, -1.8), Vector3(2.6, 0, -1.5), Vector3(5.2, 0, -1.6)]:
		var cop := Figure.police()
		add_child(cop)
		cop.position = spot
		cop.rotation.y = PI
		cop.grip(_pistol())
		_cops.append(cop)
	_chief = Figure.police(true)
	add_child(_chief)
	_chief.position = Vector3(-0.5, 0, -1.2)
	_chief.rotation.y = PI
	visible = false


## Une voiture de police, son capot vers -Z.
func _car(at: Vector3, yaw: float) -> Node3D:
	var body := Node3D.new()
	add_child(body)
	body.position = at
	body.rotation.y = yaw
	var lp := LowPoly.new()
	_shape_car(lp)
	lp.node(body)
	for k in 2:
		var lamp := LowPoly.new()
		lamp.box(Vector3(0.5, 0.16, 0.26), Vector3(-0.3 + k * 0.6, 1.62, 0.25), Color("3f7dff") if k == 0 else Color("ff3b30"))
		_lamps.append(lamp.node(body, Vector3.ZERO, "glow"))
	var front := LowPoly.new()
	for side: float in [-0.6, 0.6]:
		front.box(Vector3(0.34, 0.16, 0.05), Vector3(side, 0.62, -2.14), Color("fff3c4"))
	front.node(body, Vector3.ZERO, "glow")
	var light := OmniLight3D.new()
	light.position = Vector3(0, 2.4, 0.2)
	light.omni_range = 16
	light.light_energy = 3.0
	body.add_child(light)
	_lights.append(light)
	return body


static func _shape_car(lp: LowPoly) -> void:
	var white := Color("eef2f8")
	var dark := Color("1b1f29")
	var glass := Color("33445f")
	lp.box(Vector3(1.86, 0.5, 4.3), Vector3(0, 0.56, 0), NAVY)
	lp.box(Vector3(1.88, 0.34, 2.1), Vector3(0, 0.62, 0.2), white)
	lp.box(Vector3(1.7, 0.16, 1.2), Vector3(0, 0.86, -1.45), NAVY.lightened(0.08), Vector3(0.05, 0, 0))
	lp.box(Vector3(1.66, 0.62, 2.0), Vector3(0, 1.12, 0.35), glass)
	lp.box(Vector3(1.6, 0.1, 1.7), Vector3(0, 1.47, 0.35), white)
	for side: float in [-0.8, 0.8]:
		for z: float in [-0.62, 0.35, 1.32]:
			lp.box(Vector3(0.1, 0.62, 0.1), Vector3(side, 1.12, z), NAVY)
		for z: float in [-1.35, 1.35]:
			lp.cyl(0.36, 0.36, 0.26, Vector3(side * 1.08, 0.36, z), dark, 10, Vector3(0, 0, PI / 2))
			lp.cyl(0.17, 0.17, 0.28, Vector3(side * 1.08, 0.36, z), Color("9aa2ad"), 8, Vector3(0, 0, PI / 2))
	lp.box(Vector3(1.9, 0.18, 0.2), Vector3(0, 0.42, -2.12), dark)
	lp.box(Vector3(1.9, 0.18, 0.2), Vector3(0, 0.42, 2.12), dark)
	lp.box(Vector3(1.2, 0.08, 0.3), Vector3(0, 1.54, 0.25), dark)


static func _pistol() -> MeshInstance3D:
	var lp := LowPoly.new()
	lp.box(Vector3(0.05, 0.3, 0.07), Vector3(0, -0.16, 0), Color("23262e"))
	lp.box(Vector3(0.05, 0.08, 0.14), Vector3(0, 0.0, 0.06), Color("15171d"))
	var node := MeshInstance3D.new()
	node.mesh = lp.commit()
	return node


## Les voitures s'aperçoivent de loin : on ne les montre qu'à l'approche.
func _process(dt: float) -> void:
	_clock += dt
	var view := get_viewport().get_camera_3d()
	visible = view != null and view.global_position.z < Slope.FLAT + 400.0
	var blue := fmod(_clock, 0.7) < 0.35
	for i in _lamps.size():
		_lamps[i].visible = (i % 2 == 0) == blue
	for light in _lights:
		light.light_color = Color("4a7dff") if blue else Color("ff4538")


func begin(_x: float) -> void:
	visible = true
	var crew := Net.crew()
	for i in crew.size():
		var one := Figure.dressed(Net.look(crew[i]) if crew[i] != Net.me() else Game.look)
		add_child(one)
		one.position = Vector3((i - (crew.size() - 1) / 2.0) * 1.5, 0, 12.0 + 0.5 * (i % 2))
		_us.append(one)
	_santa = Figure.santa()
	add_child(_santa)
	_santa.position = Vector3(-9.5, 0, 14.0)
	var sleigh: Node3D = level._santa
	sleigh.visible = true
	sleigh.rotation = Vector3(0, 0.3, 0)
	sleigh.position = position + Vector3(-11.5, 0, 15.5)
	sleigh.get_child(0).visible = false
	at_line = -1
	_next()


func _next() -> void:
	at_line += 1
	_time = 0.0
	if at_line >= SCRIPT.size():
		at_line = -1
		level.jailed()
		return
	Game.say(SCRIPT[at_line][1])
	match at_line:
		3:
			_cuffed.erase(_santa)
			_santa.uncuff()
		5:
			_chief.rotation.y = PI


func step(dt: float, camera: Camera3D) -> void:
	if at_line < 0:
		return
	_time += dt
	var line: Array = SCRIPT[at_line]
	if _time > line[0] or (_time > 0.5 and not Game.ui_open and Input.is_action_just_pressed("jump")):
		_next()
		if at_line < 0:
			return
		line = SCRIPT[at_line]
	_play(dt)
	var part := smoothstep(0.0, 1.0, clampf(_time / line[0], 0.0, 1.0))
	var shot: Array = SHOTS[line[2]]
	camera.global_position = to_global((shot[0] as Vector3).lerp(shot[1], part))
	var look: Vector3 = shot[2]
	if line[2] == "depart":
		look = look.lerp(_van.position + Vector3.UP, 0.8)
	camera.look_at(to_global(look))
	camera.fov = 55.0


func _play(dt: float) -> void:
	var aiming := at_line <= 1
	for i in _cops.size():
		var cop := _cops[i]
		var goal := cop.position
		var toward := Vector3(0, 0, 12)
		if at_line in [1, 2, 3] and i < 2: # Deux d'entre eux s'occupent du Père Noël.
			goal = Vector3(-7.7 + i * 2.4, 0, 9.5)
			toward = Vector3(-6.5, 0, 9)
		elif at_line >= 4: # Puis tous, de nous.
			goal = Vector3([-3.4, -1.6, 1.8, 3.6][i], 0, 13.6)
			toward = Vector3(0, 0, 11)
		elif i < 2:
			toward = Vector3(-4, 0, 12)
		if not _stroll(cop, goal, toward, dt):
			cop.pose(0.0, PI / 2 if aiming and at_line == 0 or (aiming and i >= 2) else (1.0 if at_line in [1, 4] else 0.0))
	if at_line == 1 and _time > 2.6 and _santa not in _cuffed:
		_cuffed.append(_santa)
	if at_line == 4 and _time > 2.2:
		for one in _us:
			if one not in _cuffed:
				_cuffed.append(one)
	if not _stroll(_santa, Vector3(-6.5, 0, 9), Vector3(-5, 0, 7) if at_line < 5 else Vector3(0, 0, 12), dt):
		_santa.pose(0.0, 0.1)
	# Il se penche à l'oreille du chef.
	_santa.rotation.x = lerpf(_santa.rotation.x, -0.22 if at_line == 2 else 0.0, minf(1.0, 4.0 * dt))
	var chief_at := Vector3(-0.5, 0, -1.2)
	var chief_sees := Vector3(0, 0, 12)
	if at_line in [1, 2, 3]:
		chief_at = Vector3(-5.6, 0, 7.9)
		chief_sees = Vector3(-6.5, 0, 9)
	elif at_line >= 4:
		chief_at = Vector3(-0.1, 0, 8)
	if not _stroll(_chief, chief_at, chief_sees, dt):
		_chief.pose(0.0, 0.9 + 0.12 * sin(_clock * 6.0) if at_line in [0, 5] else 0.0)
	for i in _us.size():
		var one := _us[i]
		if at_line < 6:
			one.pose(0.0, 2.9 if at_line < 4 else 0.0) # Les mains en l'air.
		else:
			one.visible = _time < 0.1
	for one in _cuffed:
		one.cuff()
	if at_line == 6:
		for i in _cops.size():
			_cops[i].visible = i % 2 == 0
		_van.position.x = move_toward(_van.position.x, 6.0, 1.5 * dt)
		_van.position.z -= clampf(_time * 7.0, 0.0, 22.0) * dt


## Marche jusque-là, puis se tourne. Faux une fois arrivé.
func _stroll(who: Figure, goal: Vector3, toward: Vector3, dt: float) -> bool:
	var left := goal - who.position
	left.y = 0.0
	var moving := left.length() > 0.08
	var way := left if moving else toward - who.position
	who.rotation.y = lerp_angle(who.rotation.y, atan2(-way.x, -way.z), minf(1.0, 9.0 * dt))
	if moving:
		who.position = who.position.move_toward(goal, 4.4 * dt)
		who.walk(dt, 4.0)
	return moving
