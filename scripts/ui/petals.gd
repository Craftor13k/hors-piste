class_name Petals
extends Control
## Dans les menus, la souris laisse une traînée de vent et des pétales de rose, rouges,
## ou de la couleur de son rang dans l'inventaire. Ils brûlent lentement et disparaissent.
## Chaque pétale est une plaque légère : à plat, l'air la retient ; penchée, elle
## glisse de côté et tombe plus vite. Elle se balance donc comme une plume.

const STEP := 24.0 ## Un pétale tous les tant de pixels parcourus.
const MOST := 90
const GRAVITY := 260.0 ## Pixels par seconde au carré.
const FLAT := 6.2 ## Freinage de l'air sur un pétale à plat, puis sur sa tranche.
const EDGE := 1.7
const SWING := 0.95 ## Angle du balancement, en radians.
const LIFT := 330.0 ## Poussée de côté d'un pétale penché.
const TRAIL := 0.42 ## Durée de la traînée, en secondes.
const WAIT := Vector2(0.5, 1.8) ## Secondes avant de prendre feu, au moins et au plus.
const BURN := Vector2(2.6, 4.0) ## Durée du feu.
const MOST_SPARKS := 120

const RED := Color("d3122b")
## Du plus sombre au plus clair, autour de la couleur demandée.
const SHADES: Array[float] = [-0.5, -0.36, -0.2, -0.06, 0.0, 0.14]
const EMBER := Color("ffb52e")
const CHAR := Color("260a08")
## Le tour d'un pétale, la pointe en bas et une encoche en haut.
const OUTLINE: Array[Vector2] = [Vector2(0.0, 1.0), Vector2(0.42, 0.62), Vector2(0.78, 0.05), Vector2(0.80, -0.48), Vector2(0.46, -0.88), Vector2(0.0, -0.72), Vector2(-0.46, -0.88), Vector2(-0.80, -0.48), Vector2(-0.78, 0.05), Vector2(-0.42, 0.62)]
## Les filets de la traînée : écart, demi-largeur, force.
const STRANDS: Array[Vector3] = [Vector3(0.0, 5.0, 0.28), Vector3(9.0, 1.3, 0.5), Vector3(-11.0, 1.0, 0.4)]

var petals: Array[Dictionary] = [] ## {at, vel, swing, rate, turn, spin, size, color, age, down, wait, burn, from}
var trail: Array[Dictionary] = [] ## {at, drift, age}
var sparks: Array[Dictionary] = [] ## {at, vel, age, last}
var tint: Callable ## Couleur des prochains pétales.
var open: Callable ## Vrai quand un menu est affiché.
var _strength := 0.0 ## Tout s'efface quand le menu se ferme.
var _last := Vector2.INF
var _due := 0.0
var _pace := Vector2.ZERO ## Vitesse de la souris.


static func create(parent: Node, when: Callable, color := Callable()) -> Petals:
	var layer := Petals.new()
	layer.tint = color
	layer.open = when
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(layer)
	return layer


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and open.call():
			_follow((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		_last = Vector2.INF # Un doigt se pose ailleurs : la traînée ne saute pas.


func _follow(at: Vector2) -> void:
	if not _last.is_finite() or _last.distance_to(at) > 420.0:
		_last = at
		return
	var moved := at - _last
	_due += moved.length()
	while _due > STEP:
		_due -= STEP
		_drop(at - moved * randf())
	# La traînée passe par des points réguliers, même si la souris va très vite.
	var pieces := clampi(int(moved.length() / 14.0), 1, 24)
	for i in pieces:
		var drift := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 16.0
		trail.append({"at": _last.lerp(at, (i + 1.0) / pieces), "drift": drift, "age": 0.0})
	_last = at


## Un pétale se détache de la souris et garde un peu de son élan.
func _drop(at: Vector2) -> void:
	if petals.size() >= (MOST / 2 if Game.low_quality else MOST):
		return
	var shade: float = SHADES[randi() % SHADES.size()]
	var color: Color = tint.call() if tint.is_valid() else RED
	petals.append({
		"at": at + Vector2(randf_range(-6, 6), randf_range(-6, 6)),
		"vel": _pace * randf_range(0.12, 0.38) + Vector2(randf_range(-40, 40), randf_range(-60, 10)),
		"swing": randf() * TAU,
		"rate": randf_range(2.0, 3.3),
		"turn": randf() * TAU,
		"spin": randf_range(-0.7, 0.7),
		"flip": randf() * TAU,
		"size": randf_range(6.0, 12.5),
		"color": color.darkened(-shade) if shade < 0.0 else color.lightened(shade),
		"age": 0.0,
		"down": 0.0,
		"wait": randf_range(WAIT.x, WAIT.y),
		"burn": randf_range(BURN.x, BURN.y),
		"from": randf() * TAU,
	})


func _process(dt: float) -> void:
	var shown: bool = open.call()
	_strength = move_toward(_strength, 1.0 if shown else 0.0, dt * (8.0 if shown else 3.0))
	if not shown:
		_last = Vector2.INF
	if petals.is_empty() and trail.is_empty() and sparks.is_empty():
		_pace = Vector2.ZERO
		return
	dt = minf(dt, 0.05)
	for point in trail:
		point.age += dt
		point.at += point.drift * dt
	trail.assign(trail.filter(func(point: Dictionary) -> bool: return point.age < TRAIL))
	_pace = _pace.lerp(((trail[-1].at - trail[0].at) / TRAIL).limit_length(900.0) if trail.size() > 1 else Vector2.ZERO, minf(1.0, 10.0 * dt))
	for petal in petals:
		fall(petal, dt, size.y)
		var fire := burnt(petal)
		if fire > 0.05 and fire < 0.95 and randf() < 5.0 * dt and sparks.size() < (MOST_SPARKS / 3 if Game.low_quality else MOST_SPARKS):
			sparks.append({"at": petal.at + _front(petal, fire), "vel": Vector2(randf_range(-22, 22), randf_range(-70, -30)), "age": 0.0, "last": randf_range(0.4, 0.9)})
	for spark in sparks:
		spark.age += dt
		spark.vel.x += randf_range(-160, 160) * dt
		spark.at += spark.vel * dt
	sparks.assign(sparks.filter(func(spark: Dictionary) -> bool: return spark.age < spark.last and _strength > 0.0))
	petals.assign(petals.filter(func(petal: Dictionary) -> bool: return burnt(petal) < 1.0 and _strength > 0.0))
	queue_redraw()


## La part déjà brûlée, de 0 à 1.
static func burnt(petal: Dictionary) -> float:
	return clampf((petal.age - petal.wait) / petal.burn, 0.0, 1.0)


## Le milieu du front de feu, depuis le centre du pétale.
func _front(petal: Dictionary, fire: float) -> Vector2:
	return _placed(petal).basis_xform(Vector2.from_angle(petal.from) * lerpf(0.95, -0.95, fire))


## Un pétale vu de biais : il s'amincit en se retournant.
func _placed(petal: Dictionary) -> Transform2D:
	var face := cos(petal.flip)
	var thin := signf(face) * maxf(absf(face), 0.16)
	return Transform2D(petal.turn, petal.at) * Transform2D(Vector2(petal.size * thin, 0), Vector2(0, petal.size), Vector2.ZERO)


## Une image de la chute. Penché, un pétale file de côté ; à plat, il freine.
static func fall(petal: Dictionary, dt: float, floor_at: float) -> void:
	petal.age += dt
	if petal.down > 0.0:
		petal.down += dt
		return
	petal.swing = fmod(petal.swing + petal.rate * dt, TAU)
	var lean := SWING * sin(petal.swing)
	var slim := absf(sin(lean))
	var vel: Vector2 = petal.vel
	vel.y += (GRAVITY - vel.y * lerpf(FLAT, EDGE, slim)) * dt
	vel.x += (LIFT * sin(lean) - vel.x * 2.6) * dt
	# Au bout de chaque balancement, il se cabre et remonte un instant.
	vel.y -= absf(vel.x) * 0.9 * cos(lean) * dt
	petal.vel = vel
	petal.at += vel * dt
	petal.turn += (petal.spin + lean * 1.1) * dt
	petal.flip = fmod(petal.flip + (0.9 + 2.2 * slim) * dt, TAU)
	if petal.at.y > floor_at - petal.size * 0.35:
		petal.at.y = floor_at - petal.size * 0.35
		petal.down = 0.001


func _draw() -> void:
	if _strength <= 0.0:
		return
	_draw_trail()
	_draw_sparks()
	if petals.is_empty():
		return
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for petal in petals:
		_shape(petal, points, colors, indices)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors)


## Son dos est plus clair. Le feu avance d'un bord à l'autre : devant lui le pétale
## noircit, et le bord même rougeoie.
func _shape(petal: Dictionary, points: PackedVector2Array, colors: PackedColorArray, indices: PackedInt32Array) -> void:
	var fade: float = _strength * minf(1.0, petal.age * 6.0)
	var look := _placed(petal)
	var color: Color = petal.color
	if cos(petal.flip) < 0.0:
		color = color.lerp(Color.WHITE, 0.12)
	var fire := burnt(petal)
	if fire <= 0.0:
		_fan(OUTLINE, look, color, fade, points, colors, indices)
		return
	var way := Vector2.from_angle(petal.from)
	var edge := lerpf(1.05, -1.05, fire)
	var glow := 0.75 + 0.25 * sin(petal.age * 23.0 + petal.from * 5.0)
	_fan(_cut(way, edge, petal.from), look, EMBER.lerp(Color("ff4a12"), 1.0 - glow), fade, points, colors, indices, false)
	_fan(_cut(way, edge - 0.13, petal.from), look, CHAR, fade, points, colors, indices, false)
	_fan(_cut(way, edge - 0.34, petal.from + 1.0), look, color.lerp(CHAR, 0.25 * fire), fade, points, colors, indices)
	# De petites flammes montent du bord.
	for i in 2 if Game.low_quality else 3:
		var along := (i - 1) * 0.42
		var foot: Vector2 = look * (way * edge + way.orthogonal() * along)
		var tall: float = petal.size * (0.75 + 0.45 * sin(petal.age * (13.0 + i * 3.0) + i * 2.0)) * sin(PI * minf(0.97, fire + 0.12))
		var sway := 3.0 * sin(petal.age * 9.0 + i)
		for tongue: Array in [[1.0, Color("ff5a14"), 0.75], [0.55, Color("ffd84a"), 0.9]]:
			var wide: float = petal.size * 0.26 * tongue[0]
			var first := points.size()
			points.append_array([foot + Vector2(-wide, 0), foot + Vector2(0, wide * 0.7), foot + Vector2(wide, 0), foot + Vector2(sway * tongue[0], -tall * tongue[0])])
			var tone := Color(tongue[1], tongue[2] * fade)
			colors.append_array([tone, tone, tone, Color(tongue[1], 0.0)])
			indices.append_array([first, first + 1, first + 3, first + 1, first + 2, first + 3])


## Ce qui reste du pétale en deçà d'une ligne un peu dentelée.
static func _cut(way: Vector2, edge: float, ragged: float) -> Array[Vector2]:
	var kept: Array[Vector2] = []
	for i in OUTLINE.size():
		var here := OUTLINE[i]
		var next := OUTLINE[(i + 1) % OUTLINE.size()]
		var a := here.dot(way) - edge
		var b := next.dot(way) - edge
		if a <= 0.0:
			kept.append(here)
		if (a < 0.0) != (b < 0.0) and a != b:
			var cross := here.lerp(next, a / (a - b))
			kept.append(cross)
			if a < 0.0: # On traverse le front : quelques dents.
				var other := cross
				for k in OUTLINE.size():
					var c := OUTLINE[(i + 1 + k) % OUTLINE.size()]
					var d := OUTLINE[(i + 2 + k) % OUTLINE.size()]
					var e := c.dot(way) - edge
					var f := d.dot(way) - edge
					if e >= 0.0 and f < 0.0:
						other = c.lerp(d, e / (e - f))
						break
				for k in range(1, 4):
					kept.append(cross.lerp(other, k / 4.0) + way * 0.07 * sin(ragged * 7.0 + k * 2.6))
	return kept


## Une forme pleine, en éventail autour de son milieu.
static func _fan(outline: Array[Vector2], look: Transform2D, color: Color, fade: float, points: PackedVector2Array, colors: PackedColorArray, indices: PackedInt32Array, shaded := true) -> void:
	if outline.size() < 3:
		return
	var middle := Vector2.ZERO
	for point in outline:
		middle += point / outline.size()
	var first := points.size()
	points.append(look * middle)
	colors.append(Color(color.lightened(0.16) if shaded else color, fade))
	for i in outline.size():
		points.append(look * outline[i])
		# La base est plus sombre, et un côté reste dans l'ombre.
		var shade := color.darkened(0.34 * maxf(0.0, outline[i].y) + 0.12 * maxf(0.0, outline[i].x)) if shaded else color
		colors.append(Color(shade, fade * 0.96))
		indices.append_array([first, first + 1 + i, first + 1 + (i + 1) % outline.size()])


## Les étincelles que le feu laisse monter.
func _draw_sparks() -> void:
	for spark in sparks:
		var left: float = 1.0 - spark.age / spark.last
		draw_circle(spark.at, 0.7 + 1.1 * left, Color(EMBER.lerp(Color("ff4a12"), 1.0 - left), left * _strength))


## Des filets d'air qui s'écartent, s'affinent et s'effacent.
func _draw_trail() -> void:
	if trail.size() < 3:
		return
	for strand in STRANDS:
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		for i in trail.size():
			var before: Vector2 = trail[maxi(0, i - 2)].at
			var next: Vector2 = trail[mini(trail.size() - 1, i + 2)].at
			var side := (next - before).orthogonal().normalized()
			var age: float = trail[i].age / TRAIL
			var middle: Vector2 = trail[i].at + side * strand.x * (0.4 + 1.3 * age)
			# Fine aux deux bouts, large au milieu.
			var half := strand.y * (1.0 - age) * minf(1.0, 0.25 + i * 0.12) * minf(1.0, 0.12 + (trail.size() - 1 - i) * 0.13)
			points.append(middle + side * half)
			points.append(middle - side * half)
			var tint := Color(0.86, 0.94, 1.0, strand.z * _strength * pow(1.0 - age, 1.4))
			colors.append(tint)
			colors.append(tint)
			if i > 0:
				var k := i * 2
				indices.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors)
