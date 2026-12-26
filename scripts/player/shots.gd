class_name Shots
extends Node3D
## Les balles du sniper. Le tireur cherche ce qu'il touche et l'annonce à tous :
## un joueur touché perd sa vie chez lui, et l'hôte s'occupe du reste.

const RELOAD := 1500 ## Millisecondes entre deux tirs : le temps de manœuvrer la culasse.
const REACH := 700.0
const BODY := 75.0 ## Vie retirée, sur 100. L'armure en arrête une partie.
const HEAD := 150.0
const HULL := 35.0 ## Vie retirée à un véhicule.
const HEARD := 25.0 ## Le Père Noël entend un tir d'aussi loin.
const FACE := 1.42 ## Au-dessus des pieds, c'est la tête.
const MAX_HOLES := 24

var level: Level
var _last: Dictionary[int, int] = {} ## Dernier tir de chaque joueur.
var _holes: Array[MeshInstance3D] = []
static var _dark: StandardMaterial3D


## Mon tir, des yeux vers l'endroit visé.
func fire(from: Vector3, way: Vector3) -> void:
	var found := level.gravity.seek(from, way, REACH, -0.1, 0.0)
	var wall := _ray(from, from + way * REACH)
	var spot: Vector3 = from + way * REACH if wall.is_empty() else wall.position
	if found.is_empty():
		found = [GravityGun.NOTHING, 0, spot, spot]
	Net.share("shot", [from, found[3], found[0], found[1]], true)
	Game.noise(from, HEARD)


## Un tir annoncé par ce joueur, ou par moi.
func hear(sender: int, args: Array) -> void:
	var body := level.body_of(sender)
	if body == null or args.size() != 4 or not Vehicles._fine(args[0]) or not Vehicles._fine(args[1]) or level.downed.has(sender):
		return
	var now := Time.get_ticks_msec()
	# Le réseau peut rapprocher deux messages : on tolère un peu d'avance.
	if now - _last.get(sender, -9999) < RELOAD - 500 or body.global_position.distance_to(args[0]) > 8.0 or not armed(sender):
		return
	_last[sender] = now
	var from: Vector3 = args[0]
	var spot: Vector3 = args[1]
	var way := (spot - from).normalized()
	if sender == Net.me() or not Net.is_vanished(sender):
		_show(body, spot, way, args[2])
	if args[2] is int and level.gravity._known(args[2], args[3]) and _clear(from, spot):
		_strike(sender, args[2], args[3], spot, way)


## Ce joueur tient bien un sniper, dans une main ou dans l'autre.
func armed(peer: int) -> bool:
	var body := level.body_of(peer)
	return body != null and (body is Player or Game.SNIPERS.any((body as Avatar).holds))


## Rien entre le tireur et ce qu'il dit avoir touché.
func _clear(from: Vector3, spot: Vector3) -> bool:
	var wall := _ray(from, spot)
	return wall.is_empty() or wall.position.distance_to(spot) < 1.2


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _strike(sender: int, kind: int, key: Variant, spot: Vector3, way: Vector3) -> void:
	var push := Vector3(way.x, 0, way.z).normalized() * Punch.MAX_PUSH
	match kind:
		GravityGun.PLAYER:
			var victim := level.body_of(key)
			if key == sender or victim.global_position.distance_to(spot) > 4.0:
				return
			var low := 0.45 if victim.crouching else 0.0
			var amount := HEAD if spot.y - victim.global_position.y > FACE - low else BODY
			if victim is Player:
				(victim as Player).hurt(push, amount)
			elif not Net.is_creative(key):
				(victim as Avatar).redden()
		GravityGun.THING: # Un objet touché saute en l'air, au même endroit chez tous.
			level.loot.toss(key, level.loot.things[key].node.position, way * 4.0 + Vector3.UP * 3.0, sender)
		GravityGun.CORPSE:
			level.corpses[key].torso().apply_central_impulse(way * 14.0)
		GravityGun.VEHICLE:
			if Net.is_host():
				level.vehicles.harm(level.vehicles.all[key], HULL)
		_:
			if Net.is_host():
				level.shot(kind, key, spot, push)


# --- Ce qu'on voit -----------------------------------------------------------------

func _show(body: Node3D, spot: Vector3, way: Vector3, kind: Variant) -> void:
	var muzzle: Vector3 = body.call("muzzle")
	_flash(muzzle)
	_trail(muzzle, spot)
	body.call("recoil")
	if level.player and not body is Player:
		level.player.shake_from(muzzle, 0.4, 16.0)
	if spot.distance_to(muzzle) > REACH - 5.0:
		return
	if kind is int and kind in [GravityGun.PLAYER, GravityGun.NPC, GravityGun.SANTA, GravityGun.CORPSE]:
		return
	var hit := _ray(spot - way * 0.4, spot + way * 0.4)
	if not hit.is_empty():
		_impact(hit.position, hit.normal, hit.collider is StaticBody3D)


## Éclair au bout du canon : une étoile, un peu de fumée, une lumière brève.
func _flash(at: Vector3) -> void:
	var star := Fx.sparkle(self, 3, Vector3.ONE * 0.02, 0.11)
	star.global_position = at
	star.scale_amount_min = 4.0
	star.scale_amount_max = 7.0
	star.one_shot = true
	star.explosiveness = Fx.BURST
	star.finished.connect(star.queue_free)
	var smoke := Fx._particles(self, 8, 0.9, 0.35, Color("dfe4ec"), true)
	smoke.global_position = at
	smoke.one_shot = true
	smoke.explosiveness = 0.9
	smoke.spread = 40.0
	smoke.initial_velocity_min = 0.3
	smoke.initial_velocity_max = 1.1
	smoke.gravity = Vector3(0, 0.4, 0)
	smoke.color_ramp = Fx._fade(0.35)
	smoke.finished.connect(smoke.queue_free)
	smoke.emitting = true
	var light := OmniLight3D.new()
	light.light_color = Color("ffb45a")
	light.light_energy = 6.0
	light.omni_range = 9.0
	add_child(light)
	light.global_position = at
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.12)
	tween.tween_callback(light.queue_free)


## Le sillage de la balle : un trait orange qui s'éteint, puis une fumée pâle.
func _trail(from: Vector3, to: Vector3) -> void:
	var far := from.distance_to(to)
	if far < 0.5:
		return
	for spec: Array in [[0.012, Color(1.9, 1.05, 0.35, 0.95), 0.16], [0.028, Color(0.93, 0.95, 1.0, 0.42), 1.1]]:
		var tube := CylinderMesh.new()
		tube.top_radius = spec[0]
		tube.bottom_radius = spec[0]
		tube.height = far
		tube.radial_segments = 6
		tube.rings = 1
		var skin := StandardMaterial3D.new()
		skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		skin.albedo_color = spec[1]
		skin.disable_fog = true
		skin.render_priority = SunShafts.PRIORITY + 1
		tube.material = skin
		var trail := MeshInstance3D.new()
		trail.mesh = tube
		trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(trail)
		var along := (to - from) / far
		var side := along.cross(Vector3.RIGHT if absf(along.y) > 0.9 else Vector3.UP).normalized()
		trail.global_transform = Transform3D(Basis(side, along, side.cross(along)), (from + to) / 2.0)
		var tween := trail.create_tween()
		tween.tween_property(skin, "albedo_color:a", 0.0, spec[2]).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_callback(trail.queue_free)


## Là où elle s'écrase : la neige gicle, et un trou reste un moment.
func _impact(at: Vector3, normal: Vector3, still: bool) -> void:
	var bits := Fx._particles(self, 16, 0.5, 0.045, Color("f4faff") if level.snowy and normal.y > 0.5 else Color("ffcf8a"))
	bits.global_position = at + normal * 0.03
	bits.one_shot = true
	bits.explosiveness = Fx.BURST
	bits.direction = normal
	bits.spread = 45.0
	bits.initial_velocity_min = 1.5
	bits.initial_velocity_max = 4.5
	bits.gravity = Vector3(0, -9, 0)
	bits.scale_amount_curve = Fx._shrink()
	bits.finished.connect(bits.queue_free)
	bits.emitting = true
	if not still: # Un trou ne resterait pas sur un véhicule qui roule.
		return
	if _dark == null:
		_dark = Fx._puff_material().duplicate()
		_dark.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		_dark.vertex_color_use_as_albedo = false
		_dark.albedo_color = Color(0.05, 0.05, 0.07)
	var hole := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.13
	hole.mesh = quad
	hole.material_override = _dark
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hole)
	hole.global_transform = Transform3D(Basis.looking_at(-normal, Vector3.FORWARD if absf(normal.y) > 0.9 else Vector3.UP), at + normal * 0.012)
	_holes.append(hole)
	if _holes.size() > MAX_HOLES:
		_holes.pop_front().queue_free()
