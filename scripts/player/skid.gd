class_name Skid
extends RefCounted
## Glissade au sol, allongé, les pieds devant : deux pressions rapprochées sur
## « S'accroupir ». Elle double notre vitesse pendant une seconde. Dans une pente
## de plus de 10 degrés elle ne finit plus, et accélère jusqu'au triple.

const TIME := 1.0
const BOOST := 2.0
const MOST := 3.0
const STEEP := 10.0 ## Degrés.
const TOPPLE := 3.0 ## Secondes de glissade avant de pouvoir renverser quelqu'un.
const TURN := 1.3 ## Virage aux touches gauche et droite, en radians par seconde.
const PULL := 9.0 ## Accélération dans la pente.

var on := false
var time := 0.0 ## Secondes depuis le départ.
var speed := 0.0
var way := Vector3.ZERO ## Direction, à plat.
var _left := 0.0
var _pace := 0.0 ## Notre vitesse avant de glisser.


func start(toward: Vector3, pace: float) -> void:
	on = true
	time = 0.0
	way = Vector3(toward.x, 0, toward.z).normalized()
	_left = TIME
	_pace = pace
	speed = pace * BOOST


func stop() -> void:
	on = false


## Assez lancé pour faucher ceux qui sont debout.
func topples() -> bool:
	return on and time >= TOPPLE


## Avance d'une image. normal : celle du sol, nulle si on ne le touche pas.
## Renvoie la vitesse à plat ; à la fin, on n'est plus « on ».
func step(dt: float, normal: Vector3, steer: float) -> Vector3:
	time += dt
	way = way.rotated(Vector3.UP, -steer * TURN * dt)
	var down := Vector3(normal.x, 0, normal.z)
	if normal != Vector3.ZERO and rad_to_deg(normal.angle_to(Vector3.UP)) > STEEP and down.dot(way) > 0.0:
		_left = TIME
		speed = move_toward(speed, _pace * MOST, PULL * dt)
		way = way.slerp(down.normalized(), minf(1.0, 0.6 * dt)).normalized()
	elif normal != Vector3.ZERO:
		_left -= dt
		speed = move_toward(speed, _pace * BOOST, 5.0 * dt)
	if _left <= 0.0:
		on = false
	return way * speed
