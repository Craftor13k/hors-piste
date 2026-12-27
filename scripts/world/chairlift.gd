class_name Chairlift
extends Node3D
## Le télésiège : une boucle. En gare, en bas comme en haut, les sièges descendent au ras de
## la neige et ralentissent, le temps de s'y asseoir ou d'en sauter ; entre les deux, ils
## filent trois fois plus vite qu'avant. On y monte vraiment : chacun est un banc (Seat).

const FAST := 9.0 ## m/s sur la ligne…
const SLOW := 1.7 ## … et en gare.
const LOW := -283.0 ## Le centre des deux grandes roues…
const HIGH := -8.0
const APART := 1.5 ## … leur rayon : on monte d'un côté, on redescend de l'autre.
const DOCK := 11.0 ## Longueur d'une gare, à partir de sa roue.
const CLIMB := 20.0 ## Ce qu'il faut ensuite pour prendre de la hauteur.
const SEAT := 0.52 ## Hauteur de l'assise en gare…
const ALOFT := 6.55 ## … et sur la ligne.
const ROPE := 1.8 ## Du siège au câble.
const CHAIRS := 16
const STEP := 0.5

static var _table := PackedFloat32Array() ## Le temps mis pour arriver à chaque demi-mètre.

var seats: Array[Seat] = []
var clock := 0.0
var _x := 0.0
var _ground: Callable
var _chairs: Array[Node3D] = []


## ground : (x, z) -> hauteur du sol ; x : l'axe de la ligne.
static func create(parent: Node3D, x: float, ground: Callable) -> Chairlift:
	var lift := Chairlift.new()
	lift._x = x
	lift._ground = ground
	parent.add_child(lift)
	lift._build()
	lift.move(0.0)
	return lift


static func _length() -> float:
	return 2.0 * (HIGH - LOW) + TAU * APART


## La loi de la vitesse est la même pour tous : on la résume une fois.
static func _times() -> PackedFloat32Array:
	if _table.is_empty():
		var at := 0.0
		_table.append(0.0)
		for i in ceili(_length() / STEP):
			var z := _spot((i + 0.5) * STEP)[1] as float
			var deep := minf(z - LOW, HIGH - z)
			at += STEP / lerpf(SLOW, FAST, smoothstep(DOCK - 2.0, DOCK + 9.0, deep))
			_table.append(at)
	return _table


## Le temps d'un tour complet.
static func lap() -> float:
	return _times()[-1]


## À cette distance du départ : [décalage en x, z, cap]. On monte du côté de la piste.
static func _spot(far: float) -> Array:
	var up := HIGH - LOW
	var turn := PI * APART
	if far < up:
		return [-APART, LOW + far, PI]
	far -= up
	if far < turn:
		var a := far / APART
		return [-APART * cos(a), HIGH + APART * sin(a), PI + a]
	far -= turn
	if far < up:
		return [APART, HIGH - far, 0.0]
	var b := minf(far - up, turn) / APART
	return [APART * cos(b), LOW - APART * sin(b), b]


## Au-dessus de la neige, un siège est à cette hauteur.
static func high(z: float) -> float:
	return lerpf(SEAT, ALOFT, smoothstep(DOCK, DOCK + CLIMB, minf(z - LOW, HIGH - z)))


## Où est, et comment est tourné, un siège parti depuis tant de secondes.
func place(since: float) -> Transform3D:
	var times := _times()
	since = fposmod(since, times[-1])
	var i := clampi(times.bsearch(since), 1, times.size() - 1)
	var far := (i - 1 + inverse_lerp(times[i - 1], times[i], since)) * STEP
	var spot := _spot(minf(far, _length()))
	return Transform3D(Basis(Vector3.UP, spot[2]), Vector3(_x + spot[0], (_ground.call(_x + spot[0], spot[1]) as float) + high(spot[1]), spot[1]))


func move(dt: float) -> void:
	clock = fposmod(clock + dt, lap())
	for i in _chairs.size():
		_chairs[i].transform = place(clock + i * lap() / CHAIRS)


## En gare, un siège se prend ou se quitte sans danger.
static func docked(z: float) -> bool:
	return minf(z - LOW, HIGH - z) < DOCK + 3.0


func _build() -> void:
	var steel := Color("8b949e")
	var lp := LowPoly.new()
	for i in 7:
		var z := LOW + 38.0 + i * 33.2
		var p := Vector3(_x, _ground.call(_x, z), z)
		lp.cyl(0.18, 0.32, 8.0, p + Vector3.UP * 4, steel, 7)
		lp.box(Vector3(APART * 2.0 + 0.8, 0.22, 0.34), p + Vector3.UP * 8, Color("6b7480"))
		for side: float in [-APART, APART]:
			lp.cyl(0.22, 0.22, 0.12, p + Vector3(side, 8.2, 0), Color("e8b52e"), 8, Vector3(0, 0, PI / 2))
	# Le câble suit la hauteur des sièges.
	for side: float in [-APART, APART]:
		var last := Vector3.INF
		var z := LOW
		while z <= HIGH:
			var p := Vector3(_x + side, (_ground.call(_x + side, z) as float) + high(z) + ROPE, z)
			if last != Vector3.INF:
				lp.rod(last, p, 0.05, Color("30363c"))
			last = p
			z += 5.0
	# Les deux gares : une grande roue sous un auvent, et le sol damé en bleu.
	for z: float in [LOW, HIGH]:
		var way := 1.0 if z == LOW else -1.0
		var at := Vector3(_x, _ground.call(_x, z), z)
		lp.cyl(APART, APART, 0.16, at + Vector3.UP * (SEAT + ROPE), Color("e8b52e"), 18)
		lp.cyl(0.24, 0.3, SEAT + ROPE + 1.1, at + Vector3.UP * (SEAT + ROPE + 1.1) / 2.0, steel, 8)
		lp.box(Vector3(5.4, 0.26, 6.4), at + Vector3(0, 3.55, way * 1.6), Color("3d7fa8"))
		lp.box(Vector3(5.6, 0.3, 6.6), at + Vector3(0, 3.8, way * 1.6), Scenery.SNOW)
		lp.box(Vector3(5.5, 0.12, 6.5), at + Vector3(0, 3.6, way * 1.6), Color("f0f5fa"))
		LowPoly.solid_box(self, Vector3(0.6, 3.0, 0.6), at + Vector3.UP * 1.5)
		for side: float in [-2.55, 2.55]:
			for along: float in [-1.4, 4.6]:
				var foot := Vector3(_x + side, 0, z + way * along)
				foot.y = _ground.call(foot.x, foot.z)
				lp.rod(foot, Vector3(foot.x, at.y + 3.5, foot.z), 0.14, Color("2d5a78"))
	lp.node(self)
	for i in CHAIRS:
		var chair := LowPoly.new()
		chair.rod(Vector3(0, 0.0, 0.3), Vector3(0, ROPE - 0.35, 0.3), 0.06, Color("30363c"))
		chair.rod(Vector3(0, ROPE - 0.35, 0.3), Vector3(0, ROPE, 0), 0.06, Color("30363c"))
		for k in 3:
			chair.box(Vector3(1.6, 0.05, 0.15), Vector3(0, 0, 0.18 - k * 0.17), Color("b9763f"))
			chair.box(Vector3(1.6, 0.14, 0.05), Vector3(0, 0.2 + k * 0.2, 0.28), Color("d8463a"))
		for side: float in [-0.8, 0.8]:
			chair.box(Vector3(0.05, 0.05, 0.5), Vector3(side, 0.3, 0.05), Color("30363c"))
			chair.box(Vector3(0.05, 0.3, 0.05), Vector3(side, 0.15, -0.18), Color("30363c"))
		_chairs.append(chair.node(self))
		var seat := Seat.add(_chairs[i], Vector3(0, 0.03, 0.0), 1.5)
		seat.moving = true
		seats.append(seat)
