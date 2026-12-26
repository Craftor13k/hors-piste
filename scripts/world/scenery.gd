class_name Scenery
extends RefCounted
## Décors réutilisables. Les fonctions qui reçoivent un LowPoly ajoutent leurs
## formes au maillage commun, à l'endroit fixé par lp.at(...).

const WOOD := Color("8a5a38")
const DARK := Color("3a251b")
const SNOW := Color("f2f7fb")
const STONE := Color("757c8c")


# --- Ciel -------------------------------------------------------------------

## Suit la caméra : lune et étoiles restent à l'infini.
class Dome extends Node3D:
	func _process(_dt: float) -> void:
		var camera := get_viewport().get_camera_3d()
		if camera:
			global_position = camera.global_position


static func _halo(parent: Node3D, pos: Vector3, size: float, color: Color) -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, color)
	gradient.set_color(1, Color(0, 0, 0, 1))
	gradient.add_point(0.3, color * 0.35)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.disable_fog = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = material
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.position = pos
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


## Lune bleue facettée, halo et étoiles. direction pointe vers la lune.
## planet : où est la planète, devant les étoiles.
static func night_sky(parent: Node3D, direction: Vector3, planet := Vector3.ZERO) -> void:
	var dome := Dome.new()
	parent.add_child(dome)
	var pos := direction.normalized() * 620.0
	var lp := LowPoly.new()
	lp.tone = 0.1
	lp.ball(34.0, pos, Color("bfe0ff"))
	var toward := -direction.normalized()
	var side := toward.cross(Vector3.UP).normalized()
	for spot: Vector3 in [Vector3(10, 9, 7), Vector3(-12, -5, 9), Vector3(4, -14, 5), Vector3(-6, 14, 4)]:
		lp.ball(spot.z, pos + toward * 29.0 + side * spot.x + Vector3.UP * spot.y, Color("93bfe8"), Vector3(1, 1, 0.8))
	lp.node(dome, Vector3.ZERO, "sky")
	_halo(dome, pos - toward * 12.0, 330.0, Color(0.16, 0.36, 0.75))
	var stars := LowPoly.new()
	stars.tone = 0.5
	for i in 260:
		var a := LowPoly.rand(i, 1) * TAU
		var h := 0.2 + 0.78 * LowPoly.rand(i, 2)
		var d := Vector3(sin(a) * (1.0 - h * 0.6), h, cos(a) * (1.0 - h * 0.6)).normalized()
		if planet != Vector3.ZERO and d.dot(planet.normalized()) > 0.9:
			continue # La planète cache celles de derrière.
		if d.dot(direction.normalized()) > 0.985:
			continue
		stars.box(Vector3.ONE * (0.9 + 1.5 * LowPoly.rand(i, 3)), d * 660.0, Color("dcebff"), Vector3(i, i * 2, 0))
	stars.node(dome, Vector3.ZERO, "sky")


## Cumulus (Cumulus), traversés par des rayons de soleil le jour.
static func clouds(parent: Node3D, center: Vector3, sun_dir: Vector3, count := 12, beams := true, tint := Color("fffdf6"), haze := Color("c4def5")) -> Cumulus:
	var sky := Cumulus.create(parent, center, sun_dir, count, tint, haze)
	if beams:
		sky.shafts = SunShafts.create(sky, center, sun_dir.normalized())
	return sky


## Chaîne de montagnes autour de la zone de jeu.
static func mountains(parent: Node3D, center: Vector3, radius: float, count := 16, stone := Color("5d6a86")) -> void:
	var lp := LowPoly.new()
	lp.tone = 0.16
	for i in count:
		var a := TAU * i / count + LowPoly.rand(i, 4) * 0.25
		var far := radius * (0.95 + 0.35 * LowPoly.rand(i, 5))
		var height := 120.0 + 130.0 * LowPoly.rand(i, 6)
		lp.mountain(height * 0.95, height, center + Vector3(sin(a) * far, -30, cos(a) * far * 1.25), i, stone)
	lp.node(parent).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- Bâtiments --------------------------------------------------------------

## Chalet en rondins, façade vers +Z. Renvoie la position de la cheminée.
static func cabin(parent: Node3D, at: Vector3, size: Vector3, wall: Color, lit: bool, yaw := 0.0, storeys := 1) -> void:
	var lp := LowPoly.new().at(at, yaw)
	var glow := LowPoly.new().at(at, yaw)
	var rows := int(size.y / 0.42)
	for i in rows:
		var y := 0.8 + (i + 0.5) * (size.y - 0.8) / rows
		var bump := 0.0 if i % 2 == 0 else 0.1
		lp.box(Vector3(size.x + bump, (size.y - 0.8) / rows, size.z + bump), Vector3(0, y, 0), wall if i % 2 == 0 else wall.darkened(0.12))
	lp.box(Vector3(size.x + 0.3, 0.9, size.z + 0.3), Vector3(0, 0.4, 0), STONE.darkened(0.15))
	for i in int(size.x / 1.1):
		lp.rock(0.5, Vector3(-size.x / 2 + 0.6 + i * 1.1, 0.35, size.z / 2 + 0.12), STONE, i, Vector3(1, 0.85, 0.35))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			lp.box(Vector3(0.34, size.y, 0.34), Vector3(sx * size.x / 2, size.y / 2, sz * size.z / 2), DARK.lightened(0.08))
	var rise := size.y * 0.75 / sqrt(storeys)
	lp.roof(size.x + 2.4, rise, size.z + 2.0, Vector3(0, size.y + rise / 2, 0), Color("5c3b2c"))
	lp.roof(size.x + 2.7, rise, size.z + 1.7, Vector3(0, size.y + rise / 2 + 0.38, 0), SNOW)
	for i in 12:
		var x := (i - 5.5) * (size.x + 2.0) / 12.0
		var y := size.y + rise * (1.0 - absf(x) / (size.x / 2 + 1.2)) - 0.05
		lp.cyl(0.07, 0.0, 0.35 + 0.5 * LowPoly.rand(i, size.x), Vector3(x, y - 0.2, size.z / 2 + 0.86), Color("cfe6f7"), 5)
	var chimney := Vector3(size.x * 0.28, size.y + rise * 0.75, -size.z * 0.15)
	lp.box(Vector3(0.95, 2.4, 0.95), chimney, STONE)
	lp.box(Vector3(1.15, 0.25, 1.15), chimney + Vector3.UP * 1.25, SNOW)
	# Porte et marches.
	lp.box(Vector3(1.9, 2.6, 0.12), Vector3(0, 1.3, size.z / 2 + 0.06), DARK)
	for i in 4:
		lp.box(Vector3(0.34, 2.2, 0.08), Vector3(-0.54 + i * 0.36, 1.15, size.z / 2 + 0.14), Color("6e4427") if i % 2 == 0 else Color("7a4d2d"))
	lp.ball(0.07, Vector3(0.52, 1.15, size.z / 2 + 0.24), Color("d8b45a"))
	lp.box(Vector3(2.6, 0.2, 1.1), Vector3(0, 0.1, size.z / 2 + 0.6), STONE)
	var pane := Color("ffc65c") if lit else Color("55758f")
	# Étages : un balcon, trois fenêtres, et une lucarne au grenier.
	for f in range(1, storeys):
		var y := f * 3.7 + 2.1
		lp.box(Vector3(size.x + 0.5, 0.22, size.z + 0.5), Vector3(0, y - 1.55, 0), DARK)
		for x: float in [-0.32, 0.0, 0.32]:
			glow.box(Vector3(1.2, 1.2, 0.06), Vector3(x * size.x, y, size.z / 2 + 0.12), pane)
			lp.box(Vector3(0.07, 1.2, 0.12), Vector3(x * size.x, y, size.z / 2 + 0.12), DARK)
			lp.box(Vector3(1.4, 0.1, 0.2), Vector3(x * size.x, y - 0.65, size.z / 2 + 0.12), SNOW)
		glow.ball(0.55, Vector3(0, size.y + rise * 0.36, size.z / 2 + 0.95), pane, Vector3(1, 1, 0.12))
	for side: float in [-1.0, 1.0]:
		var x := side * size.x * 0.32
		var z := size.z / 2 + 0.08
		glow.box(Vector3(1.2, 1.1, 0.06), Vector3(x, 2.0, z), pane)
		lp.box(Vector3(1.4, 0.1, 0.16), Vector3(x, 2.6, z), DARK)
		lp.box(Vector3(1.6, 0.12, 0.3), Vector3(x, 1.4, z + 0.06), SNOW)
		lp.box(Vector3(0.07, 1.1, 0.12), Vector3(x, 2.0, z), DARK)
		lp.box(Vector3(1.2, 0.07, 0.12), Vector3(x, 2.0, z), DARK)
		for s: float in [-0.88, 0.88]:
			lp.box(Vector3(0.44, 1.2, 0.08), Vector3(x + s, 2.0, z), Color("3f7058"))
		glow.box(Vector3(0.06, 1.1, 1.3), Vector3(side * (size.x / 2 + 0.08), 2.0, 0), pane)
		lp.box(Vector3(0.12, 0.08, 1.4), Vector3(side * (size.x / 2 + 0.08), 2.0, 0), DARK)
	lp.node(parent)
	glow.node(parent, Vector3.ZERO, "glow" if lit else "lit")
	LowPoly.solid_box(parent, Vector3(size.x + 0.2, 8, size.z + 0.2), at + Vector3.UP * 4, yaw)
	Fx.smoke(parent, at + Basis(Vector3.UP, yaw) * (chimney + Vector3.UP * 1.5))


# --- Objets d'extérieur -------------------------------------------------------

static func bench(lp: LowPoly) -> void:
	for i in 3:
		lp.box(Vector3(1.7, 0.07, 0.15), Vector3(0, 0.48, -0.18 + i * 0.18), WOOD)
	for i in 2:
		lp.box(Vector3(1.7, 0.14, 0.06), Vector3(0, 0.72 + i * 0.2, 0.28), WOOD)
	for side: float in [-0.7, 0.7]:
		lp.box(Vector3(0.09, 0.95, 0.5), Vector3(side, 0.45, 0.05), DARK)
	lp.rock(0.4, Vector3(0.3, 0.52, 0), SNOW, 2, Vector3(1.4, 0.25, 0.5))


static func table(lp: LowPoly, cloth: Color) -> void:
	lp.box(Vector3(1.8, 0.09, 0.85), Vector3(0, 0.78, 0), WOOD)
	for side: float in [-0.75, 0.75]:
		lp.box(Vector3(1.8, 0.07, 0.3), Vector3(0, 0.45, side), WOOD.darkened(0.1))
		lp.box(Vector3(0.1, 0.8, 1.5), Vector3(side * 0.85, 0.4, 0), DARK)
	lp.cyl(0.035, 0.035, 2.6, Vector3(0, 1.3, 0), Color("d5dbe2"), 5)
	lp.cyl(0.0, 1.55, 0.55, Vector3(0, 2.6, 0), cloth, 8)
	lp.cyl(0.0, 0.8, 0.3, Vector3(0, 2.78, 0), SNOW, 8)
	for i in 3:
		lp.cyl(0.06, 0.05, 0.13, Vector3(-0.5 + i * 0.45, 0.89, 0.1 - i * 0.1), Color("d8463a").lerp(Color("f4e2c0"), i * 0.5), 6)


static func fence(lp: LowPoly, length: float) -> void:
	var posts := int(length / 1.6) + 1
	for i in posts:
		var x := -length / 2 + i * length / (posts - 1)
		lp.box(Vector3(0.12, 1.1, 0.12), Vector3(x, 0.5, 0), WOOD.darkened(0.15), Vector3(0, 0, (LowPoly.rand(i, length) - 0.5) * 0.12))
		lp.rock(0.12, Vector3(x, 1.08, 0), SNOW, i, Vector3(1, 0.6, 1))
	for y: float in [0.45, 0.8]:
		lp.box(Vector3(length, 0.09, 0.05), Vector3(0, y, 0), WOOD)


static func signpost(lp: LowPoly) -> void:
	lp.cyl(0.06, 0.08, 2.5, Vector3(0, 1.25, 0), WOOD.darkened(0.2), 6)
	var colors := [Color("2f9e5a"), Color("2d7fd1"), Color("d23c36"), Color("20242c")]
	for i in 4:
		lp.box(Vector3(0.95, 0.22, 0.05), Vector3(0.3 if i % 2 == 0 else -0.3, 2.3 - i * 0.3, 0.06), colors[i], Vector3(0, 0.15 * (i - 1.5), 0))
	lp.rock(0.16, Vector3(0, 2.52, 0), SNOW, 1, Vector3(1, 0.6, 1))


static func snowman(lp: LowPoly) -> void:
	lp.rock(0.62, Vector3(0, 0.45, 0), SNOW, 1.0)
	lp.rock(0.45, Vector3(0, 1.15, 0), SNOW, 2.0)
	lp.rock(0.32, Vector3(0, 1.7, 0), SNOW, 3.0)
	lp.cyl(0.0, 0.05, 0.3, Vector3(0, 1.7, -0.42), Color("ef7d22"), 5, Vector3(-PI / 2, 0, 0))
	for side: float in [-0.1, 0.1]:
		lp.ball(0.035, Vector3(side, 1.8, -0.28), Color("16181d"))
		lp.cyl(0.02, 0.03, 0.75, Vector3(side * 6.0, 1.3, 0), WOOD.darkened(0.3), 4, Vector3(0, 0, -side * 9.0))
	lp.cyl(0.3, 0.3, 0.04, Vector3(0, 1.97, 0), Color("20242c"), 8)
	lp.cyl(0.18, 0.19, 0.32, Vector3(0, 2.13, 0), Color("20242c"), 8)
	lp.cyl(0.27, 0.3, 0.12, Vector3(0, 1.45, 0), Color("c7352f"), 8)


static func ski_rack(lp: LowPoly) -> void:
	lp.box(Vector3(2.6, 0.08, 0.1), Vector3(0, 1.0, 0), WOOD)
	lp.box(Vector3(2.6, 0.08, 0.4), Vector3(0, 0.2, 0), WOOD.darkened(0.1))
	for side: float in [-1.25, 1.25]:
		lp.box(Vector3(0.1, 1.1, 0.4), Vector3(side, 0.55, 0), DARK)
	var colors := [Color("e2483d"), Color("3f8fd2"), Color("f0b62e"), Color("58a65c"), Color("a45bb8")]
	for i in 9:
		lp.box(Vector3(0.09, 1.75, 0.03), Vector3(-1.05 + i * 0.26, 0.95, 0.1), colors[i % 5], Vector3(-0.12, 0, (LowPoly.rand(i) - 0.5) * 0.08))


static func stall(lp: LowPoly, cloth: Color) -> void:
	lp.box(Vector3(3.0, 1.0, 0.9), Vector3(0, 0.5, 0.5), WOOD)
	lp.box(Vector3(3.2, 0.1, 1.1), Vector3(0, 1.05, 0.5), WOOD.lightened(0.15))
	lp.box(Vector3(3.0, 2.4, 0.1), Vector3(0, 1.2, -0.9), WOOD.darkened(0.2))
	for side: float in [-1.45, 1.45]:
		lp.box(Vector3(0.12, 2.6, 0.12), Vector3(side, 1.3, 0.9), DARK)
	for i in 6:
		lp.box(Vector3(0.56, 0.07, 2.4), Vector3(-1.4 + i * 0.56, 2.65, 0.15), cloth if i % 2 == 0 else SNOW, Vector3(0.18, 0, 0))
	for i in 5:
		lp.rock(0.14, Vector3(-1.1 + i * 0.5, 1.2, 0.5), Color("d8743a").lerp(Color("c7352f"), LowPoly.rand(i)), i, Vector3.ONE, Color("e9b05a"))
	lp.cyl(0.25, 0.22, 0.35, Vector3(1.2, 1.28, 0.4), Color("9aa2ad"), 8)


static func log_pile(lp: LowPoly) -> void:
	for row in 3:
		for i in 4 - row:
			var p := Vector3((i - (3 - row) / 2.0) * 0.36, 0.18 + row * 0.31, 0)
			lp.cyl(0.18, 0.18, 1.5, p, WOOD.darkened(0.1), 7, Vector3(PI / 2, 0, 0))
			lp.cyl(0.13, 0.13, 1.54, p, Color("d9ab74"), 7, Vector3(PI / 2, 0, 0))
	lp.rock(0.5, Vector3(0, 1.0, 0), SNOW, 4, Vector3(0.7, 0.3, 1.4))


## Touffe d'herbes gelées qui dépasse de la neige.
static func grass(lp: LowPoly, variant: float) -> void:
	for i in 7:
		var a := TAU * LowPoly.rand(i, variant)
		var base := Vector3(sin(a), 0, cos(a)) * 0.16
		var tip := base * (2.0 + 2.0 * LowPoly.rand(variant, i)) + Vector3.UP * (0.35 + 0.4 * LowPoly.rand(i, 2, variant))
		var side := Vector3(cos(a), 0, -sin(a)) * 0.045
		var color := Color("a8965a").lerp(Color("6f8f5a"), LowPoly.rand(i, variant, 4))
		lp.triangle(base - side, tip, base + side, color)
		lp.triangle(base + side, tip, base - side, color)


static func cannon(lp: LowPoly) -> void:
	lp.cyl(0.1, 0.5, 0.9, Vector3(0, 0.45, 0), Color("394150"), 5)
	lp.cyl(0.5, 0.42, 1.2, Vector3(0, 1.35, 0), Color("e8b52e"), 9, Vector3(PI / 2 - 0.4, 0, 0))
	lp.cyl(0.4, 0.4, 0.1, Vector3(0, 1.62, 0.6), Color("20242c"), 9, Vector3(PI / 2 - 0.4, 0, 0))


static func lamp_post(lp: LowPoly, glow: LowPoly, on: bool) -> void:
	lp.cyl(0.06, 0.1, 3.0, Vector3(0, 1.5, 0), Color("2a2f3a"), 6)
	lp.box(Vector3(0.7, 0.07, 0.07), Vector3(0.3, 2.95, 0), Color("2a2f3a"))
	lp.cyl(0.05, 0.22, 0.2, Vector3(0.6, 2.85, 0), Color("2a2f3a"), 6)
	lp.rock(0.2, Vector3(0.6, 3.0, 0), SNOW, 2, Vector3(1, 0.5, 1))
	glow.ball(0.13, Vector3(0.6, 2.68, 0), Color("ffc25c") if on else Color("8f97a5"))


static func campfire(lp: LowPoly, glow: LowPoly) -> void:
	for i in 8:
		var a := TAU * i / 8.0
		lp.rock(0.2, Vector3(sin(a) * 0.6, 0.08, cos(a) * 0.6), STONE, i)
	for i in 4:
		lp.cyl(0.07, 0.09, 1.0, Vector3(0, 0.22, 0), DARK, 5, Vector3(1.15, i * PI / 4, 0))
	for i in 5:
		var a := TAU * i / 5.0
		glow.cyl(0.0, 0.17, 0.5 + 0.4 * LowPoly.rand(i, 6), Vector3(sin(a) * 0.17, 0.45, cos(a) * 0.17), Color("ff8a1f") if i % 2 == 0 else Color("ffd34a"), 5)


static func tent(lp: LowPoly, cloth: Color) -> void:
	lp.roof(2.4, 1.6, 2.8, Vector3(0, 0.8, 0), cloth)
	lp.roof(1.0, 1.15, 0.06, Vector3(0, 0.58, 1.4), Color("20242c"))
	lp.rock(0.7, Vector3(0, 1.5, -0.2), SNOW, 6, Vector3(0.45, 0.3, 1.6))


static func gift(lp: LowPoly, size: float, color: Color, ribbon: Color) -> void:
	lp.box(Vector3.ONE * size, Vector3(0, size / 2, 0), color)
	lp.box(Vector3(size * 1.03, size * 1.03, size * 0.16), Vector3(0, size / 2, 0), ribbon)
	lp.box(Vector3(size * 0.16, size * 1.03, size * 1.03), Vector3(0, size / 2, 0), ribbon)
	for side: float in [-1.0, 1.0]:
		lp.box(Vector3(size * 0.32, size * 0.16, size * 0.1), Vector3(side * size * 0.17, size * 1.1, 0), ribbon, Vector3(0, 0, side * 0.5))


## Un renne debout, tourné vers -Z.
static func reindeer(lp: LowPoly, glow: LowPoly) -> void:
	var coat := Color("8a5a38")
	var dark := Color("5e3a22")
	lp.box(Vector3(0.52, 0.55, 1.15), Vector3(0, 0.95, 0.05), coat)
	lp.box(Vector3(0.4, 0.3, 0.5), Vector3(0, 0.78, -0.3), Color("cdb08a"))
	lp.box(Vector3(0.3, 0.62, 0.32), Vector3(0, 1.36, -0.55), coat, Vector3(-0.45, 0, 0))
	lp.box(Vector3(0.3, 0.3, 0.5), Vector3(0, 1.68, -0.8), coat)
	lp.box(Vector3(0.2, 0.18, 0.2), Vector3(0, 1.62, -1.08), Color("cdb08a"))
	glow.ball(0.075, Vector3(0, 1.67, -1.2), Color("ff5a48"))
	lp.box(Vector3(0.16, 0.2, 0.1), Vector3(0, 1.1, 0.66), Color("f2e8d5"))
	for side: float in [-1.0, 1.0]:
		lp.ball(0.035, Vector3(side * 0.15, 1.74, -0.95), Color("14100c"))
		lp.box(Vector3(0.18, 0.08, 0.06), Vector3(side * 0.22, 1.8, -0.66), coat, Vector3(0, 0, side * 0.4))
		var root := Vector3(side * 0.09, 1.82, -0.68)
		var fork := root + Vector3(side * 0.22, 0.34, 0.08)
		lp.rod(root, fork, 0.045, Color("d8c59a"))
		lp.rod(fork, fork + Vector3(side * 0.06, 0.3, -0.12), 0.035, Color("d8c59a"))
		lp.rod(fork, fork + Vector3(side * 0.2, 0.16, 0.1), 0.035, Color("d8c59a"))
		for z: float in [-0.36, 0.46]:
			lp.box(Vector3(0.14, 0.7, 0.16), Vector3(side * 0.17, 0.4, z), dark)
			lp.box(Vector3(0.16, 0.1, 0.19), Vector3(side * 0.17, 0.05, z), Color("20140c"))


static func barrel(lp: LowPoly) -> void:
	lp.cyl(0.32, 0.26, 0.45, Vector3(0, 0.23, 0), WOOD, 9)
	lp.cyl(0.26, 0.32, 0.45, Vector3(0, 0.67, 0), WOOD, 9)
	for y: float in [0.16, 0.45, 0.74]:
		lp.cyl(0.33, 0.33, 0.05, Vector3(0, y, 0), Color("4a4f59"), 9)


# --- Décor mural intérieur ------------------------------------------------------

## Le mur est en z = 0 et la pièce vers +Z.
static func wall_decor(lp: LowPoly, glow: LowPoly, kind: int, v: float) -> void:
	match kind:
		0: # Tableau de montagne
			lp.box(Vector3(1.1, 0.8, 0.06), Vector3(0, 1.75, 0.04), Color("b8892f").darkened(0.25))
			lp.box(Vector3(0.94, 0.64, 0.04), Vector3(0, 1.75, 0.07), Color("35507a"))
			for i in 3:
				lp.roof(0.42, 0.3 + 0.2 * LowPoly.rand(i, v), 0.03, Vector3(-0.26 + i * 0.26, 1.6, 0.1), Color("8fa5c4").lightened(0.2 * i))
		1: # Étagère de livres et bocaux
			for row in 2:
				var y := 1.15 + row * 0.6
				lp.box(Vector3(1.5, 0.06, 0.3), Vector3(0, y, 0.16), DARK.lightened(0.1))
				var x := -0.68
				while x < 0.62:
					var w := 0.06 + 0.07 * LowPoly.rand(x, row, v)
					lp.box(Vector3(w, 0.28 + 0.16 * LowPoly.rand(row, x, v), 0.2), Vector3(x, y + 0.2, 0.16), Color.from_hsv(LowPoly.rand(x, v, row), 0.5, 0.5))
					x += w + 0.015
		2: # Guirlande lumineuse
			var bulbs := [Color("ff5a4a"), Color("ffd34a"), Color("5fd68a"), Color("5fb8ff")]
			for i in 9:
				var x := (i - 4) * 0.28
				var y := 2.35 - cos(x * 1.2) * 0.3 + 0.12
				lp.box(Vector3(0.3, 0.025, 0.025), Vector3(x, y, 0.05), Color("1f3a2a"), Vector3(0, 0, sin(x * 1.2) * 0.35))
				glow.ball(0.045, Vector3(x, y - 0.06, 0.06), bulbs[i % 4])
		3: # Tonneaux et caisse
			var base := lp.xf
			lp.xf = base * Transform3D(Basis.IDENTITY, Vector3(-0.45, 0, 0.32))
			barrel(lp)
			lp.xf = base
			lp.box(Vector3(0.62, 0.55, 0.45), Vector3(0.45, 0.28, 0.25), WOOD, Vector3(0, 0.15, 0))
			for y: float in [0.1, 0.45]:
				lp.box(Vector3(0.66, 0.07, 0.49), Vector3(0.45, y, 0.25), DARK, Vector3(0, 0.15, 0))
		4: # Couronne de sapin
			for i in 12:
				var a := TAU * i / 12.0
				lp.rock(0.13, Vector3(sin(a) * 0.34, 1.8 + cos(a) * 0.34, 0.08), Color("2f6b45"), i + v, Vector3.ONE, Color("3f8455"))
			lp.box(Vector3(0.3, 0.12, 0.06), Vector3(0, 1.44, 0.16), Color("c7352f"))
		5: # Bougeoir
			lp.box(Vector3(0.16, 0.3, 0.05), Vector3(0, 1.6, 0.03), Color("6b5a34"))
			lp.cyl(0.1, 0.05, 0.06, Vector3(0, 1.62, 0.15), Color("b8892f"), 7)
			lp.cyl(0.035, 0.035, 0.18, Vector3(0, 1.74, 0.15), Color("efe6d0"), 6)
			glow.cyl(0.0, 0.03, 0.1, Vector3(0, 1.88, 0.15), Color("ffc23a"), 5)
		6: # Horloge comtoise
			lp.box(Vector3(0.55, 2.1, 0.3), Vector3(0, 1.05, 0.16), DARK.lightened(0.12))
			lp.cyl(0.21, 0.21, 0.05, Vector3(0, 1.72, 0.32), Color("e9dfc6"), 10, Vector3(PI / 2, 0, 0))
			lp.box(Vector3(0.025, 0.16, 0.02), Vector3(0.02, 1.78, 0.36), Color("16181d"), Vector3(0, 0, -0.4))
			lp.box(Vector3(0.025, 0.12, 0.02), Vector3(-0.04, 1.71, 0.36), Color("16181d"), Vector3(0, 0, 1.2))
			lp.cyl(0.09, 0.09, 0.03, Vector3(0, 0.85, 0.32), Color("d8a93a"), 8, Vector3(PI / 2, 0, 0))
		7: # Cadeaux abîmés
			var base := lp.xf
			for i in 3:
				lp.xf = base * Transform3D(Basis(Vector3.UP, i * 0.7 + v), Vector3(-0.5 + i * 0.45, 0, 0.28))
				gift(lp, 0.26 + 0.14 * LowPoly.rand(i, v), Color.from_hsv(LowPoly.rand(v, i), 0.55, 0.5), Color("d8c078"))
			lp.xf = base
		8: # Bois de chauffe
			for row in 3:
				for i in 5 - row:
					lp.cyl(0.09, 0.09, 0.36, Vector3((i - (4 - row) / 2.0) * 0.19, 0.1 + row * 0.17, 0.2), WOOD.lightened(0.15 * LowPoly.rand(i, row, v)), 6, Vector3(PI / 2, 0, 0))
		9: # Manteaux et bonnets
			lp.box(Vector3(1.3, 0.12, 0.05), Vector3(0, 1.9, 0.03), DARK)
			for i in 3:
				var tint := Color.from_hsv(LowPoly.rand(i, v), 0.45, 0.42)
				lp.cyl(0.1, 0.24, 0.85, Vector3(-0.42 + i * 0.42, 1.42, 0.14), tint, 6)
				lp.cyl(0.03, 0.12, 0.18, Vector3(-0.42 + i * 0.42, 1.96, 0.13), tint.lightened(0.25), 6)
		10: # Sapin de Noël
			lp.cyl(0.06, 0.06, 0.4, Vector3(0, 0.2, 0.36), DARK, 5)
			for i in 4:
				lp.cyl(0.0, 0.42 - i * 0.09, 0.55, Vector3(0, 0.55 + i * 0.33, 0.36), Color("2b6140").lightened(i * 0.05), 8)
				glow.ball(0.045, Vector3(0.26 - i * 0.12, 0.45 + i * 0.32, 0.62 - i * 0.05), [Color("ff5a4a"), Color("ffd34a"), Color("5fb8ff"), Color("ff5a4a")][i])
			glow.ball(0.08, Vector3(0, 1.88, 0.36), Color("ffe27a"))
		11: # Fenêtre condamnée, clair de lune
			glow.box(Vector3(1.0, 1.0, 0.03), Vector3(0, 1.7, 0.02), Color("4d78b8"))
			for side: float in [-0.55, 0.55]:
				lp.box(Vector3(0.12, 1.2, 0.1), Vector3(side, 1.7, 0.04), DARK)
				lp.box(Vector3(1.2, 0.12, 0.1), Vector3(0, 1.7 + side, 0.04), DARK)
			for i in 3:
				lp.box(Vector3(1.4, 0.17, 0.05), Vector3(0, 1.38 + i * 0.32, 0.1), WOOD, Vector3(0, 0, (LowPoly.rand(i, v) - 0.5) * 0.5))
