extends Level
## Final : fuite en motoneige jusqu'à la falaise, puis vol en deltaplane.
## Vue à la troisième personne, physique simplifiée et déterministe.
## À plusieurs, chacun pilote son engin et voit ceux des autres.
## En vol, le traîneau charge aussi, des rennes arrivent de face, et courir
## allume les fusées de l'aile.
## Une motoneige explose contre un sapin, sous une boule de neige, ou percutée
## par un autre joueur. Chacun décide pour la sienne et l'annonce aux autres.

enum Stage { SLED, GLIDE, DONE, WRECK }

const SANTA_SPEED := 35.0 ## Plus rapide que nous en ligne droite…
const SANTA_SIDE := 5.0 ## … mais très lent sur les côtés : on l'esquive.
const SANTA_COMMIT := 11.0 ## Plus près, il ne corrige plus : la ligne rouge ne ment pas.
const SANTA_START := 40.0
const RAM_SPEED := 3.5 ## Vitesse de rapprochement à partir de laquelle un choc fait exploser.
const WRECK_TIME := 2.0
const BALL_FLIGHT := 3.2 ## Secondes avant qu'une boule de neige croise notre route.

const AIR_SPEED := 30.0 ## En vol : plus vite que nous, sauf en fusée.
const AIR_SIDE := 6.0
const AIR_COMMIT := 13.0
const SINK := 3.2 ## Chute naturelle du deltaplane, m/s ; le traîneau la suit.
const AIR_START := 55.0
const CEILING := 60.0 ## Altitude la plus haute au-dessus de la falaise, sous le sommet des pics.
## La fusée pousse où pointe l'aile : [vitesse visée, élan vers le haut], en m/s,
## en piqué, à plat et cabré.
const ROCKET_DIVE := [62.0, 5.0]
const ROCKET_FLAT := [34.0, 21.0]
const ROCKET_CLIMB := [21.0, 28.0]
const ROCKET_FADE := 9.0 ## L'élan retombe, une fois la fusée éteinte.
const ROCKET_USE := 2.2 ## Dix fois la course à pied (Player).
const ROCKET_REST := 0.16 / 3.0 ## Trois fois plus lent qu'à pied.
const DEER_FLIGHT := 3.4 ## Secondes avant qu'un renne croise notre route.

const CLIFF := -1400.0
const LANDING := -2300.0
const VALLEY := -470.0
const HALF_WIDTH := 24.0

var stage := Stage.SLED
var pos := Vector3.ZERO
var speed := 14.0
var gap := SANTA_START ## Avance sur le traîneau du Père Noël ; négative s'il est devant.
var charging := true ## Faux quand il freine pour repasser derrière.
var balls: Array[Dictionary] = [] ## {node, vel, radius}
var blasts := 0 ## Nombre d'explosions de notre motoneige.
var _santa_at := Vector2.ZERO ## x et z.
var _warned := false
var _safe := 0.0 ## Répit après un départ.
var _wreck := 0.0
var _restart := false ## Rattrapé : la descente reprend du début.
var _aloft := false ## L'explosion a eu lieu en vol : on y repart.
var _ball_in := 4.0
var _ram_wait := 0.0
var _drift := 0.0 ## Vitesse latérale, pour les chocs.
var _flying: Array[Dictionary] = [] ## Pilotes projetés : {node, vel, left}
var _lane: Array[MeshInstance3D] = [] ## Balises rouges devant le traîneau.
var trees: Array[Vector3] = []
var pillars: Array[Vector3] = []
var drafts: Array[Vector3] = []
var others: Dictionary[int, Node3D] = {}
var stamina := 1.0 ## Réserve de la fusée.
var deer: Array[Dictionary] = [] ## Rennes en vol : {node, vel}
var _spent := false ## Vidée : il faut attendre un peu avant de rallumer.
var _santa_y := 0.0
var _deer_in := 4.0
var _lift := 0.0 ## Élan vers le haut laissé par la fusée.
var _climb := 0.0 ## Vitesse verticale en vol.
var _deer_mesh: ArrayMesh
var _nose_mesh: ArrayMesh
var _team := Node3D.new() ## Rennes attelés, en vol seulement.
var _bank := 0.0
var _ball_mesh: ArrayMesh
var _tick := 0
var _rig: Node3D
var _spray: CPUParticles3D
var _tracks: SnowTracks
var _santa := Node3D.new()
var _camera := Camera3D.new()
var _env: Environment
var _summits := Node3D.new() ## Sommets de la vallée, cachés pendant la motoneige.
var _shaker := Shake.new()


static func height(x: float, z: float) -> float:
	if z < CLIFF:
		return VALLEY + sin(x * 0.05) * 3.0 + maxf(0.0, absf(x) - 90.0) * 0.7
	return z * 0.22 + sin(z * 0.045) * 2.2 + sin(x * 0.25 + z * 0.07) * 0.4 + maxf(0.0, absf(x) - HALF_WIDTH) * 0.35


## Altitude de la neige affichée (facettes de 5 m sur la piste).
static func snow(x: float, z: float) -> float:
	return LowPoly.surface(height, Vector2(-60, CLIFF), 5.0, x, z) if z > CLIFF + 5.0 else height(x, z)


func _init() -> void:
	needs_player = false


func status() -> String:
	if stage in [Stage.SLED, Stage.WRECK]:
		return "Père Noël : %d m%s\nFalaise : %d m" % [int(absf(gap)), " devant" if gap < -3.0 else "", int(maxf(0.0, pos.z - CLIFF))]
	if stage == Stage.GLIDE:
		return "Père Noël : %d m%s\nAltitude : %d m\nVallée : %d m" % [int(absf(gap)), " devant" if gap < -3.0 else "", int(pos.y - height(pos.x, pos.z)), int(maxf(0.0, pos.z - LANDING))]
	return ""


func _ready() -> void:
	_env = sky(Color("0a1436"), Color("35498a"), 0.5, Color("2a3a70"), 0.0019)
	var moon := sun(Color("9dc2ff"), 0.85, Vector3(-32, 165, 0))
	var planet := Vector3(-0.50, 0.40, -0.77)
	Scenery.night_sky(self, moon.basis.z, planet)
	Planet.create(self, planet, 22.0, moon.basis.z, Color("35498a"), 0.4)
	add_child(_summits)
	Scenery.mountains(_summits, Vector3(0, VALLEY + 20, CLIFF - 600), 580.0, 15, Color("4d5b86"))
	Backdrop.create(self, Cumulus.night(Color("7189c4"), Color("35498a")), moon.basis.z, 0.55)
	Scenery.clouds(self, Vector3(0, -20, -400), moon.basis.z, 8, false, Color("8aa2d8"), Color("35498a"))
	Scenery.clouds(self, Vector3(0, -170, -1100), moon.basis.z, 8, false, Color("8aa2d8"), Color("35498a"))
	Scenery.clouds(self, Vector3(0, VALLEY + 160, CLIFF - 400), moon.basis.z, 12, false, Color("a3b6e4"), Color("35498a"))
	var tint := func(x: float, z: float) -> Color: return (Color("e2ebf7") if absf(x) < HALF_WIDTH else Color("bccde2")).darkened(0.05 * LowPoly.rand(x, z))
	LowPoly.terrain(self, height, Vector2(-60, CLIFF), Vector2(60, 40), 5.0, tint, false)
	LowPoly.terrain(self, height, Vector2(-420, LANDING - 400), Vector2(420, CLIFF - 10), 10.0, tint, false)
	_tracks = SnowTracks.create(self, "sled", 900)
	_cliff_face()
	_place_trees()
	_place_valley()
	_rig = _make_rig(Game.look)
	_spray = Fx.spray(_rig, 70, 1.7)
	_spray.position = Vector3(0, 0.15, 1.1)
	breeze = Breeze.create(self, height)
	breeze.snow = Fx.snowfall(_rig, 160)
	Birds.create(self, true, 0.8)
	_build_santa()
	add_child(_camera)
	_camera.far = 1500
	_camera.make_current()
	add_others()
	Net.state_received.connect(_on_state)
	Net.shared.connect(_on_shared)
	var mark := LowPoly.new()
	mark.box(Vector3(1.5, 0.08, 0.5), Vector3.ZERO, Color("ff3b2a"))
	for i in 9:
		var light := mark.node(self, Vector3.ZERO, "glow")
		light.visible = false
		_lane.append(light)


## Les engins des autres joueurs, y compris ceux qui arrivent en route.
func add_others() -> void:
	for id in Net.peers():
		if id != Net.me() and Net.known(id) and not others.has(id):
			var other := _make_rig(Net.look(id))
			other.visible = false
			others[id] = other


func _exit_tree() -> void:
	Game.rocket = -1.0


func begin() -> void:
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
		z -= rng.randf_range(6.5, 11)
	for i in 1000:
		var x := (-1.0 if i % 2 == 0 else 1.0) * rng.randf_range(HALF_WIDTH + 4, 57)
		var tz := rng.randf_range(CLIFF + 6, 30)
		spots.append(Transform3D(Basis(Vector3.UP, i).scaled(Vector3.ONE * rng.randf_range(1.0, 2.3)), Vector3(x, snow(x, tz), tz)))
	for i in 220:
		var x := rng.randf_range(-150, 150)
		var tz := rng.randf_range(LANDING - 150, CLIFF - 40)
		if tz < LANDING + 40 and absf(x) < 30:
			continue
		spots.append(Transform3D(Basis(Vector3.UP, i).scaled(Vector3.ONE * rng.randf_range(1.5, 3.0)), Vector3(x, height(x, tz) - 0.3, tz)))
	LowPoly.forest(self, spots)
	var side_props := LowPoly.new()
	for i in 190:
		var x := (-1.0 if i % 2 == 0 else 1.0) * rng.randf_range(HALF_WIDTH + 1.5, 50)
		var rz := rng.randf_range(CLIFF + 10, 20)
		side_props.at(Vector3(x, snow(x, rz), rz), i).rock(rng.randf_range(0.6, 3.0), Vector3.ZERO, Color("626c84"), i, Vector3(1.2, 0.9, 1.0))
	for i in int((-CLIFF - 30.0) / 29.0):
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
	for i in 11:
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
		wing.cyl(0.13, 0.13, 1.1, Vector3(side * 1.3, 2.68, 0.2), Color("d8342c"), 8, Vector3(-PI / 2, 0, 0))
		wing.cyl(0.0, 0.13, 0.35, Vector3(side * 1.3, 2.68, -0.52), Color("f4f7fb"), 8, Vector3(-PI / 2, 0, 0))
	wing.rod(Vector3(-0.8, 1.25, -0.2), Vector3(0.8, 1.25, -0.2), 0.05, Color("30343c"))
	var glider := wing.node(rig)
	glider.name = "Glider"
	glider.visible = false
	var fire := LowPoly.new()
	for side: float in [-1.3, 1.3]:
		fire.cyl(0.0, 0.16, 2.0, Vector3(side, 2.68, 1.75), Color("ff8a2a"), 6, Vector3(PI / 2, 0, 0))
		fire.cyl(0.0, 0.09, 1.2, Vector3(side, 2.68, 1.4), Color("fff0b0"), 6, Vector3(PI / 2, 0, 0))
	var flames := fire.node(glider, Vector3.ZERO, "glow")
	flames.name = "Flames"
	flames.visible = false
	# Le vent s'enroule aux bouts de l'aile, et plus finement sous la toile.
	var wind: Array[Ribbon] = []
	for side: float in [-1.0, 1.0]:
		wind.append(Ribbon.create(glider, Vector3(side * 5.0, 2.7, 1.35), 0.2, 1.1))
		wind.append(Ribbon.create(glider, Vector3(side * 2.6, 2.75, 1.5), 0.07, 0.6))
	rig.set_meta("wind", wind)
	return rig


## Plus on va vite, plus la traînée se voit.
func _stir(rig: Node3D, pace: float) -> void:
	for ribbon: Ribbon in rig.get_meta("wind"):
		ribbon.strength = clampf(0.35 + (pace - 10.0) / 45.0, 0.35, 1.0)


func _burn(rig: Node3D, on: bool) -> void:
	var flames: Node3D = rig.get_node("Glider/Flames")
	flames.visible = on
	flames.scale.z = randf_range(0.7, 1.3)


## Au galop, pattes tendues.
static func _shape_deer(lp: Sculpt, nose: Sculpt) -> void:
	var coat := Color("7d5636")
	var pale := Color("d8c6a8")
	var horn := Color("d9c7a0")
	lp.tube([[Vector3(0, 1.12, 0.78), 0.2], [Vector3(0, 1.14, 0.5), 0.31], [Vector3(0, 1.08, 0.1), 0.32], [Vector3(0, 1.12, -0.35), 0.33], [Vector3(0, 1.22, -0.58), 0.24]], coat)
	lp.egg(Vector3(0.22, 0.2, 0.55), Vector3(0, 0.95, 0.05), pale)
	lp.tube([[Vector3(0, 1.15, -0.45), 0.24], [Vector3(0, 1.42, -0.66), 0.17], [Vector3(0, 1.72, -0.82), 0.13]], coat)
	lp.rock(0.24, Vector3(0, 1.12, -0.6), pale, 1.0, Vector3(0.9, 1.2, 0.75))
	lp.egg(Vector3(0.14, 0.15, 0.19), Vector3(0, 1.86, -0.9), coat)
	lp.tube([[Vector3(0, 1.85, -0.95), 0.115], [Vector3(0, 1.8, -1.1), 0.09], [Vector3(0, 1.78, -1.2), 0.075]], coat.lightened(0.08))
	lp.rock(0.11, Vector3(0, 1.32, 0.95), Color("efe6d6"), 2.0)
	for side: float in [-1.0, 1.0]:
		lp.egg(Vector3(0.045, 0.1, 0.03), Vector3(side * 0.19, 1.96, -0.82), coat.darkened(0.1), Vector3(0, 0, side * -1.0))
		lp.tube([[Vector3(side * 0.07, 1.98, -0.85), 0.035], [Vector3(side * 0.24, 2.22, -0.74), 0.032], [Vector3(side * 0.42, 2.5, -0.7), 0.028], [Vector3(side * 0.4, 2.76, -0.8), 0.022], [Vector3(side * 0.33, 2.95, -0.95), 0.008]], horn)
		lp.tube([[Vector3(side * 0.24, 2.22, -0.74), 0.028], [Vector3(side * 0.24, 2.42, -0.95), 0.022], [Vector3(side * 0.28, 2.6, -1.12), 0.007]], horn)
		lp.tube([[Vector3(side * 0.42, 2.5, -0.7), 0.026], [Vector3(side * 0.56, 2.64, -0.62), 0.02], [Vector3(side * 0.64, 2.82, -0.6), 0.007]], horn)
		for leg: Array in [[Vector3(side * 0.17, 1.0, -0.42), Vector3(side * 0.18, 0.72, -0.72), Vector3(side * 0.18, 0.5, -1.08)], [Vector3(side * 0.17, 1.0, 0.6), Vector3(side * 0.18, 0.74, 0.92), Vector3(side * 0.18, 0.46, 1.24)]]:
			lp.tube([[leg[0], 0.13], [leg[1], 0.062], [leg[2], 0.045]], coat.darkened(0.15))
			lp.egg(Vector3(0.055, 0.045, 0.07), leg[2], Color("2a1d16"))
		nose.ball(0.036, Vector3(side * 0.105, 1.92, -1.02), Color("ff3b2a"))
	nose.ball(0.085, Vector3(0, 1.79, -1.26), Color("ff2a1e"))


func _make_deer(parent: Node3D) -> Node3D:
	if _deer_mesh == null:
		var lp := Sculpt.new()
		var nose := Sculpt.new()
		_shape_deer(lp, nose)
		_deer_mesh = lp.commit()
		_nose_mesh = nose.commit("glow")
	var node := Node3D.new()
	parent.add_child(node)
	for part: ArrayMesh in [_deer_mesh, _nose_mesh]:
		var shown := MeshInstance3D.new()
		shown.mesh = part
		node.add_child(shown)
	return node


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
	_santa.add_child(_team)
	_team.visible = false
	var reins := LowPoly.new()
	for side: float in [-0.65, 0.65]:
		_make_deer(_team).position = Vector3(side, -0.2, -3.4)
		reins.rod(Vector3(side, 1.0, -1.3), Vector3(side, 1.0, -3.2), 0.04, Color("3a2418"))
	reins.node(_team)
	var lantern := OmniLight3D.new()
	lantern.light_color = Color("ff5a2c")
	lantern.light_energy = 4.0
	lantern.omni_range = 14
	lantern.position = Vector3(0, 2.0, -2.0)
	_santa.add_child(lantern)


# --- Déroulement ------------------------------------------------------------------

func _start_sled() -> void:
	stage = Stage.SLED
	_summits.visible = false
	_team.visible = false
	var rank := Net.slot(Net.me()) % 9
	var x := (rank + 1) / 2 * (3.0 if rank % 2 == 1 else -3.0)
	pos = Vector3(x, snow(x, 0), 0)
	speed = 14.0
	_place_santa(SANTA_START)
	_safe = 2.0
	_ball_in = 3.0
	_rig.visible = true
	_show_vehicle(_rig, false)
	_camera.position = pos + Vector3(0, 3.6, 8.0)
	Game.objective("Fuir en motoneige jusqu'à la falaise")
	Game.say("Gauche/droite : évite les sapins et les boules de neige. Écarte-toi quand le Père Noël charge !")


func _start_glide() -> void:
	stage = Stage.GLIDE
	_santa.visible = true
	_summits.visible = true
	_team.visible = true
	_rig.visible = true
	for light in _lane:
		light.visible = false
	for ball in balls:
		ball.node.queue_free()
	balls.clear()
	for one in deer:
		one.node.queue_free()
	deer.clear()
	_deer_in = 4.0
	_lift = 0.0
	stamina = 1.0
	_spent = false
	pos = Vector3(clampf(pos.x, -20, 20), height(0, CLIFF) + 6.0, CLIFF - 2.0)
	speed = 20.0
	_place_santa(AIR_START)
	_santa_y = pos.y + 4.0
	_spray.emitting = false
	_show_vehicle(_rig, true)
	Game.objective("Semer le traîneau jusqu'à la vallée")
	Game.say("Avant : piquer.  Arrière : cabrer.  %s : fusée, qui fait monter, ou foncer en piqué.\nEsquive le traîneau et les rennes." % ("Fusée" if Game.touch else Controls.name_of("run")))


func _on_state(peer: int, state: Array) -> void:
	if not others.has(peer) or state.size() != 5:
		return
	var rig := others[peer]
	if Net.is_vanished(peer):
		rig.visible = false
		return
	rig.set_meta("goal", state[0])
	rig.set_meta("vel", state[3])
	rig.set_meta("sled", state[2] == Stage.SLED)
	rig.rotation = state[1]
	if not rig.visible or rig.position.distance_to(state[0]) > 25.0:
		rig.position = state[0]
	rig.visible = state[2] != Stage.WRECK
	_show_vehicle(rig, state[2] != Stage.SLED)
	_burn(rig, state[2] == Stage.GLIDE and state[4])
	_stir(rig, state[3].length())


## Messages des autres joueurs, vérifiés : chocs, explosions, boules de neige.
func _on_shared(sender: int, what: String, args: Array) -> void:
	if what in ["ram", "boom"] and (Net.is_vanished(sender) or Net.is_vanished(Net.me())):
		return
	match what:
		"ram":
			if args.size() == 1 and args[0] == Net.me() and stage == Stage.SLED and _safe <= 0.0 and others.has(sender) and others[sender].position.distance_to(pos) < 9.0:
				explode("%s t'a percuté !" % Net.title(sender))
		"boom":
			if args.size() == 1 and args[0] is Vector3 and args[0].is_finite() and others.has(sender):
				others[sender].visible = false
				_blast(args[0], Net.look(sender))
		"ball":
			if args.size() == 3 and args[0] is Vector3 and args[0].is_finite() and args[1] is Vector3 and args[1].is_finite() and args[2] is float and balls.size() < 24:
				_add_ball(args[0], (args[1] as Vector3).limit_length(30.0), clampf(args[2], 0.5, 2.0))
		"deer":
			if stage == Stage.GLIDE and args.size() == 2 and args[0] is Vector3 and args[0].is_finite() and args[1] is Vector3 and args[1].is_finite() and deer.size() < 16:
				_add_deer(args[0], (args[1] as Vector3).limit_length(40.0))


func on_peer_left(peer: int) -> void:
	if others.has(peer):
		others[peer].queue_free()
		others.erase(peer)


func _physics_process(dt: float) -> void:
	for rig: Node3D in others.values():
		if rig.has_meta("goal"):
			# Il avance pendant le trajet du message : on prolonge sa course.
			rig.set_meta("goal", rig.get_meta("goal") + rig.get_meta("vel") * dt)
			rig.position = rig.position.lerp(rig.get_meta("goal"), minf(1.0, 12.0 * dt))
	_tick += 1
	if _tick % 3 == 0:
		var pace := Vector3(_drift, _climb if stage == Stage.GLIDE else 0.0, -speed) if stage in [Stage.SLED, Stage.GLIDE] else Vector3.ZERO
		Net.send_state([_rig.position, _rig.rotation, stage, pace, (_rig.get_node("Glider/Flames") as Node3D).visible])
	var input := Game.move_vector()
	match stage:
		Stage.SLED:
			_sled_step(dt, input)
		Stage.GLIDE:
			_glide_step(dt, input)
		Stage.WRECK:
			_wreck_step(dt)
	_tumble(dt)
	if stage == Stage.DONE or not is_inside_tree():
		return
	_shaker.rumble(clampf((speed - 12.0) / (26.0 if stage == Stage.SLED else 50.0), 0.0, 1.0) * (0.7 if stage == Stage.SLED else 0.9))
	_shaker.step(dt, 0.0)
	_bank = lerpf(_bank, -input.x * (0.25 if stage == Stage.SLED else 0.6), 5.0 * dt)
	_rig.position = pos
	_rig.rotation = Vector3(_pitch(input), -input.x * 0.2, _bank)
	_camera.position = _camera.position.lerp(pos + Vector3(-_bank * 2.0, 3.6, 8.0), minf(1.0, 10.0 * dt))
	_camera.look_at(pos + Vector3(0, 1.3, -7))
	_shaker.apply(_camera)
	_camera.fov = lerpf(_camera.fov, minf(125.0, Game.fov - 13.0 + speed * 0.7), 3.0 * dt)


func _pitch(input: Vector2) -> float:
	if stage == Stage.GLIDE:
		return input.y * 0.3 + _lift * 0.012
	return atan2(height(pos.x, pos.z - 2.0) - height(pos.x, pos.z), 2.0)


func _sled_step(dt: float, input: Vector2) -> void:
	_safe -= dt
	_ram_wait -= dt
	var before := pos.x
	var top := 28.0 if input.y < -0.1 else (12.0 if input.y > 0.1 else 21.0)
	speed = move_toward(speed, top, 11.0 * dt)
	pos.x = clampf(pos.x + input.x * 15.0 * dt, -HALF_WIDTH, HALF_WIDTH)
	pos.z -= speed * dt
	pos.y = snow(pos.x, pos.z)
	_drift = lerpf(_drift, (pos.x - before) / dt, minf(1.0, 20.0 * dt))
	# Elle clignote tant qu'elle ne risque rien.
	_rig.visible = _safe <= 0.0 or fmod(_safe, 0.2) > 0.07
	_spray.emitting = true
	_spray.initial_velocity_max = 2.0 + speed * 0.22
	_tracks.follow("me", pos)
	_chase(dt)
	_roll(dt)
	if _safe <= 0.0 and stage == Stage.SLED:
		if hits(trees, 1.35):
			explode("En plein dans le sapin !")
		elif absf(gap) < 2.6 and absf(_santa_at.x - pos.x) < 1.9:
			_restart = true
			explode("Rattrapé ! On recommence la descente.")
	if stage == Stage.SLED:
		_ram(dt)
		if pos.z <= CLIFF:
			_start_glide()


func _place_santa(behind: float) -> void:
	charging = true
	_warned = false
	gap = behind
	_santa_at = Vector2(clampf(-pos.x, -12, 12), pos.z + behind)


## Il fonce tout droit, plus vite que nous, mais tourne à peine. Esquivé, il nous
## dépasse, se range sur le côté, freine, et revient à la charge.
func _chase(dt: float) -> void:
	gap = _santa_at.y - pos.z
	if charging:
		if gap > SANTA_COMMIT:
			_santa_at.x = move_toward(_santa_at.x, pos.x, SANTA_SIDE * dt)
		_santa_at.y -= SANTA_SPEED * dt
		if gap < 24.0 and not _warned:
			_warned = true
			Game.say("Il charge ! Sors de la ligne rouge !")
		if gap < -16.0:
			charging = false
	else:
		_santa_at.x = move_toward(_santa_at.x, (HALF_WIDTH - 3.0) * (-1.0 if pos.x > 0.0 else 1.0), 9.0 * dt)
		_santa_at.y -= 9.0 * dt
		if gap > SANTA_START - 4.0:
			_place_santa(SANTA_START)
	gap = _santa_at.y - pos.z
	_santa.position = Vector3(_santa_at.x, height(_santa_at.x, _santa_at.y), _santa_at.y)
	# Il ne doit pas boucher la vue en traversant la caméra.
	_santa.visible = _santa.position.distance_to(_camera.position - Vector3.UP * 2.5) > 3.6
	# On ne voit pas derrière soi : des balises rouges montrent sa trajectoire.
	for i in _lane.size():
		var z := pos.z + 3.0 - i * 3.2
		_lane[i].visible = charging and gap > -1.0 and gap < 26.0 and z < _santa_at.y and (_tick / 6 + i) % 3 != 0
		_lane[i].position = Vector3(_santa_at.x, snow(_santa_at.x, z) + 0.12, z)


## Deux motoneiges qui se touchent se repoussent ; un vrai choc détruit celle qui
## le subit. La plus rapide vers l'autre est celle qui frappe : les deux joueurs
## arrivent au même résultat.
func _ram(dt: float) -> void:
	if Net.is_vanished(Net.me()):
		return
	for peer: int in others:
		var rig := others[peer]
		if not rig.visible or not rig.get_meta("sled", false):
			continue
		var away := Vector2(rig.position.x - pos.x, rig.position.z - pos.z)
		if absf(away.x) > 1.5 or absf(away.y) > 2.7:
			continue
		var dir := Vector2(away.x, away.y * 0.55).normalized()
		var theirs: Vector3 = rig.get_meta("vel")
		var push := Vector2(_drift, -speed).dot(dir)
		var closing := push - Vector2(theirs.x, theirs.z).dot(dir)
		if closing > RAM_SPEED and push > -Vector2(theirs.x, theirs.z).dot(dir) and _ram_wait <= 0.0:
			_ram_wait = 0.8
			speed *= 0.75
			_shaker.hit(0.6)
			Net.share("ram", [peer])
			Game.say("Tu as percuté %s !" % Net.title(peer))
		pos.x = clampf(pos.x - (signf(away.x) if away.x != 0.0 else 1.0) * 6.0 * dt, -HALF_WIDTH, HALF_WIDTH)


## Notre motoneige explose ; on repart un peu plus haut, le Père Noël plus près.
func explode(why: String) -> void:
	if stage not in [Stage.SLED, Stage.GLIDE]:
		return
	_aloft = stage == Stage.GLIDE
	stage = Stage.WRECK
	blasts += 1
	_wreck = WRECK_TIME
	_rig.visible = false
	_spray.emitting = false
	Game.rumble(1.0, 0.9)
	Game.say(why)
	Net.share("boom", [pos])
	_blast(pos, Game.look)


## L'explosion, la même pour tous, et le pilote projeté en l'air.
func _blast(at: Vector3, look: Array[int]) -> void:
	Fx.explosion(self, at)
	_shaker.hit(1.0 - at.distance_to(pos) / 60.0)
	var rider := Figure.dressed(look)
	add_child(rider)
	rider.position = at + Vector3.UP * 0.5
	_flying.append({"node": rider, "vel": Vector3(randf_range(-4, 4), 11.0, -9.0), "left": 2.6})


func _tumble(dt: float) -> void:
	for flight: Dictionary in _flying.duplicate():
		var node: Node3D = flight.node
		flight.left -= dt
		var ground := snow(node.position.x, node.position.z)
		if node.position.y > ground + 0.2 or flight.vel.y > 0.0:
			flight.vel += Vector3.DOWN * 18.0 * dt
			node.position += flight.vel * dt
			node.rotate_object_local(Vector3.RIGHT, -7.0 * dt)
		else:
			node.position.y = ground + 0.2
			node.rotation = Vector3(-PI / 2, node.rotation.y, 0)
		if flight.left <= 0.0:
			node.queue_free()
			_flying.erase(flight)


func _wreck_step(dt: float) -> void:
	_wreck -= dt
	speed = 0.0
	_drift = 0.0
	Game.rocket = -1.0
	_roll(dt)
	if _wreck > 0.0:
		return
	if _restart:
		_restart = false
		_start_sled()
		return
	if _aloft:
		_fly_again()
		return
	stage = Stage.SLED
	pos.z = minf(pos.z + 14.0, 0.0)
	pos.x = _clear_lane()
	pos.y = snow(pos.x, pos.z)
	speed = 14.0
	_safe = 2.4
	_ball_in = 2.0
	_place_santa(SANTA_START - 6.0)


## Après un renne : une nouvelle aile, un peu plus haut, sans refaire tout le vol.
func _fly_again() -> void:
	stage = Stage.GLIDE
	for one in deer:
		one.node.queue_free()
	deer.clear()
	_deer_in = 3.0
	_lift = 0.0
	stamina = 1.0
	_spent = false
	speed = 20.0
	pos.y = minf(maxf(pos.y + 12.0, height(pos.x, pos.z) + 45.0), height(0, CLIFF) + CEILING)
	_rig.visible = true
	_place_santa(AIR_START)
	_santa_y = pos.y + 4.0


## L'endroit de la piste où l'on a le plus de champ libre devant soi.
func _clear_lane() -> float:
	var best := 0.0
	var room := -1.0
	for i in 15:
		var x := (i - 7) * 2.8
		var free := 60.0
		for tree in trees:
			var ahead := pos.z - tree.z
			if ahead > -3.0 and absf(tree.x - x) < 2.6:
				free = minf(free, ahead)
		if free - absf(x) * 0.2 > room:
			room = free - absf(x) * 0.2
			best = x
	return best


## Les boules de neige dévalent les pentes de chaque côté et coupent la piste.
func _roll(dt: float) -> void:
	_ball_in -= dt
	if _ball_in <= 0.0 and stage == Stage.SLED:
		# Chaque joueur en lâche, et tous voient les mêmes.
		_ball_in = randf_range(1.8, 3.0) * Net.peers().size()
		var side := -1.0 if randf() < 0.5 else 1.0
		var z := pos.z - (speed - 7.0) * BALL_FLIGHT
		if z - 7.0 * BALL_FLIGHT > CLIFF + 20.0:
			var from := Vector3(side * (HALF_WIDTH + 22.0), 0, z)
			var goal := clampf(pos.x + randf_range(-6, 6), -HALF_WIDTH, HALF_WIDTH)
			var vel := Vector3((goal - from.x) / BALL_FLIGHT, 0, -7.0)
			var radius := randf_range(0.9, 1.7)
			_add_ball(from, vel, radius)
			Net.share("ball", [from, vel, radius])
	for ball: Dictionary in balls.duplicate():
		var node: Node3D = ball.node
		var radius: float = ball.radius
		node.position += ball.vel * dt
		node.position.y = snow(node.position.x, node.position.z) + radius * 0.85
		node.rotate(Vector3.UP.cross(ball.vel).normalized(), ball.vel.length() / radius * dt)
		var at := Vector2(node.position.x, node.position.z)
		if stage == Stage.SLED and _safe <= 0.0 and at.distance_to(Vector2(pos.x, pos.z)) < radius + 0.7:
			explode("Écrasé par une boule de neige !")
			_pop(ball)
		elif trees.any(func(tree: Vector3) -> bool: return at.distance_to(Vector2(tree.x, tree.z)) < radius * 0.7 + 0.3):
			_pop(ball)
		elif absf(at.x) > 58.0 or at.y < CLIFF + 6.0 or at.y > pos.z + 60.0:
			node.queue_free()
			balls.erase(ball)


func _add_ball(from: Vector3, vel: Vector3, radius: float) -> void:
	if _ball_mesh == null:
		var lp := LowPoly.new()
		lp.tone = 0.1
		lp.rock(1.0, Vector3.ZERO, Color("e9f2fc"), 3)
		_ball_mesh = lp.commit()
	var node := MeshInstance3D.new()
	node.mesh = _ball_mesh
	node.scale = Vector3.ONE * radius
	add_child(node)
	node.position = Vector3(from.x, snow(from.x, from.z) + radius, from.z)
	balls.append({"node": node, "vel": vel, "radius": radius})


func _pop(ball: Dictionary) -> void:
	Fx.burst(self, ball.node.position)
	ball.node.queue_free()
	balls.erase(ball)


func hits(obstacles: Array[Vector3], radius: float) -> bool:
	for o in obstacles:
		if Vector2(pos.x - o.x, pos.z - o.z).length() < radius:
			return true
	return false


func _glide_step(dt: float, input: Vector2) -> void:
	speed = move_toward(speed, 20.0 - input.y * 8.0, 8.0 * dt)
	_climb = -SINK + input.y * (2.0 if input.y > 0.0 else 7.0)
	if hits(drafts, 9.0):
		_climb += 14.0
	if _rockets(dt):
		var push := _thrust(input.y)
		speed = move_toward(speed, push.x, 160.0 * dt)
		_lift = move_toward(_lift, push.y, 90.0 * dt)
	else:
		_lift = move_toward(_lift, 0.0, ROCKET_FADE * dt)
	_climb += _lift
	_stir(_rig, Vector2(speed, _climb).length())
	_drift = input.x * 17.0
	pos += Vector3(_drift, _climb, -speed) * dt
	pos.x = clampf(pos.x, -85, 85)
	pos.y = minf(pos.y, height(0, CLIFF) + CEILING)
	var progress := clampf((CLIFF - pos.z) / (CLIFF - LANDING), 0.0, 1.0)
	_dawn(progress)
	_hunt(dt)
	_herd(dt)
	if stage != Stage.GLIDE:
		return
	if pos.z <= LANDING:
		stage = Stage.DONE
		Game.rocket = -1.0
		for light in _lane:
			light.visible = false
		Game.objective("")
		Game.say("Le traîneau fait demi-tour. C'est fini… non ?")
		Net.ready_for("win")
	elif pos.y < height(pos.x, pos.z) + 1.0 or (pos.y < VALLEY + 236.0 and hits(pillars, 9.5)):
		_shaker.hit(1.0)
		_start_glide()
		Game.say("Crash ! Nouveau décollage.")
	elif absf(gap) < 3.6 and Vector2(_santa_at.x - pos.x, _santa_y - pos.y).length() < 2.6:
		Game.rumble(1.0, 0.9)
		_shaker.hit(1.0)
		_start_glide()
		Game.say("Rattrapé en plein vol ! Nouveau décollage.")


## Ce que donne la fusée selon l'aile : x la vitesse, y la montée.
static func _thrust(tilt: float) -> Vector2:
	var to: Array = ROCKET_CLIMB if tilt > 0.0 else ROCKET_DIVE
	return Vector2(ROCKET_FLAT[0], ROCKET_FLAT[1]).lerp(Vector2(to[0], to[1]), absf(tilt))


## Fusées de l'aile : une demi-seconde de réserve, longue à recharger.
func _rockets(dt: float) -> bool:
	var on := Game.held("run") and not Game.ui_open and not _spent and stamina > 0.0
	if Net.is_creative(Net.me()):
		stamina = 1.0
	elif on:
		stamina = maxf(0.0, stamina - ROCKET_USE * dt)
		_spent = stamina == 0.0
	else:
		stamina = minf(1.0, stamina + ROCKET_REST * dt)
		if stamina > 0.35:
			_spent = false
	if on:
		_shaker.rumble(1.4)
		if not (_rig.get_node("Glider/Flames") as Node3D).visible:
			Game.rumble(0.5, 0.3)
	_burn(_rig, on)
	Game.rocket = stamina
	return on


## Le traîneau en vol, comme sur la piste : il fonce, on s'écarte ou on plonge, il
## dépasse, freine et revient.
func _hunt(dt: float) -> void:
	gap = _santa_at.y - pos.z
	if charging:
		if gap > AIR_COMMIT:
			_santa_at.x = move_toward(_santa_at.x, pos.x, AIR_SIDE * dt)
			_santa_y = move_toward(_santa_y, pos.y, AIR_SIDE * dt)
		_santa_y -= SINK * dt
		_santa_at.y -= AIR_SPEED * dt
		if gap < 28.0 and not _warned:
			_warned = true
			Game.say("Le traîneau charge ! Sors de la ligne rouge !")
		if gap < -20.0:
			charging = false
	else:
		_santa_at.x = move_toward(_santa_at.x, -40.0 if pos.x > 0.0 else 40.0, 12.0 * dt)
		_santa_y = move_toward(_santa_y, pos.y + 8.0, 9.0 * dt)
		_santa_at.y -= 7.0 * dt
		if gap > AIR_START - 5.0:
			_place_santa(AIR_START)
	# Semé par une fusée, il ne disparaît pas pour autant.
	_santa_at.y = minf(_santa_at.y, pos.z + 75.0)
	gap = _santa_at.y - pos.z
	_santa.position = Vector3(_santa_at.x, _santa_y - 1.0 + sin(_tick * 0.05) * 0.3, _santa_at.y)
	_santa.visible = _santa.position.distance_to(_camera.position - Vector3.UP * 2.5) > 6.0
	for i in _lane.size():
		var z := pos.z + 3.0 - i * 3.6
		_lane[i].visible = charging and gap > -1.0 and gap < 30.0 and z < _santa_at.y and (_tick / 6 + i) % 3 != 0
		_lane[i].position = Vector3(_santa_at.x, _santa_y - SINK * (_santa_at.y - z) / AIR_SPEED, z)


## Des rennes échappés arrivent de face, nez rouge allumé.
func _herd(dt: float) -> void:
	_deer_in -= dt
	if _deer_in <= 0.0:
		_deer_in = randf_range(1.6, 2.6) * Net.peers().size()
		var goal := pos + Vector3(randf_range(-7, 7), -SINK * DEER_FLIGHT + randf_range(-3, 3), -20.0 * DEER_FLIGHT)
		var vel := Vector3(randf_range(-5, 5), randf_range(-2, 2), 16.0)
		var from := goal - vel * DEER_FLIGHT
		if from.z > LANDING + 10.0 and from.y > height(from.x, from.z) + 6.0:
			_add_deer(from, vel)
			Net.share("deer", [from, vel])
	for one: Dictionary in deer.duplicate():
		var node: Node3D = one.node
		node.position += one.vel * dt
		node.rotation.x = sin(_tick * 0.25 + node.position.x) * 0.25
		var at := node.position + Vector3.UP * 1.1
		if at.distance_to(pos + Vector3.UP * 1.4) < 2.4:
			_lose(one)
			explode("Un renne t'a percuté !")
			return
		elif pillars.any(func(p: Vector3) -> bool: return Vector2(at.x - p.x, at.z - p.z).length() < 9.0):
			_lose(one)
		elif at.z > pos.z + 40.0:
			node.queue_free()
			deer.erase(one)


func _add_deer(from: Vector3, vel: Vector3) -> void:
	var node := _make_deer(self)
	node.position = from
	node.rotation.y = atan2(-vel.x, -vel.z)
	deer.append({"node": node, "vel": vel})


func _lose(one: Dictionary) -> void:
	Fx.burst(self, one.node.position)
	one.node.queue_free()
	deer.erase(one)


func _dawn(progress: float) -> void:
	var material := _env.sky.sky_material as ProceduralSkyMaterial
	material.sky_top_color = Color("0a1436").lerp(Color("5a8fd0"), progress)
	material.sky_horizon_color = Color("35498a").lerp(Color("ffb27a"), progress)
	_env.fog_light_color = Color("2a3a70").lerp(Color("f0b795"), progress)
	_env.ambient_light_energy = 0.5 + progress * 0.4
