extends NightLand
## La tournée : en traîneau avec le Père Noël. D'abord, larguer le père Fouettard au-dessus
## de la prison ; puis la vieille ville, une nuit de fête. On prend un cadeau dans la hotte,
## on se laisse tomber dans une cheminée, on le pose sous le sapin, la cheminée nous
## recrache en deltaplane, et l'on retombe sur le traîneau.

enum Stage { DROP, TOUR, FINALE }

const Den := preload("res://scripts/world/den.gd")
const JAIL := Vector3(0, 0, 0)
const YARD := 13.0 ## Rayon de la cour : c'est là qu'il doit tomber.
const TOWN := Vector3(0, 0, -470)
const HIGH := 46.0
const PACE := 15.0
const WIDE := Vector2(74, 88) ## L'ellipse que suit le traîneau au-dessus de la ville.
const LEAVE := 16.0 ## Secondes pour passer d'un cercle à l'autre.
const FALL := 18.0
const HOMES: Array[Vector2] = [Vector2(-66, -36), Vector2(60, -60), Vector2(76, 26), Vector2(-30, 84), Vector2(-74, 34)] ## Autour du centre de la ville.
const CELLAR := Vector3(0, -80, -470) ## Les salons sont rangés sous la ville.
const APART := 40.0
const MOON := Vector3(0, 150, -1010)

var stage := Stage.DROP
var clock := 0.0
var done: Array[int] = []
var taken := 0 ## Cadeaux sortis de la hotte.
var ogre: Noel
var falling := -1.0 ## Depuis quand il tombe.
var _from := Vector3.ZERO
var _push := Vector3.ZERO
var _sleigh: Sleigh
var _seats: Array[Seat] = []
var _speed := Vector3.ZERO ## Du traîneau.
var _tops: Array[Vector3] = [] ## Le haut des cheminées à servir.
var _beacons: Array[Node3D] = []
var _placed: Array[Node3D] = []
var _inside := -1
var _stuck := 0.0
var _tick := 0
var _rope: MeshInstance3D
var _ending := 0.0


func tune() -> String:
	return "calme"


func land(x: float, z: float) -> float:
	return LowPoly.surface(_height, Vector2(-200, -720), 10.0, x, z)


static func _height(x: float, z: float) -> float:
	var out := maxf(0.0, absf(x) - 125.0)
	return out * 0.6 + (sin(x * 0.2 + z * 0.13) * 2.0 if out > 3.0 else 0.0)


func spawn() -> Transform3D:
	return Transform3D(Basis.IDENTITY, (ground(TOWN + Vector3(0, 0, 16)) if stage != Stage.DROP else JAIL + Vector3(0, 0, 40)) + Vector3.UP * 0.1)


func status() -> String:
	return "" if stage == Stage.DROP else "Cadeaux livrés : %d / %d" % [done.size(), HOMES.size()]


func _ready() -> void:
	flyable = true
	lent = true
	belted = true
	_air(Vector3(0, 0, -330), Vector3(-22, 180, 0), 0.0018, false)
	LowPoly.terrain(self, _height, Vector2(-200, -720), Vector2(200, 130), 10.0, _snow)
	_jail()
	_town()
	for i in HOMES.size():
		_parlour(i)
	_moon()
	_sleigh = Sleigh.create()
	add_child(_sleigh)
	_sleigh.gait(Reindeer.Gait.GALLOP, 1.0)
	_seats = Den.seats_of(_sleigh)
	_finish()
	saint.reparent(_sleigh, false)
	saint.transform = Transform3D(Basis.IDENTITY, Sleigh.DRIVER + Vector3.DOWN * saint.figure.seat_height())
	ogre = Noel.new()
	_sleigh.add_child(ogre)
	Den.bind(ogre)
	Den.hang(ogre)
	landings.add(func() -> Vector3: return JAIL if stage == Stage.DROP else Vector3.INF, YARD, func() -> void: pass)
	landings.add(func() -> Vector3: return _sleigh.global_position + Vector3.UP * 2.4, 4.2, _reseat)
	for i in HOMES.size():
		landings.add(func() -> Vector3: return _tops[i] if stage == Stage.TOUR and i not in done and Game.items.has(Game.GIFT) else Vector3.INF, 3.0, _go_down.bind(i))
	_move(0.0)


# --- Le chemin du traîneau -------------------------------------------------------

## Où est le traîneau : autour de la prison, en passant droit au-dessus, puis de la ville.
static func way(part: Stage, at: float) -> Vector3:
	if part == Stage.DROP: # Un huit couché, dont le milieu est la cour.
		var a := at * PACE / 62.0 - PI * 0.5
		return JAIL + Vector3(sin(2.0 * a) * 34.0, HIGH - 8.0, -cos(a) * 78.0)
	var b := maxf(0.0, at) * PACE / 81.0
	var round_town := TOWN + Vector3(sin(b) * WIDE.x, HIGH + sin(b * 2.0) * 3.0, cos(b) * WIDE.y)
	if part == Stage.TOUR:
		return round_town
	return round_town.lerp(MOON + Vector3(0, 10, 160), smoothstep(0.0, 1.0, at / 30.0))


func _place(part: Stage, at: float) -> Vector3:
	if part == Stage.TOUR and at < LEAVE:
		return _from_stage.lerp(way(part, at), smoothstep(0.0, 1.0, at / LEAVE))
	if part == Stage.FINALE:
		return _from_stage.lerp(MOON + Vector3(0, 6, 190), smoothstep(0.0, 1.0, minf(1.0, at / 22.0)))
	return way(part, at)


var _from_stage := Vector3.ZERO


func _move(dt: float) -> void:
	clock += dt
	var here := _place(stage, clock)
	var next := _place(stage, clock + 0.1)
	_speed = (next - here) / 0.1
	var turn := _sleigh.basis
	if _speed.length() > 0.5:
		var wanted := Basis.looking_at(_speed)
		turn = wanted if dt == 0.0 else turn.slerp(wanted, minf(1.0, 3.0 * dt)).orthonormalized()
	_sleigh.transform = Transform3D(turn, here)


# --- Décor --------------------------------------------------------------------

func _jail() -> void:
	var stone := Color("6b7385")
	var lp := _props.at(JAIL)
	for i in 4: # Quatre ailes autour d'une cour.
		var turn := Basis(Vector3.UP, i * PI / 2)
		var at := turn * Vector3(0, 6.5, -24)
		var size := Vector3(58, 13, 10) if i % 2 == 0 else Vector3(10, 13, 38)
		lp.box(size, at, stone.darkened(0.04 * i))
		lp.box(size * Vector3(1.01, 0.05, 1.02), at + Vector3.UP * 6.8, Scenery.SNOW)
		LowPoly.solid_box(self, size, at)
		for k in 8:
			for y: float in [4.0, 9.0]:
				_props.box(Vector3(1.4, 1.8, 0.2) if i % 2 == 0 else Vector3(0.2, 1.8, 1.4), turn * Vector3(-15.0 + k * 4.2, y, -18.95), Color("1c222e"))
	for i in 24: # La cible, peinte dans la cour.
		var a := TAU * i / 24.0
		_glow.at(JAIL).box(Vector3(1.4, 0.06, 0.5), Vector3(cos(a) * YARD, 0.12, sin(a) * YARD), Color("ff5a4a"), Vector3(0, -a + PI / 2, 0))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var at := JAIL + Vector3(x * 24, 13, z * 24)
			_props.at(at).cyl(2.4, 2.4, 5.0, Vector3(0, 2.5, 0), stone.lightened(0.05), 8)
			_props.cyl(0.0, 3.0, 2.6, Vector3(0, 6.3, 0), Color("384058"), 8)
			_glow.at(at).box(Vector3(3.6, 1.0, 3.6), Vector3(0, 3.6, 0), Color("ffe9a8"))
			bulb(JAIL + Vector3(x * 10, 6, z * 10), Color("ffd27a"), 1.6, 18)
	_sign("PRISON", JAIL + Vector3(0, 10, 29.2), 0.0, 0.03)


## Une maison haute et un peu de travers, comme dans un vieux conte.
func _townhouse(at: Vector3, yaw: float, size: Vector3, seed_: float, chimney := false) -> Vector3:
	var hues: Array[Color] = [Color("8a5a4a"), Color("6f6480"), Color("b98d62"), Color("5f7480"), Color("9c6b72"), Color("c0a27c")]
	var wall := hues[int(LowPoly.rand(seed_, 1) * 6.0) % 6]
	var beam := Color("35241f")
	var lp := _props.at(at, yaw)
	var glow := _glow.at(at, yaw)
	lp.box(Vector3(size.x + 0.4, 1.0, size.z + 0.4), Vector3(0, 0.5, 0), Color("6d7280"))
	var floors := maxi(2, int(size.y / 3.4))
	for f in floors: # Chaque étage déborde un peu du précédent.
		var out := f * 0.35
		var y := 1.0 + f * 3.4
		var lean := (LowPoly.rand(seed_, f, 3) - 0.5) * 0.3
		lp.box(Vector3(size.x + out, 3.4, size.z + out), Vector3(lean, y + 1.7, 0), wall if f % 2 == 0 else wall.lightened(0.07))
		lp.box(Vector3(size.x + out + 0.3, 0.26, size.z + out + 0.3), Vector3(lean, y, 0), beam)
		for side: float in [-1.0, 1.0]:
			for x: float in [-0.5, 0.5]:
				lp.box(Vector3(0.24, 3.4, 0.24), Vector3(lean + x * (size.x + out), y + 1.7, side * (size.z + out) / 2), beam)
			for k in 2:
				var x := (k - 0.5) * size.x * 0.5
				if LowPoly.rand(seed_, f * 7 + k, side) < 0.24:
					continue
				var spot := Vector3(lean + x, y + 1.9, side * ((size.z + out) / 2 + 0.06))
				glow.box(Vector3(1.1, 1.5, 0.08), spot, Color("ffcf6e") if LowPoly.rand(seed_, f, k) > 0.3 else Color("ff9f52"))
				lp.box(Vector3(0.09, 1.5, 0.16), spot, beam)
				lp.box(Vector3(1.1, 0.09, 0.16), spot, beam)
				lp.box(Vector3(1.4, 0.16, 0.4), spot + Vector3(0, -0.85, side * 0.1), Scenery.SNOW)
	var top := 1.0 + floors * 3.4
	var rise := size.x * 0.85
	lp.box(Vector3(1.3, 2.3, 0.16), Vector3(0, 2.1, size.z / 2 + 0.12), Color("7a2f2a"))
	glow.ball(0.16, Vector3(0.9, 3.1, size.z / 2 + 0.35), Color("ffdf9a"))
	lp.roof(size.x + 2.0, rise, size.z + 1.8, Vector3(0, top + rise / 2, 0), Color("3a3148"))
	lp.roof(size.x + 2.4, rise, size.z + 1.3, Vector3(0, top + rise / 2 + 0.4, 0), Scenery.SNOW)
	LowPoly.solid_box(self, Vector3(size.x + 1.0, top + rise * 0.55, size.z + 1.0), at + Vector3.UP * (top + rise * 0.55) / 2, yaw)
	var stack := Vector3(0 if chimney else size.x * 0.3, top + rise * (1.0 if chimney else 0.75), 0 if chimney else -size.z * 0.2)
	var fat := 2.2 if chimney else 0.9
	lp.box(Vector3(fat, 3.4, fat), stack, Color("7c4a3c"))
	lp.box(Vector3(fat + 0.4, 0.4, fat + 0.4), stack + Vector3.UP * 1.7, Color("5a342b"))
	lp.box(Vector3(fat * 0.65, 0.1, fat * 0.65), stack + Vector3.UP * 1.92, Color("0c0a0c"))
	return at + Basis(Vector3.UP, yaw) * (stack + Vector3.UP * 1.95)


func _town() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1843
	for i in HOMES.size():
		var at := ground(TOWN + Vector3(HOMES[i].x, 0, HOMES[i].y))
		_tops.append(_townhouse(at, atan2(-HOMES[i].x, -HOMES[i].y), Vector3(9, 11, 9), 40.0 + i, true))
		var ray := LowPoly.new()
		ray.cyl(1.4, 1.4, 60.0, Vector3(0, 30, 0), Color(1.0, 0.82, 0.4), 10)
		var beam := ray.node(self, _tops[i], "glow")
		beam.material_override = _light_shaft()
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beacons.append(beam)
		bulb(_tops[i] + Vector3.UP * 2.0, Color("ffd27a"), 2.0, 14)
	# Des rues en cercles autour de la place.
	for ring in 4:
		var far := 34.0 + ring * 21.0
		var count := 10 + ring * 5
		for i in count:
			var a := TAU * (i + 0.5 * (ring % 2)) / count
			var at := Vector3(sin(a) * far, 0, cos(a) * far * 1.12)
			if i % 5 == 4 or HOMES.any(func(home: Vector2) -> bool: return Vector2(at.x, at.z).distance_to(home) < 13.5):
				continue
			_townhouse(ground(TOWN + at), a + PI, Vector3(rng.randf_range(5.5, 8.0), rng.randf_range(7, 15), rng.randf_range(6, 8)), ring * 31.0 + i)
	# La place : un grand sapin, l'horloge, les lampadaires, la patinoire.
	var middle := ground(TOWN)
	var tree := _props.at(middle)
	for i in 6:
		tree.cyl(0.4, 6.4 - i * 0.9, 4.0, Vector3(0, 3.0 + i * 2.5, 0), Color("2c6a48").lightened(0.03 * i), 12)
	tree.cyl(0.7, 0.9, 2.0, Vector3(0, 1.0, 0), Color("5a3a28"), 8)
	var balls: Array[Color] = [Color("ff5a4a"), Color("ffd35c"), Color("6fc4ff"), Color("ff9adf")]
	for i in 60:
		var t := i / 60.0
		var a := i * 0.83
		_glow.at(middle).ball(0.24, Vector3(cos(a) * (6.2 - t * 5.6), 1.6 + t * 15.0, sin(a) * (6.2 - t * 5.6)), balls[i % 4])
	for i in 5:
		var a := TAU * i / 5.0
		_glow.at(middle).rod(Vector3(0, 18.4, 0), Vector3(sin(a) * 1.4, 18.4 + cos(a) * 1.4, 0), 0.5, Color("ffe27a"))
	bulb(middle + Vector3(0, 8, 8), Color("ffd08a"), 3.0, 26)
	LowPoly.solid_box(self, Vector3(6, 14, 6), middle + Vector3.UP * 7)
	_props.at(ground(TOWN + Vector3(0, 0, 22))).cyl(8.5, 8.7, 0.2, Vector3(0, 0.05, 0), Color("a8d4ec"), 24)
	var clock_at := ground(TOWN + Vector3(-19, 0, -17))
	var tower := _props.at(clock_at, 0.7)
	tower.box(Vector3(6, 26, 6), Vector3(0, 13, 0), Color("6f6a7c"))
	for y: float in [8.0, 17.0, 26.0]:
		tower.box(Vector3(6.8, 0.6, 6.8), Vector3(0, y, 0), Color("4d4960"))
	tower.cyl(0.0, 5.4, 9.0, Vector3(0, 30.8, 0), Color("34405e"), 4, Vector3(0, PI / 4, 0))
	LowPoly.solid_box(self, Vector3(6.4, 30, 6.4), clock_at + Vector3.UP * 15, 0.7)
	for i in 4:
		var face := Basis(Vector3.UP, 0.7 + i * PI / 2)
		_glow.at(clock_at, 0.7 + i * PI / 2).cyl(2.1, 2.1, 0.12, Vector3(0, 21.5, 3.05), Color("ffeab0"), 20, Vector3(PI / 2, 0, 0))
		_props.at(clock_at, 0.7 + i * PI / 2).box(Vector3(0.2, 1.7, 0.1), Vector3(0, 22.2, 3.16), Color("2a2230"))
		_props.box(Vector3(0.24, 1.2, 0.1), Vector3(-0.12, 22.0, 3.16), Color("2a2230"), Vector3(0, 0, 0.24))
	for i in 20:
		var a := TAU * i / 20.0
		var far := 24.5 if i % 2 == 0 else 45.0
		var at := ground(TOWN + Vector3(cos(a) * far, 0, sin(a) * far * 1.12))
		Scenery.lamp_post(_props.at(at, -a), _glow.at(at, -a), true)
		if i % 4 == 0:
			bulb(at + Vector3.UP * 2.8, Color("ffc27a"), 1.8, 15)
	# Des guirlandes d'une rue à l'autre.
	for i in 14:
		var a := TAU * i / 14.0
		var from := ground(TOWN) + Vector3(cos(a) * 26.0, 7.5, sin(a) * 29.0)
		var to := ground(TOWN) + Vector3(cos(a + TAU / 14.0) * 26.0, 7.5, sin(a + TAU / 14.0) * 29.0)
		for k in 9:
			var t := k / 8.0
			_glow.at(from.lerp(to, t) + Vector3.DOWN * sin(t * PI) * 1.6).ball(0.15, Vector3.ZERO, balls[k % 4])
	var spots: Array[Transform3D] = []
	for i in 420:
		var at := Vector3(rng.randf_range(-190, 190), 0, rng.randf_range(-700, 120))
		if Vector2(at.x, (at.z - TOWN.z) / 1.12).length() < 116.0 or Vector2(at.x, at.z).length() < 52.0:
			continue
		spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.9, 2.0)), ground(at)))
	LowPoly.forest(self, spots)


static func _light_shaft() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	m.albedo_color = Color(1.0, 0.76, 0.32, 0.22)
	return m


## La grande lune, devant laquelle on passe.
func _moon() -> void:
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 115.0
	mesh.height = 230.0
	ball.mesh = mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	var noise := FastNoiseLite.new()
	noise.seed = 24
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var skin := NoiseTexture2D.new()
	skin.width = 512
	skin.height = 256
	skin.seamless = true
	skin.noise = noise
	var tint := Gradient.new()
	tint.set_color(0, Color("cdbf98"))
	tint.set_color(1, Color("fff8df"))
	tint.add_point(0.55, Color("f4e9c4"))
	skin.color_ramp = tint
	m.albedo_texture = skin
	ball.material_override = m
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.position = MOON
	add_child(ball)


## Le salon d'une maison, avec son sapin et sa cheminée.
func _parlour(i: int) -> void:
	var at := CELLAR + Vector3((i - 2) * APART, 0, 0)
	var papers: Array[Color] = [Color("7a3f48"), Color("3f5a6b"), Color("5d6b46"), Color("7d5a86"), Color("8a6a3c")]
	var wood := Color("6b4632")
	var lp := _props.at(at)
	lp.box(Vector3(10.4, 0.2, 9.4), Vector3(0, -0.1, 0), wood)
	lp.box(Vector3(10.4, 0.2, 9.4), Vector3(0, 4.3, 0), Color("d8ccb4"))
	LowPoly.solid_box(self, Vector3(10.4, 0.4, 9.4), at + Vector3.DOWN * 0.2)
	LowPoly.solid_box(self, Vector3(10.4, 0.4, 9.4), at + Vector3.UP * 4.4)
	for side: float in [-1.0, 1.0]:
		lp.box(Vector3(0.2, 4.2, 9.4), Vector3(side * 5.1, 2.1, 0), papers[i])
		lp.box(Vector3(10.4, 4.2, 0.2), Vector3(0, 2.1, side * 4.6), papers[i])
		lp.box(Vector3(0.26, 1.1, 9.2), Vector3(side * 5.05, 0.55, 0), wood)
		lp.box(Vector3(10.2, 1.1, 0.26), Vector3(0, 0.55, side * 4.55), wood)
		LowPoly.solid_box(self, Vector3(0.4, 4.4, 9.4), at + Vector3(side * 5.2, 2.2, 0))
		LowPoly.solid_box(self, Vector3(10.4, 4.4, 0.4), at + Vector3(0, 2.2, side * 4.7))
	for k in 9:
		lp.box(Vector3(0.05, 3.1, 0.24), Vector3(-4.4 + k * 1.1, 2.65, -4.52), papers[i].lightened(0.12))
	# La cheminée, au fond.
	lp.box(Vector3(3.0, 4.2, 1.0), Vector3(0, 2.1, -4.0), Color("8b8f99"))
	lp.box(Vector3(3.5, 0.24, 1.4), Vector3(0, 1.95, -3.9), wood)
	lp.box(Vector3(1.7, 1.6, 0.2), Vector3(0, 0.85, -3.45), Color("120d0c"))
	LowPoly.solid_box(self, Vector3(3.0, 4.2, 1.2), at + Vector3(0, 2.1, -4.0))
	for k in 4:
		lp.box(Vector3(0.26, 0.5, 0.12), Vector3(-1.1 + k * 0.74, 1.6, -3.2), [Color("c22f3a"), Color("f4ecdc"), Color("58a65c"), Color("e0ad45")][k])
	_glow.at(at).ball(0.24, Vector3(0, 0.3, -3.35), Color("ff8a2a"), Vector3(1.8, 0.8, 0.7))
	# Le sapin, un fauteuil, un tapis, la fenêtre bleue de la nuit.
	for k in 4:
		lp.cyl(0.1, 1.25 - k * 0.26, 1.1, Vector3(3.2, 0.95 + k * 0.72, -2.4), Color("2f7a50").lightened(0.04 * k), 10)
	lp.cyl(0.16, 0.2, 0.5, Vector3(3.2, 0.25, -2.4), wood, 8)
	var balls: Array[Color] = [Color("ff5a4a"), Color("ffd35c"), Color("6fc4ff"), Color("ff9adf")]
	for k in 22:
		var t := k / 22.0
		_glow.at(at).ball(0.07, Vector3(3.2 + cos(k * 1.7) * (1.15 - t), 0.7 + t * 2.7, -2.4 + sin(k * 1.7) * (1.15 - t)), balls[k % 4])
	_glow.at(at).ball(0.18, Vector3(3.2, 3.75, -2.4), Color("ffe27a"))
	lp = _props.at(at)
	lp.cyl(2.0, 2.0, 0.04, Vector3(0, 0.03, 0.2), Color("b8493e"), 18)
	lp.cyl(1.5, 1.5, 0.05, Vector3(0, 0.03, 0.2), Color("f0e0c0"), 18)
	lp.box(Vector3(1.4, 0.6, 1.3), Vector3(-3.4, 0.4, -1.4), Color("456b5c"))
	lp.box(Vector3(1.4, 1.5, 0.3), Vector3(-3.4, 0.95, -0.75), Color("456b5c"))
	LowPoly.solid_box(self, Vector3(1.4, 1.2, 1.4), at + Vector3(-3.4, 0.6, -1.2))
	_glow.at(at).box(Vector3(0.08, 1.9, 1.7), Vector3(-4.96, 2.3, 1.8), Color("5f7fc8"))
	_props.at(at).box(Vector3(0.14, 1.9, 0.1), Vector3(-4.94, 2.3, 1.8), Color("f4ecdc"))
	_props.box(Vector3(0.14, 0.1, 1.7), Vector3(-4.94, 2.3, 1.8), Color("f4ecdc"))
	bulb(at + Vector3(0, 1.4, -2.4), Color("ff9a4a"), 2.4, 9)
	bulb(at + Vector3(1.6, 3.2, 1.0), Color("ffd8a0"), 1.4, 9)
	Interactable.create(self, at + Vector3(3.0, 0.9, -1.9), "Poser le cadeau sous le sapin", func() -> void: Net.request("deliver", [i]), 3.4, Vector3(2.4, 1.8, 2.2))
	Interactable.create(self, at + Vector3(0, 0.95, -3.3), "Remonter par la cheminée", _go_up.bind(i), 3.0, Vector3(1.8, 1.8, 0.8))
	var gift := LowPoly.new()
	Scenery.gift(gift, 0.6, Color("c22f3a"), Color("f3d27a"))
	var box := gift.node(self, at + Vector3(2.4, 0.02, -1.3))
	box.visible = false
	_placed.append(box)


# --- Jouer --------------------------------------------------------------------

func begin() -> void:
	super()
	_reseat()
	Game.objective("Larguer le père Fouettard dans la cour de la prison : deux fois %s" % ("Accroupi" if Game.touch else Controls.name_of("crouch")))
	Game.say("« Ho ho ho ! On rend d'abord ce malandrin à la police. Vise la cour ! »")


## Ma place dans le traîneau.
func berth(peer: int) -> Array:
	var all: Array = []
	for seat in _seats:
		for place: Vector3 in seat.places():
			all.append([seat, place])
	return all[maxi(0, Net.slot(peer)) % all.size()]


func _reseat() -> void:
	var mine := berth(Net.me())
	_stuck = 0.0
	landings.dropping = false
	player.set_mode(Player.Mode.WALK)
	player.padded = false
	player.sit(mine[0], mine[1])
	player.look_down(-0.5)


func seated_prompt() -> String:
	return "Prendre un cadeau dans la hotte" if stage == Stage.TOUR and clock > LEAVE * 0.5 and not Game.items.has(Game.GIFT) and done.size() < HOMES.size() else ""


func seated_use() -> void:
	Net.request("gift")


## Deux fois accroupi, sur le traîneau.
func leap() -> void:
	if stage == Stage.DROP:
		if falling < 0.0:
			Net.request("release")
		return
	if stage == Stage.FINALE:
		return
	if not Game.items.has(Game.GIFT) and done.size() < HOMES.size():
		Game.say("« Et le cadeau, gamin ? Prends-en un dans la hotte ! »")
		return
	var pace := _speed
	player.set_mode(player.standing())
	player.global_position += Vector3.UP * 0.8
	player.velocity = pace
	landings.drop(pace)


func _home(i: int) -> Vector3:
	return CELLAR + Vector3((i - 2) * APART, 0, 0)


func _go_down(i: int) -> void:
	_inside = i
	_stuck = 0.0
	player.set_mode(player.standing())
	player.place(Transform3D(Basis(Vector3.UP, PI), _home(i) + Vector3(0, 0.1, -2.2)))
	player.shake(0.8)
	Fx.burst(self, player.global_position)
	Game.say("Pouf ! Dans la suie jusqu'aux oreilles. Le sapin est juste là.")


## La cheminée nous recrache, l'aile ouverte, face au traîneau.
func _go_up(i: int) -> void:
	_inside = -1
	var top := _tops[i] + Vector3.UP * (HIGH - _tops[i].y + 26.0)
	var to := _place(stage, clock + 4.0) - top
	player.place(Transform3D(Basis(Vector3.UP, atan2(-to.x, -to.z)), top))
	player.shake(1.0)
	Fx.burst(self, _tops[i])
	landings.dropping = false
	Net.request("wing", [top, atan2(-to.x, -to.z)])
	Game.say("Vise le traîneau, et laisse-toi tomber dessus !")


func on_request(sender: int, what: String, args: Array) -> void:
	match what:
		"release":
			if stage == Stage.DROP and falling < 0.0:
				Net.event("released", [ogre.global_position, _speed])
		"gift":
			if stage == Stage.TOUR and loot.held(sender, Game.GIFT) < 0 and done.size() < HOMES.size() and not downed.has(sender):
				Net.event("gifted", [sender])
		"deliver":
			if args.size() != 1 or not args[0] is int or args[0] < 0 or args[0] >= HOMES.size() or args[0] in done:
				return
			var index := loot.held(sender, Game.GIFT)
			if index < 0 or spot(sender).distance_to(_home(args[0])) > 9.0:
				Net.event("no_gift", [sender])
				return
			loot.spend(index)
			Net.event("delivered", [args[0], sender])
		_:
			super(sender, what, args)


func on_event(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	match what:
		"released":
			_from = args[0]
			_push = args[1]
			falling = 0.0
			ogre.reparent(self)
			Game.say("« NOOOOOON ! »")
		"reeled":
			falling = -1.0
			ogre.reparent(_sleigh, false)
			Den.hang(ogre)
			Game.say("À côté ! Le Père Noël le rattrape au lasso. On refait un tour.")
		"clock": # L'heure de l'hôte : le même traîneau pour tous.
			if args[0] == stage:
				clock = args[1] if absf(args[1] - clock) > 0.8 else lerpf(clock, args[1], 0.25)
		"stage":
			_enter(args[0], args[1])
		"gifted":
			taken += 1
			_empty()
			if args[0] == Net.me():
				Game.add_item(Game.GIFT)
				Game.objective("Se laisser tomber dans une cheminée éclairée (deux fois %s)" % ("Accroupi" if Game.touch else Controls.name_of("crouch")))
			loot.add(Game.GIFT, Vector3.ZERO, args[0])
		"no_gift":
			if args[0] == Net.me():
				Game.say("Il te faut un cadeau de la hotte.")
		"delivered":
			_deliver(args[0])
			Game.say("Cadeau livré ! Reprends la cheminée." if args[1] == Net.me() else "%s a livré un cadeau !" % Net.title(args[1]))
			if args[1] == Net.me():
				Game.objective("Remonter par la cheminée, puis retomber sur le traîneau")


## La hotte se vide au fil de la tournée.
func _empty() -> void:
	_sleigh.leave(ceili(Sleigh.GIFTS * (1.0 - minf(1.0, float(taken) / HOMES.size()))))


func _deliver(i: int) -> void:
	if i not in done:
		done.append(i)
	_beacons[i].visible = false
	_placed[i].visible = true


func _enter(part: Stage, from: Vector3) -> void:
	stage = part
	clock = 0.0
	_from_stage = from
	if part == Stage.TOUR:
		falling = -1.0
		if ogre.get_parent() != self:
			ogre.reparent(self)
		ogre.transform = Transform3D(Basis.IDENTITY, JAIL + Vector3(0, 0.05, 0))
		Game.say("En plein dans la cour ! « Et maintenant, gamin… LES CADEAUX ! »")
		Game.objective("Prendre un cadeau dans la hotte")
	elif part == Stage.FINALE:
		Game.objective("")
		Game.say("« C'était le dernier. Merci, gamin… Regarde cette lune ! JOYEUX NOËL ! »")


func snapshot() -> Dictionary:
	return super().merged({"stage": stage, "clock": clock, "from": _from_stage, "done": done, "taken": taken})


func restore(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	var now: Dictionary = args[0]
	if now.is_empty():
		return
	if now.stage != stage:
		_enter(now.stage, now.from)
	clock = now.clock
	taken = now.taken
	_empty()
	for i: int in now.done:
		_deliver(i)


func _physics_process(dt: float) -> void:
	_count_down(dt)
	_tick += 1
	if player == null:
		return
	_move(dt)
	player.padded = true # Cette nuit, personne ne se fait mal en tombant.
	_drop_step(dt)
	if stage == Stage.DROP and falling < 0.0 and player.mode == Player.Mode.SIT:
		landings.aim(ogre.global_position, _speed)
	elif stage == Stage.TOUR and player.mode == Player.Mode.SIT and Game.items.has(Game.GIFT):
		landings.aim(player.global_position + Vector3.UP * 0.8, _speed)
	# Tombé dans la rue : le Père Noël repasse nous prendre.
	if _inside < 0 and player.mode in [Player.Mode.WALK, Player.Mode.SKI] and player.is_on_floor() and not player.flying and not downed.has(Net.me()):
		_stuck += dt
		if _stuck > 2.5:
			Game.say("« Raté, gamin ! Allez, remonte. »")
			_reseat()
	elif player.mode != Player.Mode.RIDE:
		_stuck = 0.0
	if Net.is_host():
		if _tick % 20 == 0:
			Net.stream("clock", [stage, clock])
		_lead(dt)


## Il tombe, tournoie, et l'hôte regarde où.
func _drop_step(dt: float) -> void:
	if falling < 0.0:
		return
	falling += dt
	var at := _from + Vector3(_push.x, 0, _push.z) * 0.75 * falling + Vector3.DOWN * Landings.PULL * falling * falling / 2.0
	ogre.global_position = Vector3(at.x, maxf(0.2, at.y), at.z)
	ogre.rotate_object_local(Vector3.RIGHT, 6.0 * dt)
	if at.y <= 0.2 and Net.is_host() and _tick % 6 == 0:
		if Vector2(at.x - JAIL.x, at.z - JAIL.z).length() < YARD:
			Net.event("stage", [Stage.TOUR, _sleigh.position])
		else:
			Net.event("reeled")


func _lead(dt: float) -> void:
	if stage == Stage.TOUR and done.size() == HOMES.size():
		var home := Net.crew().all(func(peer: int) -> bool:
			var body := body_of(peer)
			return body == null or body.mode == Player.Mode.SIT)
		_ending = _ending + dt if home else 0.0
		if _ending > 1.0:
			Net.event("stage", [Stage.FINALE, _sleigh.position])
	elif stage == Stage.FINALE and clock > 21.0 and _ending >= 0.0:
		_ending = -1.0
		Net.travel("win")


func _process(dt: float) -> void:
	saint.figure.act("conduite", dt)
	if stage == Stage.TOUR and ogre.get_parent() == self:
		ogre.walk(dt, 0.0)
