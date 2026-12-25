class_name Player
extends CharacterBody3D
## Joueur local, vu de l'intérieur, de dos ou de face : à pied, à ski, caché,
## immobilisé, renversé (ragdoll) ou mort.

enum Mode { WALK, SKI, HIDDEN, FROZEN, DOWN, DEAD }

const GRAVITY := 18.0
const WALK_SPEED := 3.0
const RUN_SPEED := 4.7
const CROUCH_SPEED := 1.5
const JUMP_SPEED := 5.4
const DOUBLE_TAP := 320 ## Millisecondes entre deux sauts pour s'envoler.
const FLY_SPEED := 9.0
const FLY_FAST := 18.0
const CLIMB_SPEED := 7.0
const MAX_SKI_SPEED := 17.0
const DOOR_CONTACT := 0.55 ## Distance à laquelle on est collé à une porte.
const PUNCH_REACH := 2.1
const PUNCH_EVERY := 0.55
const DAMAGE := 10.0 ## Vie retirée par un coup.
const REVIVE_TIME := 3.0
const TAP := 0.35 ## Plus court, « Agir » traîne le corps au lieu de le réanimer.
const STATE_EVERY := 3 ## Envoi réseau toutes les 3 images physiques (20 Hz).

var mode := Mode.WALK
var camera := Camera3D.new() ## Les yeux : c'est elle qui vise, dans toutes les vues.
var outer := Camera3D.new() ## Vue à la troisième personne.
var figure: Figure
var dragging: Corpse
var reviving: Corpse
var _help := 0.0
var speed_factor := 1.0
var winded: bool:
	get:
		return _winded
var lamp := SpotLight3D.new()
var stamina := 1.0
var ski_speed := 0.0
var crouching := false
var flying := false ## Mode créatif seulement.
var cold := false ## Active la buée.
var target: Interactable
var hide_spot: Interactable
var invisible := false ## Grâce à la cape : ni les autres ni le Père Noël ne me voient.
var _leap := false
var _last_jump := -9999
var _pitch := 0.0
var _step := 0.0
var _winded := false
var _skis: MeshInstance3D
var _spray: CPUParticles3D
var _breath: CPUParticles3D
var _breath_in := 1.5
var _shown := ""
var _tick := 0
var _shake := 0.0
var _before := Mode.WALK
var _grace := 0.0
var _punch_wait := 0.0
var _arm: MeshInstance3D
var _watched: Corpse
var _door: Interactable ## Dernière porte poussée : il faut s'en écarter pour recommencer.


func _ready() -> void:
	add_to_group("players")
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.8
	floor_max_angle = deg_to_rad(55)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)
	camera.position.y = 1.6
	camera.fov = Game.fov
	camera.near = 0.07
	camera.far = 1500
	add_child(camera)
	camera.make_current()
	add_child(outer)
	outer.top_level = true
	outer.near = 0.07
	outer.far = 1500
	lamp.spot_range = 16
	lamp.spot_angle = 34
	lamp.light_energy = 2.2
	lamp.light_color = Color("fff0d0")
	lamp.visible = false
	camera.add_child(lamp)
	var skis := LowPoly.new()
	for side: float in [-0.2, 0.2]:
		skis.box(Vector3(0.12, 0.04, 2.1), Vector3(side, 0.06, -0.95), Color("1fc7b6"))
		skis.box(Vector3(0.03, 0.045, 2.0), Vector3(side, 0.062, -0.95), Color("0e6e7a"))
		skis.box(Vector3(0.12, 0.04, 0.3), Vector3(side, 0.13, -2.12), Color("ff7a1a"), Vector3(0.5, 0, 0))
	_skis = skis.node(self)
	_skis.visible = false
	_spray = Fx.spray(self, 40)
	_breath = Fx.breath(camera, Vector3(0, -0.2, -0.4))
	_dress(false)
	var arm := LowPoly.new()
	arm.cyl(0.05, 0.07, 0.5, Vector3(0, 0, 0.25), Look.coat(Game.look), 7, Vector3(PI / 2, 0, 0))
	arm.ball(0.07, Vector3(0, 0, -0.04), Look.CLOTH[Game.look[Look.HAT]].darkened(0.35))
	_arm = arm.node(camera)
	_arm.visible = false


func _dress(skis: bool) -> void:
	if figure:
		figure.queue_free()
	figure = Figure.dressed(Game.look, skis)
	figure.set_meta("skis", skis)
	figure.visible = false
	figure.anchor = func(where: Vector3) -> void: global_position = _floor(where)
	figure.recovered.connect(func() -> void:
		_grace = 1.0
		set_mode(_before))
	add_child(figure)


func _floor(where: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(where + Vector3.UP * 0.4, where + Vector3.DOWN * 4.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return where if hit.is_empty() else hit.position + Vector3.UP * 0.03


func feet() -> Vector3:
	return global_position


func eye() -> Vector3:
	return camera.global_position


func lit() -> bool:
	return lamp.visible


func set_mode(value: Mode) -> void:
	mode = value
	if value != Mode.DOWN and figure.down:
		figure.reset()
	if value in [Mode.WALK, Mode.SKI] and figure.get_meta("skis") != (value == Mode.SKI):
		_dress(value == Mode.SKI)
	if value != Mode.WALK:
		dragging = null
	reviving = null
	if value != Mode.DEAD:
		_watched = null
	if value not in [Mode.WALK, Mode.SKI]:
		flying = false
	if value in [Mode.DOWN, Mode.DEAD]:
		invisible = false
	velocity = Vector3.ZERO
	ski_speed = 0.0
	_skis.visible = value == Mode.SKI
	_spray.emitting = false


func place(xf: Transform3D) -> void:
	global_position = xf.origin
	rotation = Vector3(0, xf.basis.get_euler().y, 0)
	_pitch = 0.0
	camera.rotation = Vector3.ZERO
	velocity = Vector3.ZERO


## Projeté par un autre joueur : même ragdoll et même durée que les passants.
func knock(impulse: Vector3) -> bool:
	if mode not in [Mode.WALK, Mode.SKI] or _grace > 0.0:
		return false
	_before = mode
	set_mode(Mode.DOWN)
	Game.rumble(0.8, 0.35)
	figure.visible = true
	figure.knock(impulse)
	return true


## À terre : on voit son propre corps, de l'extérieur, jusqu'à être réanimé.
func die(corpse: Corpse) -> void:
	Game.health = 0.0
	Game.rumble(1.0, 0.8)
	set_mode(Mode.DEAD)
	_pitch = 0.0
	camera.rotation = Vector3.ZERO
	_watched = corpse


func rise(at: Vector3, skis := false) -> void:
	set_mode(Mode.SKI if skis else Mode.WALK)
	global_position = at + Vector3.UP * 0.05
	Game.health = Game.MAX_HEALTH / 2.0
	_grace = 2.0


## Un coup reçu : il fait mal et repousse, mais ne renverse qu'à 0 % de vie.
func hurt(impulse: Vector3) -> void:
	if mode not in [Mode.WALK, Mode.SKI, Mode.DOWN] or _grace > 0.0 or Net.is_creative(Net.me()):
		return
	Game.hurt(DAMAGE)
	shake(0.8)
	if Game.health <= 0.0:
		Net.share("fell", [impulse], true)
	elif mode != Mode.DOWN:
		velocity += Vector3(impulse.x, 0, impulse.z)


func punch() -> void:
	if mode not in [Mode.WALK, Mode.SKI] or _punch_wait > 0.0:
		return
	_punch_wait = PUNCH_EVERY
	figure.punch()
	Sfx.play("thump", -16.0, 1.7)
	Net.share("punch")
	var best: Avatar
	for node in get_tree().get_nodes_in_group("avatars"):
		var other := node as Avatar
		if not other.can_fall():
			continue
		var to := other.global_position - global_position
		if to.length() > PUNCH_REACH or (to.length() > 0.5 and to.normalized().dot(-global_basis.z) < 0.5):
			continue
		var ray := PhysicsRayQueryParameters3D.create(eye(), other.eye(), 1)
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty() and (best == null or to.length() < best.global_position.distance_to(global_position)):
			best = other
	if best:
		Net.share("hit", [best.peer, -global_basis.z * 4.5 + Vector3.UP * 2.8], true)


## Un saut ; en créatif, deux sauts rapprochés font voler ou retomber.
func jump() -> void:
	if mode not in [Mode.WALK, Mode.SKI]:
		return
	var now := Time.get_ticks_msec()
	if Net.is_creative(Net.me()) and now - _last_jump < DOUBLE_TAP:
		flying = not flying
		_leap = false
		_last_jump = -9999
		ski_speed = 0.0
		dragging = null
		return
	_last_jump = now
	if not flying and is_on_floor() and dragging == null:
		_leap = true
		Sfx.play("step", -10.0, 1.3)
		Game.noise(global_position, 6.0)


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _unhandled_input(event: InputEvent) -> void:
	# Sur téléphone, un doigt imite aussi la souris : ce n'est pas un clic.
	if Game.ui_open or (event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION):
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look((event as InputEventMouseMotion).relative * 0.0022 * Game.sensitivity)
	elif event.is_action_pressed("interact"):
		interact()
	elif event.is_action_pressed("jump"):
		jump()
	elif event.is_action_pressed("lamp"):
		lamp.visible = not lamp.visible
	elif event.is_action_pressed("view"):
		Game.view = (Game.view + 1) % 3
	elif event.is_action_pressed("hit") and (Game.touch or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		punch()


func interact() -> void:
	if dragging:
		dragging = null
	elif mode == Mode.HIDDEN and hide_spot:
		hide_spot.use()
	elif mode in [Mode.WALK, Mode.SKI] and target and is_instance_valid(target):
		if target.get_parent() is Corpse and (target.get_parent() as Corpse).waiting():
			reviving = target.get_parent()
			_help = 0.0
		elif target.get_parent() is Corpse:
			dragging = target.get_parent() if mode == Mode.WALK else null
		else:
			target.use()
	elif mode in [Mode.WALK, Mode.SKI] and Game.slots[Game.selected] == Game.CAPE:
		invisible = not invisible
		Sfx.play("pickup", -10.0, 0.6 if invisible else 0.9)
		Game.say("Tu es invisible." if invisible else "Tu es de nouveau visible.")


## Où tombe un objet jeté : devant soi, sans traverser les murs.
func throw_point() -> Vector3:
	var chest := global_position + Vector3.UP * 1.1
	var ahead := -global_basis.z
	var query := PhysicsRayQueryParameters3D.create(chest, chest + ahead * 2.3, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var far := 2.0 if hit.is_empty() else maxf(0.0, chest.distance_to(hit.position) - 0.35)
	return _floor(global_position + ahead * far) + Vector3.UP * 0.13


func _look(delta: Vector2) -> void:
	if mode == Mode.FROZEN:
		return
	rotation.y -= delta.x
	_pitch = clampf(_pitch - delta.y, -1.3, 1.3)
	camera.rotation.x = _pitch


func _physics_process(dt: float) -> void:
	if not Game.ui_open:
		_look(Game.look_delta * 0.005 * Game.sensitivity + Game.stick_look() * dt)
	if invisible and not Game.slots.has(Game.CAPE):
		invisible = false
	_grace -= dt
	_punch_wait -= dt
	Game.look_delta = Vector2.ZERO
	match mode:
		Mode.WALK, Mode.SKI:
			floor_snap_length = 0.0 if flying else 0.8
			if flying:
				_fly(dt)
			elif mode == Mode.WALK:
				_walk(dt)
			else:
				_ski(dt)
		Mode.DOWN:
			if figure.body():
				global_position = _floor(figure.body().global_position)
	_drag()
	_shove()
	_revive(dt)
	if mode != Mode.DEAD:
		Game.rest(dt)
	_shake = move_toward(_shake, 0.0, 1.6 * dt)
	camera.h_offset = sin(Time.get_ticks_msec() * 0.05) * _shake * 0.12
	camera.v_offset = cos(Time.get_ticks_msec() * 0.063) * _shake * 0.12
	_find_target()
	_push_doors()
	_breathe(dt)
	_place_outer(dt)
	_tick += 1
	if _tick % STATE_EVERY == 0:
		Net.send_state([global_position, rotation.y, _pitch, mode, crouching, lamp.visible, _pace(), invisible])


## Le corps suit à bout de bras, comme au bout d'une corde.
func _drag() -> void:
	if dragging == null:
		return
	var body := dragging.torso() if is_instance_valid(dragging) else null
	if body == null or body.global_position.distance_to(global_position) > 3.6:
		dragging = null
		return
	var away := body.global_position - global_position
	var goal := global_position + Vector3(away.x, 0, away.z).normalized() * 1.15 + Vector3.UP * 0.4
	dragging.pull(goal)
	if _tick % 6 == 0:
		Net.share("drag", [dragging.id, goal])


## Marcher sur un corps le pousse.
func _shove() -> void:
	var push := Vector3(velocity.x, 0, velocity.z)
	if mode not in [Mode.WALK, Mode.SKI] or flying or push.length() < 0.6:
		return
	for node in get_tree().get_nodes_in_group("corpses"):
		var corpse := node as Corpse
		if corpse != dragging and corpse != reviving and corpse.shove(global_position, push) and _tick % 6 == 0:
			Net.share("drag", [corpse.id, corpse.torso().global_position + push * 0.1])


## Garder « Agir » enfoncé réanime ; une pression courte traîne le corps.
func _revive(dt: float) -> void:
	if reviving == null:
		return
	if not is_instance_valid(reviving) or not reviving.waiting() or reviving.torso().global_position.distance_to(global_position) > 3.2:
		reviving = null
	elif not Game.held("interact"):
		if _help < TAP and mode == Mode.WALK:
			dragging = reviving
		reviving = null
	else:
		_help += dt
		if _help >= REVIVE_TIME:
			Net.share("revive", [reviving.peer], true)
			reviving = null


func third_person() -> bool:
	return mode in [Mode.DOWN, Mode.DEAD] or (Game.view != 0 and mode in [Mode.WALK, Mode.SKI])


func _place_outer(dt: float) -> void:
	var third := third_person()
	if third != outer.current:
		(outer if third else camera).make_current()
	if not figure.down:
		figure.visible = third and mode != Mode.DEAD and not invisible
		figure.scale.y = lerpf(figure.scale.y, 0.72 if crouching else 1.0, 10.0 * dt)
		if mode == Mode.SKI:
			figure.pose(0.0, -0.5)
		else:
			figure.walk(dt, _pace())
	_skis.visible = mode == Mode.SKI and not third
	var swing := 1.0 - clampf((PUNCH_EVERY - _punch_wait) / 0.3, 0.0, 1.0)
	_arm.visible = swing > 0.0 and not third
	_arm.position = Vector3(0.24, -0.24, -0.25 - 0.45 * sin(PI * swing))
	if not third:
		return
	outer.fov = camera.fov
	outer.h_offset = camera.h_offset
	outer.v_offset = camera.v_offset
	var focus := camera.global_position + Vector3.UP * 0.12
	var place: Vector3
	var aim: Vector3
	var b := camera.global_basis
	if mode in [Mode.DOWN, Mode.DEAD]:
		var body := figure.body() if mode == Mode.DOWN else (_watched.torso() if is_instance_valid(_watched) else null)
		if body:
			focus = body.global_position + Vector3.UP * 0.3
		place = focus + global_basis.z * 2.6 + Vector3.UP * 1.6
		aim = focus
	elif Game.view == 1:
		place = focus + b.z * 2.7 + b.x * 0.5
		aim = place - b.z * 5.0
	else:
		place = focus - b.z * 2.6
		aim = focus
	# Les murs repoussent la caméra vers le joueur.
	var query := PhysicsRayQueryParameters3D.create(focus, place, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var pulled: Vector3 = hit.position + (focus - place).normalized() * 0.22
		aim += pulled - place if Game.view == 1 and mode in [Mode.WALK, Mode.SKI] else Vector3.ZERO
		place = pulled
	outer.global_position = place
	if place.distance_to(aim) > 0.05:
		outer.look_at(aim)


func _breathe(dt: float) -> void:
	_breath_in -= dt
	if cold and _breath_in <= 0.0:
		_breath_in = 1.5 if stamina < 0.6 else 3.2
		_breath.restart()


## Vitesse des pas : nulle en vol, où les jambes ne bougent pas.
func _pace() -> float:
	return 0.0 if flying else Vector2(velocity.x, velocity.z).length()


func _fall(dt: float, grip: float) -> float:
	if _leap:
		_leap = false
		return JUMP_SPEED
	return -grip if is_on_floor() and velocity.y <= 0.0 else velocity.y - GRAVITY * dt


## Vol créatif : sauter pour monter, s'accroupir pour descendre et se poser.
func _fly(dt: float) -> void:
	var input := Game.move_vector()
	var climb := float(Game.held("jump")) - float(Game.held("crouch"))
	var wanted := basis * Vector3(input.x, 0, input.y) * (FLY_FAST if Game.held("run") else FLY_SPEED)
	wanted.y = climb * CLIMB_SPEED
	velocity = velocity.lerp(wanted * speed_factor, minf(1.0, 9.0 * dt))
	crouching = false
	stamina = 1.0
	_spray.emitting = false
	move_and_slide()
	camera.position.y = lerpf(camera.position.y, 1.6, 10.0 * dt)
	camera.rotation.z = lerpf(camera.rotation.z, 0.0, 5.0 * dt)
	camera.fov = lerpf(camera.fov, Game.fov, 3.0 * dt)
	if climb < 0.0 and is_on_floor():
		flying = false


func _walk(dt: float) -> void:
	var input := Game.move_vector()
	crouching = Game.held("crouch")
	if stamina <= 0.0:
		_winded = true
	elif stamina > 0.35:
		_winded = false
	var running := Game.held("run") and not crouching and dragging == null and not _winded and input.length() > 0.3
	stamina = 1.0 if Net.is_creative(Net.me()) else clampf(stamina + (-0.22 if running else 0.16) * dt, 0.0, 1.0)
	var speed := (CROUCH_SPEED if crouching else (RUN_SPEED if running else WALK_SPEED)) * speed_factor * (0.6 if dragging else 1.0)
	var wanted := basis * Vector3(input.x, 0, input.y) * speed
	velocity.x = move_toward(velocity.x, wanted.x, 28.0 * dt)
	velocity.z = move_toward(velocity.z, wanted.z, 28.0 * dt)
	velocity.y = _fall(dt, 1.0)
	var falling := velocity.y
	move_and_slide()
	if falling < -9.0 and is_on_floor():
		Game.rumble(0.5, 0.15) # Chute de plus de deux mètres.
	camera.fov = lerpf(camera.fov, Game.fov, 3.0 * dt)
	camera.position.y = lerpf(camera.position.y, 0.95 if crouching else 1.6, 10.0 * dt)
	_footsteps(dt, running)


## Plus on transporte d'objets, plus chaque pas s'entend.
func _footsteps(dt: float, running: bool) -> void:
	if not is_on_floor():
		return
	_step += Vector2(velocity.x, velocity.z).length() * dt
	if _step < 1.5:
		return
	_step = 0.0
	Sfx.play("step", -22.0 if crouching else (-6.0 if running else -13.0), randf_range(0.85, 1.15))
	Game.noise(global_position, step_noise(crouching, running, Game.items.size()))


static func step_noise(crouched: bool, running: bool, carried: int) -> float:
	if crouched:
		return 0.8 + 0.4 * carried
	return (11.0 if running else 4.0) + 1.2 * carried


func _ski(dt: float) -> void:
	var input := Game.move_vector()
	rotation.y -= input.x * 1.5 * dt
	var forward := -basis.z
	var normal := get_floor_normal() if is_on_floor() else Vector3.UP
	ski_speed += normal.dot(forward) * GRAVITY * 1.3 * dt
	if input.y < -0.1 and ski_speed < 5.0:
		ski_speed += 5.0 * dt
	var braking := input.y > 0.1
	if braking:
		ski_speed = move_toward(ski_speed, 0.0, 14.0 * dt)
	ski_speed -= ski_speed * 0.12 * dt
	ski_speed = clampf(ski_speed, 0.0, MAX_SKI_SPEED * speed_factor)
	var flat := Vector3(velocity.x, 0, velocity.z).lerp(forward * ski_speed, minf(1.0, 4.0 * dt))
	velocity = Vector3(flat.x, _fall(dt, 2.0), flat.z)
	move_and_slide()
	if is_on_wall():
		ski_speed = minf(ski_speed, 3.0)
	# La neige gicle à vitesse élevée, et davantage en virage ou au freinage.
	_spray.emitting = is_on_floor() and ski_speed > 2.5
	_spray.initial_velocity_max = 2.0 + ski_speed * 0.16 + (3.5 if braking else absf(input.x) * 2.5)
	_spray.position = Vector3(input.x * 0.4, 0.08, -1.1 if braking else -0.4)
	camera.position.y = lerpf(camera.position.y, 1.5, 8.0 * dt)
	camera.rotation.z = lerpf(camera.rotation.z, -input.x * 0.07, 5.0 * dt)
	camera.fov = lerpf(camera.fov, Game.fov + ski_speed * 0.7, 3.0 * dt)


## Avancer contre une porte suffit à la franchir, sans viser ni appuyer.
func _push_doors() -> void:
	var chest := global_position + Vector3.UP * 0.9
	if _door and (not is_instance_valid(_door) or _door.gap_to(chest) > 1.1):
		_door = null
	if _door or mode not in [Mode.WALK, Mode.SKI]:
		return
	var input := Game.move_vector()
	var wish := basis * Vector3(input.x, 0, input.y)
	if mode == Mode.SKI:
		wish = -basis.z if ski_speed > 0.3 else Vector3.ZERO
	for node in get_tree().get_nodes_in_group("interactable"):
		var it := node as Interactable
		if not it.auto or not it.enabled or it.gap_to(chest) > DOOR_CONTACT:
			continue
		var to := it.global_position - chest
		if wish.length() > 0.3 and wish.normalized().dot(Vector3(to.x, 0, to.z).normalized()) > 0.4:
			_door = it
			# Différé : franchir une porte peut supprimer ce joueur.
			it.use.call_deferred()
			return


## Il faut viser : un rayon part du centre de l'écran, les murs l'arrêtent.
func _find_target() -> void:
	var best: Interactable
	if mode == Mode.HIDDEN:
		best = hide_spot
	elif mode in [Mode.WALK, Mode.SKI] and dragging == null:
		var eyes := camera.global_position
		var ahead := -camera.global_basis.z
		var from := eyes
		if outer.current and Game.view == 1:
			# De dos, on vise ce qui est au centre de l'écran, à partir du joueur.
			from = outer.global_position + ahead * maxf(0.0, (eyes - outer.global_position).dot(ahead))
		var query := PhysicsRayQueryParameters3D.create(from, from + ahead * 6.0, 1 | Interactable.LAYER)
		query.collide_with_areas = true
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.collider is Interactable:
			var it := hit.collider as Interactable
			if it.enabled and eyes.distance_to(hit.position) <= it.reach:
				best = it
	target = best
	var text := "Lâcher le corps" if dragging else (best.prompt if best else "")
	if reviving:
		text = "Réanimation…  %d %%" % (int(_help / REVIVE_TIME * 20.0) * 5)
	if text != _shown:
		_shown = text
		Game.prompt_changed.emit(text)
