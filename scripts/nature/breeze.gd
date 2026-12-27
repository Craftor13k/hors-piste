class_name Breeze
extends Node3D
## La brise : des rafales qui avancent vers +X, comme les nuages. Au passage de
## chacune, les arbres et les herbes se penchent, la poudreuse court au ras du
## sol, les flocons filent et des filets de vent se dessinent dans l'air.

const SPEED := 11.0 ## Vitesse d'un filet de vent, en m/s.
const CURL := 0.75 ## Durée de sa boucle, en secondes.
const NEAR_GROUND := 14.0 ## Plus haut, on ne voit plus la poudreuse.

## Hauteur (m) à laquelle la plante se penche de tant de mètres.
const SOFT := {"leaf": [8.0, 0.75], "grass": [0.6, 0.3]}

static var _skins: Dictionary[String, ShaderMaterial] = {}

var gust := 0.0 ## Force du vent autour de la caméra, de 0 à 1.
var snow: CPUParticles3D ## Les flocons, que le vent emporte.
var _floor: Callable
var _now := randf() * 60.0
var _wisps: Array[Dictionary] = []
var _powder: CPUParticles3D
var _haze: CPUParticles3D ## Les nuées de neige qui rampent au sol.
var _eye := Vector3.INF
var _ahead := Vector3.FORWARD
var _drive := Vector3.ZERO ## Vitesse de la caméra : on souffle devant elle.


## ground.call(x, z) donne la hauteur du sol.
static func create(level: Node3D, ground: Callable, day := false) -> Breeze:
	var breeze := Breeze.new()
	breeze._floor = ground
	breeze._powder = Fx.powder(breeze)
	breeze._haze = Fx.drift(breeze, Color("f4f9ff") if day else Color("a9bce0"), 6.0, 150, 1.0 if day else 0.7)
	for i in 3 if Game.low_quality else 5:
		var node := Node3D.new()
		breeze.add_child(node)
		var ribbon := Ribbon.create(node, Vector3.ZERO, (0.034 if day else 0.02) + 0.009 * i, 1.15, day)
		if day:
			ribbon.tint.a = 0.95
		ribbon.strength = 0.0
		breeze._wisps.append({"node": node, "ribbon": ribbon, "age": 0.0, "life": 0.0, "wait": 0.6 + i * 1.1})
	level.add_child(breeze)
	return breeze


## La nuit, la neige soulevée ne luit pas : elle prend le bleu du ciel. dark : 0 à 1.
func dim(dark: float) -> void:
	_haze.color = Color.WHITE.lerp(Color(0.34, 0.44, 0.72, 0.4), dark)
	_powder.color = Color.WHITE.lerp(Color(0.5, 0.6, 0.85, 0.8), dark)


## Matière d'une plante souple : "leaf" pour les arbres, "grass" pour les herbes.
static func skin(kind: String) -> ShaderMaterial:
	if not _skins.has(kind):
		var material := LowPoly.lit()
		material.set_shader_parameter("high", SOFT[kind][0])
		material.set_shader_parameter("give", SOFT[kind][1])
		_skins[kind] = material
	return _skins[kind]


## Force de la rafale à cet endroit, de 0 à 1 : la même formule que LowPoly.LIT.
static func gust_at(x: float, z: float, now: float) -> float:
	return smoothstep(-0.2, 1.0, sin(now * 0.55 - x * 0.045 + sin(z * 0.021 + now * 0.07) * 1.4))


func _process(dt: float) -> void:
	_now += dt
	for kind in _skins:
		_skins[kind].set_shader_parameter("now", _now)
	var view := get_viewport().get_camera_3d()
	if view == null:
		return
	var eye := view.global_position
	if _eye.is_finite() and dt > 0.0:
		_drive = _drive.lerp(((eye - _eye) / dt).limit_length(70.0), minf(1.0, 3.0 * dt))
	_eye = eye
	gust = gust_at(eye.x, eye.z, _now)
	var ground: float = _floor.call(eye.x, eye.z)
	_powder.global_position = Vector3(eye.x - 4.0, ground + 0.25, eye.z) + _drive * 0.6
	_powder.emitting = gust > 0.3 and eye.y - ground < NEAR_GROUND
	_haze.global_position = Vector3(eye.x - 6.0, ground + 0.5, eye.z) + _drive * 0.6 + _ahead * 9.0
	_haze.global_position.y = _floor.call(_haze.global_position.x, _haze.global_position.z) + 0.5
	_haze.emitting = eye.y - ground < NEAR_GROUND
	_haze.speed_scale = 0.8 + 0.9 * gust
	if is_instance_valid(snow):
		snow.gravity = Vector3(4.5 * gust, -0.6, 0.0)
	_ahead = Vector3(-view.global_basis.z.x, 0.0, -view.global_basis.z.z).normalized()


## Au pas des rubans, pour que leurs boucles restent rondes sur un appareil lent.
func _physics_process(dt: float) -> void:
	if _eye.is_finite():
		for wisp in _wisps:
			_blow(wisp, dt, _eye, _ahead)


## Un filet naît au vent du joueur, passe devant lui, fait une boucle et s'efface.
func _blow(wisp: Dictionary, dt: float, eye: Vector3, ahead: Vector3) -> void:
	var ribbon: Ribbon = wisp.ribbon
	wisp.age += dt
	if wisp.age > wisp.life:
		ribbon.strength = 0.0
		wisp.wait -= dt * (0.35 + 1.4 * gust)
		if wisp.wait > 0.0:
			return
		wisp.life = randf_range(2.4, 3.6)
		wisp.age = 0.0
		wisp.wait = randf_range(0.8, 3.2)
		wisp.phase = randf() * TAU
		wisp.size = randf_range(0.45, 1.1)
		wisp.curl = randf_range(0.9, 1.7) if randf() < 0.65 else 99.0
		var from := eye + _drive * 1.3 + ahead * randf_range(5.0, 24.0)
		from.y = maxf(_floor.call(from.x, from.z) + 0.5, eye.y - 1.4) + randf_range(0.2, 4.2)
		wisp.from = from + Vector3(-SPEED * wisp.life * 0.5, 0.0, randf_range(-3.0, 3.0))
		(wisp.node as Node3D).global_position = _along(wisp, 0.0)
		ribbon.cut()
	(wisp.node as Node3D).global_position = _along(wisp, wisp.age)
	ribbon.strength = sin(PI * clampf(wisp.age / wisp.life, 0.0, 1.0)) * 0.9


static func _along(wisp: Dictionary, age: float) -> Vector3:
	var curl := clampf(age - wisp.curl, 0.0, CURL)
	var turn := TAU * curl / CURL
	var at: Vector3 = wisp.from + Vector3(SPEED * (age - curl * 0.8), 0.0, 0.0)
	at += Vector3(0.0, sin(age * 1.9 + wisp.phase) * 0.5, sin(age * 1.4 + wisp.phase * 2.0) * 1.1)
	return at + Vector3(sin(turn), 1.0 - cos(turn), 0.3 * sin(turn)) * wisp.size
