class_name Landings
extends Node3D
## Se laisser tomber sur quelque chose : une voiture, une cheminée, le traîneau. On lâche
## l'aile (ou le bord) en s'accroupissant deux fois ; le rond montre où l'on tombe, et passe
## au vert quand la cible est à portée. Le jeu aide un peu : près du but, on est attiré.

const PULL := 32.0 ## La chute du joueur, voir Stride.
const HELP := 1.8 ## La cible attire à cette distance, en rayons.

var level: Level
var drift := Vector3.ZERO
var dropping := false
var _spots: Array[Dictionary] = []
var _ring: MeshInstance3D
var _good: MeshInstance3D
var _since := 0.0


static func create(owner_: Level) -> Landings:
	var one := Landings.new()
	one.level = owner_
	one.process_physics_priority = -2
	owner_.add_child(one)
	return one


func _ready() -> void:
	_ring = _circle(Color("ff4a3a"))
	_good = _circle(Color("5dff8a"))


func _circle(color: Color) -> MeshInstance3D:
	var lp := LowPoly.new()
	for i in 20:
		var a := TAU * i / 20.0
		var b := TAU * (i + 0.7) / 20.0
		lp.rod(Vector3(cos(a), 0, sin(a)) * 1.7, Vector3(cos(b), 0, sin(b)) * 1.7, 0.16, color)
		if i % 5 == 0:
			lp.rod(Vector3(cos(a), 0, sin(a)) * 0.4, Vector3(cos(a), 0, sin(a)) * 1.0, 0.12, color)
	var node := lp.node(self, Vector3.ZERO, "glow")
	node.visible = false
	return node


## at : () -> Vector3, le dessus de la cible, INF si elle ne sert plus ; land : () -> void.
func add(at: Callable, reach: float, land: Callable) -> void:
	_spots.append({"at": at, "reach": reach, "land": land})


## Lâché ici, avec cet élan.
func drop(pace: Vector3) -> void:
	dropping = true
	_since = 0.0
	drift = Vector3(pace.x, 0, pace.z) * 0.75


## La cible la plus proche de ce point, à cette distance au plus en rayons.
func near(point: Vector3, wide: float) -> Dictionary:
	var best := {}
	var least := INF
	for spot in _spots:
		var at: Vector3 = spot.at.call()
		if at == Vector3.INF or at.y > point.y + 1.5:
			continue
		var far := Vector2(at.x - point.x, at.z - point.z).length() / float(spot.reach)
		if far < wide and far < least:
			least = far
			best = {"at": at, "reach": spot.reach, "land": spot.land}
	return best


## Où l'on tomberait en lâchant maintenant.
func landing(from: Vector3, pace: Vector3) -> Vector3:
	var flat := Vector3(pace.x, 0, pace.z) * 0.75
	var best := level._floor_below(from)
	for spot in _spots: # À la hauteur de la cible que l'on survole.
		var at: Vector3 = spot.at.call()
		if at == Vector3.INF or at.y > from.y:
			continue
		var there := from + flat * _fall(from.y - at.y, minf(0.0, pace.y))
		if Vector2(there.x - at.x, there.z - at.z).length() < float(spot.reach) * HELP:
			return Vector3(there.x, at.y, there.z)
	return Vector3(from.x, best.y, from.z) + flat * _fall(from.y - best.y, minf(0.0, pace.y))


static func _fall(height: float, pace: float) -> float:
	return (pace + sqrt(pace * pace + 2.0 * PULL * maxf(0.0, height))) / PULL


## from, pace : d'où l'on tomberait ; à appeler à chaque image où l'on vise.
func aim(from: Vector3, pace: Vector3) -> void:
	var at := landing(from, pace)
	var hit := not near(at + Vector3.UP, HELP).is_empty()
	for one: MeshInstance3D in [_ring, _good]:
		one.visible = one == (_good if hit else _ring)
		one.global_position = at + Vector3.UP * 0.25
		one.rotation.y += 0.03


func _physics_process(dt: float) -> void:
	var me := level.player
	if me == null:
		return
	_ring.visible = false
	_good.visible = false
	if me.mode == Player.Mode.RIDE and me.vehicle and me.vehicle.kind == Vehicle.WING:
		aim(me.global_position, me.velocity)
		return
	if not dropping:
		return
	_since += dt
	if me.mode != Player.Mode.WALK or (me.is_on_floor() and _since > 0.15):
		dropping = false
		if me.mode == Player.Mode.WALK:
			await get_tree().physics_frame
			await get_tree().physics_frame
			me.padded = false
		return
	me.padded = true
	var goal := near(landing(me.global_position, me.velocity / 0.75), HELP)
	if goal.is_empty():
		goal = near(me.global_position, HELP)
	if not goal.is_empty():
		var to: Vector3 = goal.at - me.global_position
		var left := maxf(0.06, _fall(-to.y, minf(0.0, me.velocity.y)))
		drift = drift.lerp((Vector3(to.x, 0, to.z) / left).limit_length(30.0), minf(1.0, 9.0 * dt))
		if to.y > -1.3 - absf(me.velocity.y) * dt and Vector2(to.x, to.z).length() < float(goal.reach) * 1.15:
			dropping = false
			me.padded = false
			me.velocity = Vector3.ZERO
			me.shake(0.6)
			(goal.land as Callable).call()
			return
	me.velocity = Vector3(drift.x, me.velocity.y, drift.z)
	if goal.is_empty():
		aim(me.global_position, me.velocity / 0.75)
	else:
		_good.visible = true
		_good.global_position = goal.at + Vector3.UP * 0.25
