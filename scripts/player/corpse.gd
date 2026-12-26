class_name Corpse
extends Node3D
## Corps d'un joueur à terre ou mort : un ragdoll, et son sang.
## On peut le traîner, ou le pousser en marchant dessus ; le sang laisse alors
## une traînée. Chaque joueur simule son exemplaire ; celui qui le déplace
## envoie où il l'emmène.


const CUT := 0.1 ## Part des morts coupés en deux.
static var always_cut := false ## Pour les tests et les images.

var id := ""
var peer := 0
var npc: Array = [] ## [sorte, numéro] si c'est un passant et non un joueur.
var level: Level
var _age := 0.0
var figure: Figure
var handle: Interactable
var _goal := Vector3.ZERO
var _pull_left := 0.0
var _pull_fast := 5.0
var blood := Blood.new()
var _wide := 0.0 ## Largeur au bout de la traînée.
var _pool := -1 ## Numéro de la flaque qui grandit, -1 si le corps bouge.
var _pool_at := Vector3.ZERO
var _pool_normal := Vector3.UP
var _pool_age := 0.0
var _pool_size := 1.0
var _pool_radius := 0.0
var _last := Vector3.INF
var _still := 0.0
var cut := false ## Coupé en deux : le bas du corps est de son côté.
var _low_still := 0.0
var _low_pool := -1
var _low_at := Vector3.INF
var _low_up := Vector3.UP
var _supply := 1.0 ## Le sang s'épuise à force de traîner le corps.


## Sans skis : ils tombent à côté, avec les autres objets.
static func drop(where: Level, name_id: String, owner_peer: int, at: Transform3D, impulse: Vector3) -> Corpse:
	return _lay(where, name_id, owner_peer, [], Figure.dressed(Net.look(owner_peer)), at, impulse)


static func drop_npc(where: Level, name_id: String, who: Array, dressed: Figure, at: Transform3D, impulse: Vector3) -> Corpse:
	return _lay(where, name_id, 0, who, dressed, at, impulse)


static func _lay(where: Level, name_id: String, owner_peer: int, who: Array, dressed: Figure, at: Transform3D, impulse: Vector3) -> Corpse:
	var corpse := Corpse.new()
	corpse.npc = who
	corpse.id = name_id
	corpse.peer = owner_peer
	corpse.level = where
	corpse.add_to_group("corpses")
	where.add_child(corpse)
	corpse.figure = dressed
	corpse.figure.dead = true
	corpse.add_child(corpse.figure)
	corpse.figure.global_transform = at
	corpse.cut = halved(name_id)
	corpse.figure.knock(impulse, corpse.cut)
	corpse.handle = Interactable.create(corpse, at.origin, "Traîner le corps", Callable(), 2.4, Vector3(0.9, 0.7, 0.9))
	return corpse


## Un mort sur dix est coupé en deux : le même chez tout le monde, d'après son numéro.
static func halved(name_id: String) -> bool:
	if Game.fast and not always_cut:
		return false
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([name_id, Net.level_seed])
	dice.randi()
	return always_cut or dice.randf() < CUT


func _ready() -> void:
	blood.top_level = true
	add_child(blood)


func torso() -> RigidBody3D:
	return figure.body() if figure else null


## Il est encore à réanimer.
func waiting() -> bool:
	return figure != null and (not npc.is_empty() or level.downed.get(peer) == self)


func ask_revive() -> void:
	if npc.is_empty():
		Net.share("revive", [peer], true)
	else:
		Net.request("npc_up", npc)


## Le joueur s'est relevé : il ne reste que son sang.
func vacate() -> void:
	remove_from_group("corpses")
	figure.queue_free()
	figure = null
	handle.enabled = false


## Personne ne l'a réanimé : il est reparti ailleurs, et son corps reste là, en deux.
func split() -> void:
	npc = []
	_supply = 1.0
	_pool = -1
	if not cut and torso():
		cut = true
		figure.split()


## Poussé du pied, sans le tenir. Renvoie vrai s'il a été touché.
func shove(from: Vector3, push: Vector3) -> bool:
	if figure == null:
		return false
	var touched := false
	for part in figure.bodies():
		var to := part.global_position - from
		var flat := Vector3(to.x, 0, to.z)
		if absf(to.y) > 1.1 or flat.length() > 0.7 or flat.dot(push) < -0.15:
			continue
		touched = true
		part.sleeping = false
		part.linear_velocity = (push * 1.2 + flat.normalized() * 0.7).limit_length(6.0) + Vector3.UP * 0.25
	if touched:
		var body := torso()
		body.sleeping = false
		body.linear_velocity = body.linear_velocity.lerp(push * 1.1, 0.5)
	return touched


## Appelé en continu par le joueur qui traîne le corps, ou depuis le réseau.
func pull(to: Vector3, fast := 5.0) -> void:
	_goal = to
	_pull_left = 0.3
	_pull_fast = fast


func _physics_process(dt: float) -> void:
	var body := torso()
	if body == null:
		return
	_age += dt
	if not npc.is_empty():
		handle.prompt = "Réanimer (maintenir)"
	elif waiting():
		handle.prompt = "Réanimer %s (maintenir)" % Net.title(peer)
		# Un message a pu se croiser : s'il est debout chez lui, il l'est ici.
		var other := level.body_of(peer)
		if other is Avatar and _age > 2.0 and other.mode != Player.Mode.DEAD:
			level.revive(peer)
			return
	else:
		handle.prompt = "Traîner le corps"
	handle.global_position = body.global_position
	if _pull_left > 0.0:
		_pull_left -= dt
		body.sleeping = false
		body.linear_velocity = ((_goal - body.global_position) * 7.0).limit_length(_pull_fast)
	_bleed(dt, body.global_position)
	if cut:
		_bleed_low(dt, figure.lower().global_position)


func _bleed(dt: float, at: Vector3) -> void:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 0.9, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return # Encore en l'air.
	var ground: Vector3 = hit.position
	if _last == Vector3.INF or ground.distance_to(_last) > 1.5: # Reposé plus loin.
		_last = ground
		_pool = -1
		_wide = 0.0
	var moved := ground - _last
	if moved.length() > 0.16:
		# Déplacé : la tache s'étale en traînée, de plus en plus fine.
		_still = 0.0
		_pool = -1
		var width := (0.13 + 0.07 * LowPoly.rand(blood.count)) * (0.35 + 0.65 * _supply)
		blood.smear(_last, ground, hit.normal, _wide, width)
		_wide = width
		_supply *= 0.985
		_last = ground
		return
	_still += dt
	if _pool < 0 and _still > 0.35:
		_pool = blood.pool(ground, hit.normal)
		_pool_at = ground
		_pool_normal = hit.normal
		_pool_age = 0.0
		_pool_size = 0.85 * _supply + 0.12
	if _pool >= 0 and _pool_age < 30.0:
		_pool_age += dt
		var size := _pool_size * (0.2 + 0.8 * (1.0 - exp(-_pool_age / 6.0)))
		_pool_radius = size
		blood.grow(_pool, _pool_at, _pool_normal, size)


## Le bas du corps, une fois immobile, a sa propre flaque.
func _bleed_low(dt: float, at: Vector3) -> void:
	if _low_at == Vector3.INF or at.distance_to(_low_at) > 0.16:
		_low_at = at
		_low_still = 0.0
		_low_pool = -1
		return
	_low_still += dt
	if _low_still < 0.35 or _low_still > 25.0:
		return
	if _low_pool < 0:
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 0.9, 1))
		if hit.is_empty():
			return
		_low_up = hit.normal
		_low_pool = blood.pool(hit.position, _low_up)
	var ground := at + Vector3.DOWN * 0.1
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 0.9, 1))
	if not hit.is_empty():
		ground = hit.position
	blood.grow(_low_pool, ground, _low_up, 0.65 * (0.2 + 0.8 * (1.0 - exp(-_low_still / 6.0))))


func stains() -> int:
	return blood.size()


func pool_radius() -> float:
	return 0.0 if _pool < 0 else _pool_radius
