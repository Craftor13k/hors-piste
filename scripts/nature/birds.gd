class_name Birds
extends Node3D
## Des oiseaux très haut dans le ciel, autour du joueur. Chaque espèce a sa
## silhouette et sa façon de voler : l'aigle et le gypaète tournent sans battre des
## ailes, les chocards et les niverolles jouent en bande, les oies passent en V, et
## la nuit une chouette harfang rôde.

enum { SOAR, FLOCK, VEE }

## Sorte de vol, nombre, demi-envergure (m), hauteur (m), battements par seconde.
const DAY := {
	"aigle": [SOAR, 2, 2.5, 62.0, 1.6],
	"gypaete": [SOAR, 1, 2.9, 76.0, 1.3],
	"chocard": [FLOCK, 9, 1.0, 40.0, 2.6],
	"niverolle": [FLOCK, 14, 0.62, 33.0, 5.5],
	"oie": [VEE, 11, 1.7, 70.0, 2.1],
}
const NIGHT := {
	"harfang": [SOAR, 2, 1.7, 34.0, 1.5],
	"oie": [VEE, 11, 1.7, 62.0, 2.1],
}
const CROSSING := 420.0 ## Longueur du passage des oies, en mètres.

var flocks: Array[Dictionary] = [] ## {kind, way, size, height, rate, multi, seed}
var _middle := Vector3.INF ## Le centre du ciel suit le joueur de loin.
var _follow := 0.12
var _now := randf() * 100.0


static func create(level: Node3D, night: bool, follow := 0.12) -> Birds:
	var birds := Birds.new()
	birds._follow = follow
	var kinds := NIGHT if night else DAY
	for kind: String in kinds:
		var spec: Array = kinds[kind]
		var count: int = maxi(1, spec[1] / 2) if Game.low_quality and spec[0] == FLOCK else spec[1]
		var multi := Wings.flock(birds, shape(kind), count, Wings.skin(0.07, 0.42))
		birds.flocks.append({"kind": kind, "way": spec[0], "size": spec[2], "height": spec[3], "rate": spec[4], "multi": multi, "seed": randf() * TAU})
	level.add_child(birds)
	Quality.extra(birds)
	return birds


## Où se trouve cet oiseau à cet instant, par rapport au milieu du ciel.
static func place(flock: Dictionary, i: int, now: float) -> Vector3:
	var own := LowPoly.rand(i, 3) * TAU
	var luck: float = flock.seed
	match flock.way:
		SOAR: # Un grand cercle dont le centre dérive.
			var turn := now * (0.17 if i % 2 == 0 else -0.14) + own
			var wide := 38.0 + 13.0 * sin(now * 0.05 + own)
			var center := Vector3(sin(now * 0.021 + own + luck) * 70.0, flock.height + sin(now * 0.07 + own) * 8.0 + i * 9.0, cos(now * 0.017 + own * 2.0) * 70.0 - 30.0)
			return center + Vector3(cos(turn), 0.0, sin(turn)) * wide
		FLOCK: # Chacun virevolte autour du même chemin.
			var path := Vector3(sin(now * 0.10 + luck) * 85.0, flock.height + sin(now * 0.23 + luck) * 8.0, cos(now * 0.077 + luck * 2.0) * 75.0 - 20.0)
			var spread := 5.0 + 2.5 * sin(now * 0.31)
			return path + Vector3(sin(now * 0.83 + own) + 0.6 * sin(now * 0.37 + i), 0.55 * sin(now * 0.95 + own * 3.0), cos(now * 0.71 + own * 2.0) + 0.6 * cos(now * 0.43 + i * 2.0)) * spread
	# En V : la première oie, puis les autres de chaque côté.
	var row := (i + 1) / 2
	var side := -1.0 if i % 2 == 0 else 1.0
	var along := fposmod(now * 12.0 + luck * 60.0, CROSSING) - CROSSING / 2.0
	var lane := sin(floorf((now * 12.0 + luck * 60.0) / CROSSING) * 2.4) * 70.0
	return Vector3(lane + side * row * 3.2 + 0.4 * sin(now * 0.6 + own), flock.height + 0.5 * sin(now * 0.8 + own), along + row * 3.6).rotated(Vector3.UP, 0.7)


func _process(dt: float) -> void:
	var view := get_viewport().get_camera_3d()
	if view == null:
		return
	_now += dt
	var eye := view.global_position
	_middle = _middle.lerp(eye, minf(1.0, _follow * dt)) if _middle.is_finite() and _middle.distance_to(eye) < 260.0 else eye
	for flock in flocks:
		_fly(flock)


func _fly(flock: Dictionary) -> void:
	var multi: MultiMesh = flock.multi
	for i in multi.instance_count:
		var here := place(flock, i, _now)
		var soon := place(flock, i, _now + 0.25)
		var later := place(flock, i, _now + 0.5)
		var size: float = flock.size
		if flock.way == VEE:
			# Elles apparaissent et disparaissent au loin, pas d'un coup.
			var end := CROSSING / 2.0 - absf(fposmod(_now * 12.0 + flock.seed * 60.0, CROSSING) - CROSSING / 2.0)
			size *= clampf(end / 45.0, 0.001, 1.0)
			later = soon + (soon - here)
		var ahead := soon - here
		if ahead.length() < 0.001 or (here - soon).length() > 40.0:
			ahead = Vector3.BACK
		var bank := clampf(Vector3(ahead.x, 0, ahead.z).signed_angle_to(Vector3((later - soon).x, 0, (later - soon).z), Vector3.UP) * 4.0, -0.75, 0.75)
		var basis := Basis.looking_at(ahead) * Basis(Vector3.BACK, bank)
		multi.set_instance_transform(i, Transform3D(basis.scaled_local(Vector3.ONE * size), _middle + here))
		multi.set_instance_custom_data(i, _beat(flock, i))


## Phase, ampleur et repos des ailes : les planeurs ne battent que par moments.
func _beat(flock: Dictionary, i: int) -> Color:
	var own := LowPoly.rand(i, 7) * TAU
	var phase := fmod(_now * flock.rate * TAU + own, TAU)
	match flock.way:
		SOAR:
			return Color(phase, 0.03 + 0.5 * smoothstep(0.72, 0.9, sin(_now * 0.33 + own)), 0.14, 0)
		FLOCK:
			return Color(phase, 0.12 + 0.62 * smoothstep(-0.5, 0.2, sin(_now * 0.8 + own)), 0.1, 0)
	return Color(phase, 0.5, 0.06, 0)


# --- Silhouettes, pour une demi-envergure de 1 ---------------------------------------

static func shape(kind: String) -> LowPoly:
	var lp := LowPoly.new()
	lp.tone = 0.18
	match kind:
		"aigle":
			_body(lp, 0.085, 0.62, Color("5a3f22"), Color("b98d45"), Color("f0b62e"))
			_wing(lp, Color("4a331c"), Color("2d2014"), 0.40, 0.30, 4)
			_tail(lp, 0.17, 0.30, Color("d9cdb8"), Color("33241a"))
		"gypaete":
			_body(lp, 0.08, 0.66, Color("d98f3c"), Color("f3d9ac"), Color("3b3f4a"))
			_wing(lp, Color("49505e"), Color("2a2e38"), 0.32, 0.22, 3)
			# Une longue queue en losange.
			Wings.pair(lp, Vector3(0, 0, 0.22), Vector3(0.13, 0, 0.5), Vector3(0, 0, 0.78), Color("343a46"))
		"chocard":
			_body(lp, 0.10, 0.7, Color("1b1d26"), Color("1b1d26"), Color("f5c52e"))
			_wing(lp, Color("20232e"), Color("14161d"), 0.46, 0.34, 3)
			_tail(lp, 0.13, 0.34, Color("1b1d26"), Color("111319"))
		"niverolle":
			_body(lp, 0.12, 0.78, Color("8c6f58"), Color("8b93a2"), Color("e8a13a"))
			_wing(lp, Color("f7f9fc"), Color("20232b"), 0.42, 0.30, 2)
			_tail(lp, 0.12, 0.30, Color("f7f9fc"), Color("20232b"))
		"oie":
			_body(lp, 0.12, 0.62, Color("9a8b78"), Color("9a8b78"), Color("9a8b78"))
			lp.rod(Vector3(0, 0.01, -0.28), Vector3(0, 0.03, -0.66), 0.062, Color("22252d")) # Un long cou tendu.
			lp.ball(0.062, Vector3(0, 0.035, -0.69), Color("22252d"), Vector3(0.9, 0.9, 1.4))
			lp.box(Vector3(0.06, 0.035, 0.06), Vector3(0, 0.0, -0.66), Color("f4f6f8"))
			lp.cyl(0.0, 0.03, 0.1, Vector3(0, 0.03, -0.82), Color("e2822e"), 4, Vector3(-PI / 2, 0, 0))
			_wing(lp, Color("847562"), Color("3f3a35"), 0.34, 0.20, 2)
			_tail(lp, 0.10, 0.16, Color("f4f6f8"), Color("2a2723"))
		"harfang":
			_body(lp, 0.12, 0.6, Color("f4f7fb"), Color("ffffff"), Color("39424e"))
			_wing(lp, Color("eef3f9"), Color("c3ccd9"), 0.48, 0.38, 3)
			_tail(lp, 0.14, 0.2, Color("eef3f9"), Color("c3ccd9"))
	return lp


static func _body(lp: LowPoly, wide: float, long: float, coat: Color, head: Color, beak: Color) -> void:
	lp.ball(wide, Vector3(0, 0, 0.02), coat, Vector3(1.0, 0.85, long / wide * 0.5))
	lp.ball(wide * 0.72, Vector3(0, 0.015, -long * 0.5), head, Vector3(0.95, 0.95, 1.25))
	lp.cyl(0.0, wide * 0.3, wide * 0.9, Vector3(0, 0.0, -long * 0.5 - wide * 1.15), beak, 4, Vector3(-PI / 2, 0, 0))


## Une aile : le bras, la main plus sombre, puis des plumes écartées.
static func _wing(lp: LowPoly, near: Color, far: Color, deep: float, end: float, fingers: int) -> void:
	var front := -deep * 0.42
	var elbow := Vector3(0.5, 0, front - 0.05)
	var elbow_back := Vector3(0.5, 0, front - 0.05 + deep)
	Wings.pair(lp, Vector3(0.04, 0, front + 0.04), elbow, elbow_back, near)
	Wings.pair(lp, Vector3(0.04, 0, front + 0.04), elbow_back, Vector3(0.04, 0, front + deep), near.darkened(0.08))
	var wrist := Vector3(0.78, 0, front + 0.03)
	var wrist_back := Vector3(0.76, 0, front + 0.03 + end)
	Wings.pair(lp, elbow, wrist, wrist_back, near.lerp(far, 0.5))
	Wings.pair(lp, elbow, wrist_back, elbow_back, far)
	for i in fingers:
		var f := float(i) / maxi(1, fingers - 1)
		var foot := wrist.lerp(wrist_back, f * 0.8)
		var tip := Vector3(1.0 - 0.05 * f, 0, front + 0.02 + end * 1.15 * f)
		Wings.pair(lp, foot, tip, foot + Vector3(0, 0, end * (0.28 if fingers > 2 else 0.6)), far)


static func _tail(lp: LowPoly, wide: float, long: float, near: Color, far: Color) -> void:
	Wings.pair(lp, Vector3(0, 0, 0.2), Vector3(wide * 0.6, 0, 0.2 + long * 0.7), Vector3(0, 0, 0.2 + long * 0.75), near)
	Wings.pair(lp, Vector3(0, 0, 0.2 + long * 0.75), Vector3(wide * 0.6, 0, 0.2 + long * 0.7), Vector3(wide * 0.8, 0, 0.2 + long), far)
	Wings.pair(lp, Vector3(0, 0, 0.2 + long * 0.75), Vector3(wide * 0.8, 0, 0.2 + long), Vector3(0, 0, 0.2 + long * 1.05), far)
