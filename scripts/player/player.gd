class_name Player
extends CharacterBody3D
## Joueur local à la première personne : à pied, à ski, caché ou immobilisé.

enum Mode { WALK, SKI, HIDDEN, FROZEN }

const GRAVITY := 18.0
const WALK_SPEED := 3.0
const RUN_SPEED := 4.7
const CROUCH_SPEED := 1.5
const MAX_SKI_SPEED := 17.0
const STICK_LOOK_SPEED := 2.8 ## Radians par seconde, stick droit à fond.
const DOOR_CONTACT := 0.55 ## Distance à laquelle on est collé à une porte.
const STATE_EVERY := 3 ## Envoi réseau toutes les 3 images physiques (20 Hz).

var mode := Mode.WALK
var camera := Camera3D.new()
var lamp := SpotLight3D.new()
var stamina := 1.0
var ski_speed := 0.0
var crouching := false
var cold := false ## Active la buée.
var target: Interactable
var hide_spot: Interactable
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
	camera.fov = 75
	camera.near = 0.07
	camera.far = 1500
	add_child(camera)
	camera.make_current()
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


func feet() -> Vector3:
	return global_position


func eye() -> Vector3:
	return camera.global_position


func lit() -> bool:
	return lamp.visible


func set_mode(value: Mode) -> void:
	mode = value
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


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look((event as InputEventMouseMotion).relative * 0.0022)
	elif event.is_action_pressed("interact"):
		interact()
	elif event.is_action_pressed("lamp"):
		lamp.visible = not lamp.visible


func interact() -> void:
	if mode == Mode.HIDDEN and hide_spot:
		hide_spot.use()
	elif mode != Mode.FROZEN and target and is_instance_valid(target):
		target.use()


func _look(delta: Vector2) -> void:
	if mode == Mode.FROZEN:
		return
	rotation.y -= delta.x
	_pitch = clampf(_pitch - delta.y, -1.3, 1.3)
	camera.rotation.x = _pitch


func _physics_process(dt: float) -> void:
	_look(Game.look_delta * 0.005 + Game.look_vector() * STICK_LOOK_SPEED * dt)
	Game.look_delta = Vector2.ZERO
	match mode:
		Mode.WALK:
			_walk(dt)
		Mode.SKI:
			_ski(dt)
	_shake = move_toward(_shake, 0.0, 1.6 * dt)
	camera.h_offset = sin(Time.get_ticks_msec() * 0.05) * _shake * 0.12
	camera.v_offset = cos(Time.get_ticks_msec() * 0.063) * _shake * 0.12
	_find_target()
	_push_doors()
	_breathe(dt)
	_tick += 1
	if _tick % STATE_EVERY == 0:
		Net.send_state([global_position, rotation.y, _pitch, mode, crouching, lamp.visible, Vector2(velocity.x, velocity.z).length()])


func _breathe(dt: float) -> void:
	_breath_in -= dt
	if cold and _breath_in <= 0.0:
		_breath_in = 1.5 if stamina < 0.6 else 3.2
		_breath.restart()


func _walk(dt: float) -> void:
	var input := Game.move_vector()
	crouching = Input.is_action_pressed("crouch")
	if stamina <= 0.0:
		_winded = true
	elif stamina > 0.35:
		_winded = false
	var running := Input.is_action_pressed("run") and not crouching and not _winded and input.length() > 0.3
	stamina = clampf(stamina + (-0.22 if running else 0.16) * dt, 0.0, 1.0)
	var speed := CROUCH_SPEED if crouching else (RUN_SPEED if running else WALK_SPEED)
	var wanted := basis * Vector3(input.x, 0, input.y) * speed
	velocity.x = move_toward(velocity.x, wanted.x, 28.0 * dt)
	velocity.z = move_toward(velocity.z, wanted.z, 28.0 * dt)
	velocity.y = -1.0 if is_on_floor() else velocity.y - GRAVITY * dt
	move_and_slide()
	camera.position.y = lerpf(camera.position.y, 0.95 if crouching else 1.6, 10.0 * dt)
	_footsteps(dt, running)


## Plus on transporte d'objets, plus chaque pas s'entend.
func _footsteps(dt: float, running: bool) -> void:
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
	ski_speed = clampf(ski_speed, 0.0, MAX_SKI_SPEED)
	var flat := Vector3(velocity.x, 0, velocity.z).lerp(forward * ski_speed, minf(1.0, 4.0 * dt))
	velocity = Vector3(flat.x, -2.0 if is_on_floor() else velocity.y - GRAVITY * dt, flat.z)
	move_and_slide()
	if is_on_wall():
		ski_speed = minf(ski_speed, 3.0)
	# La neige gicle à vitesse élevée, et davantage en virage ou au freinage.
	_spray.emitting = is_on_floor() and ski_speed > 2.5
	_spray.initial_velocity_max = 2.0 + ski_speed * 0.16 + (3.5 if braking else absf(input.x) * 2.5)
	_spray.position = Vector3(input.x * 0.4, 0.08, -1.1 if braking else -0.4)
	camera.position.y = lerpf(camera.position.y, 1.5, 8.0 * dt)
	camera.rotation.z = lerpf(camera.rotation.z, -input.x * 0.07, 5.0 * dt)
	camera.fov = lerpf(camera.fov, 75.0 + ski_speed * 0.7, 3.0 * dt)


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
	elif mode != Mode.FROZEN:
		var from := camera.global_position
		var query := PhysicsRayQueryParameters3D.create(from, from - camera.global_basis.z * 6.0, 1 | Interactable.LAYER)
		query.collide_with_areas = true
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.collider is Interactable:
			var it := hit.collider as Interactable
			if it.enabled and from.distance_to(hit.position) <= it.reach:
				best = it
	target = best
	var text := best.prompt if best else ""
	if text != _shown:
		_shown = text
		Game.prompt_changed.emit(text)
