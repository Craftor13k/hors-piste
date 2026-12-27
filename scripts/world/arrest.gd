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
	[11.0, "« Emmenez-les. En prison. »", "depart"],
]
## Plans de caméra, dans le repère de la scène : [de, vers, ce qu'on regarde].
const SHOTS := {
	"face": [Vector3(6.5, 2.6, -7.5), Vector3(4.5, 2.4, -7.0), Vector3(0, 2.6, 12)],
	"santa": [Vector3(-1.5, 1.9, 4.5), Vector3(-2.2, 1.9, 5.4), Vector3(-6.5, 1.4, 9)],
	"secret": [Vector3(-3.6, 1.8, 6.2), Vector3(-4.3, 1.75, 6.9), Vector3(-6.3, 1.6, 9)],
	"nous": [Vector3(3.4, 2.0, 6.5), Vector3(2.4, 1.9, 7.2), Vector3(0, 1.2, 12)],
	"chef": [Vector3(0.9, 1.75, 11.4), Vector3(0.7, 1.7, 11.0), Vector3(-0.1, 1.55, 8)],
	"depart": [Vector3(4.4, 1.9, -4.6), Vector3(4.9, 1.6, -5.6), Vector3(9, 1.1, 2)],
}
## Dans une voiture, capot vers -Z : les deux policiers devant, puis nous sur la banquette.
const PLACES := [Vector3(-0.48, 0.86, -0.12), Vector3(0.48, 0.86, -0.12), Vector3(-0.62, 0.86, 0.95), Vector3(0.62, 0.86, 0.95), Vector3(0, 0.86, 0.95)]
const DOORS: Array[String] = ["Porte_AV_G", "Porte_AV_D", "Porte_AR_G", "Porte_AR_D", "Porte_AR_G"]
const BEHIND := 3 ## Prisonniers par voiture.
const HEADLAMPS: Array[Vector3] = [Vector3(-0.85, 0.85, -3.1), Vector3(0.85, 0.85, -3.1)]
const TAIL: Array[Vector3] = [Vector3(-0.85, 0.95, 3.1), Vector3(0.85, 0.95, 3.1)]
const SHUT := 6.2 ## Les portières se referment…
const LEAVE := 7.0 ## … et l'on s'en va.

var level: Node3D
var at_line := -1 ## Réplique en cours dans SCRIPT, -1 avant et après.
var _time := 0.0
var _cops: Array[Figure] = []
var _chief: Figure
var _santa: Figure
var _us: Array[Figure] = []
var _van: CarBody ## Celle qui m'emmène, si je suis des trois premiers.
var _fleet: Array[CarBody] = []
var _aboard: Array[Figure] = [] ## Ceux qui sont déjà assis.
var _fast := 0.0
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
	_van = _car(Vector3(9.4, 0, 2), 0.0)
	_car(Vector3(0.6, 0, 0.2), PI / 2 - 0.15)
	_car(Vector3(-8.0, 0, 0), PI / 2 + 0.12)
	for spot: Vector3 in [Vector3(-7.0, 0, -2.2), Vector3(-4.2, 0, -2.2), Vector3(0.6, 0, -2.2), Vector3(3.2, 0, -2.0)]:
		var cop := Folk.create(Folk.COPS[_cops.size() % 2])
		add_child(cop)
		cop.position = spot
		cop.rotation.y = PI
		cop.grip(_pistol())
		_cops.append(cop)
	_chief = Folk.create("policier")
	add_child(_chief)
	_chief.position = Vector3(-0.5, 0, -1.2)
	_chief.rotation.y = PI
	visible = false


## Une voiture de police, son capot vers -Z.
func _car(at: Vector3, yaw: float) -> CarBody:
	var car := CarBody.create(CarBody.POLICE)
	add_child(car)
	car.position = at
	car.rotation.y = yaw
	var beams := Beams.create(HEADLAMPS, TAIL)
	car.add_child(beams)
	beams.on = true
	var light := OmniLight3D.new()
	light.position = Vector3(0, 2.8, 0.2)
	light.omni_range = 16
	light.light_energy = 3.0
	car.add_child(light)
	_lights.append(light)
	_fleet.append(car)
	return car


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
	for car in _fleet:
		for i in car.sirens.size():
			car.sirens[i].visible = (i % 2 == 0) == blue
	for light in _lights:
		light.light_color = Color("4a7dff") if blue else Color("ff4538")


func begin(_x: float) -> void:
	visible = true
	var crew := Net.crew()
	for i in crew.size():
		var one := Figure.dressed(Net.look(crew[i]))
		add_child(one)
		one.position = Vector3((i - (crew.size() - 1) / 2.0) * 1.5, 0, 12.0 + 0.5 * (i % 2))
		_us.append(one)
	_santa = Noel.new()
	add_child(_santa)
	_santa.position = Vector3(-9.5, 0, 14.0)
	var sleigh: Node3D = level._santa
	sleigh.visible = true
	sleigh.rotation = Vector3(0, 0.3, 0)
	sleigh.position = position + Vector3(-11.5, 0, 15.5)
	level._sleigh._coach.visible = false
	level._sleigh.gait(Reindeer.Gait.STAND)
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
		look = _van.position + Vector3.UP * 1.1
	camera.look_at(to_global(look))
	camera.fov = 55.0


func _play(dt: float) -> void:
	var aiming := at_line <= 1
	for i in _cops.size():
		if at_line == 6 and i < _escorts() * 2:
			continue # Ils nous emmènent : voir _take_away.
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
	if at_line == 6:
		_take_away(dt)
		return
	for one in _cuffed:
		one.cuff()


## Combien de voitures il faut pour nous emmener.
func _escorts() -> int:
	return mini(ceili(_us.size() / float(BEHIND)), 2)


## Chacun rejoint sa portière et s'assied : deux policiers à l'avant, nous à l'arrière.
func _take_away(dt: float) -> void:
	var used := _escorts()
	for k in used:
		var car := _fleet[k]
		var riders: Array[Figure] = [_cops[k * 2], _cops[k * 2 + 1]]
		for i in range(k * BEHIND, _us.size() if k == used - 1 else (k + 1) * BEHIND):
			riders.append(_us[i])
		var ajar := smoothstep(0.6, 1.5, _time) * (1.0 - smoothstep(SHUT, SHUT + 0.6, _time))
		for door in DOORS:
			car.open(door, ajar)
		for i in riders.size():
			var one := riders[i]
			var place := mini(i, PLACES.size() - 1)
			if one not in _aboard:
				var side := signf((PLACES[place] as Vector3).x) if place < 4 else -1.0
				var door := car.transform * Vector3(side * 1.75, 0, PLACES[place].z + 0.35)
				if _time < SHUT - 0.3 and _stroll(one, door, car.position, dt):
					continue
				if _time < 1.5 + 0.35 * place: # Un à la fois, par des portières ouvertes.
					one.walk(dt, 0.0)
					continue
				_aboard.append(one)
				one.reparent(car)
				one.visible = i < PLACES.size() # Au-delà, il n'y a plus de place où les montrer.
			_sit(one, car, place)
		if _time > LEAVE:
			_fast = minf(_fast + 5.0 * dt / used, 24.0)
			car.rotation.y = move_toward(car.rotation.y, 0.0, _fast * dt / 5.0) # Vers la route.
			var ahead := -car.basis.z
			car.position += ahead * _fast * dt
			car.roll(_fast * dt, 0.0, dt)


func _sit(one: Figure, car: CarBody, place: int) -> void:
	var small := 0.64 if one is Hero else 1.0
	one.scale = Vector3.ONE * small
	one.rotation = Vector3.ZERO
	one.position = PLACES[place] + Vector3.DOWN * (0.84 * small if one is Hero else (one as Folk).seat_height())
	one.board(car, Transform3D(Basis.from_scale(one.scale), one.position), place == 0)
	one.pose(1.35, 0.9 if place == 0 else 0.35)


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
