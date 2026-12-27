class_name Santa
extends Node3D
## Le Père Noël : ronde, enquête, poursuite, recherche. Simulé par l'hôte ;
## chez les autres joueurs (puppet), il rejoue les positions reçues.

signal caught(victim: Node3D)
signal spotted(victim: Node3D)

enum State { PATROL, INVESTIGATE, CHASE, SEARCH, DAZED }

const SPEED := {State.PATROL: 1.9, State.INVESTIGATE: 3.0, State.CHASE: 4.7, State.SEARCH: 2.4} ## Plus vite qu'un joueur qui marche, moins qu'un joueur qui court.
const VIEW_DISTANCE := 10.0
const VIEW_COS := 0.42
const CATCH_DISTANCE := 1.3
const CLOSET_DISTANCE := 2.1
const STRIDE := 0.95 ## Mètres entre deux de ses pas, qui font trembler le plancher.
const MERCY := 8.0 ## Secondes de répit pour qui vient de se réveiller au départ.
const DAZE := 5.0 ## Secondes à genoux après chaque balle.

var state := State.PATROL
var maze: Maze
var active := true
var puppet := false
var _path := PackedVector3Array()
var haste := 1.0 ## Pendant une alerte, il presse le pas.
var _figure: Figure
var _breath: CPUParticles3D
var _breath_in := 1.0
var _prey: Node3D
var _saw_hiding := false
var _last_seen := Vector3.ZERO
var _unseen := 99.0
var _wait := 0.0
var _search_left := 0.0
var _repath := 0.0
var _net_position := Vector3.ZERO
var _net_yaw := 0.0
var _towed := 0.0 ## Secondes pendant lesquelles un gravity gun le tient encore.
var _airborne := false
var _fall := Vector3.ZERO
var _strode := 0.0
var _spared: Dictionary[int, float] = {} ## Joueur -> répit qu'il lui reste.
var _dazed := 0.0
var _bow := 0.0 ## 1 : à genoux.


## Une autre silhouette : le gardien de la prison.
func _init(figure: Figure = null) -> void:
	_figure = figure if figure else Noel.new()


func _ready() -> void:
	add_child(_figure)
	var lantern := OmniLight3D.new()
	lantern.light_color = Color("ff7a3c")
	lantern.light_energy = 1.4
	lantern.omni_range = 6
	lantern.position = Vector3(0.5, 1.1, -0.5)
	add_child(lantern)
	_breath = Fx.breath(_figure.head(), Vector3(0, -0.05, -0.34))
	_net_position = global_position


func hear(where: Vector3, radius: float) -> void:
	if not active or puppet or state in [State.CHASE, State.DAZED] or global_position.distance_to(where) > radius:
		return
	state = State.INVESTIGATE
	_wait = 0.0
	_go_to(where)


## Il ne peut ni voir ni toucher un joueur en créatif, invisible ou caché.
func _ignored(target: Node3D) -> bool:
	var peer := (target as Avatar).peer if target is Avatar else Net.me()
	if _figure is Folk and target.disguised and state != State.CHASE and not target.hurried():
		return true
	return _spared.has(peer) or target.invisible or Net.is_creative(peer) or Net.is_vanished(peer)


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
	if distance > VIEW_DISTANCE:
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


## Il vient d'attraper quelqu'un : il repart à pied, loin de l'endroit donné.
func walk_away(from: Vector3) -> void:
	state = State.PATROL
	_prey = null
	_saw_hiding = false
	_unseen = 99.0
	_wait = 1.0
	var far := global_position
	for i in 8:
		var to := maze.random_floor(Maze.storey_at(global_position.y))
		if to.distance_to(from) > far.distance_to(from):
			far = to
	_go_to(far)


func spare(peer: int) -> void:
	_spared[peer] = MERCY


## Pour les tests seulement : dans une partie, il ne se téléporte jamais.
func reset_to(where: Vector3) -> void:
	_spared.clear()
	global_position = where
	_airborne = false
	state = State.PATROL
	_path.clear()
	_prey = null
	_saw_hiding = false
	_unseen = 99.0
	_wait = 1.0


## Hôte : une balle le met à genoux, autant de fois qu'on tire.
func daze() -> bool:
	if not active or puppet:
		return false
	state = State.DAZED
	_dazed = DAZE
	_path.clear()
	_prey = null
	return true


## Il engloutit ce joueur : dure tant de secondes, 0 si cette silhouette ne sait pas.
func devour(victim: Node3D, prey: Figure) -> float:
	var ogre := _figure as Noel
	if ogre == null:
		prey.free()
		return 0.0
	var to := victim.feet() - global_position as Vector3
	if Vector2(to.x, to.z).length() > 0.05:
		rotation.y = atan2(-to.x, -to.z)
		_net_yaw = rotation.y
	ogre.devour(prey, Transform3D(Basis(Vector3.UP, victim.rotation.y), victim.feet()))
	return Noel.MEAL


func ogre() -> Noel:
	return _figure as Noel


func redden() -> void:
	_figure.redden()


## À genoux, penché en avant ; il se redresse en grondant.
func _kneel(dt: float) -> void:
	_bow = lerpf(_bow, 1.0 if state == State.DAZED else 0.0, minf(1.0, 6.0 * dt))
	_figure.rotation.x = -0.42 * _bow
	_figure.position.y = -0.36 * _bow
	if state == State.DAZED:
		_figure.pose(1.1, 0.35 + 0.1 * sin(Time.get_ticks_msec() * 0.004))


## Pris par un gravity gun, il se débat sans pouvoir attraper personne.
func tow(feet: Vector3, dt: float) -> void:
	_towed = 0.25
	_airborne = true
	_fall = Vector3.ZERO
	global_position = global_position.lerp(feet, minf(1.0, 9.0 * dt))
	_figure.pose(0.5 * sin(Time.get_ticks_msec() * 0.012), 2.5)


func toss(push: Vector3) -> void:
	_towed = 0.0
	_fall = push.limit_length(9.0)


## Il retombe là où on l'a lâché, puis cherche qui lui a fait ça.
func _drop(dt: float) -> void:
	_fall.y -= 18.0 * dt
	var step := Vector3(_fall.x, 0, _fall.z) * dt
	if _blocked(global_position + Vector3.UP, global_position + Vector3.UP + step + step.normalized() * 0.5):
		_fall = Vector3(0, _fall.y, 0)
		step = Vector3.ZERO
	global_position += step
	var under := Maze.ground(global_position)
	if Maze.symbol(Maze.cell_of(global_position)) in Maze.HOLES:
		under -= Maze.STOREY # Au-dessus du balcon, il tombe à l'étage du bas.
	global_position.y += _fall.y * dt
	if global_position.y > under:
		return
	global_position.y = under
	_airborne = false
	state = State.SEARCH
	_search_left = 8.0
	_last_seen = global_position
	_path.clear()
	if not maze.walkable(Maze.cell_of(global_position)): # Dans un meuble ou un mur : il en sort à pied.
		_path.append(maze.graph.get_point_position(maze.graph.get_closest_point(global_position)))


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
	_kneel(dt)
	for peer: int in _spared.keys():
		_spared[peer] -= dt
		if _spared[peer] <= 0.0:
			_spared.erase(peer)
	if puppet:
		_replay(dt)
		return
	if _towed > 0.0:
		_towed -= dt
		return
	if _airborne:
		_drop(dt)
		return
	if not active:
		return
	if state == State.DAZED:
		_dazed -= dt
		if _dazed <= 0.0: # Il cherche d'abord d'où venait la balle.
			state = State.SEARCH
			_search_left = 10.0
			_last_seen = global_position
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
	var players := get_tree().get_nodes_in_group("players").filter(func(node: Node) -> bool: return not Net.is_vanished((node as Avatar).peer if node is Avatar else Net.me()))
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
	var step: float = SPEED[state] * haste * dt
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
	_figure.walk(dt, step / dt)
	_stomp(step)


## Il est lourd : près de lui, chaque pas secoue la vue.
func _stomp(step: float) -> void:
	_strode += step
	if _strode < STRIDE:
		return
	_strode = 0.0
	for node in get_tree().get_nodes_in_group("players"):
		if node is Player:
			(node as Player).shake_from(global_position, 0.42 if state == State.CHASE else 0.32, 11.0)


func _replay(dt: float) -> void:
	var before := global_position
	if before.distance_to(_net_position) > 4.0:
		global_position = _net_position
	else:
		global_position = before.lerp(_net_position, minf(1.0, 12.0 * dt))
	rotation.y = lerp_angle(rotation.y, _net_yaw, minf(1.0, 12.0 * dt))
	if state == State.DAZED:
		return
	var step := minf(before.distance_to(global_position), 0.2)
	_figure.walk(dt, step / dt)
	_stomp(step)
