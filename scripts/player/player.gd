class_name Player
extends CharacterBody3D
## Joueur local, vu de l'intérieur, de dos ou de face : à pied, à ski, caché,
## immobilisé, renversé (ragdoll) ou mort.

var _eater: Noel ## Celui qui est en train de m'engloutir.
enum Mode { WALK, SKI, HIDDEN, FROZEN, DOWN, DEAD, RIDE, SIT }

## À pied, tout vient de Stride. À ski, on tombe plus doucement.
const GRAVITY := Stride.PULL * Stride.RATE * Stride.RATE
const WALK_SPEED := Stride.WALK_SPEED
const RUN_SPEED := Stride.RUN_SPEED
const JUMP_SPEED := Stride.JUMP * Stride.RATE
const SKI_GRAVITY := 18.0
const SKI_JUMP := 5.4
const EDGE := 0.6 ## Accroupi, on ne tombe pas d'un bord plus haut que cela.
const UNHURT := 500 ## Millisecondes entre deux reculs.
const DOUBLE_TAP := 320 ## Millisecondes entre deux sauts pour s'envoler, ou deux accroupissements pour glisser.
const FLY_SPEED := 9.0
const FLY_FAST := 18.0
const CLIMB_SPEED := 7.0
const MAX_SKI_SPEED := 17.0
const SKI_BOOST := 11.0 ## Ce qu'un dash en l'air donne, au plus, à qui est lent.
const DOOR_CONTACT := 0.55 ## Distance à laquelle on est collé à une porte.
const DAMAGE := Punch.DAMAGE
const REVIVE_TIME := 3.0
const BLAST_DAMAGE := 80.0
const WALL_PUSH := 8.0 ## Élan pris contre un mur.
const VEHICLE_REACH := 3.4
const BACK_SPEED := WALK_SPEED / 2.0 ## À reculons, sur les skis.
const ZOOM := 0.3 ## Champ de vision pendant le zoom, par rapport au réglage.
const ZOOM_NEAR := 0.05 ## Le plus fort et le plus faible zoom à la molette.
const ZOOM_FAR := 0.8
const HURLED := 11.0 ## Élan qui renverse quand un gravity gun lâche quelqu'un, en m/s.
const POWER_MIN := 2.5 ## Grossissement de la lunette du sniper.
const POWER_MAX := 12.0
const TOUCH := 0.62 ## Deux personnes debout ne s'approchent pas davantage, en mètres.
const PART := 2.4 ## Vitesse à laquelle on se dégage de quelqu'un, en m/s.
const TAP := 0.35 ## Plus court, « Agir » traîne le corps au lieu de le réanimer.
const STATE_EVERY := 3 ## Envoi réseau toutes les 3 images physiques (20 Hz).

var level: Level
var mode := Mode.WALK
var camera := Camera3D.new() ## Les yeux : c'est elle qui vise, dans toutes les vues.
var outer := Camera3D.new() ## Vue à la troisième personne.
var figure: Figure
var _tag := NameTag.new() ## Mon pseudo, si je veux le voir.
var _worn: Array[int] = [] ## Ce que porte figure, pour le comparer à ma tenue.
var dragging: Corpse
var reviving: Corpse
var _help := 0.0
var speed_factor := 1.0
var winded: bool:
	get:
		return _winded
var stamina := 1.0
var ski_speed := 0.0
var crouching := false
var _stepped := 0 ## Dernier pas de jeu, en ms.
var cramped := false ## Dans un conduit : on y rampe, qu'on le veuille ou non.
## Mode créatif seulement. En vol, on passe à travers les murs.
var flying := false:
	set(value):
		flying = value
		collision_mask = 0 if value else 1
var _firm := Vector3.INF ## Dernier endroit où l'on tenait debout.
var _widen := 0.0 ## Champ de vision en plus, avec la vitesse.
var _zoom := ZOOM
var scoped := false ## L'œil dans la lunette du sniper.
var power := 4.0 ## Son grossissement.
var sway := Vector2.ZERO ## Elle bouge avec la respiration.
var _kick := 0.0 ## Recul de l'arme tenue, de 1 à 0.
var _shod := false ## Des skis aux pieds, même s'ils ne servent pas ici.

var vehicle: Vehicle
var seat := 0
var _on_foot := Mode.WALK ## Mode à reprendre en descendant.
var _close := false ## En véhicule : vue depuis le siège.
var _heading := 0.0 ## Direction du véhicule à l'image précédente.
var cold := false ## Active la buée.
var target: Interactable
var hide_spot: Interactable
var padded := false ## Lâché d'une aile ou d'un traîneau : la neige amortit.
var disguised := false ## En tenue de policier : les gardiens ne se méfient pas.
var invisible := false ## Grâce à la cape : ni les autres ni le Père Noël ne me voient.
var _leap := false
var _hopping := false ## « Sauter » reste enfoncé : on repart dès qu'on touche le sol.
var _slide := 0.0 ## Secondes pendant lesquelles l'élan d'un coup ou d'un mur l'emporte.
var _last_wall := Vector3.ZERO ## Dernier mur poussé : il en faut un autre avant de recommencer.
var _reload := 0.0
var _hands: Array[Node3D] = [null, null]
var _in_hands: Array[String] = ["", ""]
var _ghostly := false ## Mes mains sont déjà à moitié transparentes.
var _tow := Vector3.ZERO ## Où m'emmène un gravity gun.
var _tow_left := 0.0
var dash := Dash.new() ## Roulade et dash.
var bench: Seat ## Où je suis assis.
var _spot := Vector3.ZERO ## Et à quelle place.
var _beat := 0 ## Image du temps en cours, voir Stride.
var _grounded := false ## Les pieds au sol au temps d'avant.
var _dart := false ## « Avancer » pressé deux fois : on court.
var _last_forward := -9999
var _knocked_at := -9999
var skid := Skid.new() ## Glissade au sol.
var dust := Dust.new()
var _shaker := Shake.new()
var _tilt := 0.0 ## Inclinaison de la vue, dans un virage ou une glissade.
var _above := 0.0 ## De dos, la caméra reste haute quand on glisse allongé.
var _last_jump := -9999
var _last_crouch := -9999
var _fast_before := 0.0 ## Vitesse du véhicule à l'image précédente.
var _pitch := 0.0
var _step := 0.0
var _winded := false
var _skis: MeshInstance3D
var _spray: CPUParticles3D
var _breath: CPUParticles3D
var _breath_in := 1.5
var _shown := ""
var _tick := 0
var _before := Mode.WALK
var _grace := 0.0
var foe: Array = [] ## Qui recevrait mon coup : voir _seek_foe().
var _punch_wait := 0.0 ## Secondes avant que le prochain coup soit chargé.
var _portal_wait := 0.0
var _sprinting := false
var _jumped := false ## En l'air à cause d'un saut, et non d'une chute.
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
	_skis = MeshInstance3D.new()
	_skis.mesh = LowPoly.asset("skis")
	_skis.position = Vector3(0, 0.03, -0.75)
	add_child(_skis)
	_skis.visible = false
	_spray = Fx.spray(self, 40)
	add_child(dust)
	_breath = Fx.breath(camera, Vector3(0, -0.2, -0.4))
	_dress()
	_worn = Net.look(Net.me())
	_make_arm()
	_tag.position.y = 2.25
	_tag.visible = false
	add_child(_tag)
	_name_me()
	Net.roster_changed.connect(_name_me)


func _name_me() -> void:
	_tag.say(Net.title(Net.me()), Look.coat(Net.look(Net.me())).lightened(0.3), Net.is_admin(Net.me()), Net.tier(Net.me()))


## Met ou enlève la capuche de mon sweat.
func toggle_hood() -> void:
	if (figure as Hero).can_hood() and mode not in [Mode.DOWN, Mode.DEAD]:
		Game.hooded = not Game.hooded
		(figure as Hero).hood(Game.hooded)


func _make_arm() -> void:
	var arm := LowPoly.new()
	arm.cyl(0.05, 0.07, 0.5, Vector3(0, 0, 0.25), Look.coat(Net.look(Net.me())), 7, Vector3(PI / 2, 0, 0))
	arm.ball(0.07, Vector3(0, 0, -0.04), Look.glove(Net.look(Net.me())))
	_arm = arm.node(camera)
	_arm.visible = false


## Une nouvelle tenue, choisie pendant la pause.
func change_clothes() -> void:
	if figure.down:
		return # Il l'aura en se relevant.
	_worn = Net.look(Net.me())
	(figure as Hero).dye(_worn)
	_tag.say(Net.title(Net.me()), Look.coat(_worn).lightened(0.3), Net.is_admin(Net.me()), Net.tier(Net.me()))
	_arm.queue_free()
	_make_arm()


func _dress() -> void:
	figure = Figure.dressed(Net.look(Net.me()), true)
	figure.show_skis(false)
	(figure as Hero).hood(Game.hooded, true)
	figure.visible = false
	figure.anchor = func(where: Vector3) -> void:
		global_position = _floor(where)
		figure.transform = Transform3D.IDENTITY
	figure.recovered.connect(func() -> void:
		_grace = 1.0
		set_mode(_before))
	figure.crashed.connect(func(speed: float) -> void: _crash(speed))
	add_child(figure)


func _floor(where: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(where + Vector3.UP * 0.4, where + Vector3.DOWN * 4.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return where if hit.is_empty() else hit.position + Vector3.UP * 0.03


func feet() -> Vector3:
	return global_position


func eye() -> Vector3:
	return camera.global_position


## Il court : même en policier, cela se remarque.
func hurried() -> bool:
	return _pace() > (WALK_SPEED + RUN_SPEED) / 2.0



## Moi seul me vois, à moitié transparent : sous la cape, ou caché (vanish).
func unseen() -> bool:
	return invisible or Net.is_vanished(Net.me())


func set_mode(value: Mode) -> void:
	if flying and value not in [Mode.WALK, Mode.SKI]:
		land(true)
	if value != Mode.RIDE:
		(figure as Hero).show_wing(false)
		figure.leave()
		figure.headless(false)
	if vehicle and value != Mode.RIDE:
		_let_go()
	if value != Mode.SIT:
		bench = null
	mode = value
	scoped = false
	skid.stop()
	dash.stop()
	if value != Mode.DOWN and figure.down:
		figure.reset()
	if value != Mode.DOWN: # Renversé, on garde ses skis aux pieds.
		figure.show_skis(value == Mode.SKI)
	if value != Mode.WALK:
		dragging = null
	reviving = null
	if value != Mode.DEAD:
		_watched = null
	velocity = Vector3.ZERO
	ski_speed = 0.0
	_sprinting = false
	_jumped = false
	_skis.visible = value == Mode.SKI
	_spray.emitting = false


func place(xf: Transform3D) -> void:
	global_position = xf.origin
	rotation = Vector3(0, xf.basis.get_euler().y, 0)
	_pitch = 0.0
	camera.rotation = Vector3.ZERO
	velocity = Vector3.ZERO


## Mon corps si je suis renversé, sinon null.
func limp() -> Figure:
	return figure if mode == Mode.DOWN and figure.limp() else null


## S'asseoir à cette place.
func sit(on: Seat, spot: Vector3) -> void:
	if mode not in [Mode.WALK, Mode.SKI]:
		return
	set_mode(Mode.SIT)
	bench = on
	_spot = spot
	crouching = false
	rotation.y = on.global_rotation.y
	_pitch = 0.0
	camera.rotation = Vector3.ZERO
	_last_jump = -9999
	if not level.belted:
		Game.say("Avance ou saute pour te relever.")


## Baisse ou lève les yeux d'un coup.
func look_down(angle: float) -> void:
	_pitch = angle


## Se relever, devant le siège s'il y a la place.
func stand() -> void:
	if mode != Mode.SIT:
		return
	var from := bench if is_instance_valid(bench) else null
	var here := global_position + Vector3.UP * (Seat.HIP + 0.05)
	set_mode(standing())
	global_position = here
	if from:
		var out := from.front(_spot) - here
		var hit := move_and_collide(Vector3(out.x, 0, out.z), true)
		global_position += Vector3(out.x, 0, out.z) if hit == null else hit.get_travel()


func _sit(dt: float) -> void:
	if not is_instance_valid(bench) or (Game.move_vector().length() > 0.4 and not level.belted):
		stand()
		return
	global_position = bench.feet_at(_spot)
	velocity = Vector3.ZERO
	camera.position.y = lerpf(camera.position.y, 1.55, 10.0 * dt)
	_tilt = lerpf(_tilt, 0.0, 8.0 * dt)
	_widen = 0.0


## Projeté par un autre joueur : même ragdoll et même durée que les passants.
func knock(impulse: Vector3) -> bool:
	if _grace <= 0.0:
		stand()
	if mode not in [Mode.WALK, Mode.SKI] or _grace > 0.0 or Net.is_vanished(Net.me()):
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


## Entre les mains du Père Noël : je vois sa tête grossir, puis plus rien.
func be_eaten(by: Noel) -> void:
	_eater = by


func _stare(dt: float) -> void:
	if not is_instance_valid(_eater) or mode != Mode.FROZEN:
		_eater = null
		camera.transform = Transform3D(Basis(Vector3.RIGHT, _pitch), Vector3.UP * 1.55)
		return
	var ahead := -_eater.global_basis.z
	var face := _eater.head().global_position
	var place := _eater.hands() + ahead * 0.35 + Vector3.UP * 0.12
	if _eater.eating < Noel.MEAL - Noel.GULP + 0.2: # Sa tête vient à moi.
		place = _eater.global_position + ahead * 0.95 + Vector3.UP * 1.75
	camera.global_position = camera.global_position.lerp(place, minf(1.0, 7.0 * dt))
	if camera.global_position.distance_to(face) > 0.2:
		camera.look_at(face)


func rise(at: Vector3) -> void:
	set_mode(standing())
	global_position = at + Vector3.UP * 0.05
	Game.health = Game.MAX_HEALTH / 2.0
	_grace = 2.0


## Sur la neige, les skis portés à la place des bottes font skier.
func standing() -> Mode:
	return Mode.SKI if _shod and level.snowy else Mode.WALK


## Arrive skis aux pieds là où il n'y a pas de neige, sans qu'on le lui rappelle.
func wear_quietly() -> void:
	_shod = Game.slots[Game.GEAR + 3] == Game.SKIS


## Suit la case des bottes : on chausse et on déchausse depuis l'inventaire.
func _strap() -> void:
	var shod: bool = Game.slots[Game.GEAR + 3] == Game.SKIS
	if shod and not _shod and not level.snowy:
		Game.say("Sans neige, les skis ne servent à rien.")
	_shod = shod
	if mode in [Mode.WALK, Mode.SKI] and mode != standing():
		var pace := velocity
		set_mode(standing())
		velocity = pace


## Un coup reçu : il fait mal et repousse, mais ne renverse qu'à 0 % de vie.
## impulse : voir Stride.knock.
func hurt(impulse: Vector3, amount := DAMAGE) -> void:
	if mode not in [Mode.WALK, Mode.SKI, Mode.DOWN, Mode.SIT] or _grace > 0.0 or Net.is_creative(Net.me()) or Net.is_vanished(Net.me()):
		return
	stand()
	var pieces := 0
	for i in 4:
		pieces += (Game.worn() >> i) & 1
	Game.hurt(amount * (1.0 - Game.GUARD * pieces))
	figure.redden()
	shake(0.8)
	if Game.health <= 0.0:
		Net.share("fell", [Stride.hurl(impulse)], true)
	elif mode != Mode.DOWN and not impulse.is_zero_approx():
		_recoil_from(impulse)


## Repoussé comme dans Minecraft. Des coups trop rapprochés ne s'ajoutent pas.
func _recoil_from(impulse: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now - _knocked_at < UNHURT:
		return
	_knocked_at = now
	dash.stop()
	skid.stop()
	velocity = Stride.knock(velocity, impulse, is_on_floor() and not _leap)
	_slide = 0.5
	_beat = 1 # Le coup compte en entier avant d'être freiné.
	if mode == Mode.SKI: # On y retombe plus lentement : moins haut suffit.
		velocity.y = minf(velocity.y, SKI_JUMP)


## Tombé de haut, debout ou renversé : on perd de la vie.
func _crash(speed: float) -> void:
	if padded:
		return
	var amount := Fall.landing(speed) if mode == Mode.WALK else Fall.damage(speed)
	if amount > 0.0:
		hurt(Vector3.ZERO, amount)


## Pris dans l'explosion d'un obus.
func blow(push: Vector3) -> void:
	stand()
	if mode not in [Mode.WALK, Mode.SKI]:
		return
	hurt(Vector3.ZERO, BLAST_DAMAGE)
	if Game.health > 0.0 and knock(push):
		shake(1.0)


## De 0, juste après un coup, à 1, quand le suivant est chargé.
func charge() -> float:
	return 1.0 - clampf(_punch_wait / Punch.FULL, 0.0, 1.0)


## En redescendant d'un saut, un coup est critique.
func plunging() -> bool:
	return _jumped and not flying and not is_on_floor() and velocity.y < 0.0


## Avec ces armes, « Taper » tire.
func _boxes() -> bool:
	return holding() not in [Game.PORTALS, Game.SNIPER, Game.LOTUS, Game.GRAVITY, Game.BALL]


func punch() -> void:
	if mode not in [Mode.WALK, Mode.SKI]:
		return
	var full := charge() >= 1.0
	var critical := plunging()
	var blow := [Punch.damage(charge(), critical), critical]
	_punch_wait = Punch.FULL
	figure.punch()
	Net.share("punch")
	var struck_one := _seek_foe()
	if not struck_one.is_empty():
		var hard := full and _sprinting
		var foe_at: Vector3 = (struck_one[0] as Avatar).global_position if struck_one[0] is Avatar else struck_one[2]
		var toward := foe_at - global_position
		if Vector2(toward.x, toward.z).length() < 0.05:
			toward = -global_basis.z
		var push := Punch.push(toward, hard)
		if hard: # Un coup donné en courant nous arrête.
			velocity = Vector3(velocity.x * Stride.BRAKE, velocity.y, velocity.z * Stride.BRAKE)
			_sprinting = false
		if struck_one[0] is Avatar:
			Net.share("hit", [(struck_one[0] as Avatar).peer, push] + blow, true)
		else:
			Net.request("npc_hit", struck_one + [push] + blow)
		return
	var hit := _aim(8.0, 1 | Interactable.LAYER)
	if hit.is_empty() or eye().distance_to(hit.position) > VEHICLE_REACH:
		return
	var struck: Node = hit.collider if hit.collider is Vehicle else hit.collider.get_parent()
	if struck is Vehicle:
		Net.request("strike", [(struck as Vehicle).id] + blow)


## Le plus proche de ceux que mon coup toucherait : [Avatar] pour un joueur,
## [sorte, numéro, position] pour un passant, [] s'il n'y a personne.
func _seek_foe() -> Array:
	var best: Avatar
	for node in get_tree().get_nodes_in_group("avatars"):
		var other := node as Avatar
		if other.can_fall() and can_hit(other.global_position, other.eye()) and (best == null or other.global_position.distance_to(global_position) < best.global_position.distance_to(global_position)):
			best = other
	var passer := level.npc_facing(self) if level else []
	if best and (passer.is_empty() or best.global_position.distance_to(global_position) <= global_position.distance_to(passer[2])):
		return [best]
	return passer


## À trois mètres au plus, sous le viseur ou tout près, et sans mur entre les deux.
func can_hit(feet_at: Vector3, eyes: Vector3) -> bool:
	if feet_at.distance_to(global_position) > Punch.REACH:
		return false
	var line := sight_line()
	var near := Geometry3D.get_closest_points_between_segments(line[0], line[0] + line[1] * (Punch.REACH + 1.0), feet_at + Vector3.UP * 0.25, eyes + Vector3.UP * 0.35)
	if near[0].distance_to(near[1]) > Punch.WIDE:
		return false
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye(), eyes, 1)).is_empty()


## Contre un mur, en l'air : on repart de l'autre côté, et vers le haut.
func _wall_jump() -> void:
	for i in 8:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		var wall := move_and_collide(way * 0.3, true)
		if wall == null or absf(wall.get_normal().y) > 0.3:
			continue
		var out := Vector3(wall.get_normal().x, 0, wall.get_normal().z).normalized()
		if out.dot(_last_wall) > 0.7:
			continue
		_last_wall = out
		_jumped = true
		velocity = out * WALL_PUSH + Vector3.UP * JUMP_SPEED
		_beat = 1
		dust.puff(0.6)
		Game.noise(global_position, 7.0)
		return


## « Tab » : au sol une roulade, en l'air un dash. À ski, seulement en l'air.
func tumble() -> void:
	if mode not in [Mode.WALK, Mode.SKI] or flying or dragging or _tow_left > 0.0:
		return
	var grounded := is_on_floor() and not _leap
	if mode == Mode.SKI and grounded:
		return
	var input := Game.move_vector()
	var toward := basis * Vector3(input.x, 0, input.y) if input.length() > 0.3 else -basis.z
	if not dash.start(toward, grounded):
		return
	skid.stop()
	dust.puff(0.8)
	if not grounded and not invisible and not Net.is_vanished(Net.me()):
		Boom.create(get_parent(), self, dash.way)
	Game.rumble(0.3, 0.12)
	Game.noise(global_position, 9.0 if grounded else 6.0)


## Une image de roulade ou de dash.
func _dash(dt: float) -> void:
	crouching = false
	var rolling := dash.kind == Dash.ROLL
	var flat := dash.step(dt) * speed_factor
	velocity = Vector3(flat.x, _fall(dt, 4.0) if rolling else 0.0, flat.z)
	_advance()
	if is_on_wall() and get_wall_normal().dot(flat) < -0.5 * flat.length():
		dash.stop()
	if mode == Mode.SKI:
		ski_speed = clampf(maxf(ski_speed, minf(flat.dot(-basis.z), SKI_BOOST)), 0.0, MAX_SKI_SPEED)
	elif dash.kind == Dash.NONE: # On repart à sa vitesse de course.
		velocity = Vector3(flat.x, velocity.y, flat.z).limit_length(RUN_SPEED * speed_factor)
	_beat = 0
	_grounded = is_on_floor()
	camera.position.y = lerpf(camera.position.y, 0.75 if rolling else 1.5, 14.0 * dt)
	_widen = 14.0 if rolling else 26.0
	_shaker.rumble(0.35 if not scoped else 0.03)
	_tilt = lerpf(_tilt, 0.0, 8.0 * dt)


## Un saut ; en créatif, deux sauts rapprochés font voler ou retomber.
func jump() -> void:
	if mode == Mode.SIT:
		if not level.belted:
			stand()
		return
	if mode not in [Mode.WALK, Mode.SKI]:
		return
	var now := Time.get_ticks_msec()
	if Net.is_creative(Net.me()) and now - _last_jump < DOUBLE_TAP:
		_leap = false
		_last_jump = -9999
		_hopping = false
		if flying:
			land()
			return
		flying = true
		ski_speed = 0.0
		dragging = null
		return
	_last_jump = now
	_hopping = not flying
	if dash.kind != Dash.NONE and not flying:
		return
	if not flying and is_on_floor() and dragging == null:
		_spring()
	elif not flying and not is_on_floor() and dragging == null and mode == Mode.WALK:
		if not open_wing():
			_wall_jump()


func _spring() -> void:
	_leap = true
	figure.hop()
	dust.puff(0.6)
	if skid.on: # On garde l'élan de la glissade.
		skid.stop()
	Game.noise(global_position, 6.0)


## Dans le vide, sauter encore ouvre l'aile que l'on porte.
func open_wing() -> bool:
	if not level.flyable or not (level.lent or Net.is_creative(Net.me()) or Game.slots[Game.GEAR + 1] == Game.GLIDER):
		return false
	if _floor(global_position).distance_to(global_position) < 0.01 or global_position.y - _floor(global_position).y > 2.5:
		Net.request("wing", [global_position, rotation.y])
		return true
	return false


## Sauter en boucle tant que la touche reste enfoncée.
func _hop() -> void:
	_hopping = _hopping and Game.held("jump") and not flying and mode in [Mode.WALK, Mode.SKI]
	if _hopping and not _leap and is_on_floor() and velocity.y <= 0.5 and dash.kind == Dash.NONE and dragging == null and _tow_left <= 0.0:
		_spring()


## Deux pressions rapprochées : une glissade. Une de plus l'arrête.
func _crouch_tap() -> void:
	var now := Time.get_ticks_msec()
	var twice := now - _last_crouch < DOUBLE_TAP
	_last_crouch = now
	if skid.on:
		if skid.time > 0.25:
			skid.stop()
	elif twice and dash.kind == Dash.NONE and mode == Mode.WALK and not flying and is_on_floor() and dragging == null:
		_last_crouch = -9999
		var flat := Vector3(velocity.x, 0, velocity.z)
		var input := Game.move_vector()
		var toward := basis * Vector3(input.x, 0, input.y) if input.length() > 0.3 else -basis.z
		skid.start(flat if flat.length() > WALK_SPEED else toward, maxf(flat.length(), WALK_SPEED * speed_factor))
		Game.noise(global_position, 9.0)


## Arrête le vol. Dans un mur ou sans rien dessous, on reste en l'air ; si on y
## est forcé, on revient là où l'on tenait debout.
func land(forced := false) -> void:
	if not flying:
		return
	var here := global_position
	var below := PhysicsRayQueryParameters3D.create(here + Vector3.UP * 0.9, here + Vector3.DOWN * 400.0, 1)
	var shape := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = 0.28
	body.height = 1.5
	shape.shape = body
	shape.transform = Transform3D(Basis.IDENTITY, here + Vector3.UP * 0.95)
	shape.collision_mask = 1
	var space := get_world_3d().direct_space_state
	if space.intersect_ray(below).is_empty() or not space.intersect_shape(shape, 1).is_empty():
		if not forced:
			Game.say("Impossible de se poser ici.")
			return
		if _firm != Vector3.INF:
			global_position = _firm
	velocity = Vector3.ZERO
	flying = false


## Monté : on suit le siège. Le premier conduit.
func ride(what: Vehicle, place_index: int) -> void:
	if mode not in [Mode.WALK, Mode.SKI]:
		Net.request("leave")
		return
	flying = false
	_on_foot = mode
	set_mode(Mode.RIDE)
	vehicle = what
	seat = place_index
	crouching = false
	_heading = what.rotation.y
	rotation.y = _heading
	_pitch = -0.1
	Game.start_tilt(true)
	var off := "Quitter" if Game.touch else Controls.name_of("crouch")
	var text := "%s : descendre du véhicule." % off
	if seat == 0 and Game.touch:
		text = "Incline le téléphone pour tourner, joystick pour avancer.\n" + text
	if what.kind == Vehicle.WING:
		text = "Avancer : piquer.  Reculer : cabrer.\nDeux fois %s : lâcher l'aile." % off
	elif seat == 0 and what.flies():
		text += "\n%s et %s : hauteur." % (["Monter", "Baisser"] if Game.touch else [Controls.name_of("jump"), Controls.name_of("run")])
	if seat == 0 and what.beams:
		text += "\n%s : phares." % ("Phares" if Game.touch else Controls.name_of("lights"))
	if seat == 0 and what.armed():
		text += "\n%s : tirer." % ("Tirer" if Game.touch else Controls.name_of("hit"))
	Game.say(text)


## Se séparer du véhicule, sans changer de mode : les autres sont prévenus.
func _let_go() -> void:
	if vehicle:
		vehicle.from_inside(false)
	var left := vehicle
	vehicle = null
	_tilt = 0.0
	rotation = Vector3(0, rotation.y, 0)
	Game.start_tilt(false)
	if left.riders.has(Net.me()):
		Net.request("leave", [left.global_position, left.rotation] if seat == 0 else [])


## Descendre à côté, là où il y a la place ; en l'air et en créatif, on vole.
func get_off() -> void:
	if vehicle == null:
		return
	var from := vehicle
	if from.kind == Vehicle.WING:
		var pace := from.velocity
		var landed := from.is_on_floor()
		set_mode(Mode.WALK)
		global_position = from.global_position + Vector3.UP * 0.1
		velocity = Vector3.ZERO if landed else pace
		padded = not landed
		if not landed and level.landings:
			level.landings.drop(pace)
		return
	var size: Vector3 = from.spec.size
	var body := CapsuleShape3D.new()
	body.radius = 0.32
	body.height = 1.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = 1
	var space := get_world_3d().direct_space_state
	var spot := from.global_position + Vector3.UP * (size.y + 0.3)
	var side := Basis(Vector3.UP, from.rotation.y)
	for way: Vector3 in [Vector3(-size.x / 2 - 0.6, 0, 0), Vector3(size.x / 2 + 0.6, 0, 0), Vector3(0, 0, size.z / 2 + 0.7), Vector3(0, 0, -size.z / 2 - 0.7)]:
		var at := _floor(from.global_position + side * way + Vector3.UP)
		query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.95)
		if space.intersect_shape(query, 1).is_empty():
			spot = at
			break
	var high := not from.is_on_floor() and _floor(from.global_position).distance_to(from.global_position) < 0.01
	var push := from.velocity
	set_mode(_on_foot)
	global_position = spot
	if high and Net.is_creative(Net.me()):
		flying = true
	elif high:
		velocity = push


func _ride(dt: float) -> void:
	if not is_instance_valid(vehicle):
		vehicle = null
		set_mode(_on_foot)
		return
	if seat == 0:
		var lift := float(Game.held("jump")) - float(Game.held("run"))
		vehicle.drive(dt, Game.steer(), -Game.move_vector().y, lift)
		if vehicle.armed():
			vehicle.aim_at(_sight())
		if vehicle.kind == Vehicle.WING:
			if vehicle.is_on_floor():
				get_off()
				return
		else:
			_run_over()
	global_position = vehicle.seat_at(seat).origin
	velocity = vehicle.velocity
	rotation.y += angle_difference(_heading, vehicle.rotation.y)
	_heading = vehicle.rotation.y
	camera.position.y = 1.68 * vehicle.fit() if vehicle.spec.has("car") else 1.55
	_widen = absf(vehicle.speed) * 0.5
	_shaker.rumble(minf(1.0, absf(vehicle.speed) / 28.0) * (1.0 if vehicle.spec.has("loud") else 0.45))
	if _fast_before - absf(vehicle.speed) > 4.0: # Freiné net : on a percuté quelque chose.
		shake(minf(1.0, (_fast_before - absf(vehicle.speed)) / 14.0))
	_fast_before = absf(vehicle.speed)


## Le point au centre de l'écran, au-delà de son propre véhicule.
func _sight() -> Vector3:
	var eyes := outer if outer.current else camera
	var ahead := -eyes.global_basis.z
	var from := eyes.global_position + ahead * maxf(0.0, (vehicle.global_position - eyes.global_position).dot(ahead))
	var query := PhysicsRayQueryParameters3D.create(from, from + ahead * 250.0, 1, [vehicle.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return from + ahead * 250.0 if hit.is_empty() else hit.position


func _fire() -> void:
	if vehicle == null or seat != 0 or not vehicle.armed() or _reload > 0.0:
		return
	_reload = Vehicles.RELOAD / 1000.0
	shake(0.5)
	Game.rumble(0.7, 0.2)
	Net.request("fire", [vehicle.muzzle(), _sight()])


## Renverser quelqu'un, comme à ski.
func _run_over() -> void:
	if absf(vehicle.speed) < Vehicles.HARSH or _tick % 2 != 0 or Net.is_vanished(Net.me()):
		return
	var ahead := -vehicle.global_basis.z * signf(vehicle.speed)
	var push := ahead * minf(absf(vehicle.speed), 16.0) * 0.8 + Vector3.UP * 4.0
	for node in get_tree().get_nodes_in_group("avatars"):
		var other := node as Avatar
		if other.can_fall() and vehicle.push_out(other.global_position) != Vector3.ZERO:
			Net.share("bump", [other.peer, push], true)
	if vehicle.get_parent().level.has_method("run_down"):
		vehicle.get_parent().level.run_down(vehicle, push)


## La case de l'objet qui sert : la main droite d'abord, sinon la gauche.
func tool() -> int:
	for slot: int in [Game.selected, Game.OFFHAND]:
		var item := Game.slots[slot]
		if item in Loot.GUNS or item in Game.VEHICLES or item in [Game.JAR, Game.BALL] or Game.piece_of(item) >= 0:
			return slot
	return Game.selected


func holding_in(slot: int) -> String:
	return Game.slots[slot] if mode in [Mode.WALK, Mode.SKI] else ""


## L'objet qui sert, "" si les mains sont prises ailleurs.
func holding() -> String:
	return Game.slots[tool()] if mode in [Mode.WALK, Mode.SKI] else ""


func holds_vehicle() -> bool:
	return Game.slots[tool()] in Game.VEHICLES


## Pose le véhicule tenu sur le sol visé, assez loin pour ne pas être dedans.
func _park() -> void:
	var kind: String = Game.slots[tool()]
	var length: float = Vehicle.KINDS[kind].size.z
	var hit := _aim(10.0, 1)
	if hit.is_empty() or hit.normal.y < 0.5:
		Game.say("Vise le sol pour poser le véhicule.")
		return
	var ahead := -global_basis.z
	var far := Vector2(hit.position.x - global_position.x, hit.position.z - global_position.z).length()
	var at := global_position + ahead * maxf(far, length / 2.0 + 1.0)
	at.y = hit.position.y
	var space := get_world_3d().direct_space_state
	var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 5.0, 1))
	var fits := not under.is_empty()
	if fits:
		at = under.position + Vector3.UP * 0.05
		var tilt := Vehicle.slope(space, kind, at, rotation.y)
		var query := PhysicsShapeQueryParameters3D.new()
		var hull := Vehicle.hull(kind)
		hull.radius *= 0.85
		query.shape = hull
		query.transform = Transform3D(Basis.from_euler(Vector3(tilt, rotation.y, 0)), at) * Vehicle.hull_at(kind, 0.3)
		query.collision_mask = 1
		fits = space.intersect_shape(query, 1).is_empty()
	if fits:
		Net.request("park", [Game.VEHICLES.find(kind), at, rotation.y])
	else:
		Game.say("Pas assez de place ici.")



## Pistolet à portails : 0 orange, 1 bleu. Le portail se pose où l'on vise.
func shoot(color: int) -> void:
	var hit := _aim(80.0, 1)
	_portal_wait = 0.25
	if hit.is_empty() or not hit.collider is StaticBody3D:
		return
	Net.share("portal", [color, hit.position, hit.normal], true)


## Départ et direction du regard au centre de l'écran, dans toutes les vues.
func sight_line() -> Array[Vector3]:
	var from := camera.global_position
	if outer.current and Game.view == 1:
		# De dos, on vise ce qui est au centre de l'écran, à partir du joueur.
		from = outer.global_position + ahead() * maxf(0.0, (from - outer.global_position).dot(ahead()))
	return [from, ahead()]


func ahead() -> Vector3:
	return -camera.global_basis.z


func _aim(far: float, mask: int) -> Dictionary:
	var line := sight_line()
	var query := PhysicsRayQueryParameters3D.create(line[0], line[0] + line[1] * far, mask)
	query.collide_with_areas = mask != 1
	return get_world_3d().direct_space_state.intersect_ray(query)


## Mon personnage, tel qu'on le voit.
func shape() -> Figure:
	return figure


## Le bout de ce que je tiens, d'où part un rayon ou une balle.
func muzzle() -> Vector3:
	if third_person():
		return figure.tip()
	for i in 2:
		if _hands[i] and Loot.TIPS.has(_in_hands[i]):
			return _hands[i].global_transform * (Loot.TIPS[_in_hands[i]] as Vector3)
	return camera.global_transform * Vector3(0.24, -0.2, -0.7)


## Les lucioles que je vise avec un bocal vide, -1 s'il n'y en a pas.
func _swarm() -> int:
	if holding() != Game.JAR or level.fireflies == null or dragging:
		return -1
	var line := sight_line()
	return level.fireflies.aimed(line[0], line[1])


func _fill_jar() -> void:
	var swarm := _swarm()
	if swarm >= 0:
		Net.request("catch", [swarm])
	else:
		Game.say("Approche-toi des lucioles et vise-les." if level.fireflies else "Les lucioles sortent la nuit, dans le village.")


## Clic droit avec le sniper : l'œil dans la lunette, puis dehors. Sans molette, au
## doigt ou à la manette, on passe d'abord par un plus fort grossissement.
func _peer_in(wheel_free: bool) -> void:
	if not scoped:
		scoped = true
		power = 4.0
	elif not wheel_free and power < 7.0:
		power = 8.0
	else:
		scoped = false


## Un tir. Sans la lunette, la balle part un peu à côté.
func _snipe() -> void:
	if _reload > 0.0 or mode not in [Mode.WALK, Mode.SKI]:
		return
	_reload = Shots.RELOAD / 1000.0
	var line := sight_line()
	var way := line[1]
	if not scoped:
		way = (way + camera.global_basis * Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.022).normalized()
	level.shots.fire(line[0], way)


## Lance la Ball tenue, un peu au-dessus de ce que je vise.
func _hurl() -> void:
	var index := level.loot.held(Net.me(), holding())
	if index < 0 or mode not in [Mode.WALK, Mode.SKI] or dragging:
		return
	var line := sight_line()
	var wall := _aim(0.7, 1)
	Net.request("hurl", [index, line[0] if wall else line[0] + line[1] * 0.5, line[1] * Ball.HURL + Vector3.UP * 2.0 + velocity * 0.5])
	figure.punch()


## Le coup est parti : l'arme se cabre et la vue saute.
func recoil() -> void:
	_kick = 1.0
	shake(0.6)
	Game.rumble(0.9, 0.25)
	_pitch = minf(1.3, _pitch + (0.035 / power if scoped else 0.03))
	figure.recoil()
	for thing in _hands:
		if thing is Rifle:
			(thing as Rifle).cycle()


## La lunette se range avec l'arme ; on y voit bouger sa propre respiration.
func _aim_down(dt: float) -> void:
	if scoped and (holding() not in Game.SNIPERS or _tow_left > 0.0 or level.downed.has(Net.me())):
		scoped = false
	var wide := 0.0
	if scoped:
		wide = (0.0011 if crouching else 0.0026) + 0.004 * minf(1.0, _pace() / WALK_SPEED)
	var beat := Time.get_ticks_msec() * 0.001
	sway = sway.lerp(Vector2(sin(beat * 0.9) + 0.4 * sin(beat * 2.3), 0.8 * sin(beat * 1.3 + 1.0)) * wide, minf(1.0, 6.0 * dt))
	if scoped or sway.length() > 0.00005:
		camera.rotation.x = _pitch + sway.y
		camera.rotation.y = sway.x
	elif mode != Mode.FROZEN:
		camera.rotation.y = 0.0
	_kick = move_toward(_kick, 0.0, 3.2 * dt)


## Le rayon s'éteint si on relâche le clic, ou si on range l'arme.
func _use_gravity() -> void:
	var gun := level.gravity
	if gun.on() and (holding() != Game.GRAVITY or (gun.holds[Net.me()].color == 0 and not Game.held("interact"))):
		gun.stop()


## Pris par le gravity gun d'un autre joueur : on le suit, sans pouvoir marcher.
func tow(feet_at: Vector3) -> void:
	stand()
	dash.stop()
	_tow = feet_at
	_tow_left = 0.35


## Lâché avec cet élan. Lancé fort, on tombe.
func toss(push: Vector3) -> void:
	_tow_left = 0.0
	if mode not in [Mode.WALK, Mode.SKI]:
		return
	velocity = push
	_beat = 1
	_slide = 1.2
	if push.length() > HURLED:
		knock(push)


func _towed(dt: float) -> void:
	_tow_left -= dt
	skid.stop()
	dragging = null
	ski_speed = 0.0
	_spray.emitting = false
	floor_snap_length = 0.0
	velocity = ((_tow - global_position) * 7.0).limit_length(24.0)
	move_and_slide()


## Sorti d'un portail : même élan, dans la nouvelle direction.
func warp(feet_at: Vector3, yaw: float, push: Vector3) -> void:
	global_position = feet_at
	rotation.y = yaw
	velocity = push
	_beat = 1
	skid.way = Vector3(push.x, 0, push.z).normalized()
	if mode == Mode.SKI:
		ski_speed = clampf(push.dot(-global_basis.z), 0.0, MAX_SKI_SPEED)


func shake(amount: float) -> void:
	_shaker.hit(amount)


## Une secousse venue de loin : de moins en moins forte jusqu'à reach.
func shake_from(where: Vector3, amount: float, reach: float) -> void:
	shake(amount * clampf(1.0 - where.distance_to(global_position) / reach, 0.0, 1.0))


## La molette règle d'abord ce qu'on est en train de faire. Faux si elle est
## libre : elle change alors de case.
func wheel(up: bool) -> bool:
	if scoped:
		power = clampf(power * (1.2 if up else 1.0 / 1.2), POWER_MIN, POWER_MAX)
		return true
	if Game.held("zoom"):
		_zoom = clampf(_zoom * (0.8 if up else 1.25), ZOOM_NEAR, ZOOM_FAR)
		return true
	return level.gravity.wheel(up)


func _unhandled_input(event: InputEvent) -> void:
	# Sur téléphone, un doigt imite aussi la souris : ce n'est pas un clic.
	if Game.ui_open or (event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION):
		return
	if event.is_action_pressed("forward") and not event.is_echo():
		var now := Time.get_ticks_msec()
		if now - _last_forward < DOUBLE_TAP and mode == Mode.WALK:
			_dart = true
		_last_forward = now
	if event.is_action_pressed("hood") and not event.is_echo():
		toggle_hood()
	if event is InputEventMouseMotion and Game.aiming():
		_glance((event as InputEventMouseMotion).relative)
	elif mode == Mode.RIDE:
		if event.is_action_pressed("crouch"):
			var twice := Time.get_ticks_msec() - _last_crouch < DOUBLE_TAP
			_last_crouch = Time.get_ticks_msec()
			if twice or vehicle == null or vehicle.kind != Vehicle.WING:
				get_off()
		elif event.is_action_pressed("hit") and (Game.touch or Game.aiming()):
			_fire()
		elif event.is_action_pressed("lights") and not event.is_echo():
			if seat == 0 and vehicle and vehicle.beams:
				Net.request("beam", [vehicle.id, not vehicle.beams.on])
		elif event.is_action_pressed("view"):
			_close = not _close
	elif event.is_action_pressed("interact"):
		# Au doigt ou à la manette, viser une porte l'ouvre quand même.
		var free := target == null or event is InputEventMouseButton
		if holding() == Game.PORTALS and free:
			shoot(1)
		elif holding() in Game.SNIPERS and free:
			_peer_in(event is InputEventMouseButton)
		elif holding() == Game.GRAVITY and (free or not target.auto):
			level.gravity.start(0)
		elif holding() == Game.JAR and (target == null or _swarm() >= 0):
			_fill_jar()
		else:
			interact()
	elif event.is_action_pressed("jump"):
		jump()
	elif event.is_action_pressed("dash"):
		tumble()
	elif event.is_action_pressed("crouch"):
		if mode == Mode.SIT and level.belted:
			var twice := Time.get_ticks_msec() - _last_crouch < DOUBLE_TAP
			_last_crouch = Time.get_ticks_msec()
			if twice:
				_last_crouch = -9999
				level.leap()
		elif mode == Mode.SIT:
			stand()
		else:
			_crouch_tap()
	elif event.is_action_pressed("view"):
		Game.view = (Game.view + 1) % 3

	elif event.is_action_pressed("hit") and (Game.touch or Game.aiming()):
		if holding() == Game.GRAVITY:
			level.gravity.toggle()
		elif holding() in Game.SNIPERS:
			_snipe()
		elif holding() == Game.BALL:
			_hurl()
		elif holding() != Game.PORTALS or (target and target.get_parent() is Vehicle):
			punch()
		elif _portal_wait <= 0.0:
			shoot(0)


func interact() -> void:
	if dragging:
		dragging = null
	elif mode == Mode.HIDDEN and hide_spot:
		hide_spot.use()
	elif mode == Mode.SIT and not level.seated_prompt().is_empty():
		level.seated_use()
	elif mode == Mode.SIT:
		if not level.belted:
			stand()
	elif mode in [Mode.WALK, Mode.SKI] and target and is_instance_valid(target):
		if target.get_parent() is Corpse and (target.get_parent() as Corpse).waiting():
			if Net.is_creative(Net.me()):
				(target.get_parent() as Corpse).ask_revive()
				return
			reviving = target.get_parent()
			_help = 0.0
		elif target.get_parent() is Corpse:
			dragging = target.get_parent() if mode == Mode.WALK else null
		else:
			target.use()
	elif mode in [Mode.WALK, Mode.SKI] and holds_vehicle():
		_park()
	elif mode in [Mode.WALK, Mode.SKI]:
		Game.equip(tool())


## La cape rend invisible tant qu'on la porte, sauf à terre.
func _hide_under_cape() -> void:
	var hidden: bool = Game.slots[Game.GEAR + 1] == Game.CAPE and mode not in [Mode.DOWN, Mode.DEAD]
	if hidden != invisible:
		invisible = hidden
		Game.say("Tu es invisible." if invisible else "Tu es de nouveau visible.")


## Les objets tenus, vus à la première personne : à droite, puis à gauche.
func _show_hands(third: bool) -> void:
	for i in 2:
		var item: String = Game.slots[Game.OFFHAND if i == 1 else Game.selected]
		if item != _in_hands[i]:
			_in_hands[i] = item
			if _hands[i]:
				_hands[i].queue_free()
				_hands[i] = null
			if not item.is_empty():
				_hands[i] = Loot.prop(item)
				camera.add_child(_hands[i])
				Figure.veil(_hands[i], _ghostly)
				_explain(item)
		if _hands[i]:
			_hands[i].visible = not third and mode in [Mode.WALK, Mode.SKI] and not scoped
			_hold(_hands[i], item, -1.0 if i == 1 else 1.0)


## Où se tient un objet devant les yeux ; side vaut -1 pour la main gauche.
func _hold(thing: Node3D, item: String, side: float) -> void:
	var gun := item in Loot.GUNS
	thing.position = Vector3(0.3 * side, -0.22, -0.5)
	thing.rotation = Vector3(0.15, -PI / 2 - 0.08 * side if gun else 0.5 * side, 0)
	thing.scale = Vector3.ONE * (0.65 if gun else 0.3)
	if item in [Game.JAR, Game.LIT_JAR]:
		thing.position = Vector3(0.25 * side, -0.165, -0.5)
		thing.rotation = Vector3(0.16, 0.4 * side, -0.07 * side)
		thing.scale = Vector3.ONE * 0.58
	elif item == Game.BALL:
		thing.position = Vector3(0.22 * side, -0.16, -0.46)
		thing.rotation = Vector3(-0.25, PI + 0.45 * side, 0) # Le bouton vers soi.
		thing.scale = Vector3.ONE * 0.72
	elif item in Game.SNIPERS:
		var back := _kick * _kick
		thing.position = Vector3(0.17 * side, -0.165 + 0.012 * back, -0.36 + 0.085 * back)
		thing.basis = Basis.from_euler(Vector3(0.11 * back, 0.035 * side, 0.02 * side)) * Basis(Vector3.UP, -PI / 2).scaled(Vector3.ONE * 0.8)
		if item == Game.LOTUS: # Sa crête monte plus haut : tenu plus bas, plus loin.
			thing.position += Vector3(0.03 * side, -0.045, -0.13)


## La première fois qu'on tient un objet qui a ses propres gestes, le jeu les dit.
func _explain(item: String) -> void:
	if item in Game.explained or mode not in [Mode.WALK, Mode.SKI]:
		return
	var first := "Taper" if Game.touch else Controls.name_of("hit")
	var second := "Agir" if Game.touch else Controls.name_of("interact")
	var text := ""
	match item:
		Game.GRAVITY:
			text = "%s, maintenu : rayon bleu, pour déplacer ce que tu vises.\n%s : rayon orange, qui tient tout seul." % [second, first]
			text += "" if Game.touch else "  Molette : distance."
		Game.SNIPER, Game.LOTUS:
			text = "%s : tirer.  %s : lunette.%s" % [first, second, "" if Game.touch else "\nMolette : grossir."]
		Game.JAR:
			text = "La nuit, vise des lucioles et %s : elles entrent dans le bocal." % ("touche « Agir »" if Game.touch else "appuie sur %s" % second)
		Game.BALL:
			text = "%s : lancer la Ball. Elle s'ouvre en vol." % first
		Game.LIT_JAR:
			text = "Il éclaire tant que tu le tiens, d'une main ou de l'autre."
	if not text.is_empty():
		Game.explained.append(item)
		Game.say(text)


## Où tombe un objet jeté : devant soi, sans traverser les murs.
func throw_point() -> Vector3:
	var chest := global_position + Vector3.UP * 1.1
	var ahead := -global_basis.z
	var query := PhysicsRayQueryParameters3D.create(chest, chest + ahead * 2.3, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var far := 2.0 if hit.is_empty() else maxf(0.0, chest.distance_to(hit.position) - 0.35)
	return _floor(global_position + ahead * far) + Vector3.UP * 0.13


func _glance(move: Vector2) -> void:
	_look(Game.glance(move, _stepped))


func _look(delta: Vector2) -> void:
	if mode == Mode.FROZEN:
		return
	if scoped:
		delta *= 1.3 / power
	elif Game.held("zoom"):
		delta *= _zoom * 1.2
	rotation.y -= delta.x
	_pitch = clampf(_pitch - delta.y, -1.3, 1.3)
	camera.rotation.x = _pitch


func _physics_process(dt: float) -> void:
	_stepped = Time.get_ticks_msec()
	if not Game.ui_open:
		_look(Game.look_delta * 0.005 * Game.sensitivity + Game.stick_look() * dt)
	if _eater:
		_stare(dt)
	_strap()
	_hide_under_cape()
	figure.wear(Game.worn() | (16 if Game.disguised() else 0))
	if Game.disguised() != disguised:
		disguised = not disguised
		Game.say("Te voilà en policier. En courant, tu te trahirais." if disguised else "Tu n'es plus déguisé.")
	_reload -= dt
	_slide -= dt
	_grace -= dt
	_punch_wait -= dt
	_portal_wait -= dt
	dash.wait(dt, is_on_floor())
	Game.look_delta = Vector2.ZERO
	_hop()
	match mode:
		Mode.WALK, Mode.SKI:
			floor_snap_length = 0.0 if flying else 0.8
			if _tow_left > 0.0:
				_towed(dt)
			elif flying:
				_fly(dt)
			elif dash.kind != Dash.NONE:
				_dash(dt)
			elif mode == Mode.WALK:
				_walk(dt)
			else:
				_ski(dt)
		Mode.RIDE:
			_ride(dt)
		Mode.SIT:
			_sit(dt)
		Mode.DOWN:
			if figure.body():
				global_position = _floor(figure.body().global_position)
	_use_gravity()
	_drag()
	_shove()
	_revive(dt)
	if mode != Mode.DEAD:
		Game.rest(dt)
	_aim_down(dt)
	_shaker.step(dt, _pace() if mode == Mode.WALK and is_on_floor() and not skid.on and not scoped else 0.0)
	_shaker.apply(camera, _tilt)
	if not Game.held("zoom"):
		_zoom = ZOOM
	var sight := Game.fov * _zoom if Game.held("zoom") else Game.fov + _widen
	if scoped:
		sight = rad_to_deg(2.0 * atan(tan(deg_to_rad(Game.fov) / 2.0) / power))
	camera.fov = lerpf(camera.fov, sight, minf(1.0, (14.0 if scoped or Game.held("zoom") or camera.fov < Game.fov * 0.95 else 3.0) * dt))
	if mode in [Mode.WALK, Mode.SKI] and not flying and is_on_floor():
		_firm = global_position
	dust.snowy = level != null and level.snowy
	dust.follow(mode == Mode.WALK and _sprinting and _pace() > WALK_SPEED, mode == Mode.WALK and (skid.on or dash.kind == Dash.ROLL), is_on_floor() and not flying and _tow_left <= 0.0)
	_find_target()
	foe = _seek_foe() if mode in [Mode.WALK, Mode.SKI] and _boxes() and not Game.ui_open else []
	_push_doors()
	_breathe(dt)
	_place_outer(dt)
	_tick += 1
	if _tick % STATE_EVERY == 0:
		var facing := bench.global_rotation.y if mode == Mode.SIT and is_instance_valid(bench) else rotation.y
		var state := [global_position, facing, _pitch, mode, crouching, _pace(), int(invisible) | (Game.worn() << 1) | (int(skid.on) << 5) | (dash.kind << 6) | (int(Game.hooded and (figure as Hero).can_hood()) << 8) | (int(disguised) << 9), _carried()]
		if vehicle and seat == 0:
			state.append([vehicle.id, vehicle.global_position, vehicle.rotation, vehicle.speed, vehicle.aim])
		Net.send_state(state)


## Ce que les autres voient dans mes mains : deux numéros en un, 0 pour rien.
func _carried() -> int:
	return Game.ITEMS.find(Game.slots[Game.selected]) + 1 + (Game.ITEMS.find(Game.slots[Game.OFFHAND]) + 1) * 256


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
	if mode not in [Mode.WALK, Mode.SKI] or flying or push.length() < 0.6 or Net.is_vanished(Net.me()):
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
			reviving.ask_revive()
			reviving = null


func third_person() -> bool:
	return mode in [Mode.DOWN, Mode.DEAD] or (mode == Mode.SIT and level.belted) or (mode == Mode.RIDE and (not _close or (vehicle != null and vehicle.boarding(seat)))) or (Game.view != 0 and not scoped and mode in [Mode.WALK, Mode.SKI, Mode.SIT])


## Une arme pointée ou un coup de poing : le corps fait face à ce qu'on vise.
func _busy() -> bool:
	return holding_in(Game.selected) in Loot.GUNS or holding_in(Game.OFFHAND) in Loot.GUNS or _punch_wait > Punch.FULL - 0.35


func _place_outer(dt: float) -> void:
	var third := third_person()
	if third != outer.current:
		(outer if third else camera).make_current()
	if not figure.down:
		if _worn != Net.look(Net.me()):
			change_clothes()
		# Au volant, on voit ses propres mains.
		var driving := mode == Mode.RIDE and vehicle != null and vehicle.spec.has("car")
		figure.visible = (third or driving) and mode != Mode.DEAD
		if vehicle:
			vehicle.welcome(figure, seat)
			figure.headless(driving and not third)
			vehicle.from_inside(not third)
		if mode == Mode.SKI:
			figure.ski(dt, ski_speed > 2.0 and Game.held("back"))
		elif mode == Mode.RIDE:
			if vehicle == null:
				figure.pose(1.2, 1.1)
			elif not vehicle.boarding(seat):
				vehicle.hold(figure, dt)
		elif mode == Mode.SIT:
			figure.sit()
		elif dash.kind != Dash.NONE:
			figure.tumble(dash.kind, dash.part())
		elif not skid.on:
			figure.walk(dt, _pace())
		if vehicle:
			if not vehicle.boarding(seat): # Sinon, c'est son animation qui le mène à sa place.
				figure.transform = Transform3D.IDENTITY
				figure.global_basis = vehicle.global_basis.scaled_local(Vector3.ONE * vehicle.fit())
			(figure as Hero).square()
			(figure as Hero).aside = clampf(angle_difference(vehicle.rotation.y, rotation.y), -1.1, 1.1)
		elif mode == Mode.SIT and is_instance_valid(bench):
			figure.global_basis = Basis(Vector3.UP, bench.global_rotation.y)
			(figure as Hero).square()
			(figure as Hero).aside = clampf(angle_difference(bench.global_rotation.y, rotation.y), -1.1, 1.1)
		elif dash.kind == Dash.NONE:
			figure.lie(dt, skid.on, crouching, Figure.along(get_real_velocity(), global_rotation.y))
			if mode == Mode.WALK and not skid.on:
				(figure as Hero).face(dt, rotation.y, _pace() > 0.4 or _busy())
			else:
				(figure as Hero).square(rotation.y)
		else:
			(figure as Hero).square(rotation.y)
	(figure as Hero).mouth = Net.voice.mouth(Net.me())
	_tag.visible = Game.own_name and third and not crouching and mode not in [Mode.DOWN, Mode.DEAD]
	figure.fade(unseen())
	figure.carry(holding_in(Game.selected), holding_in(Game.OFFHAND))
	figure.aim = _pitch
	_skis.visible = mode == Mode.SKI and not third
	if _ghostly != unseen():
		_ghostly = unseen()
		for part: Node3D in [_skis, _arm] + _hands:
			if part:
				Figure.veil(part, _ghostly)
	var swing := 1.0 - clampf((Punch.FULL - _punch_wait) / 0.3, 0.0, 1.0)
	_arm.visible = swing > 0.0 and not third
	_show_hands(third)
	_arm.position = Vector3(0.24, -0.24, -0.25 - 0.45 * sin(PI * swing))
	if not third:
		return
	outer.fov = camera.fov
	_above = lerpf(_above, 1.0 if skid.on else 0.0, minf(1.0, 8.0 * dt))
	var focus := camera.global_position + Vector3.UP * (0.12 + _above)
	var place: Vector3
	var aim: Vector3
	var b := camera.global_basis
	if mode in [Mode.DOWN, Mode.DEAD]:
		var body := figure.body() if mode == Mode.DOWN else (_watched.torso() if is_instance_valid(_watched) else null)
		if body:
			focus = body.global_position + Vector3.UP * 0.3
		place = focus + global_basis.z * 2.6 + Vector3.UP * 1.6
		aim = focus
	elif mode == Mode.RIDE:
		var size: Vector3 = vehicle.spec.size
		focus = vehicle.global_position + Vector3.UP * (size.y * 0.8 + 0.4)
		place = focus + b.z * (2.6 + size.z * 0.95) + Vector3.UP * size.y * 0.35
		aim = place - b.z * 5.0
	elif mode == Mode.SIT and level.belted: # Du traîneau, on veut voir ce qu'on survole.
		focus = bench.global_position + Vector3.UP * 2.6
		place = focus + b.z * 9.5
		aim = place - b.z * 5.0
	elif Game.view == 1:
		place = focus + b.z * 2.7 + b.x * 0.5
		aim = place - b.z * 5.0
	else:
		place = focus - b.z * 2.6
		aim = focus
	# Les murs repoussent la caméra vers le joueur.
	var query := PhysicsRayQueryParameters3D.create(focus, place, 1)
	if vehicle:
		query.exclude = [vehicle.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var pulled: Vector3 = hit.position + (focus - place).normalized() * 0.22
		aim += pulled - place if Game.view == 1 and mode in [Mode.WALK, Mode.SKI] else Vector3.ZERO
		place = pulled
	outer.global_position = place
	if place.distance_to(aim) > 0.05:
		outer.look_at(aim)
	_shaker.apply(outer)



func _breathe(dt: float) -> void:
	_breath.visible = not scoped and not level.dark # Grossie par la lunette, la buée cacherait tout.
	_breath_in -= dt
	if cold and _breath_in <= 0.0:
		_breath_in = 1.5 if stamina < 0.6 else 3.2
		_breath.restart()


## Vitesse des pas : nulle en vol, où les jambes ne bougent pas.
func _pace() -> float:
	return 0.0 if flying else Vector2(velocity.x, velocity.z).length()


func _fall(dt: float, grip: float, pull := GRAVITY, jump_speed := JUMP_SPEED) -> float:
	if _leap:
		_leap = false
		_jumped = true
		return jump_speed
	return -grip if is_on_floor() and velocity.y <= 0.0 else velocity.y - pull * dt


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
	_tilt = lerpf(_tilt, 0.0, 5.0 * dt)
	_widen = 0.0
	# Descendre jusqu'au sol pose le joueur, même si les murs n'arrêtent plus rien.
	if climb < 0.0 and velocity.y < 0.0:
		var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.6, global_position + Vector3.DOWN * 0.05, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.normal.y > 0.5:
			global_position.y = hit.position.y + 0.02
			land()


## Personne ne traverse personne : l'élan vers quelqu'un s'arrête contre lui, et
## deux personnes déjà l'une dans l'autre se dégagent doucement, sans rester coincées.
func _hold_off() -> void:
	if flying or Net.is_vanished(Net.me()):
		return
	var others := level.solids(global_position) if level else []
	for node in get_tree().get_nodes_in_group("avatars"):
		if (node as Avatar).solid():
			others.append(node.global_position)
	for at: Vector3 in others:
		var away := global_position - at
		var flat := Vector3(away.x, 0, away.z)
		if absf(away.y) > 1.6 or flat.length() >= TOUCH:
			continue
		var out := flat.normalized() if flat.length() > 0.02 else basis.x.rotated(Vector3.UP, Net.me() % 7)
		var into := velocity.dot(out)
		if into < 0.0:
			velocity -= out * into
			ski_speed = minf(ski_speed, maxf(0.0, ski_speed + into))
		if flat.length() < TOUCH - 0.03:
			move_and_collide(out * minf(TOUCH - flat.length(), PART * get_physics_process_delta_time()))


## Avance sans oublier la réception : elle secoue la vue.
func _advance() -> void:
	_hold_off()
	var falling := velocity.y
	var before := velocity
	var airborne := not is_on_floor()
	move_and_slide()
	if is_on_floor():
		_jumped = false
	if airborne and is_on_floor():
		# À pied, on tombe plus vite : le même saut ne doit pas secouer davantage.
		var bump := -falling * (0.64 if mode == Mode.WALK else 1.0)
		_shaker.land(bump)
		if bump > 9.0:
			Game.rumble(0.5, 0.15) # Chute de plus de deux mètres.
		if bump > 2.5:
			dust.puff(clampf(bump / 12.0, 0.4, 1.0))
		# Une pente dans le sens de la chute amortit, comme pour un vrai skieur.
		_crash(-before.dot(get_floor_normal()))


## Allongé sur le dos, les pieds devant.
func _skid(dt: float) -> void:
	var input := Game.move_vector()
	crouching = false
	_sprinting = false
	var flat := skid.step(dt, get_floor_normal() if is_on_floor() else Vector3.ZERO, input.x)
	velocity = Vector3(flat.x, _fall(dt, 4.0), flat.z)
	_advance()
	if input.y > 0.5 or (is_on_wall() and get_wall_normal().dot(skid.way) < -0.5):
		skid.stop()
	if skid.topples() and _tick % 4 == 0:
		_mow()
	_spray.emitting = is_on_floor() and level.snowy
	_spray.initial_velocity_max = 1.5 + skid.speed * 0.2
	_spray.position = Vector3(0, 0.08, 0.2)
	camera.position.y = lerpf(camera.position.y, 0.55, 12.0 * dt)
	_tilt = lerpf(_tilt, 0.05 - input.x * 0.08, 6.0 * dt)
	_widen = skid.speed * 1.1
	_shaker.rumble(skid.speed / 14.0 * (0.1 if scoped else 1.0))
	if not skid.on:
		_spray.emitting = false


## Faucher ceux qui sont debout sur le chemin, comme en les bousculant à ski.
func _mow() -> void:
	if Net.is_vanished(Net.me()):
		return
	var push := skid.way * skid.speed * 0.8 + Vector3.UP * (1.6 + skid.speed * 0.16)
	for node in get_tree().get_nodes_in_group("avatars"):
		var other := node as Avatar
		var away := other.global_position - global_position
		if other.can_fall() and not other.sliding and absf(away.y) < 1.6 and Vector2(away.x, away.z).length() < 1.1:
			Net.share("bump", [other.peer, push], true)
			shake(0.6)
	if level.has_method("run_over") and level.run_over(global_position, push, 1.1):
		shake(0.6)


func _walk(dt: float) -> void:
	if skid.on:
		_skid(dt)
		return
	var input := Game.move_vector()
	crouching = Game.held("crouch") or cramped
	if stamina <= 0.0:
		_winded = true
	elif stamina > 0.35:
		_winded = false
	_choose_pace(input)
	stamina = 1.0 if Net.is_creative(Net.me()) else clampf(stamina + (-0.22 if _sprinting else 0.16) * dt, 0.0, 1.0)
	if is_on_floor():
		_last_wall = Vector3.ZERO
	if _beat == 0:
		_take_step(basis * Vector3(input.x, 0, input.y))
	_beat = (_beat + 1) % Stride.BEAT
	_advance()
	_widen = Game.fov * 0.15 if _sprinting else 0.0
	_tilt = lerpf(_tilt, 0.0, 8.0 * dt)
	camera.position.y = lerpf(camera.position.y, 0.8 if cramped else 0.95 if crouching else 1.6, 10.0 * dt)
	_footsteps(dt, _sprinting)


## On ne court que vers l'avant. Une fois lancé, on continue tant qu'on avance.
func _choose_pace(input: Vector2) -> void:
	var blocked := is_on_wall() and get_wall_normal().dot(-basis.z) < -0.8
	if input.y > -0.3 or crouching or dragging != null or _winded or blocked:
		_sprinting = false
		_dart = _dart and input.y > -0.3 and Time.get_ticks_msec() - _last_forward < 100
	elif Game.held("run") or _dart:
		_sprinting = true
		_dart = false


## Un temps de marche, voir Stride.
func _take_step(wish: Vector3) -> void:
	var grounded := is_on_floor() and velocity.y <= 0.5
	var leap := _leap and is_on_floor()
	_leap = false
	_jumped = _jumped or leap
	if crouching:
		wish *= Stride.SNEAK
	velocity = Stride.step(velocity, wish, grounded or leap, _grounded, _sprinting, leap, -basis.z, speed_factor * (0.6 if dragging else 1.0))
	_grounded = grounded
	if crouching and grounded and not leap:
		_hold_edge()


## Accroupi, on s'arrête au bord du vide.
func _hold_edge() -> void:
	for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var ahead_by := axis * velocity.dot(axis) / Stride.RATE
		if not ahead_by.is_zero_approx() and not test_move(global_transform.translated(ahead_by), Vector3.DOWN * EDGE):
			velocity -= axis * velocity.dot(axis)
	var both := Vector3(velocity.x, 0, velocity.z) / Stride.RATE
	if not both.is_zero_approx() and not test_move(global_transform.translated(both), Vector3.DOWN * EDGE):
		velocity = Vector3(0, velocity.y, 0)


## Plus on transporte d'objets, plus chaque pas s'entend.
func _footsteps(dt: float, running: bool) -> void:
	if not is_on_floor():
		return
	_step += Vector2(velocity.x, velocity.z).length() * dt
	if _step < 1.5:
		return
	_step = 0.0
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
	ski_speed += normal.dot(forward) * SKI_GRAVITY * 1.3 * dt
	if input.y < -0.1 and ski_speed < 5.0:
		ski_speed += 5.0 * dt
	var braking := input.y > 0.1
	if braking:
		# On freine, puis on recule doucement, même face à la pente.
		ski_speed = move_toward(ski_speed, -BACK_SPEED * speed_factor, 14.0 * dt)
	ski_speed -= ski_speed * 0.12 * dt
	ski_speed = clampf(ski_speed, -BACK_SPEED * speed_factor if braking else 0.0, MAX_SKI_SPEED * speed_factor)
	var flat := Vector3(velocity.x, 0, velocity.z).lerp(forward * ski_speed, minf(1.0, (4.0 if _slide <= 0.0 else 1.0) * dt))
	velocity = Vector3(flat.x, _fall(dt, 2.0, SKI_GRAVITY, SKI_JUMP), flat.z)
	_advance()
	if is_on_wall():
		if ski_speed > 6.0:
			shake(ski_speed / MAX_SKI_SPEED)
		ski_speed = minf(ski_speed, 3.0)
	_shaker.rumble(maxf(0.0, ski_speed) / MAX_SKI_SPEED * 0.8 if is_on_floor() else 0.0)
	# La neige gicle à vitesse élevée, et davantage en virage ou au freinage.
	_spray.emitting = is_on_floor() and ski_speed > 2.5
	_spray.initial_velocity_max = 2.0 + ski_speed * 0.16 + (3.5 if braking else absf(input.x) * 2.5)
	_spray.position = Vector3(input.x * 0.4, 0.08, -1.1 if braking else -0.4)
	camera.position.y = lerpf(camera.position.y, 1.5, 8.0 * dt)
	_tilt = lerpf(_tilt, -input.x * 0.07, 5.0 * dt)
	_widen = maxf(0.0, ski_speed) * 0.7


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
	var text_sit := ""
	var best: Interactable
	if mode == Mode.HIDDEN:
		best = hide_spot
	elif mode == Mode.SIT:
		text_sit = level.seated_prompt()
		if text_sit.is_empty() and not level.belted:
			text_sit = "Se lever"
	elif mode in [Mode.WALK, Mode.SKI] and dragging == null:
		var eyes := camera.global_position
		var hit := _aim(6.0, 1 | Interactable.LAYER)
		if not hit.is_empty() and (hit.collider is Interactable or hit.collider is Vehicle):
			var it: Interactable = (hit.collider as Vehicle).handle if hit.collider is Vehicle else hit.collider
			if it.enabled and eyes.distance_to(hit.position) <= it.reach:
				best = it
	target = best
	var text := "Lâcher le corps" if dragging else (best.prompt if best else "")
	if best and best.get_parent() is Vehicle and (best.get_parent() as Vehicle).takes_kit():
		text = "Installer le kit neige"
	if not text_sit.is_empty():
		text = text_sit
	if _swarm() >= 0:
		text = "Attraper les lucioles"
	if reviving:
		text = "Réanimation…  %d %%" % (int(_help / REVIVE_TIME * 20.0) * 5)
	if text != _shown:
		_shown = text
		Game.prompt_changed.emit(text)
