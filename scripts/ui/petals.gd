class_name Petals
extends Control
## Dans les menus, la souris laisse une traînée de vent et des pétales de rose.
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
const REST := 1.6 ## Secondes passées en bas de l'écran avant de s'effacer.

## Du rouge profond au rose pâle.
const COLORS: Array[Color] = [Color("a80f2c"), Color("d1183f"), Color("e94b6f"), Color("f77f9b"), Color("ffb3c4"), Color("ffd9e1")]
## Le tour d'un pétale, la pointe en bas et une encoche en haut.
const OUTLINE: Array[Vector2] = [Vector2(0.0, 1.0), Vector2(0.42, 0.62), Vector2(0.78, 0.05), Vector2(0.80, -0.48), Vector2(0.46, -0.88), Vector2(0.0, -0.72), Vector2(-0.46, -0.88), Vector2(-0.80, -0.48), Vector2(-0.78, 0.05), Vector2(-0.42, 0.62)]
## Les filets de la traînée : écart, demi-largeur, force.
const STRANDS: Array[Vector3] = [Vector3(0.0, 5.0, 0.28), Vector3(9.0, 1.3, 0.5), Vector3(-11.0, 1.0, 0.4)]

var petals: Array[Dictionary] = [] ## {at, vel, swing, rate, turn, spin, size, color, age, down}
var trail: Array[Dictionary] = [] ## {at, drift, age}
var open: Callable ## Vrai quand un menu est affiché.
var _strength := 0.0 ## Tout s'efface quand le menu se ferme.
var _last := Vector2.INF
var _due := 0.0
var _pace := Vector2.ZERO ## Vitesse de la souris.


static func create(parent: Node, when: Callable) -> Petals:
	var layer := Petals.new()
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
	petals.append({
		"at": at + Vector2(randf_range(-6, 6), randf_range(-6, 6)),
		"vel": _pace * randf_range(0.12, 0.38) + Vector2(randf_range(-40, 40), randf_range(-60, 10)),
		"swing": randf() * TAU,
		"rate": randf_range(2.0, 3.3),
		"turn": randf() * TAU,
		"spin": randf_range(-0.7, 0.7),
		"flip": randf() * TAU,
		"size": randf_range(6.0, 12.5),
		"color": COLORS[randi() % COLORS.size()],
		"age": 0.0,
		"down": 0.0,
	})


func _process(dt: float) -> void:
	var shown: bool = open.call()
	_strength = move_toward(_strength, 1.0 if shown else 0.0, dt * (8.0 if shown else 3.0))
	if not shown:
		_last = Vector2.INF
	if petals.is_empty() and trail.is_empty():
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
	petals.assign(petals.filter(func(petal: Dictionary) -> bool: return petal.down < REST and petal.age < 14.0 and _strength > 0.0))
	queue_redraw()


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
	if petals.is_empty():
		return
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for petal in petals:
		_shape(petal, points, colors, indices)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors)


## Un pétale vu de biais : il s'amincit en se retournant, et son dos est plus clair.
func _shape(petal: Dictionary, points: PackedVector2Array, colors: PackedColorArray, indices: PackedInt32Array) -> void:
	var face := cos(petal.flip)
	var thin := signf(face) * maxf(absf(face), 0.16)
	var fade: float = _strength * minf(1.0, petal.age * 6.0) * clampf((REST - petal.down) / REST, 0.0, 1.0)
	var look := Transform2D(petal.turn, petal.at) * Transform2D(Vector2(petal.size * thin, 0), Vector2(0, petal.size), Vector2.ZERO)
	var color: Color = petal.color
	if face < 0.0:
		color = color.lerp(Color.WHITE, 0.28)
	var first := points.size()
	points.append(look * Vector2(0.0, -0.05))
	colors.append(Color(color.lightened(0.16), fade))
	for i in OUTLINE.size():
		points.append(look * OUTLINE[i])
		# La base est plus sombre, et un côté reste dans l'ombre.
		var shade := color.darkened(0.34 * maxf(0.0, OUTLINE[i].y) + 0.12 * maxf(0.0, OUTLINE[i].x * thin))
		colors.append(Color(shade, fade * 0.96))
		indices.append_array([first, first + 1 + i, first + 1 + (i + 1) % OUTLINE.size()])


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
