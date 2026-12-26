class_name Butterflies
extends Node3D
## Des papillons de toutes les couleurs, qui volettent au ras du sol en plein jour.
## Ils restent près du joueur : ceux qu'il laisse derrière lui le rejoignent plus
## loin. Ils s'écartent de ceux qui passent.

const COUNT := 40
const NEAR := 4.0
const FAR := 26.0
const LOW := 0.35 ## Entre ces deux hauteurs au-dessus du sol.
const HIGH := 1.7
const COLORS: Array[Color] = [Color("ffd23a"), Color("4aa3ff"), Color("ff7a2e"), Color("ffffff"), Color("b56cf0"), Color("ff6fa3"), Color("5fe0c0")]

var multi: MultiMesh
var flies: Array[Dictionary] = [] ## {pos, vel, home, goal, left, beat, size}
var _ground: Callable


## ground.call(point) donne le point du sol, à la verticale.
static func create(level: Node3D, ground: Callable) -> Butterflies:
	var all := Butterflies.new()
	all._ground = ground
	var count := COUNT / 2 if Game.low_quality else COUNT
	all.multi = Wings.flock(all, _shape(), count, Wings.skin(0.012, 9.0))
	for i in count:
		all.multi.set_instance_color(i, COLORS[i % COLORS.size()])
		all.flies.append({"pos": Vector3.INF, "vel": Vector3.ZERO, "home": Vector3.ZERO, "goal": Vector3.ZERO, "left": 0.0, "beat": randf() * TAU, "size": randf_range(0.85, 1.35)})
	level.add_child(all)
	Quality.extra(all)
	return all


## Deux ailes par côté, claires au milieu et bordées de noir : la couleur de chacun
## s'y ajoute.
static func _shape() -> LowPoly:
	var lp := LowPoly.new()
	lp.tone = 0.06
	var edge := Color("1d1a22")
	var pale := Color("ffffff")
	var fore := [Vector3(0.008, 0, -0.03), Vector3(0.13, 0, -0.12), Vector3(0.145, 0, -0.035), Vector3(0.02, 0, 0.005)]
	var hind := [Vector3(0.008, 0, 0.0), Vector3(0.115, 0, 0.0), Vector3(0.10, 0, 0.085), Vector3(0.035, 0, 0.11)]
	for wing: Array in [fore, hind]:
		Wings.pair(lp, wing[0], wing[1], wing[2], pale)
		Wings.pair(lp, wing[0], wing[2], wing[3], pale.darkened(0.12))
		var lift := Vector3(0, 0.0012, 0) # La bordure et la tache, posées sur l'aile.
		for face: float in [1.0, -1.0]:
			Wings.pair(lp, wing[1] + lift * face, wing[2] + lift * face, (wing[1] as Vector3).lerp(wing[0], 0.24) + lift * face, edge)
			Wings.pair(lp, wing[2] + lift * face, (wing[2] as Vector3).lerp(wing[0], 0.22) + lift * face, (wing[1] as Vector3).lerp(wing[0], 0.24) + lift * face, edge)
	lp.box(Vector3(0.014, 0.014, 0.11), Vector3(0, 0, 0.005), edge)
	for side: float in [-1.0, 1.0]:
		lp.rod(Vector3(0.003 * side, 0.004, -0.05), Vector3(0.022 * side, 0.02, -0.095), 0.004, edge)
	return lp


func _process(dt: float) -> void:
	var view := get_viewport().get_camera_3d()
	if view == null:
		return
	var eye := view.global_position
	var ahead := -view.global_basis.z
	for i in flies.size():
		var fly := flies[i]
		var gone: float = Vector2(fly.pos.x - eye.x, fly.pos.z - eye.z).length() if fly.pos.is_finite() else INF
		if gone > FAR + 8.0:
			_settle(fly, eye, Vector3(ahead.x, 0, ahead.z).normalized(), gone < INF)
		_flutter(fly, eye, dt)
		var way := Vector3(fly.vel.x, fly.vel.y * 0.35, fly.vel.z)
		var basis := Basis.looking_at(way if way.length() > 0.05 else Vector3.FORWARD)
		multi.set_instance_transform(i, Transform3D(basis.scaled_local(Vector3.ONE * fly.size), fly.pos))
		multi.set_instance_custom_data(i, Color(fly.beat, 0.95, 0.35, 0))


## Un nouvel endroit où voleter, plutôt devant le joueur s'il avance.
func _settle(fly: Dictionary, eye: Vector3, ahead: Vector3, passed: bool) -> void:
	var turn := randf_range(-1.1, 1.1) if passed else randf() * TAU
	fly.home = eye + ahead.rotated(Vector3.UP, turn) * randf_range(NEAR if not passed else FAR * 0.5, FAR)
	fly.pos = _over(fly.home, randf_range(LOW, HIGH))
	fly.goal = fly.pos
	fly.left = 0.0


func _over(at: Vector3, height: float) -> Vector3:
	var ground: Vector3 = _ground.call(at)
	return ground + Vector3.UP * height


## Des zigzags, avec un coup d'aile qui le soulève à chaque battement.
func _flutter(fly: Dictionary, eye: Vector3, dt: float) -> void:
	fly.left -= dt
	if fly.left <= 0.0:
		fly.left = randf_range(0.35, 1.3)
		fly.goal = _over(fly.home + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)), randf_range(LOW, HIGH))
	var pull: Vector3 = (fly.goal - fly.pos).limit_length(1.0) * 1.9
	var from: Vector3 = fly.pos - eye + Vector3.UP * 0.8
	if from.length() < 1.6:
		pull += Vector3(from.x, 0.6, from.z).normalized() * 3.0
	fly.vel = fly.vel.lerp(pull, minf(1.0, 3.2 * dt))
	fly.beat = fmod(fly.beat + dt * 21.0, TAU)
	fly.pos += (fly.vel + Vector3.UP * sin(fly.beat) * 0.55) * dt
	fly.pos.y = maxf(fly.pos.y, _over(fly.pos, LOW * 0.6).y)
