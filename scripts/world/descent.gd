extends Level
## Final : la fuite sur la montagne (Slope), en motoneige puis en deltaplane, plusieurs
## fois. À la troisième personne, physique simplifiée et déterministe.
## Au bout de la neige, on saute avant les rochers, où la motoneige explose, et un second
## saut ouvre l'aile. Au bout du vol, on s'accroupit deux fois au-dessus d'une motoneige
## garée pour lâcher l'aile et tomber dessus. Le premier vol finit mal : un renne déchire
## la voile, et il faut en enfiler une neuve soi-même dans l'inventaire.
## En bas, la police attend (Arrest).
##
## À plusieurs, chacun pilote son engin, a son propre poursuivant, et voit les autres.

enum Stage { SLED, GLIDE, DONE, WRECK, LEAP, FOOT, ARREST }

const FAST := 40.0 ## Motoneige à fond, au naturel et au frein.
const CRUISE := 32.0
const SLOW := 19.0
const SANTA_SPEED := 48.0 ## Plus rapide que nous en ligne droite…
const SANTA_SIDE := 6.0 ## … mais très lent sur les côtés une fois lancé : on l'esquive.
const SANTA_COMMIT := 10.0 ## Plus près, il ne corrige plus : la ligne rouge ne ment pas.
const SANTA_START := 48.0
const LANE := 30.0 ## La ligne rouge apparaît à cette distance, pile derrière nous.
const RAM_SPEED := 3.5 ## Vitesse de rapprochement à partir de laquelle un choc fait exploser.
const WRECK_TIME := 1.8
const BALL_FLIGHT := 3.0 ## Secondes avant qu'une boule de neige croise notre route.

const AIR_SPEED := 46.0
const AIR_SIDE := 7.0
const AIR_COMMIT := 12.0
const AIR_START := 60.0
const SINK := 0.8 ## L'aile s'enfonce un peu sous la ligne de la pente, en m/s.
const CEILING := 42.0 ## Hauteur la plus grande au-dessus de cette ligne.
## La fusée pousse où pointe l'aile : [vitesse visée, élan vers le haut], en m/s,
## en piqué, à plat et cabré.
const ROCKET_DIVE := [68.0, 4.0]
const ROCKET_FLAT := [44.0, 13.0]
const ROCKET_CLIMB := [30.0, 18.0]
const ROCKET_FADE := 9.0 ## L'élan retombe, une fois la fusée éteinte.
const ROCKET_USE := 2.2 ## Dix fois la course à pied (Player).
const ROCKET_REST := 0.16 / 3.0 ## Trois fois plus lent qu'à pied.
const DEER_FLIGHT := 2.6 ## Secondes avant qu'un renne croise notre route.
const HERD_TIME := 6.5 ## Durée d'une charge de rennes.

const FALL := 22.0 ## Chute libre, en m/s².
const LEAP_UP := 11.0
const EARLY := 120.0 ## Trop loin des rochers, on ne saute pas de la motoneige.
const LAST := 110.0 ## Passé les motoneiges garées de cette distance, c'est trop tard.
const CATCH := 3.4 ## Tombé si près d'une motoneige, on est dessus.
const TWICE := 0.45 ## Secondes entre deux appuis pour lâcher l'aile.
const LOOK_BACK := 1.5 ## Secondes sans toucher à la caméra avant qu'elle revienne derrière.
const REPAIR := 45.0 ## Secondes pour changer de voile avant que le Père Noël arrive.

const HALF_WIDTH := Slope.HALF_WIDTH

var stage := Stage.SLED
var zone := 0 ## Dans Slope.ZONES.
var pos := Vector3.ZERO
var speed := CRUISE
var gap := SANTA_START ## Avance sur le traîneau du Père Noël ; négative s'il est devant.
var charging := true ## Faux quand il freine pour repasser derrière.
var balls: Array[Dictionary] = [] ## {node, vel, radius}
var blasts := 0 ## Nombre d'explosions ou de chutes.
var trees: Array[Vector3] = []
var rocks: Array[Vector3] = []
var needles: Array[Array] = [] ## [pied, rayon, sommet]
var parked: Array[Vector3] = []
var others: Dictionary[int, Node3D] = {}
var stamina := 1.0 ## Réserve de la fusée.
var deer: Array[Dictionary] = [] ## Rennes en vol : {node, vel}
var flocks: Array[Dictionary] = [] ## Oiseaux en bande : {multi, node, vel, at}
var herding := false ## Aux rennes de charger ; sinon, c'est au Père Noël.
var arrest: Arrest
var _santa_at := Vector2.ZERO ## x et z.
var _santa_y := 0.0
var _warned := false
var _safe := 0.0 ## Répit après un départ.
var _wreck := 0.0
var _again := Callable() ## Où l'on repart après une chute.
var _ball_in := 4.0
var _ram_wait := 0.0
var _drift := 0.0 ## Vitesse latérale, pour les chocs.
var _flying: Array[Dictionary] = [] ## Pilotes projetés : {node, vel, left}
var _lane: Array[MeshInstance3D] = [] ## Balises rouges devant le traîneau.
var _spent := false ## Vidée : il faut attendre un peu avant de rallumer.
var _deer_in := 0.0
var _herd_left := 0.0
var _flock_in := 4.0
var _stun := 0.0 ## Secoué par des oiseaux : l'aile n'obéit plus.
var _lift := 0.0 ## Élan vers le haut laissé par la fusée.
var _climb := 0.0 ## Vitesse verticale, hors de la neige.
var _crouched := -9.0 ## Heure du dernier appui.
var _clock := 0.0
var _torn := false ## Le renne a déchiré la voile : on tombe vers la neige.
var _fate: Dictionary = {} ## Ce renne-là, qu'on n'évite pas.
var _fall := {} ## La chute qu'il provoque : {from, to, time}
var _repair := 0.0
var _taught: Array[int] = [] ## Vols dont on a déjà dit les commandes.
var _nagged := 0.0
var _empty: Array[Dictionary] = [] ## Motoneiges sans pilote : {node, at, speed, end}
var _marks: Array[MeshInstance3D] = [] ## Repères sur les motoneiges à viser.
var _target: MeshInstance3D ## Où l'on tomberait en lâchant l'aile maintenant.
var _clouds: Array[Cumulus] = []
var _soaked := 0.0 ## Épaisseur du nuage que l'on traverse.
var _wisps := 0.0 ## Secondes de traînée après en être sorti.
var _deer_mesh: ArrayMesh
var _nose_mesh: ArrayMesh
var _team := Node3D.new() ## Rennes attelés, en vol seulement.
var _bank := 0.0
var _ball_mesh: ArrayMesh
var _sled_mesh: ArrayMesh
var _tick := 0
var _rig: Node3D
var _spray: CPUParticles3D
var _tracks: SnowTracks
var _santa := Node3D.new()
var _camera := Camera3D.new()
var _eye := Vector3.ZERO ## Où serait la caméra si on ne la tournait pas.
var _turn := Vector2.ZERO ## Tournée par le joueur : autour de lui, et en hauteur.
var _still := 0.0 ## Depuis combien de temps il n'y touche plus.
var _stepped := 0 ## Dernier pas de jeu, en ms.
var _env: Environment
var _shaker := Shake.new()
var _peaks := Node3D.new() ## Les sommets d'en face : loin en dessous au départ, autour de nous en bas.


func _init() -> void:
	super()
	needs_player = false
	has_bag = true


func tune() -> String:
	return "chasse" if stage != Stage.ARREST and stage != Stage.DONE else ""


func status() -> String:
	var chaser := "Père Noël : %d m%s" % [int(absf(gap)), " devant" if gap < -3.0 else ""]
	var left := int(maxf(0.0, pos.z - Slope.BOTTOM))
	match stage:
		Stage.SLED, Stage.WRECK:
			var end: float = Slope.ZONES[zone][2]
			return "%s\n%s : %d m\nVallée : %d m" % [chaser, "Rochers" if end > Slope.BOTTOM else "Route", int(maxf(0.0, pos.z - end)), left]
		Stage.GLIDE, Stage.LEAP:
			return "%s\nAltitude : %d m\nVallée : %d m" % ["Rennes en vue !" if herding else chaser, int(pos.y - Slope.height(pos.x, pos.z)), left]
		Stage.FOOT:
			return "Père Noël : dans %d s" % ceili(_repair)
	return ""


func _ready() -> void:
	_env = sky(Color("0a1436"), Color("35498a"), 0.5, Color("2a3a70"), 0.0016)
	var moon := sun(Color("9dc2ff"), 0.85, Vector3(-32, 165, 0))
	var planet := Vector3(-0.50, 0.30, -0.81)
	Scenery.night_sky(self, moon.basis.z, planet)
	Planet.create(self, planet, 22.0, moon.basis.z, Color("35498a"), 0.4)
	Backdrop.create(self, Cumulus.night(Color("7189c4"), Color("35498a")), moon.basis.z, 0.55)
	Slope.build(self)
	var both := Slope.obstacles()
	trees = both[0]
	rocks = both[1]
	Slope.dress(self, trees, rocks)
	needles = Slope.needles(self)
	parked = Slope.parked()
	_place_clouds(moon.basis.z)
	Slope.peaks(_peaks)
	add_child(_peaks)
	_tracks = SnowTracks.create(self, "sled", 900)
	_rig = _make_rig(Game.look)
	_spray = Fx.spray(_rig, 70, 1.7)
	_spray.position = Vector3(0, 0.15, 1.1)
	breeze = Breeze.create(self, Slope.height)
	breeze.snow = Fx.snowfall(_rig, 160)
	_build_santa()
	_park_sleds()
	arrest = Arrest.new()
	arrest.level = self
	add_child(arrest)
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
	Game.fill(Game.GEAR + 1, Game.GLIDER, 1)
	Game.inventory_changed.emit()
	_start_zone(0)
	Game.objective("Descendre la montagne")
	Game.say("Un deltaplane sur le dos, et la montagne à descendre !")


# --- Décor --------------------------------------------------------------------

## Trois nuages en travers de chaque vol : on passe dedans.
func _place_clouds(moon: Vector3) -> void:
	for i in Slope.ZONES.size():
		if not Slope.ZONES[i][0]:
			continue
		var bank := Scenery.clouds(self, Vector3.ZERO, moon, 5, false, Color("8aa2d8"), Color("35498a"))
		var top: float = Slope.ZONES[i][1]
		for k in bank._clouds.size():
			# Les trois premiers barrent la route, les autres flottent de côté.
			var z: float = top - [150.0, 285.0, 400.0, 210.0, 460.0][k]
			var x: float = [6.0, -14.0, 10.0, -150.0, 160.0][k]
			bank.lay(k, Vector3(x, Slope.line(z) + [-4.0, 2.0, -6.0, 30.0, 25.0][k], z))
		_clouds.append(bank)


func _soak() -> float:
	var thick := 0.0
	for bank in _clouds:
		thick = maxf(thick, bank.inside(pos + Vector3.UP * 1.5))
	return thick


func _park_sleds() -> void:
	var shape := LowPoly.new()
	_shape_sled(shape, Color("c9402f"))
	_sled_mesh = shape.commit()
	var ring := LowPoly.new()
	for i in 14:
		var a := TAU * i / 14.0
		ring.box(Vector3(0.75, 0.1, 0.22), Vector3(sin(a) * 2.6, 0.0, cos(a) * 2.6), Color("ffd34a"), Vector3(0, a, 0))
	var circle := ring.commit("glow")
	var spots: Array[Transform3D] = []
	for spot in parked:
		var slant := atan2(Slope.snow(spot.x, spot.z - 2.0) - spot.y, 2.0)
		spots.append(Transform3D(Basis(Vector3.RIGHT, slant), spot))
		var mark := MeshInstance3D.new()
		mark.mesh = circle
		mark.transform = spots[-1].translated_local(Vector3.UP * 0.3)
		mark.visibility_range_end = 420.0
		add_child(mark)
		_marks.append(mark)
	for k in range(0, spots.size(), Slope.PARKED.size()):
		LowPoly.scatter(self, _sled_mesh, spots.slice(k, k + Slope.PARKED.size()))
	var aim := LowPoly.new()
	for i in 4:
		aim.at(Vector3.ZERO, TAU * i / 4.0).box(Vector3(0.35, 0.1, 1.5), Vector3(0, 0.0, 1.5), Color("ff3b2a"))
	_target = aim.node(self, Vector3.ZERO, "glow")
	_target.visible = false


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
	rig.set_meta("rider", rider)
	var sled := LowPoly.new()
	_shape_sled(sled, coat)
	var body := sled.node(rig)
	body.name = "Sled"
	var headlight := SpotLight3D.new()
	headlight.position = Vector3(0, 0.95, -1.4)
	headlight.rotation.x = -0.12
	headlight.spot_range = 55
	headlight.spot_angle = 35
	headlight.light_energy = 5.0
	body.add_child(headlight)
	_make_wing(rig, coat)
	return rig


static func _shape_sled(sled: LowPoly, coat: Color) -> void:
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


func _make_wing(rig: Node3D, coat: Color) -> void:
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
	# En sortant d'un nuage, l'aile en emporte des lambeaux.
	var mist: Array[Ribbon] = []
	for x: float in [-4.2, -1.6, 1.6, 4.2]:
		var wisp := Ribbon.create(glider, Vector3(x, 2.4, 1.6), 0.75, 1.5)
		wisp.tint = Color(0.86, 0.91, 1.0, 0.75)
		wisp.strength = 0.0
		mist.append(wisp)
	rig.set_meta("mist", mist)
	var puffs := Fx.wisps(rig)
	rig.set_meta("puffs", puffs)
	# La voile déchirée : des lambeaux sur une armature tordue.
	var rags := LowPoly.new()
	for side: float in [-1.0, 1.0]:
		rags.rod(Vector3(0, 2.6, -1.4), Vector3(side * 2.6, 2.2, 0.4), 0.07, Color("30343c"))
		rags.rod(Vector3(side * 2.6, 2.2, 0.4), Vector3(side * 3.1, 1.2, 1.4), 0.07, Color("30343c"))
		for k in 5:
			var at := Vector3(side * (0.5 + k * 0.5), 2.5 - k * 0.09, -0.9 + k * 0.32)
			var tail := at + Vector3(side * 0.2, -0.5 - 0.5 * LowPoly.rand(k, side), 1.3 + LowPoly.rand(k, 2.0))
			for flip: Array in [[at, at + Vector3(side * 0.42, -0.05, 0.25), tail], [at, tail, at + Vector3(side * 0.42, -0.05, 0.25)]]:
				rags.triangle(flip[0], flip[1], flip[2], coat if k % 2 == 0 else Color("f4f7fb"))
	var torn := rags.node(rig)
	torn.name = "Torn"
	torn.visible = false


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


## what : "sled", "glider", "torn", ou "" pour un pilote à pied ou en chute.
func _show_vehicle(rig: Node3D, what: String) -> void:
	(rig.get_node("Sled") as Node3D).visible = what == "sled"
	(rig.get_node("Glider") as Node3D).visible = what == "glider"
	(rig.get_node("Torn") as Node3D).visible = what == "torn"
	if rig.get_meta("shown", "?") != what:
		rig.set_meta("shown", what)
		(rig.get_meta("rider") as Figure).pose(1.2 if what == "sled" else 0.35, 1.1 if what in ["sled", "glider"] else 0.2)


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

## Départ d'une zone, au début ou après s'être fait rattraper.
func _start_zone(index: int) -> void:
	zone = index
	var top: float = Slope.ZONES[index][1]
	_clear_sky()
	if Slope.ZONES[index][0]:
		pos = Vector3(clampf(pos.x, -18, 18), Slope.line(top) + 12.0, top - 12.0)
		_wear()
		_take_off()
		_safe = 1.5
		return
	var rank := Net.slot(Net.me()) % 9
	var x := (rank + 1) / 2 * (3.0 if rank % 2 == 1 else -3.0)
	pos = Vector3(x, 0, top - (0.0 if index == 0 else 90.0))
	_ride(20.0)
	_eye = pos + Vector3(0, 4.6, 8.0)
	_turn = Vector2.ZERO
	_camera.position = _eye


## En selle, à cet endroit.
func _ride(pace: float) -> void:
	stage = Stage.SLED
	pos.y = Slope.snow(pos.x, pos.z)
	speed = pace
	_safe = 2.0
	_ball_in = 2.5
	_lift = 0.0
	_rig.visible = true
	_team.visible = false
	_target.visible = false
	_clear_sky()
	_show_vehicle(_rig, "sled")
	_place_santa(SANTA_START)


## L'aile s'ouvre.
func _take_off() -> void:
	stage = Stage.GLIDE
	zone = clampi(zone if Slope.ZONES[zone][0] else zone + 1, 1, Slope.ZONES.size() - 2)
	speed = maxf(speed, 30.0)
	_lift = 5.0
	_stun = 0.0
	stamina = 1.0
	_spent = false
	_rig.visible = true
	_team.visible = true
	_spray.emitting = false
	_show_vehicle(_rig, "glider")
	_place_santa(AIR_START)
	herding = false
	_flock_in = 3.0
	for ball in balls:
		ball.node.queue_free()
	balls.clear()
	if zone not in _taught:
		_taught.append(zone)
		if zone == 1:
			Game.say("Avant : piquer.  Arrière : cabrer.  %s : fusée." % ("Fusée" if Game.touch else Controls.name_of("run")))
		else:
			Game.say("Au bout, vise une motoneige : %s deux fois pour lâcher l'aile." % ("Accroupi" if Game.touch else Controls.name_of("crouch")))


func _wing_on() -> bool:
	return Game.slots[Game.GEAR + 1] == Game.GLIDER


## Remet un deltaplane en état dans la case du plastron, après une chute.
func _wear() -> void:
	if not _wing_on():
		var old := Game.slots[Game.GEAR + 1]
		var spare := Game.slots.find(Game.GLIDER)
		if spare >= 0:
			Game.fill(spare, "", 0)
		Game.fill(Game.GEAR + 1, Game.GLIDER, 1)
		if not old.is_empty() and old != Game.TORN:
			Game.add_item(old)
		Game.inventory_changed.emit()


func _clear_sky() -> void:
	for one in deer:
		one.node.queue_free()
	deer.clear()
	_fate = {}
	for flock in flocks:
		flock.node.queue_free()
	flocks.clear()
	herding = false


func _on_state(peer: int, state: Array) -> void:
	if not others.has(peer) or state.size() != 5:
		return
	var rig := others[peer]
	if Net.is_vanished(peer) or state[2] in [Stage.ARREST, Stage.DONE]:
		rig.visible = false
		return
	rig.set_meta("goal", state[0])
	rig.set_meta("vel", state[3])
	rig.set_meta("sled", state[2] == Stage.SLED)
	rig.rotation = state[1]
	if not rig.visible or rig.position.distance_to(state[0]) > 25.0:
		rig.position = state[0]
	rig.visible = state[2] != Stage.WRECK
	_show_vehicle(rig, {Stage.SLED: "sled", Stage.GLIDE: "glider"}.get(state[2], ""))
	_burn(rig, state[2] == Stage.GLIDE and state[4])
	_stir(rig, state[3].length())


## Messages des autres joueurs, vérifiés : chocs, explosions, boules de neige.
func _on_shared(sender: int, what: String, args: Array) -> void:
	if what in ["ram", "boom"] and (Net.is_vanished(sender) or Net.is_vanished(Net.me())):
		return
	match what:
		"ram":
			if args.size() == 1 and args[0] == Net.me() and stage == Stage.SLED and _safe <= 0.0 and others.has(sender) and others[sender].position.distance_to(pos) < 9.0:
				explode("%s t'a percuté !" % Net.title(sender), _retry)
		"boom":
			if args.size() == 1 and args[0] is Vector3 and args[0].is_finite() and others.has(sender):
				others[sender].visible = false
				_blast(args[0], Net.look(sender))
		"ball":
			if args.size() == 3 and args[0] is Vector3 and args[0].is_finite() and args[1] is Vector3 and args[1].is_finite() and args[2] is float and balls.size() < 24:
				_add_ball(args[0], (args[1] as Vector3).limit_length(30.0), clampf(args[2], 0.5, 2.0))


## Pendant l'arrestation, tout le monde est ensemble.
func spot(peer: int) -> Vector3:
	if stage in [Stage.ARREST, Stage.DONE]:
		return Vector3.ZERO
	if peer == Net.me():
		return pos
	return others[peer].position if others.has(peer) and others[peer].has_meta("goal") else Vector3.INF


func on_peer_left(peer: int) -> void:
	if others.has(peer):
		others[peer].queue_free()
		others.erase(peer)


func _pressed(action: String) -> bool:
	return not Game.ui_open and Input.is_action_just_pressed(action)


func _physics_process(dt: float) -> void:
	_clock += dt
	for rig: Node3D in others.values():
		if rig.has_meta("goal"):
			# Il avance pendant le trajet du message : on prolonge sa course.
			rig.set_meta("goal", rig.get_meta("goal") + rig.get_meta("vel") * dt)
			rig.position = rig.position.lerp(rig.get_meta("goal"), minf(1.0, 12.0 * dt))
	_tick += 1
	if _tick % 3 == 0:
		var pace := Vector3(_drift, _climb if stage != Stage.SLED else 0.0, -speed) if stage in [Stage.SLED, Stage.GLIDE, Stage.LEAP] else Vector3.ZERO
		Net.send_state([_rig.position, _rig.rotation, stage, pace, (_rig.get_node("Glider/Flames") as Node3D).visible])
	var input := Game.move_vector()
	match stage:
		Stage.SLED:
			_sled_step(dt, input)
		Stage.GLIDE:
			_glide_step(dt, input)
		Stage.LEAP:
			_leap_step(dt, input)
		Stage.FOOT:
			_foot_step(dt, input)
		Stage.WRECK:
			_wreck_step(dt)
		Stage.ARREST:
			arrest.step(dt, _camera)
	_tumble(dt)
	_run_empty(dt)
	_dawn(clampf(pos.z / Slope.BOTTOM, 0.0, 1.0))
	if stage in [Stage.DONE, Stage.ARREST] or not is_inside_tree():
		return
	_place_target()
	var quick := speed if stage != Stage.FOOT else 0.0
	_shaker.rumble(clampf((quick - 18.0) / (34.0 if stage == Stage.SLED else 46.0), 0.0, 1.0) * 0.8)
	_shaker.step(dt, 0.0)
	_bank = lerpf(_bank, -input.x * (0.25 if stage == Stage.SLED else (0.6 if stage == Stage.GLIDE else 0.0)), 5.0 * dt)
	_rig.position = pos
	if stage == Stage.LEAP and _torn:
		_rig.rotation = Vector3(_fall.time * 5.0, _fall.time * 2.0, _fall.time * 3.0)
	elif stage != Stage.FOOT:
		_rig.rotation = Vector3(_pitch(input), -input.x * 0.2, _bank)
	_follow_me(dt)


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion and not Game.ui_open and motion.device != InputEvent.DEVICE_ID_EMULATION and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look(Game.glance(motion.relative, _stepped))


## Tourner autour de soi, à la souris, au doigt ou au stick droit.
func _look(delta: Vector2) -> void:
	if delta == Vector2.ZERO:
		return
	_still = 0.0
	_turn = Vector2(wrapf(_turn.x - delta.x, -PI, PI), clampf(_turn.y + delta.y, -0.45, 0.85))


## Sans y toucher, la caméra revient derrière : la route arrive vite.
func _settle(dt: float) -> void:
	_stepped = Time.get_ticks_msec()
	if not Game.ui_open:
		_look(Game.look_delta * 0.005 * Game.sensitivity + Game.stick_look() * dt)
	Game.look_delta = Vector2.ZERO
	_still += dt
	if _still > LOOK_BACK:
		_turn = _turn.lerp(Vector2.ZERO, minf(1.0, 3.0 * dt))


func _follow_me(dt: float) -> void:
	_settle(dt)
	# En vol, l'œil se place plus haut : on voit la pente, et ce que l'on vise.
	var back := Vector3(-_bank * 2.0, 4.8, 8.0)
	# Le regard reste plus droit que la pente : on la voit plonger.
	var ahead := Vector3(0, 0.6, -7)
	if stage == Stage.GLIDE or (stage == Stage.LEAP and not _torn):
		back = Vector3(-_bank * 2.0, 6.2, 8.6)
		ahead = Vector3(0, 0.4, -7)
	elif stage == Stage.FOOT:
		back = Vector3(0, 3.6, 5.6)
		ahead = Vector3(0, 0.4, -4)
	var fast := 11.0 if stage != Stage.FOOT else 5.0
	_eye = _eye.lerp(pos + back, minf(1.0, fast * dt))
	if _eye.distance_to(pos) > 40.0:
		_eye = pos + back
	var turned := Basis(Vector3.UP, _turn.x) * Basis(Vector3.RIGHT, -_turn.y)
	_camera.position = pos + turned * (_eye - pos)
	if _turn.length() > 0.05: # Jamais sous la neige.
		_camera.position.y = maxf(_camera.position.y, Slope.snow(_camera.position.x, _camera.position.z) + 1.0)
	_camera.look_at(pos + turned * ahead)
	_shaker.apply(_camera)
	var wide := speed * 0.62 if stage != Stage.FOOT else 8.0
	_camera.fov = lerpf(_camera.fov, minf(122.0, Game.fov - 13.0 + wide), 3.0 * dt)


func _pitch(input: Vector2) -> float:
	if stage == Stage.GLIDE:
		return input.y * 0.3 - 0.3 + _lift * 0.02
	if stage == Stage.LEAP:
		return clampf(_climb * 0.012, -0.4, 0.25)
	return atan2(Slope.height(pos.x, pos.z - 2.0) - Slope.height(pos.x, pos.z), 2.0)


# --- Sur la neige -------------------------------------------------------------------

func _sled_step(dt: float, input: Vector2) -> void:
	_safe -= dt
	_ram_wait -= dt
	var before := pos.x
	var top := FAST if input.y < -0.1 else (SLOW if input.y > 0.1 else CRUISE)
	# De champ en champ, la montagne va de plus en plus vite.
	speed = move_toward(speed, top + zone * 0.7, 15.0 * dt)
	pos.x = clampf(pos.x + input.x * 18.0 * dt, -HALF_WIDTH, HALF_WIDTH)
	pos.z -= speed * dt
	pos.y = Slope.snow(pos.x, pos.z)
	_drift = lerpf(_drift, (pos.x - before) / dt, minf(1.0, 20.0 * dt))
	# Elle clignote tant qu'elle ne risque rien.
	_rig.visible = _safe <= 0.0 or fmod(_safe, 0.2) > 0.07
	_spray.emitting = true
	_spray.initial_velocity_max = 2.0 + speed * 0.22
	_tracks.follow("me", pos)
	_chase(dt)
	_roll(dt)
	var end: float = Slope.ZONES[zone][2]
	var last := end <= Slope.BOTTOM
	if last and pos.z <= end:
		_arrive()
		return
	if not last:
		if pos.z < end + 7.0:
			explode("Fracassée sur les rochers ! Il fallait sauter avant.", _retry)
			return
		if pos.z - end < EARLY and _nagged < _clock - 6.0:
			_nagged = _clock
			Game.say("Les rochers ! %s : saute de la motoneige, puis encore pour ouvrir le deltaplane !" % ("Sauter" if Game.touch else Controls.name_of("jump")))
			if not _wing_on():
				Game.say("Les rochers ! Ton deltaplane n'est pas sur ton dos : %s, vite !" % ("Sac" if Game.touch else Controls.name_of("inventory")))
		if _pressed("jump"):
			if pos.z - end < EARLY:
				_jump_off()
				return
			Game.say("Trop tôt : attends les balises rouges.")
	if _safe <= 0.0:
		if hits(trees, 1.35):
			explode("En plein dans le sapin !", _retry)
		elif hits(rocks, 2.3):
			explode("En plein dans les rochers !", _retry)
		elif charging and absf(gap) < 2.6 and absf(_santa_at.x - pos.x) < 1.9:
			explode("Rattrapé ! On recommence ce champ de neige.", _start_zone.bind(zone))
	if stage == Stage.SLED:
		_ram(dt)


## Le pilote quitte sa motoneige, qui continue toute seule jusqu'aux rochers.
func _jump_off() -> void:
	stage = Stage.LEAP
	_torn = false
	_climb = LEAP_UP
	_spray.emitting = false
	_rig.visible = true
	_show_vehicle(_rig, "")
	for light in _lane:
		light.visible = false
	var node := MeshInstance3D.new()
	node.mesh = _sled_mesh
	add_child(node)
	node.position = pos
	_empty.append({"node": node, "speed": speed, "end": float(Slope.ZONES[zone][2]) + 6.0})


func _run_empty(dt: float) -> void:
	for sled: Dictionary in _empty.duplicate():
		var node: Node3D = sled.node
		node.position.z -= sled.speed * dt
		node.position.y = Slope.snow(node.position.x, node.position.z)
		node.rotation.x = atan2(Slope.height(node.position.x, node.position.z - 2.0) - Slope.height(node.position.x, node.position.z), 2.0)
		if node.position.z <= sled.end:
			Fx.explosion(self, node.position)
			_shaker.hit(0.7)
			Game.rumble(0.7, 0.4)
			node.queue_free()
			_empty.erase(sled)


func _place_santa(behind: float) -> void:
	charging = true
	_warned = false
	gap = behind
	_santa_at = Vector2(pos.x, pos.z + behind)
	_santa_y = pos.y + 3.0


## Il se cale pile derrière nous, et ne se lance qu'alors : la ligne rouge apparaît
## toujours sous nos pieds. Lancé, il tourne à peine. Esquivé, il nous dépasse, se range
## sur le côté, freine, et revient.
func _chase(dt: float) -> void:
	gap = _santa_at.y - pos.z
	if charging:
		if gap > LANE:
			_santa_at.x = move_toward(_santa_at.x, pos.x, 60.0 * dt)
		elif gap > SANTA_COMMIT:
			_santa_at.x = move_toward(_santa_at.x, pos.x, SANTA_SIDE * dt)
		_santa_at.y -= (SANTA_SPEED + zone * 0.7) * dt
		if gap < LANE and not _warned:
			_warned = true
			Game.say("Il charge ! Sors de la ligne rouge !")
		if gap < -16.0:
			charging = false
	else:
		_santa_at.x = move_toward(_santa_at.x, (HALF_WIDTH - 3.0) * (-1.0 if pos.x > 0.0 else 1.0), 9.0 * dt)
		_santa_at.y -= 10.0 * dt
		if gap > SANTA_START - 4.0:
			_place_santa(SANTA_START)
	gap = _santa_at.y - pos.z
	_santa.position = Vector3(_santa_at.x, Slope.snow(_santa_at.x, _santa_at.y), _santa_at.y)
	_santa.rotation.x = -atan(Slope.STEEP)
	# Il ne doit pas boucher la vue en traversant la caméra.
	_santa.visible = _santa.position.distance_to(_camera.position - Vector3.UP * 2.5) > 3.6
	# On ne voit pas derrière soi : des balises rouges montrent sa trajectoire.
	for i in _lane.size():
		var z := pos.z + 3.0 - i * 3.2
		_lane[i].visible = charging and gap > -1.0 and gap < LANE and z < _santa_at.y and (_tick / 6 + i) % 3 != 0
		_lane[i].position = Vector3(_santa_at.x, Slope.snow(_santa_at.x, z) + 0.15, z)
		_lane[i].rotation.x = -atan(Slope.STEEP)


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


## Les boules de neige dévalent les pentes de chaque côté et coupent la piste.
func _roll(dt: float) -> void:
	_ball_in -= dt
	if _ball_in <= 0.0 and stage == Stage.SLED:
		# Chaque joueur en lâche, et tous voient les mêmes.
		_ball_in = randf_range(1.5, 2.6) * Net.peers().size()
		var side := -1.0 if randf() < 0.5 else 1.0
		var z := pos.z - (speed - 8.0) * BALL_FLIGHT
		if z - 8.0 * BALL_FLIGHT > Slope.ZONES[zone][2] + 40.0:
			var from := Vector3(side * (HALF_WIDTH + 22.0), 0, z)
			var goal := clampf(pos.x + randf_range(-6, 6), -HALF_WIDTH, HALF_WIDTH)
			var vel := Vector3((goal - from.x) / BALL_FLIGHT, 0, -8.0)
			var radius := randf_range(0.9, 1.7)
			_add_ball(from, vel, radius)
			Net.share("ball", [from, vel, radius])
	for ball: Dictionary in balls.duplicate():
		var node: Node3D = ball.node
		var radius: float = ball.radius
		node.position += ball.vel * dt
		node.position.y = Slope.snow(node.position.x, node.position.z) + radius * 0.85
		node.rotate(Vector3.UP.cross(ball.vel).normalized(), ball.vel.length() / radius * dt)
		var at := Vector2(node.position.x, node.position.z)
		if stage == Stage.SLED and _safe <= 0.0 and at.distance_to(Vector2(pos.x, pos.z)) < radius + 0.7:
			explode("Écrasé par une boule de neige !", _retry)
			_pop(ball)
		elif trees.any(func(tree: Vector3) -> bool: return at.distance_to(Vector2(tree.x, tree.z)) < radius * 0.7 + 0.3):
			_pop(ball)
		elif absf(at.x) > 58.0 or Slope.depth(at.y - 10.0) > 0.0 or at.y > pos.z + 60.0:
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
	node.position = Vector3(from.x, Slope.snow(from.x, from.z) + radius, from.z)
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


# --- Chutes ---------------------------------------------------------------------------

## Tout explose, ou presque ; again dit d'où l'on repart.
func explode(why: String, again: Callable) -> void:
	if stage in [Stage.WRECK, Stage.DONE, Stage.ARREST]:
		return
	stage = Stage.WRECK
	_again = again
	_torn = false
	blasts += 1
	_wreck = WRECK_TIME
	_rig.visible = false
	_spray.emitting = false
	_target.visible = false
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
		var ground := Slope.snow(node.position.x, node.position.z)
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
	if _wreck <= 0.0 and _again.is_valid():
		_again.call()


## Sur la neige : on repart un peu plus haut, le Père Noël plus près. Contre les rochers
## du bout, on a de quoi reprendre son élan.
func _retry() -> void:
	var end: float = Slope.ZONES[zone][2]
	pos.z = minf(pos.z + 14.0, Slope.ZONES[zone][1] - (0.0 if zone == 0 else 20.0))
	if end > Slope.BOTTOM and pos.z < end + 190.0:
		pos.z = end + 190.0
	pos.x = _clear_lane()
	if zone > 0 and Game.slots.find(Game.GLIDER) < 0:
		_wear()
	_ride(20.0)
	_place_santa(SANTA_START - 6.0)


## En l'air : une nouvelle aile, un peu plus haut, sans refaire tout le vol. Après un
## atterrissage manqué, on a de quoi viser à nouveau.
func _fly_again() -> void:
	var top: float = Slope.ZONES[zone][1]
	var end: float = Slope.ZONES[zone][2]
	pos.z = clampf(pos.z + 25.0, end + 230.0, top - 12.0)
	pos.x = clampf(pos.x, -20, 20)
	for needle in needles: # Pas nez à nez avec une aiguille.
		if absf(needle[0].x - pos.x) < 12.0 and needle[0].z < pos.z + 10.0 and needle[0].z > pos.z - 60.0:
			pos.x = needle[0].x + (20.0 if needle[0].x < 0.0 else -20.0)
	pos.y = Slope.line(pos.z) + 16.0
	_wear()
	_clear_sky()
	_take_off()
	_safe = 1.5


## L'endroit de la piste où l'on a le plus de champ libre devant soi.
func _clear_lane() -> float:
	var best := 0.0
	var room := -1.0
	for i in 15:
		var x := (i - 7) * 2.8
		var free := 70.0
		for list: Array[Vector3] in [trees, rocks]:
			for tree in list:
				var ahead := pos.z - tree.z
				if ahead > -3.0 and absf(tree.x - x) < (2.6 if list == trees else 3.6):
					free = minf(free, ahead)
		if free - absf(x) * 0.2 > room:
			room = free - absf(x) * 0.2
			best = x
	return best


# --- Sans engin -------------------------------------------------------------------------

## En l'air, sans rien : après avoir sauté de la motoneige, lâché l'aile, ou perdu la voile.
func _leap_step(dt: float, input: Vector2) -> void:
	Game.rocket = -1.0
	if _torn:
		_spin_down(dt)
		return
	_climb = maxf(_climb - FALL * dt, -55.0)
	speed = move_toward(speed, 26.0, 5.0 * dt)
	_drift = input.x * 13.0
	pos += Vector3(_drift, _climb, -speed) * dt
	if _pressed("jump"):
		if _wing_on():
			_take_off()
			return
		Game.say("Ta voile est déchirée, elle ne te porte plus !" if Game.slots[Game.GEAR + 1] == Game.TORN else "Pas de deltaplane sur le dos !")
	if pos.y > Slope.snow(pos.x, pos.z) + 0.3:
		return
	pos.y = Slope.snow(pos.x, pos.z)
	var seat := _seat_near(CATCH)
	if seat >= 0:
		_mount(seat)
	elif Slope.ZONES[zone][0]:
		explode("Raté ! Tombe juste sur une motoneige.", _fly_again)
	else:
		explode("Il fallait ouvrir le deltaplane en l'air !" if Slope.depth(pos.z - 6.0) > 0.0 else "Sauté trop tôt : tu retombes sans motoneige.", _retry)


## La motoneige garée la plus proche, si elle est à portée.
func _seat_near(reach: float) -> int:
	var best := -1
	for i in parked.size():
		var far := Vector2(parked[i].x - pos.x, parked[i].z - pos.z).length()
		if far < reach:
			reach = far
			best = i
	return best


func _mount(seat: int) -> void:
	zone = Slope.zone_at(parked[seat].z)
	pos = parked[seat]
	Fx.burst(self, pos)
	_shaker.land(12.0)
	Game.rumble(0.7, 0.3)
	_ride(maxf(18.0, speed * 0.8))
	_nagged = _clock
	Game.say("En selle !" if _wing_on() else "En selle ! Enfile un deltaplane avant les rochers (%s)." % ("Sac" if Game.touch else Controls.name_of("inventory")))


## Où l'on tomberait en lâchant l'aile maintenant, près de l'arrivée d'un vol.
func _place_target() -> void:
	_target.visible = false
	var falling: bool = stage == Stage.LEAP and Slope.ZONES[zone][0] and not _torn
	if (stage != Stage.GLIDE and not falling) or pos.z > Slope.ZONES[zone][2] + 260.0:
		return
	var at := landing()
	_target.visible = at.z < Slope.ZONES[zone][2] + 60.0
	_target.position = at + Vector3.UP * 0.5
	_target.rotation = Vector3(-atan(Slope.STEEP), 0, 0)
	_target.rotate_object_local(Vector3.UP, _clock * 2.0)


func landing() -> Vector3:
	var at := pos
	var fall := _climb if stage == Stage.LEAP else minf(_climb, 0.0)
	var pace := speed
	for i in 140:
		fall = maxf(fall - FALL * 0.05, -55.0)
		pace = move_toward(pace, 26.0, 0.25)
		at += Vector3(0, fall, -pace) * 0.05
		if at.y <= Slope.height(at.x, at.z):
			break
	at.y = Slope.height(at.x, at.z)
	return at


## La voile est en lambeaux : on tournoie jusqu'à la neige, à côté des motoneiges.
func _spin_down(dt: float) -> void:
	_fall.time += dt
	var part := clampf(_fall.time / 2.8, 0.0, 1.0)
	pos = (_fall.from as Vector3).lerp(_fall.to, part)
	pos.y += sin(part * PI) * 7.0
	if part < 1.0:
		return
	pos.y = Slope.snow(pos.x, pos.z)
	stage = Stage.FOOT
	_torn = false
	_repair = REPAIR
	_climb = 0.0
	speed = 0.0
	zone += 1
	_shaker.hit(0.9)
	Game.rumble(0.9, 0.5)
	Fx.burst(self, pos)
	_rig.rotation = Vector3.ZERO
	_show_vehicle(_rig, "")
	Game.add_item(Game.GLIDER)
	Game.objective("Changer de deltaplane, puis monter sur une motoneige")
	Game.say("Ta voile est déchirée ! Un deltaplane neuf traînait dans la neige : il est dans ton sac.\n%s : enlève l'ancien de la case du plastron et mets le neuf." % ("Sac" if Game.touch else Controls.name_of("inventory")))


## À pied dans la neige, le temps de changer de voile.
func _foot_step(dt: float, input: Vector2) -> void:
	_repair -= dt
	var top: float = Slope.ZONES[zone][1]
	var way := Vector3(input.x, 0, input.y)
	pos += way * 6.0 * dt
	pos = Vector3(clampf(pos.x, -HALF_WIDTH, HALF_WIDTH), 0, clampf(pos.z, top - 95.0, top - 8.0))
	pos.y = Slope.snow(pos.x, pos.z)
	_drift = way.x * 6.0
	var rider: Figure = _rig.get_meta("rider")
	rider.walk(dt, way.length() * 6.0)
	if way.length() > 0.1:
		_rig.rotation.y = lerp_angle(_rig.rotation.y, atan2(-way.x, -way.z), minf(1.0, 10.0 * dt))
	_santa.visible = false
	var seat := _seat_near(1.9)
	if seat >= 0 and _clock > _nagged + 2.5:
		if _wing_on():
			Game.objective("Descendre la montagne")
			_mount(seat)
		else:
			_nagged = _clock
			Game.say("Enfile d'abord le deltaplane neuf dans la case du plastron (%s)." % ("Sac" if Game.touch else Controls.name_of("inventory")))
	if _repair <= 0.0 and stage == Stage.FOOT:
		zone -= 1
		explode("Trop tard, le traîneau t'a rattrapé !", _start_zone.bind(zone))


# --- En vol --------------------------------------------------------------------------------

func _glide_step(dt: float, input: Vector2) -> void:
	_safe -= dt
	_stun -= dt
	if _stun > 0.0: # Des plumes plein les yeux.
		input = Vector2(sin(_clock * 13.0), -0.3)
	speed = move_toward(speed, 33.0 + zone * 0.6 - input.y * 9.0, 10.0 * dt)
	_climb = -SINK + input.y * (6.0 if input.y > 0.0 else 11.0) - (8.0 if _stun > 0.0 else 0.0)
	if _rockets(dt):
		var push := _thrust(input.y)
		speed = move_toward(speed, push.x, 160.0 * dt)
		_lift = move_toward(_lift, push.y, 90.0 * dt)
	else:
		_lift = move_toward(_lift, 0.0, ROCKET_FADE * dt)
	# L'aile suit la pente ; piquer, cabrer et la fusée en écartent.
	_climb += _lift + (Slope.line(pos.z - 1.0) - Slope.line(pos.z)) * speed
	_stir(_rig, Vector2(speed, _climb).length())
	_drift = input.x * 21.0
	pos += Vector3(_drift, _climb, -speed) * dt
	pos.x = clampf(pos.x, -62, 62)
	pos.y = minf(pos.y, Slope.line(pos.z) + CEILING)
	_through_clouds(dt)
	_meet_air(dt)
	if stage != Stage.GLIDE:
		return
	var end: float = Slope.ZONES[zone][2]
	if not _fate.is_empty(): # Il nous aura : on ne s'écrase pas avant.
		pos.y = maxf(pos.y, Slope.height(pos.x, pos.z) + 8.0)
	elif pos.y < Slope.height(pos.x, pos.z) + 1.0:
		explode("Trop bas : écrasé contre la montagne !", _fly_again)
	elif needles.any(func(needle: Array) -> bool: return pos.y < needle[2] and Vector2(pos.x - needle[0].x, pos.z - needle[0].z).length() < needle[1] + 1.8):
		explode("En plein dans l'aiguille de pierre !", _fly_again)
	elif pos.z < end - LAST:
		explode("Une rafale te plaque au sol ! Pose-toi sur une motoneige.", _fly_again)
	elif _pressed("crouch"):
		if _clock - _crouched < TWICE:
			_let_go()
		_crouched = _clock


## L'aile se replie : on tombe.
func _let_go() -> void:
	if zone == 1:
		Game.say("Trop haut pour tomber sans te briser les jambes !")
		return
	stage = Stage.LEAP
	_torn = false
	_crouched = -9.0
	_climb = minf(_climb, 0.0)
	_burn(_rig, false)
	_team.visible = false
	_santa.visible = false
	_show_vehicle(_rig, "")
	for light in _lane:
		light.visible = false


## Dans un nuage, on ne voit que de la brume ; on en sort en traînant des lambeaux.
func _through_clouds(dt: float) -> void:
	var now := _soak()
	if _soaked > 0.35:
		_wisps = 1.7
	_soaked = maxf(now, _soaked - 2.0 * dt) if now < _soaked else now
	_wisps -= dt
	for ribbon: Ribbon in _rig.get_meta("mist"):
		ribbon.strength = clampf(_wisps, 0.0, 1.0) if now < 0.35 else 0.0
	var puffs: CPUParticles3D = _rig.get_meta("puffs")
	puffs.emitting = _wisps > 0.0 and now < 0.35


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


## Tout ce qui vole contre nous. Le traîneau charge, puis les rennes, puis le traîneau :
## jamais les deux ensemble. Des bandes d'oiseaux s'en mêlent. Près du but, plus rien
## de nouveau : il faut viser.
func _meet_air(dt: float) -> void:
	var end: float = Slope.ZONES[zone][2]
	var calm := pos.z < end + 210.0
	if zone == 1 and pos.z < end + 190.0 and _fate.is_empty():
		_send_fate()
	if herding:
		_herd_left -= dt
		_deer_in -= dt
		_santa.visible = false
		for light in _lane:
			light.visible = false
		if _deer_in <= 0.0 and _herd_left > DEER_FLIGHT and not calm:
			_deer_in = randf_range(0.8, 1.2)
			_send_deer()
		if _herd_left <= 0.0 and deer.is_empty():
			herding = false
			_place_santa(AIR_START)
	else:
		_hunt(dt, calm)
	if stage != Stage.GLIDE:
		return
	_flock_in -= dt
	if _flock_in <= 0.0 and not calm:
		_flock_in = randf_range(4.0, 6.0)
		_send_flock()
	_move_deer(dt)
	_move_flocks(dt)


## Le traîneau en vol, comme sur la piste : il se cale derrière, fonce, on s'écarte.
## Une fois passé, c'est au tour des rennes.
func _hunt(dt: float, calm: bool) -> void:
	gap = _santa_at.y - pos.z
	# Plus haut sur la pente, mais à la même hauteur que nous au-dessus d'elle.
	var level_with := pos.y + Slope.line(_santa_at.y) - Slope.line(pos.z)
	if gap > LANE:
		if calm: # Il n'attaque plus : il attend plus bas.
			_santa.visible = false
			return
		_santa_at.x = move_toward(_santa_at.x, pos.x, 60.0 * dt)
		_santa_y = move_toward(_santa_y, level_with, 80.0 * dt)
	elif gap > AIR_COMMIT:
		_santa_at.x = move_toward(_santa_at.x, pos.x, AIR_SIDE * dt)
		_santa_y = move_toward(_santa_y, level_with, AIR_SIDE * dt)
	var fast := maxf(AIR_SPEED, speed + 8.0) if gap > 0.0 else AIR_SPEED + 14.0
	_santa_y += (Slope.line(_santa_at.y - fast * dt) - Slope.line(_santa_at.y))
	_santa_at.y -= fast * dt
	if gap < LANE and not _warned:
		_warned = true
		Game.say("Le traîneau charge ! Sors de la ligne rouge !")
	gap = _santa_at.y - pos.z
	_santa.position = Vector3(_santa_at.x, _santa_y - 1.0 + sin(_tick * 0.05) * 0.3, _santa_at.y)
	_santa.rotation.x = -atan(Slope.STEEP) * 0.8
	_santa.visible = _santa.position.distance_to(_camera.position - Vector3.UP * 2.5) > 6.0
	for i in _lane.size():
		var z := pos.z + 3.0 - i * 3.6
		_lane[i].visible = gap > -1.0 and gap < LANE and z < _santa_at.y and (_tick / 6 + i) % 3 != 0
		_lane[i].position = Vector3(_santa_at.x, _santa_y + Slope.line(z) - Slope.line(_santa_at.y), z)
		_lane[i].rotation.x = -atan(Slope.STEEP)
	if _safe <= 0.0 and absf(gap) < 3.8 and Vector2(_santa_at.x - pos.x, _santa_y - pos.y).length() < 2.8:
		explode("Rattrapé en plein vol ! On reprend au décollage.", _start_zone.bind(zone))
	elif gap < -75.0:
		herding = true
		_herd_left = HERD_TIME
		_deer_in = 0.3
		if not calm:
			Game.say("Les rennes chargent !")


## Un renne échappé fonce de face, nez rouge allumé, vers là où l'on sera.
func _send_deer() -> void:
	var there := pos + Vector3(randf_range(-6, 6), 0, -speed * DEER_FLIGHT)
	there.y += Slope.line(there.z) - Slope.line(pos.z) + randf_range(-3, 3)
	var vel := Vector3(randf_range(-6, 6), 0, 20.0)
	var from := there - vel * DEER_FLIGHT
	from.y = there.y + Slope.line(from.z) - Slope.line(there.z)
	vel.y = (there.y - from.y) / DEER_FLIGHT
	_add_deer(from, vel)


func _add_deer(from: Vector3, vel: Vector3) -> Dictionary:
	var node := _make_deer(self)
	node.position = from
	node.rotation.y = atan2(-vel.x, -vel.z)
	var one := {"node": node, "vel": vel}
	deer.append(one)
	return one


func _move_deer(dt: float) -> void:
	for one: Dictionary in deer.duplicate():
		var node: Node3D = one.node
		var fated: bool = one == _fate
		if fated: # Celui-là ne se laisse pas éviter.
			var way := (pos + Vector3.DOWN * 0.3 - node.position).normalized() * 46.0
			one.vel = way + Vector3(_drift, _climb, -speed) # Piquer ne le sème pas.
			node.rotation.y = atan2(-way.x, -way.z)
		node.position += one.vel * dt
		node.rotation.x = sin(_tick * 0.25 + node.position.x) * 0.25
		var at := node.position + Vector3.UP * 1.1
		if fated and at.distance_to(pos + Vector3.UP * 1.4) < 3.2:
			_tear()
			return
		if not fated and _safe <= 0.0 and at.distance_to(pos + Vector3.UP * 1.4) < 2.4:
			_lose(one)
			explode("Un renne t'a percuté !", _fly_again)
			return
		elif not fated and needles.any(func(needle: Array) -> bool: return at.y < needle[2] and Vector2(at.x - needle[0].x, at.z - needle[0].z).length() < needle[1]):
			_lose(one)
		elif at.z > pos.z + 40.0 and not fated:
			node.queue_free()
			deer.erase(one)


func _lose(one: Dictionary) -> void:
	Fx.burst(self, one.node.position)
	one.node.queue_free()
	deer.erase(one)


## Au bout du premier vol, un renne vise la voile, et ne la manque pas.
func _send_fate() -> void:
	for one in deer:
		one.node.queue_free()
	deer.clear()
	_fate = _add_deer(pos + Vector3(randf_range(-12, 12), 8.0, -95.0), Vector3(0, 0, 40))
	(_fate.node as Node3D).scale = Vector3.ONE * 1.35
	Game.say("Celui-là fonce droit sur ta voile !")


func _tear() -> void:
	_lose(_fate)
	_clear_sky()
	Game.rocket = -1.0
	stage = Stage.LEAP
	_torn = true
	_burn(_rig, false)
	_team.visible = false
	_santa.visible = false
	for light in _lane:
		light.visible = false
	_show_vehicle(_rig, "torn")
	Game.fill(Game.GEAR + 1, Game.TORN, 1)
	Game.inventory_changed.emit()
	_shaker.hit(1.0)
	Game.rumble(1.0, 0.8)
	Game.say("Le renne a déchiré ta voile !")
	var z: float = Slope.ZONES[zone][2] - 50.0
	var x := clampf(pos.x, -14, 14)
	_fall = {"from": pos, "to": Vector3(x, Slope.snow(x, z), z), "time": 0.0}


## Une bande d'oiseaux en V, qui traverse de biais.
func _send_flock() -> void:
	const COUNT := 9
	var node := Node3D.new()
	add_child(node)
	var multi := Wings.flock(node, Birds.shape("oie"), COUNT, Wings.skin(0.07, 0.42))
	var side := -1.0 if randf() < 0.5 else 1.0
	var vel := Vector3(side * randf_range(2, 9), 0, 13.0)
	var time := 3.2
	var there := pos + Vector3(randf_range(-7, 7), 0, -speed * time)
	there.y += Slope.line(there.z) - Slope.line(pos.z) + randf_range(-2, 2)
	var from := there - vel * time
	from.y = there.y + Slope.line(from.z) - Slope.line(there.z)
	vel.y = (there.y - from.y) / time
	flocks.append({"multi": multi, "node": node, "vel": vel, "at": from})
	_wave_wings(flocks[-1])


func _bird(flock: Dictionary, i: int) -> Vector3:
	var row := (i + 1) / 2
	var ahead := Vector3(flock.vel.x, 0, flock.vel.z).normalized()
	var side := ahead.cross(Vector3.UP) * (-1.0 if i % 2 == 0 else 1.0)
	return flock.at + side * row * 1.9 - ahead * row * 1.8 + Vector3.UP * (0.5 * sin(_clock * 2.0 + i))


func _wave_wings(flock: Dictionary) -> void:
	var multi: MultiMesh = flock.multi
	var turn := Basis.looking_at(flock.vel).scaled_local(Vector3.ONE * 1.5)
	for i in multi.instance_count:
		multi.set_instance_transform(i, Transform3D(turn, _bird(flock, i)))
		multi.set_instance_custom_data(i, Color(fmod(_clock * 13.0 + i, TAU), 0.55, 0.06, 0))


func _move_flocks(dt: float) -> void:
	for flock: Dictionary in flocks.duplicate():
		flock.at += flock.vel * dt
		_wave_wings(flock)
		if _stun <= 0.0 and _safe <= 0.0:
			for i in 9:
				if _bird(flock, i).distance_to(pos + Vector3.UP * 1.8) < 2.0:
					_stun = 1.1
					_shaker.hit(0.7)
					Game.rumble(0.7, 0.4)
					Fx.burst(self, _bird(flock, i))
					Game.say("Des oiseaux ! Tu perds le contrôle !")
					break
		if flock.at.z > pos.z + 30.0:
			flock.node.queue_free()
			flocks.erase(flock)


# --- En bas ------------------------------------------------------------------------------------

func _arrive() -> void:
	stage = Stage.ARREST
	Game.rocket = -1.0
	Game.objective("")
	_spray.emitting = false
	_rig.visible = false
	_santa.visible = false
	for light in _lane:
		light.visible = false
	arrest.begin(pos.x)


## La police nous emmène.
func jailed() -> void:
	if stage == Stage.ARREST:
		stage = Stage.DONE
		Net.ready_for("prison")


func _dawn(progress: float) -> void:
	_peaks.position = Vector3(0, pos.y - 330.0 * (1.0 - progress) - 20.0, pos.z)
	var material := _env.sky.sky_material as ProceduralSkyMaterial
	material.sky_top_color = Color("0a1436").lerp(Color("5a8fd0"), progress)
	material.sky_horizon_color = Color("35498a").lerp(Color("ffb27a"), progress)
	# L'aube ne teinte les lointains que près de la vallée : plus haut, la roche reste grise.
	_env.fog_light_color = Color("2a3a70").lerp(Color("f0b795"), pow(progress, 4.0) * 0.8)
	_env.ambient_light_energy = 0.5 + progress * 0.4
