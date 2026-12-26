class_name Corpse
extends Node3D
## Corps d'un joueur à terre ou mort : un ragdoll, et son sang.
## On peut le traîner, ou le pousser en marchant dessus ; le sang laisse alors
## une traînée. Chaque joueur simule son exemplaire ; celui qui le déplace
## envoie où il l'emmène.

const MAX_STAINS := 220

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
var _stains: MultiMeshInstance3D
var _count := 0
var _pool := -1 ## Numéro de la flaque qui grandit, -1 si le corps bouge.
var _pool_at := Transform3D.IDENTITY
var _pool_age := 0.0
var _pool_size := 1.0
var _pool_radius := 0.0
var _last := Vector3.INF
var _still := 0.0
var _blood := 1.0 ## Le sang s'épuise à force de traîner le corps.
static var _blob: ArrayMesh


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
	corpse.figure.knock(impulse)
	corpse.handle = Interactable.create(corpse, at.origin, "Traîner le corps", Callable(), 2.4, Vector3(0.9, 0.7, 0.9))
	return corpse


func _ready() -> void:
	_stains = MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _blob_mesh()
	many.instance_count = MAX_STAINS
	many.visible_instance_count = 0
	_stains.multimesh = many
	_stains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stains.custom_aabb = AABB(Vector3(-600, -400, -2000), Vector3(1200, 800, 4000))
	add_child(_stains)


## Tache irrégulière de rayon 1, posée à plat.
static func _blob_mesh() -> ArrayMesh:
	if _blob == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		for i in 16:
			for corner: int in [-1, i, (i + 1) % 16]:
				var r := 0.0 if corner < 0 else 0.74 + 0.26 * LowPoly.rand(corner, 5)
				var a := TAU * corner / 16.0
				tool.add_vertex(Vector3(cos(a) * r, 0, sin(a) * r))
		_blob = tool.commit()
		var wet := StandardMaterial3D.new()
		wet.albedo_color = Color("6d0911")
		wet.roughness = 0.25
		wet.cull_mode = BaseMaterial3D.CULL_DISABLED
		_blob.surface_set_material(0, wet)
	return _blob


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


func _bleed(dt: float, at: Vector3) -> void:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 0.9, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return # Encore en l'air.
	var ground: Vector3 = hit.position
	if _last == Vector3.INF:
		_last = ground
	var moved := ground - _last
	if moved.length() > 0.16:
		# Déplacé : la tache s'étale en traînée, de plus en plus fine.
		_still = 0.0
		_pool = -1
		var width := (0.17 + 0.09 * LowPoly.rand(_count)) * (0.35 + 0.65 * _blood)
		_stain(_flat(ground - moved * 0.5, hit.normal, moved, Vector3(width, 1, moved.length() * 0.5 + width)))
		_blood *= 0.985
		_last = ground
		return
	_still += dt
	if _pool < 0 and _still > 0.35:
		_pool = _stain(Transform3D(Basis.from_scale(Vector3.ONE * 0.001), ground))
		_pool_at = _flat(ground, hit.normal, Vector3(LowPoly.rand(_count, 2) - 0.5, 0, 0.5), Vector3.ONE)
		_pool_age = 0.0
		_pool_size = 0.95 * _blood + 0.15
	if _pool >= 0 and _pool_age < 30.0:
		_pool_age += dt
		var size := _pool_size * (0.2 + 0.8 * (1.0 - exp(-_pool_age / 6.0)))
		_pool_radius = size
		_stains.multimesh.set_instance_transform(_pool, Transform3D(_pool_at.basis.scaled_local(Vector3(size, 1, size)), _pool_at.origin))


func _flat(at: Vector3, normal: Vector3, along: Vector3, size: Vector3) -> Transform3D:
	var side := normal.cross(along).normalized()
	if side.length() < 0.5:
		side = normal.cross(Vector3.FORWARD).normalized()
	# Chaque tache est un cheveu plus haute : pas de scintillement.
	return Transform3D(Basis(side, normal, side.cross(normal)).scaled_local(size), at + normal * (0.012 + (_count % 60) * 0.0004))


func _stain(at: Transform3D) -> int:
	var index := _count % MAX_STAINS
	_count += 1
	_stains.multimesh.visible_instance_count = mini(_count, MAX_STAINS)
	_stains.multimesh.set_instance_transform(index, at)
	return index


func stains() -> int:
	return _stains.multimesh.visible_instance_count


func pool_radius() -> float:
	return 0.0 if _pool < 0 else _pool_radius
