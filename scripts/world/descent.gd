extends Level
## Final : fuite en motoneige jusqu'à la falaise, puis vol en deltaplane.
## Vue à la troisième personne, physique simplifiée et déterministe.
## À plusieurs, chacun pilote son engin et voit ceux des autres.

enum Stage { SLED, GLIDE, DONE }

const CLIFF := -800.0
const LANDING := -1500.0
const VALLEY := -330.0
const HALF_WIDTH := 24.0

var stage := Stage.SLED
var pos := Vector3.ZERO
var speed := 14.0
var gap := 32.0 ## Avance sur le traîneau du Père Noël, en mètres.
var trees: Array[Vector3] = []
var pillars: Array[Vector3] = []
var drafts: Array[Vector3] = []
var others: Dictionary[int, Node3D] = {}
var _stun := 0.0
var _bank := 0.0
var _tick := 0
var _rig: Node3D
var _spray: CPUParticles3D
var _tracks: SnowTracks
var _santa := Node3D.new()
var _camera := Camera3D.new()
var _env: Environment
var _summits := Node3D.new() ## Sommets autour de la piste, cachés pendant le vol.
var _engine: AudioStreamPlayer


static func height(x: float, z: float) -> float:
	if z < CLIFF:
		return VALLEY + sin(x * 0.05) * 3.0 + maxf(0.0, absf(x) - 90.0) * 0.7
	return z * 0.22 + sin(z * 0.045) * 2.2 + sin(x * 0.25 + z * 0.07) * 0.4 + maxf(0.0, absf(x) - HALF_WIDTH) * 0.6


## Altitude de la neige affichée (facettes de 5 m sur la piste).
static func snow(x: float, z: float) -> float:
	return LowPoly.surface(height, Vector2(-60, CLIFF), 5.0, x, z) if z > CLIFF + 5.0 else height(x, z)


func _init() -> void:
	needs_player = false


func status() -> String:
	if stage == Stage.SLED:
		return "Père Noël : %d m\nFalaise : %d m" % [int(gap), int(maxf(0.0, pos.z - CLIFF))]
	if stage == Stage.GLIDE:
		return "Altitude : %d m\nVallée : %d m" % [int(pos.y - height(pos.x, pos.z)), int(maxf(0.0, pos.z - LANDING))]
	return ""


func _ready() -> void:
	_env = sky(Color("0a1436"), Color("35498a"), 0.5, Color("2a3a70"), 0.0019)
	var moon := sun(Color("9dc2ff"), 0.85, Vector3(-32, 165, 0))
	Scenery.night_sky(self, moon.basis.z)
	add_child(_summits)
	Scenery.mountains(_summits, Vector3(0, -120, -420), 620.0, 15, Color("414f7a"))
	Scenery.mountains(self, Vector3(0, VALLEY + 20, -1350), 520.0, 15, Color("4d5b86"))
	Scenery.clouds(self, Vector3(0, -20, -400), moon.basis.z, 8, false, Color("8aa2d8"), Color("35498a"))
	Scenery.clouds(self, Vector3(0, -170, -1150), moon.basis.z, 12, false, Color("a3b6e4"), Color("35498a"))
	var tint := func(x: float, z: float) -> Color: return (Color("e2ebf7") if absf(x) < HALF_WIDTH else Color("bccde2")).darkened(0.05 * LowPoly.rand(x, z))
	LowPoly.terrain(self, height, Vector2(-60, CLIFF), Vector2(60, 40), 5.0, tint, false)
	LowPoly.terrain(self, height, Vector2(-420, -1900), Vector2(420, CLIFF - 10), 10.0, tint, false)
	_tracks = SnowTracks.create(self, "sled", 900)
	_cliff_face()
	_place_trees()
	_place_valley()
	_rig = _make_rig(Game.look)
	_spray = Fx.spray(_rig, 70, 1.7)
	_spray.position = Vector3(0, 0.15, 1.1)
	Fx.snowfall(_rig, 160)
	_build_santa()
	add_child(_camera)
	_camera.far = 1500
	_camera.make_current()
	_engine = AudioStreamPlayer.new()
	_engine.volume_db = -14
	add_child(_engine)
	for id in Net.peers():
		if id != Net.me():
			var other := _make_rig(Net.look(id))
			other.visible = false
			others[id] = other
	Net.state_received.connect(_on_state)


func begin() -> void:
	Sfx.music("chase", -7.0)
	_start_sled()


# --- Décor --------------------------------------------------------------------

func _cliff_face() -> void:
	var lp := LowPoly.new()
	lp.tone = 0.2
	for i in 24:
		var x := -57.5 + i * 5.0
		var top := height(x, CLIFF)
		for k in 6:
			var y := lerpf(top - 9.0, VALLEY, k / 5.0)
			lp.rock(9.0 + 4.0 * LowPoly.rand(i, k), Vector3(x, y, CLIFF + 7.0 + 3.0 * LowPoly.rand(k, i)), Color("56617c"), i * 7 + k, Vector3(0.9, 1.6, 0.8))
	lp.box(Vector3(9, 0.4, 14), Vector3(0, height(0, CLIFF) + 0.6, CLIFF + 6), Color("a86a3c"), Vector3(0.16, 0, 0))
	for side: float in [-4.6, 4.6]:
		for i in 5:
			lp.cyl(0.05, 0.07, 1.6, Vector3(side, height(0, CLIFF) + 1.4, CLIFF + 1.0 + i * 3.0), Color("ff7a1a"), 5)
	lp.node(self)


func _place_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2412
	var spots: Array[Transform3D] = []
	var z := -60.0
	while z > CLIFF + 45.0:
		var x := rng.randf_range(-HALF_WIDTH + 2, HALF_WIDTH - 2)
		trees.append(Vector3(x, snow(x, z), z))
		spots.append(Transform3D(Basis(Vector3.UP, z).scaled(Vector3.ONE * 1.15), trees[-1]))
		z -= rng.randf_range(9, 15)
	for i in 320:
		var x := (-1.0 if i % 2 == 0 else 1.0) * rng.randf_range(HALF_WIDTH + 4, 57)
		var tz := rng.randf_range(CLIFF + 6, 30)
		spots.append(Transform3D(Basis(Vector3.UP, i).scaled(Vector3.ONE * rng.randf_range(1.0, 2.1)), Vector3(x, snow(x, tz), tz)))
	for i in 170:
		var x := rng.randf_range(-150, 150)
		var tz := rng.randf_range(-1650, CLIFF - 40)
		if tz < LANDING + 40 and absf(x) < 30:
			continue
		spots.append(Transform3D(Basis(Vector3.UP, i).scaled(Vector3.ONE * rng.randf_range(1.5, 3.0)), Vector3(x, height(x, tz) - 0.3, tz)))
	LowPoly.forest(self, spots)
	var side_props := LowPoly.new()
	for i in 110:
		var x := (-1.0 if i % 2 == 0 else 1.0) * rng.randf_range(HALF_WIDTH + 1.5, 50)
		var rz := rng.randf_range(CLIFF + 10, 20)
		side_props.at(Vector3(x, snow(x, rz), rz), i).rock(rng.randf_range(0.6, 3.0), Vector3.ZERO, Color("626c84"), i, Vector3(1.2, 0.9, 1.0))
	for i in 26:
		for side: float in [-1.0, 1.0]:
			var pz := -20.0 - i * 29.0
			side_props.at(Vector3(side * (HALF_WIDTH + 0.6), snow(side * (HALF_WIDTH + 0.6), pz), pz)).cyl(0.05, 0.06, 2.0, Vector3(0, 1.0, 0), Color("ff7a1a"), 5)
			side_props.box(Vector3(0.12, 0.3, 0.12), Vector3(0, 1.7, 0), Color("ffe9a0"))
	side_props.node(self)


func _place_valley() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var rocks := LowPoly.new()
	rocks.tone = 0.2
	var glow := LowPoly.new()
	for i in 8:
		var pz := CLIFF - 110.0 - i * 68.0
		var px := rng.randf_range(-45, 45)
		pillars.append(Vector3(px, VALLEY, pz))
		for k in 7:
			var f := k / 6.0
			rocks.cyl(lerpf(10.5, 5.0, f), lerpf(12.0, 6.0, f), 34, Vector3(px + (LowPoly.rand(i, k) - 0.5) * 1.6, VALLEY + 16 + k * 33.0, pz), Color("56617c").lightened(0.05 * (k % 2)), 7, Vector3(0, k * 0.4, 0))
		rocks.rock(6.6, Vector3(px, VALLEY + 231, pz), Scenery.SNOW, i, Vector3(1, 0.7, 1))
		var dx := clampf(px + (30.0 if px < 0.0 else -30.0), -45, 45)
		drafts.append(Vector3(dx, 0, pz + 25))
		for k in 9:
			for side in 10:
				var a := TAU * side / 10.0 + k * 0.3
				glow.box(Vector3(1.6, 0.18, 0.4), Vector3(dx + sin(a) * 5.0, VALLEY + 30 + k * 22, pz + 25 + cos(a) * 5.0), Color("6fe0f2"), Vector3(0, a, 0))
	for i in 10:
		for side: float in [-1.0, 1.0]:
			glow.ball(0.8, Vector3(side * 14, VALLEY + 3, LANDING + 30 - i * 12), Color("ffb347"))
	rocks.node(self)
	glow.node(self, Vector3.ZERO, "glow")
	# Le village de la vallée, où tout s'arrête.
	for i in 5:
		var x := -52.0 + i * 26.0
		Scenery.cabin(self, Vector3(x, height(x, LANDING - 125.0), LANDING - 125.0 - absf(i - 2.0) * -10.0), Vector3(11, 4.5, 9), Color("8f5f3d"), true)


# --- Engins ---------------------------------------------------------------------

func _make_rig(look: Array[int]) -> Node3D:
	var coat := Look.coat(look)
	var rig := Node3D.new()
	add_child(rig)
	var rider := Figure.dressed(look)
	rider.scale = Vector3.ONE * 0.9
	rider.position = Vector3(0, 0.05, 0.35)
	rider.pose(1.2, 1.1)
	rig.add_child(rider)
	var sled := LowPoly.new()
	sled.box(Vector3(0.62, 0.35, 1.9), Vector3(0, 0.5, 0.1), Color("1b2433"))
	sled.box(Vector3(0.46, 0.18, 1.1), Vector3(0, 0.76, 0.5), Color("2c3546"))
	sled.box(Vector3(0.78, 0.3, 0.9), Vector3(0, 0.68, -0.85), coat, Vector3(-0.3, 0, 0))
	sled.box(Vector3(0.62, 0.24, 0.5), Vector3(0, 0.48, -1.3), coat.darkened(0.15), Vector3(-0.15, 0, 0))
	sled.box(Vector3(0.6, 0.42, 0.04), Vector3(0, 1.08, -0.8), Color("a9d9e8"), Vector3(0.5, 0, 0))
	sled.box(Vector3(0.85, 0.05, 0.05), Vector3(0, 1.1, -0.5), Color("30363c"))
	for side: float in [-0.5, 0.5]:
		sled.box(Vector3(0.17, 0.05, 1.4), Vector3(side, 0.07, -1.1), Color("e8b52e"))
		sled.box(Vector3(0.17, 0.05, 0.3), Vector3(side, 0.15, -1.9), Color("e8b52e"), Vector3(0.6, 0, 0))
		sled.rod(Vector3(side, 0.1, -1.1), Vector3(side * 0.5, 0.5, -0.9), 0.06, Color("30363c"))
	sled.box(Vector3(0.44, 0.28, 1.7), Vector3(0, 0.2, 0.5), Color("14171d"))
	for i in 7:
		sled.box(Vector3(0.48, 0.05, 0.06), Vector3(0, 0.06, -0.25 + i * 0.25), Color("30363c"))
	var body := sled.node(rig)
	body.name = "Sled"
	var headlight := SpotLight3D.new()
	headlight.position = Vector3(0, 0.95, -1.4)
	headlight.rotation.x = -0.12
	headlight.spot_range = 55
	headlight.spot_angle = 35
	headlight.light_energy = 5.0
	body.add_child(headlight)
	var wing := LowPoly.new()
	for side: float in [-1.0, 1.0]:
		var nose := Vector3(0, 2.95, -1.8)
		var last_front := nose
		var last_back := Vector3(0, 2.8, 0.9)
		for k in 4:
			var f := (k + 1) / 4.0
			var front := Vector3(side * 5.0 * f, 2.95 - f * 0.25 + sin(f * PI) * 0.25, -1.8 + 3.0 * f)
			var back := Vector3(side * 5.0 * f, 2.8 - f * 0.12, 0.9 + 0.7 * f + (0.25 if k % 2 == 0 else 0.0))
			var color := coat if k % 2 == 0 else Color("f4f7fb")
			for tri: Array in [[last_front, front, back], [last_front, back, last_back]]:
				wing.triangle(tri[0], tri[1], tri[2], color)
				wing.triangle(tri[0], tri[2], tri[1], color.darkened(0.25))
			last_front = front
			last_back = back
		wing.rod(nose, last_front, 0.07, Color("30343c"))
		wing.rod(Vector3(side * 0.7, 1.25, -0.2), Vector3(0, 2.9, -0.3), 0.05, Color("30343c"))
	wing.rod(Vector3(-0.8, 1.25, -0.2), Vector3(0.8, 1.25, -0.2), 0.05, Color("30343c"))
	var glider := wing.node(rig)
	glider.name = "Glider"
	glider.visible = false
	return rig


func _show_vehicle(rig: Node3D, flying: bool) -> void:
	(rig.get_node("Sled") as Node3D).visible = not flying
	(rig.get_node("Glider") as Node3D).visible = flying


func _build_santa() -> void:
	add_child(_santa)
	var chaser := Figure.santa()
	chaser.position = Vector3(0, 0.5, 0.4)
	chaser.pose(1.2, 1.4)
	_santa.add_child(chaser)
	var sleigh := LowPoly.new()
	sleigh.box(Vector3(1.5, 0.6, 2.6), Vector3(0, 0.7, 0), Color("4a1c28"))
	sleigh.box(Vector3(1.6, 0.9, 0.2), Vector3(0, 1.1, 1.3), Color("4b5a3c"))
	sleigh.box(Vector3(1.5, 0.5, 0.2), Vector3(0, 1.0, -1.3), Color("4a1c28"), Vector3(0.4, 0, 0))
	for side: float in [-0.78, 0.78]:
		sleigh.box(Vector3(0.1, 0.12, 3.4), Vector3(side, 0.15, -0.2), Color("b8892f"))
		sleigh.box(Vector3(0.1, 0.12, 0.8), Vector3(side, 0.42, -2.1), Color("b8892f"), Vector3(0.9, 0, 0))
		sleigh.box(Vector3(0.06, 0.1, 2.6), Vector3(side, 1.02, 0), Color("b8892f"))
	for i in 4:
		sleigh.at(Vector3(-0.45 + (i % 2) * 0.8, 1.0, 0.95 + 0.1 * i), i)
		Scenery.gift(sleigh, 0.4, [Color("2f6b45"), Color("7d1420"), Color("35507a"), Color("8a6a2a")][i], Color("d8c078"))
	sleigh.node(_santa)
	var lantern := OmniLight3D.new()
	lantern.light_color = Color("ff5a2c")
	lantern.light_energy = 4.0
	lantern.omni_range = 14
	lantern.position = Vector3(0, 2.0, -2.0)
	_santa.add_child(lantern)


# --- Déroulement ------------------------------------------------------------------

func _start_sled() -> void:
	stage = Stage.SLED
	var x := Vector3([0.0, 3.0, -3.0, 6.0][Net.slot(Net.me())], 0, 0).x
	pos = Vector3(x, snow(x, 0), 0)
	speed = 14.0
	gap = 32.0
	_stun = 0.0
	_show_vehicle(_rig, false)
	_camera.position = pos + Vector3(0, 3.6, 8.0)
	_engine.stream = Sfx.streams["engine"]
	_engine.play()
	Game.objective("Fuir en motoneige jusqu'à la falaise")
	Game.say("Avant : accélérer.  Gauche/droite : éviter les sapins !")


func _start_glide() -> void:
	stage = Stage.GLIDE
	_summits.visible = false
	pos = Vector3(clampf(pos.x, -20, 20), height(0, CLIFF) + 6.0, CLIFF - 2.0)
	speed = 20.0
	_spray.emitting = false
	_show_vehicle(_rig, true)
	_engine.stream = Sfx.streams["wind"]
	_engine.play()
	Game.objective("Planer jusqu'à la vallée")
	Game.say("Deltaplane !  Avant : piquer.  Arrière : cabrer.  Les anneaux bleus font monter.")


func _on_state(peer: int, state: Array) -> void:
	if not others.has(peer) or state.size() != 3:
		return
	var rig := others[peer]
	rig.set_meta("goal", state[0])
	rig.rotation = state[1]
	if not rig.visible or rig.position.distance_to(state[0]) > 25.0:
		rig.position = state[0]
	rig.visible = true
	_show_vehicle(rig, state[2] != Stage.SLED)


func on_peer_left(peer: int) -> void:
	if others.has(peer):
		others[peer].queue_free()
		others.erase(peer)


func _physics_process(dt: float) -> void:
	for rig: Node3D in others.values():
		if rig.has_meta("goal"):
			rig.position = rig.position.lerp(rig.get_meta("goal"), minf(1.0, 12.0 * dt))
	_tick += 1
	if _tick % 3 == 0:
		Net.send_state([_rig.position, _rig.rotation, stage])
	var input := Game.move_vector()
	match stage:
		Stage.SLED:
			_sled_step(dt, input)
		Stage.GLIDE:
			_glide_step(dt, input)
	if stage == Stage.DONE or not is_inside_tree():
		return
	_bank = lerpf(_bank, -input.x * (0.25 if stage == Stage.SLED else 0.6), 5.0 * dt)
	_rig.position = pos
	_rig.rotation = Vector3(_pitch(input), -input.x * 0.2, _bank)
	_camera.position = _camera.position.lerp(pos + Vector3(-_bank * 2.0, 3.6, 8.0), minf(1.0, 10.0 * dt))
	_camera.look_at(pos + Vector3(0, 1.3, -7))
	_camera.fov = lerpf(_camera.fov, 62.0 + speed * 0.7, 3.0 * dt)


func _pitch(input: Vector2) -> float:
	if stage == Stage.GLIDE:
		return input.y * 0.3
	return atan2(height(pos.x, pos.z - 2.0) - height(pos.x, pos.z), 2.0)


func _sled_step(dt: float, input: Vector2) -> void:
	_stun -= dt
	var top := 28.0 if input.y < -0.1 else (12.0 if input.y > 0.1 else 21.0)
	speed = move_toward(speed, top, 11.0 * dt)
	pos.x = clampf(pos.x + input.x * 15.0 * dt, -HALF_WIDTH, HALF_WIDTH)
	pos.z -= speed * dt
	pos.y = snow(pos.x, pos.z)
	_engine.pitch_scale = 0.7 + speed / 30.0
	_spray.emitting = true
	_spray.initial_velocity_max = 2.0 + speed * 0.22
	_tracks.follow("me", pos)
	if _stun <= 0.0 and hits(trees, 1.35):
		_stun = 1.0
		speed = 5.0
		Fx.burst(self, pos)
		Sfx.play("slam", -4.0, 1.3)
	gap = minf(gap + (speed - 24.0) * dt, 45.0)
	var behind := pos.z + gap
	var sx := pos.x * 0.8
	_santa.position = Vector3(sx, height(sx, behind), behind)
	if gap < 2.5:
		Sfx.play("caught")
		Game.say("Rattrapé ! On recommence la descente.")
		_start_sled()
	elif pos.z <= CLIFF:
		_start_glide()


func hits(obstacles: Array[Vector3], radius: float) -> bool:
	for o in obstacles:
		if Vector2(pos.x - o.x, pos.z - o.z).length() < radius:
			return true
	return false


func _glide_step(dt: float, input: Vector2) -> void:
	speed = move_toward(speed, 20.0 - input.y * 8.0, 8.0 * dt)
	var climb := -3.2 + input.y * (2.0 if input.y > 0.0 else 7.0)
	if hits(drafts, 9.0):
		climb += 14.0
	pos += Vector3(input.x * 17.0, climb, -speed) * dt
	pos.x = clampf(pos.x, -85, 85)
	pos.y = minf(pos.y, height(0, CLIFF) + 30.0)
	var progress := clampf((CLIFF - pos.z) / (CLIFF - LANDING), 0.0, 1.0)
	_dawn(progress)
	_santa.position = pos + Vector3(-pos.x * 0.3, 3.0 + sin(pos.z * 0.05) * 2.0, 16.0 + progress * 90.0)
	if pos.z <= LANDING:
		stage = Stage.DONE
		_engine.stop()
		Sfx.music("")
		Game.objective("")
		Game.say("Le traîneau fait demi-tour. C'est fini… non ?")
		Net.ready_for("win")
	elif pos.y < height(pos.x, pos.z) + 1.0 or (pos.y < VALLEY + 236.0 and hits(pillars, 9.5)):
		Sfx.play("slam")
		Game.say("Crash ! Nouveau décollage.")
		_start_glide()


func _dawn(progress: float) -> void:
	var material := _env.sky.sky_material as ProceduralSkyMaterial
	material.sky_top_color = Color("0a1436").lerp(Color("5a8fd0"), progress)
	material.sky_horizon_color = Color("35498a").lerp(Color("ffb27a"), progress)
	_env.fog_light_color = Color("2a3a70").lerp(Color("f0b795"), progress)
	_env.ambient_light_energy = 0.5 + progress * 0.4
