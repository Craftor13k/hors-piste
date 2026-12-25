class_name Santa
extends Node3D
## Le Père Noël : ronde, enquête, poursuite, recherche. Simulé par l'hôte ;
## chez les autres joueurs (puppet), il rejoue les positions reçues.

signal caught(victim: Node3D)
signal spotted(victim: Node3D)

enum State { PATROL, INVESTIGATE, CHASE, SEARCH }

const SPEED := {State.PATROL: 1.6, State.INVESTIGATE: 2.5, State.CHASE: 3.9, State.SEARCH: 2.0}
const VIEW_DISTANCE := 13.0
const VIEW_COS := 0.42
const CATCH_DISTANCE := 1.3
const CLOSET_DISTANCE := 2.1

var state := State.PATROL
var maze: Maze
var active := true
var puppet := false
var _path := PackedVector3Array()
var _figure := Figure.santa()
var _bells: AudioStreamPlayer3D
var _breath: CPUParticles3D
var _breath_in := 1.0
var _prey: Node3D
var _saw_hiding := false
var _last_seen := Vector3.ZERO
var _unseen := 99.0
var _wait := 0.0
var _search_left := 0.0
var _stride := 0.0
var _repath := 0.0
var _net_position := Vector3.ZERO
var _net_yaw := 0.0


func _ready() -> void:
	add_child(_figure)
	var lantern := OmniLight3D.new()
	lantern.light_color = Color("ff7a3c")
	lantern.light_energy = 1.4
	lantern.omni_range = 6
	lantern.position = Vector3(0.5, 1.1, -0.5)
	add_child(lantern)
	_bells = Sfx.emitter(self, "bell", 4.0)
	_breath = Fx.breath(_figure.head(), Vector3(0, -0.05, -0.34))
	_net_position = global_position


func hear(where: Vector3, radius: float) -> void:
	if not active or puppet or state == State.CHASE or global_position.distance_to(where) > radius:
		return
	state = State.INVESTIGATE
	_wait = 0.0
	_go_to(where)


## Il ne peut ni voir ni toucher un joueur en créatif ou invisible.
func _ignored(target: Node3D) -> bool:
	return target.invisible or Net.is_creative((target as Avatar).peer if target is Avatar else Net.me())


func _hittable(target: Node3D) -> bool:
	if _ignored(target):
		return false
	return target.mode not in [Player.Mode.HIDDEN, Player.Mode.FROZEN, Player.Mode.DEAD]


## Distance au sol ; un autre étage est toujours loin.
func _flat_distance(to: Vector3) -> float:
	return Vector2(global_position.x - to.x, global_position.z - to.z).length() + (50.0 if absf(global_position.y - to.y) > 2.2 else 0.0)


func _blocked(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func sees(target: Node3D) -> bool:
	if not _hittable(target):
		return false
	var eye := global_position + Vector3.UP * 1.9
	var to: Vector3 = target.eye() - eye
	var distance := to.length()
	if distance > VIEW_DISTANCE * (1.0 if target.lit() else 0.75):
		return false
	var flat := Vector3(to.x, 0, to.z).normalized()
	if distance > 1.8 and flat.dot(-global_basis.z) < VIEW_COS:
		return false
	return not _blocked(eye, eye + to)


## Contact physique : attrape toujours, même de dos ou en plein sprint.
## Seul un mur entre les deux protège.
func touches(target: Node3D) -> bool:
	return _hittable(target) and _flat_distance(target.feet()) < CATCH_DISTANCE \
		and not _blocked(global_position + Vector3.UP * 0.8, target.feet() + Vector3.UP * 0.8)


func reset_to(where: Vector3) -> void:
	global_position = where
	state = State.PATROL
	_path.clear()
	_prey = null
	_saw_hiding = false
	_unseen = 99.0
	_wait = 1.0


## État reçu de l'hôte.
func follow_host(where: Vector3, yaw: float, new_state: int) -> void:
	_net_position = where
	_net_yaw = yaw
	state = new_state as State


func _physics_process(dt: float) -> void:
	_breath_in -= dt
	if _breath_in <= 0.0:
		_breath_in = 1.4 if state == State.CHASE else 2.6
		_breath.restart()
	if puppet:
		_replay(dt)
		return
	if not active:
		return
	_unseen += dt
	_repath -= dt
	if _hunt():
		return
	match state:
		State.CHASE:
			if _repath <= 0.0:
				_repath = 0.2
				_go_to(_last_seen)
			if _unseen > 1.5 and _path.is_empty() and not _saw_hiding:
				state = State.SEARCH
				_search_left = 9.0
		State.INVESTIGATE:
			if _path.is_empty():
				state = State.SEARCH
				_search_left = 6.0
				_last_seen = global_position
		State.SEARCH:
			_search_left -= dt
			if _search_left <= 0.0:
				state = State.PATROL
			elif _path.is_empty():
				_go_to(maze.random_near(_last_seen, 3))
		State.PATROL:
			if _path.is_empty():
				_wait -= dt
				if _wait <= 0.0:
					_wait = randf_range(0.5, 2.0)
					_go_to(maze.random_floor(_busy_storey() if randf() < 0.65 else -1))
	_follow(dt)
	# Vérifié aussi après le déplacement : le contact ne peut pas être manqué.
	_grab()


## Étage d'un joueur pris au hasard : sa ronde ne l'éloigne jamais trop.
func _busy_storey() -> int:
	var players := get_tree().get_nodes_in_group("players")
	return Maze.storey_at(players.pick_random().global_position.y) if not players.is_empty() else -1


func _grab() -> bool:
	for node in get_tree().get_nodes_in_group("players"):
		if touches(node):
			caught.emit(node)
			return true
	return false


## Repère la proie la plus proche. Renvoie vrai si quelqu'un est attrapé.
func _hunt() -> bool:
	if _grab():
		return true
	var nearest: Node3D
	for node in get_tree().get_nodes_in_group("players"):
		if sees(node) and (nearest == null or _flat_distance(node.feet()) < _flat_distance(nearest.feet())):
			nearest = node
	if nearest:
		if state != State.CHASE:
			spotted.emit(nearest)
		state = State.CHASE
		_prey = nearest
		_saw_hiding = false
		_unseen = 0.0
		_last_seen = nearest.feet()
	elif state == State.CHASE and is_instance_valid(_prey) and _prey.mode == Player.Mode.HIDDEN and not _ignored(_prey):
		# Entré dans l'armoire sous ses yeux : il vient l'en sortir.
		if _unseen < 0.6:
			_saw_hiding = true
		if _saw_hiding:
			_last_seen = _prey.feet()
			if _flat_distance(_last_seen) < CLOSET_DISTANCE:
				caught.emit(_prey)
				return true
	else:
		_saw_hiding = false
	return false


func _go_to(where: Vector3) -> void:
	_path = maze.path(global_position, where)


## Passage dégagé en ligne droite, sur la largeur de ses épaules.
func _straight_way(to: Vector3) -> bool:
	if absf(to.y - Maze.ground(global_position)) > 0.5 or not Maze._stair(global_position).is_empty():
		return false
	var from := global_position + Vector3.UP * 0.6
	var end := Vector3(to.x, from.y, to.z)
	var side := (end - from).cross(Vector3.UP).normalized() * 0.45
	return not _blocked(from + side, end + side) and not _blocked(from - side, end - side)


func _follow(dt: float) -> void:
	var step: float = SPEED[state] * dt
	var next: Vector3
	var direct := state == State.CHASE and _unseen == 0.0 and _straight_way(_last_seen)
	if direct:
		# Il fonce sur le joueur lui-même, pas sur le centre de sa case.
		next = _last_seen
		_path.clear()
	elif _path.is_empty():
		_figure.walk(dt, 0.0)
		return
	else:
		next = _path[0]
	next.y = global_position.y
	var to := next - global_position
	if to.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, 8.0 * dt))
	global_position = global_position.move_toward(next, step)
	if not direct and global_position.distance_to(next) < 0.05:
		_path.remove_at(0)
	global_position.y = Maze.ground(global_position)
	_walk_sound(dt, step)


func _replay(dt: float) -> void:
	var before := global_position
	if before.distance_to(_net_position) > 4.0:
		global_position = _net_position
	else:
		global_position = before.lerp(_net_position, minf(1.0, 12.0 * dt))
	rotation.y = lerp_angle(rotation.y, _net_yaw, minf(1.0, 12.0 * dt))
	_walk_sound(dt, minf(before.distance_to(global_position), 0.2))


func _walk_sound(dt: float, step: float) -> void:
	_figure.walk(dt, step / dt)
	_stride += step
	if _stride > 1.7:
		_stride = 0.0
		_bells.pitch_scale = randf_range(0.85, 1.05)
		_bells.play()
