class_name Shake
extends RefCounted
## Secousses de la caméra : le balancement des pas, les réceptions, les chocs et
## les vibrations de la vitesse. Elle ne touche pas à la visée.

const STRIDE := 1.5 ## Mètres par pas, comme les empreintes.
const STIFF := 170.0 ## Ressort des réceptions.
const DAMP := 17.0

var offset := Vector2.ZERO ## Décalage de l'image, en mètres.
var roll := 0.0 ## Inclinaison, en radians.
var _jolt := 0.0 ## Dernier choc, de 0 à 1.
var _rumble := 0.0
var _wanted := 0.0
var _walked := 0.0
var _bob := 0.0
var _dip := 0.0
var _dive := 0.0 ## Vitesse de _dip.
var _time := 0.0
var _noise := FastNoiseLite.new()


func _init() -> void:
	_noise.seed = randi()
	_noise.frequency = 1.0


## Un choc : coup reçu, explosion, collision.
func hit(amount: float) -> void:
	_jolt = maxf(_jolt, clampf(amount, 0.0, 1.0))


## Réception d'un saut ou d'une chute, à cette vitesse.
func land(fall: float) -> void:
	if fall > 2.5:
		_dive -= minf(fall, 14.0) * 0.16


## Vibration continue pour cette image : la vitesse, un moteur.
func rumble(amount: float) -> void:
	_wanted = maxf(_wanted, amount)


## pace : vitesse des pas, nulle si on ne marche pas.
func step(dt: float, pace: float) -> void:
	_time += dt
	_jolt = move_toward(_jolt, 0.0, 1.7 * dt)
	_rumble = lerpf(_rumble, _wanted, minf(1.0, 6.0 * dt))
	_wanted = 0.0
	_dive += (-STIFF * _dip - DAMP * _dive) * dt
	_dip += _dive * dt
	_walked = fmod(_walked + pace * dt, 2.0 * STRIDE)
	_bob = lerpf(_bob, clampf(pace / Player.RUN_SPEED, 0.0, 1.3), minf(1.0, 8.0 * dt))
	var step_at := PI * _walked / STRIDE
	# Au repos, la respiration seule fait bouger l'image.
	offset = Vector2(sin(step_at) * 0.024, -absf(sin(step_at)) * 0.05 + 0.025) * _bob
	offset += Vector2(_wave(0.35, 0), _wave(0.3, 20)) * 0.012
	offset.y += _dip
	roll = sin(step_at) * 0.006 * _bob
	var strength := _jolt * _jolt * 0.16 + _rumble * 0.03
	offset += Vector2(_wave(9.0, 40), _wave(9.0, 60)) * strength
	roll += _wave(7.0, 80) * strength * 0.45


func _wave(pace: float, row: float) -> float:
	return clampf(_noise.get_noise_2d(_time * pace, row) * 1.7, -1.0, 1.0)


## tilt : l'inclinaison voulue par ailleurs, dans un virage à ski par exemple.
func apply(camera: Camera3D, tilt := 0.0) -> void:
	camera.h_offset = offset.x
	camera.v_offset = offset.y
	camera.rotation.z = tilt + roll
