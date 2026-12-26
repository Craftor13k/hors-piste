class_name Slope
extends RefCounted
## La montagne de la descente : son tracé, son relief et son décor.
## Une seule pente raide, où alternent des champs de neige, pour les motoneiges, et des
## pans de roche grise, qu'on ne passe qu'en volant. Chaque champ de neige finit sur
## des rochers et une faille ; au bout de chaque pan, des motoneiges attendent.

const STEEP := 0.5 ## Mètres descendus par mètre avancé.
const HALF_WIDTH := 24.0
## [en vol, début, fin] de chaque zone, de haut en bas (vers -Z).
const ZONES: Array[Array] = [
	[false, 0.0, -750.0], [true, -750.0, -1400.0],
	[false, -1400.0, -1900.0], [true, -1900.0, -2450.0],
	[false, -2450.0, -2950.0], [true, -2950.0, -3500.0],
	[false, -3500.0, -4000.0]]
const BOTTOM := -4000.0
const RUN_OUT := -3800.0 ## Là où la pente s'adoucit…
const FLAT := -4050.0 ## … et là où elle est finie.
const CHASM := 90.0 ## Profondeur des pans de roche sous la ligne de vol.
const RIM := 55.0 ## Le bord de la piste ; au-delà, le flanc plonge.
const STEP := 5.0 ## Facettes de la piste.
const ROCK := Color("5d6472")
const PARKED: Array[Vector2] = [Vector2(-16, -30), Vector2(-8, -30), Vector2(0, -30), Vector2(8, -30), Vector2(16, -30), Vector2(-12, -70), Vector2(-4, -70), Vector2(4, -70), Vector2(12, -70)]


## Numéro de la zone à cet endroit.
static func zone_at(z: float) -> int:
	for i in ZONES.size():
		if z > ZONES[i][2]:
			return i
	return ZONES.size() - 1


## La pente sans ses failles : la ligne que suit un deltaplane bien réglé.
static func line(z: float) -> float:
	if z >= RUN_OUT:
		return z * STEEP
	var along := minf(RUN_OUT - z, RUN_OUT - FLAT)
	return RUN_OUT * STEEP - STEEP * (along - along * along / (2.0 * (RUN_OUT - FLAT)))


## 0 sur la neige, 1 au plus profond d'un pan de roche.
static func depth(z: float) -> float:
	for zone in ZONES:
		if zone[0] and z < zone[1] and z > zone[2]:
			return smoothstep(0.0, 45.0, zone[1] - z) * smoothstep(0.0, 250.0, z - zone[2])
	return 0.0


static func height(x: float, z: float) -> float:
	var side := absf(x)
	var deep := depth(z)
	var y := line(z) - CHASM * deep
	y += (sin(z * 0.045) * 1.6 + sin(x * 0.25 + z * 0.07) * 0.4) * (1.0 - deep) * clampf((z - BOTTOM) / 60.0, 0.0, 1.0)
	y += deep * (7.0 * sin(x * 0.11 + z * 0.071) * sin(z * 0.053) + 3.0 * sin(x * 0.31 - z * 0.17))
	y += (clampf(side, HALF_WIDTH, RIM) - HALF_WIDTH) * 0.35 * (1.0 - deep)
	var beyond := maxf(0.0, side - RIM)
	y -= beyond * 0.6 - smoothstep(0.0, 60.0, beyond) * (13.0 * sin(x * 0.045 + z * 0.021) * sin(z * 0.033) + 5.0 * sin(x * 0.13 + z * 0.11))
	return maxf(y, line(FLAT) - 0.5 + sin(x * 0.05) * 1.5 * smoothstep(40.0, 90.0, side))


## Altitude de la neige affichée : sur les facettes, pas sur la courbe.
static func snow(x: float, z: float) -> float:
	return LowPoly.surface(height, Vector2(-60, FLAT - 50.0), STEP, x, z) if absf(x) < 60.0 and z > FLAT - 50.0 and z < 40.0 else height(x, z)


static func tint(x: float, z: float) -> Color:
	var side := absf(x)
	var grain := LowPoly.rand(x, z)
	var steep := Vector2(height(x + 4.0, z) - height(x - 4.0, z), height(x, z + 4.0) - height(x, z - 4.0)).length() / 8.0
	var rocky := smoothstep(0.02, 0.3, depth(z)) * (0.75 + 0.5 * grain) - 0.4 * smoothstep(0.4, 0.15, steep)
	if side > RIM:
		rocky = maxf(rocky, smoothstep(0.62, 1.0, steep) * 1.2 - 0.3 * grain)
	for zone in ZONES: # Les rochers et la faille, au bout de la neige.
		if not zone[0] and z < zone[2] + 14.0 and z > zone[2] - 40.0 and zone[2] > BOTTOM:
			rocky = 1.0
	if z < FLAT:
		rocky = 0.0
	var white := Color("e6eef9") if side < HALF_WIDTH else Color("bccde2")
	# La roche ou la neige, jamais un gris entre les deux.
	return ROCK.lightened(0.16 * grain).darkened(0.1 * LowPoly.rand(z, x)) if rocky > 0.55 else white.darkened(0.05 * grain)


# --- Décor --------------------------------------------------------------------

## Les montagnes d'en face, qui suivent le joueur : découpées en deux tons dans la brume.
static func peaks(parent: Node3D) -> void:
	var lp := LowPoly.new()
	lp.tone = 0.05
	for i in 15:
		var a := TAU * i / 15.0 + LowPoly.rand(i, 4) * 0.25
		var far := 760.0 * (0.95 + 0.35 * LowPoly.rand(i, 5))
		var tall := 150.0 + 150.0 * LowPoly.rand(i, 6)
		lp.mountain(tall * 0.95, tall, Vector3(sin(a) * far, -30, cos(a) * far), i, Color("4a5da0"), Color("93a7e6"))
		lp.cyl(tall * 1.25, tall * 1.5, 500.0, Vector3(sin(a) * far, -275, cos(a) * far), Color("4a5da0"), 9)
	lp.node(parent, Vector3.ZERO, "glow").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func build(level: Node3D) -> void:
	LowPoly.terrain(level, height, Vector2(-60, FLAT - 50.0), Vector2(60, 40), STEP, tint, false)
	for side: float in [-1.0, 1.0]:
		var from := -345.0 if side < 0.0 else 60.0
		LowPoly.terrain(level, height, Vector2(from, FLAT - 50.0), Vector2(from + 285.0, 40), 15.0, tint, false)
	LowPoly.terrain(level, height, Vector2(-600, FLAT - 650.0), Vector2(600, FLAT - 50.0), 20.0, tint, false)


## Les sapins et les rochers de la piste, à éviter : [sapins, rochers].
static func obstacles() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2412
	var trees: Array[Vector3] = []
	var rocks: Array[Vector3] = []
	for i in ZONES.size():
		if ZONES[i][0]:
			continue
		var z: float = ZONES[i][1] - (60.0 if i == 0 else 120.0)
		var next_rock := z - 40.0
		while z > ZONES[i][2] + 75.0:
			var x := rng.randf_range(-HALF_WIDTH + 2, HALF_WIDTH - 2)
			if z < next_rock:
				next_rock = z - rng.randf_range(38, 60)
				rocks.append(Vector3(x, snow(x, z), z))
			else:
				trees.append(Vector3(x, snow(x, z), z))
			z -= rng.randf_range(6.5, 10.5)
	return [trees, rocks]


static func dress(level: Node3D, trees: Array[Vector3], rocks: Array[Vector3]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var spots: Array[Transform3D] = []
	for tree in trees:
		spots.append(Transform3D(Basis(Vector3.UP, tree.z).scaled(Vector3.ONE * 1.15), tree))
	for i in ZONES.size():
		var top: float = ZONES[i][1]
		var end: float = ZONES[i][2]
		var props := LowPoly.new()
		props.tone = 0.2
		if ZONES[i][0]:
			for k in 90: # Des blocs éboulés sur la roche.
				var x := rng.randf_range(-58, 58)
				var z := rng.randf_range(end + 130.0, top - 30.0)
				props.rock(rng.randf_range(1.5, 6.5), Vector3(x, height(x, z), z), ROCK.lightened(rng.randf() * 0.12), k, Vector3(1.1, 0.9, 1.0))
		else:
			for k in 260:
				var x := (-1.0 if k % 2 == 0 else 1.0) * rng.randf_range(HALF_WIDTH + 4, 57)
				var z := rng.randf_range(end + 16.0, top + (30.0 if i == 0 else -6.0))
				spots.append(Transform3D(Basis(Vector3.UP, k).scaled(Vector3.ONE * rng.randf_range(1.0, 2.3)), Vector3(x, snow(x, z), z)))
			for k in 34:
				var x := (-1.0 if k % 2 == 0 else 1.0) * rng.randf_range(HALF_WIDTH + 1.5, 52)
				var z := rng.randf_range(end + 14.0, top)
				props.at(Vector3(x, snow(x, z), z), k).rock(rng.randf_range(0.6, 3.0), Vector3.ZERO, ROCK, k, Vector3(1.2, 0.9, 1.0))
			var z := top - 15.0
			while z > end + 20.0:
				# Les balises deviennent rouges quand approchent les rochers.
				var close := z < end + 130.0 and end > BOTTOM
				for side: float in [-1.0, 1.0]:
					var x := side * (HALF_WIDTH + 0.6)
					props.at(Vector3(x, snow(x, z), z)).cyl(0.05, 0.06, 2.0, Vector3(0, 1.0, 0), Color("ff7a1a"), 5)
					props.box(Vector3(0.12, 0.3, 0.12), Vector3(0, 1.7, 0), Color("ff3b2a") if close else Color("ffe9a0"))
				z -= 14.0 if close else 29.0
			if end > BOTTOM:
				_barrier(props, end)
		for rock in rocks:
			if rock.z <= top and rock.z > end:
				for k in 5:
					var a := TAU * k / 5.0
					var far := 0.0 if k == 0 else 1.5
					props.at(rock + Vector3(sin(a) * far, 0.1, cos(a) * far), k).rock(1.5 if k == 0 else 0.8, Vector3.ZERO, ROCK.lightened(0.06 * k), rock.z + k, Vector3(1.1, 1.0, 1.0))
		props.node(level)
	for i in 160: # La forêt de la vallée, de part et d'autre de la route.
		var x := (-1.0 if i % 2 == 0 else 1.0) * rng.randf_range(34, 260)
		var z := rng.randf_range(FLAT - 520.0, FLAT + 20.0)
		spots.append(Transform3D(Basis(Vector3.UP, i).scaled(Vector3.ONE * rng.randf_range(1.5, 3.0)), Vector3(x, height(x, z) - 0.3, z)))
	LowPoly.forest(level, spots)


## Les rochers qui barrent la fin de la neige, au bord de la faille.
static func _barrier(lp: LowPoly, end: float) -> void:
	for i in 26:
		for row in 2:
			var x := -56.0 + i * 4.5 + row * 2.0
			var z := end + 3.0 - row * 5.0
			lp.at(Vector3(x, height(x, z), z), i * 3 + row).rock(2.0 + 1.4 * LowPoly.rand(i, row, end), Vector3.ZERO, ROCK.darkened(0.08 * row), i + row * 40, Vector3(1.0, 1.1, 0.9))
	for i in 24:
		for k in 5: # La paroi de la faille.
			var x := -57.5 + i * 5.0
			var z := end - 6.0 - k * 8.0
			lp.at(Vector3(x, height(x, z), z), i * 7 + k).rock(4.0 + 2.5 * LowPoly.rand(i, k, end), Vector3.ZERO, ROCK.darkened(0.12), i * 5 + k, Vector3(0.9, 1.4, 0.8))


## Les aiguilles de pierre à contourner en vol : [pied, rayon, sommet].
static func needles(level: Node3D) -> Array[Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var all: Array[Array] = []
	for zone in ZONES:
		if not zone[0]:
			continue
		var lp := LowPoly.new()
		lp.tone = 0.2
		var z: float = zone[1] - 130.0
		while z > zone[2] + 230.0:
			var x := rng.randf_range(-42, 42)
			var foot := height(x, z) - 6.0
			var top := line(z) + rng.randf_range(20, 60)
			for k in 6:
				var f := k / 6.0
				var tall := (top - foot) / 6.0
				lp.cyl(lerpf(8.5, 3.6, f + 0.16), lerpf(9.5, 4.4, f), tall + 1.0, Vector3(x + (LowPoly.rand(k, z) - 0.5) * 1.4, foot + tall * (k + 0.5), z), ROCK.lightened(0.05 * (k % 2)), 7, Vector3(0, k * 0.4, 0))
			lp.rock(4.4, Vector3(x, top, z), Scenery.SNOW, z, Vector3(1, 0.7, 1))
			all.append([Vector3(x, foot, z), 7.5, top + 2.0])
			z -= rng.randf_range(62, 88)
		lp.node(level)
	return all


## Les motoneiges qui attendent en haut de chaque champ de neige, sauf le premier.
static func parked() -> Array[Vector3]:
	var all: Array[Vector3] = []
	for i in range(2, ZONES.size(), 2):
		for spot in PARKED:
			var z: float = ZONES[i][1] + spot.y
			all.append(Vector3(spot.x, snow(spot.x, z), z))
	return all
