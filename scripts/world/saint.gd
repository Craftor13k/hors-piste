class_name Saint
extends Node3D
## Le vrai Père Noël, que l'on délivre : il nous suit à pied, puis partage notre voiture, le
## télésiège et enfin son traîneau. Chacun le fait marcher de son côté.

const NEAR := 1.9 ## Il s'arrête à cette distance de celui qu'il suit.
const STROLL := 4.4
const HASTE := 6.2

var free := false
var figure := Folk.create(Folk.KIND)
var _way := PackedVector3Array()
var _again := 0.0
var _pace := 0.0


func _init() -> void:
	add_child(figure)


## path : (de, vers) -> les points du chemin ; sans elle, il va tout droit.
func follow(who: Node3D, dt: float, path := Callable()) -> void:
	if not free:
		figure.walk(dt, 0.0)
		return
	var goal: Vector3 = who.feet() if who else global_position
	var far := Vector2(goal.x - global_position.x, goal.z - global_position.z).length() + absf(goal.y - global_position.y)
	_again -= dt
	if far < NEAR or who == null:
		_way.clear()
	elif _again <= 0.0:
		_again = 0.35
		_way = path.call(global_position, goal) if path.is_valid() else PackedVector3Array([goal])
	var wanted := 0.0
	if not _way.is_empty():
		var next := Vector3(_way[0].x, global_position.y, _way[0].z)
		wanted = HASTE if far > 7.0 else STROLL
		var to := next - global_position
		if to.length() > 0.05:
			rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, 8.0 * dt))
		global_position = global_position.move_toward(next, wanted * dt)
		if global_position.distance_to(next) < 0.1:
			_way.remove_at(0)
	_pace = lerpf(_pace, wanted, minf(1.0, 10.0 * dt))
	figure.walk(dt, _pace)


## Assis : dans la voiture, sur un siège, ou aux rênes.
func ride(at: Transform3D, dt: float) -> void:
	global_transform = at
	figure.act("conduite", dt)
