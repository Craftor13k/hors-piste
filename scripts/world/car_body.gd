class_name CarBody
extends Node3D
## Une des voitures du propriétaire du projet (assets/*.glb) : ses roues roulent, celles
## de devant pivotent avec le volant. Vehicle la fait avancer ; le garage du chalet s'en
## sert aussi.

const OLD := "Ancienne Porsche"
const WRECK := "Vieille Porsche" ## Celle que l'on répare dans le garage du chalet.
const POLICE := "Voiture de police"
const FILES := {WRECK: "porsche_vieille", POLICE: "voiture_police", OLD: "porsche_ancienne", "Ferrari 458 Italia": "ferrari_458", "Ferrari F40": "ferrari_f40", "Lamborghini Huracan": "huracan", "Porsche 911": "porsche_911"}
const PAINTS := {WRECK: Color("a03a26"), POLICE: Color("1c2947"), OLD: Color("d8231c"), "Ferrari 458 Italia": Color("d8342c"), "Ferrari F40": Color("c8202a"), "Lamborghini Huracan": Color("f2c414"), "Porsche 911": Color("26406e")}
const PAINTWORK: Array[String] = ["Carrosserie", "Vielle Porsche"] ## Ce qui porte l'image, le reste est uni.
## Ce qui s'ouvre : l'axe de sa charnière, et son angle grand ouvert.
const HINGES := {"Capot_avant": [Vector3.RIGHT, 0.98], "Capot_moteur": [Vector3.RIGHT, -1.1], "Trappe_essence": [Vector3.BACK, -1.4],
	"Porte_AV_G": [Vector3.UP, -1.01], "Porte_AV_D": [Vector3.UP, 1.01], "Porte_AR_G": [Vector3.UP, -0.96], "Porte_AR_D": [Vector3.UP, 0.96]}
## L'angle de ses portières de devant, en radians, quand on y monte.
const DOORS := {WRECK: 1.17, POLICE: 1.33, OLD: 1.17, "Ferrari 458 Italia": 1.32, "Ferrari F40": 1.32, "Lamborghini Huracan": 1.32, "Porsche 911": 1.32}
const LOCK := 0.5 ## Angle des roues avant, volant à fond, en radians…
const WHEEL := 1.9 ## … et du volant.
const GRIP := 0.6 ## Au-delà, les mains glissent sur le volant.
const GLASS := Color(0.41, 0.52, 0.6, 0.2)

static var _shapes: Dictionary[String, Mesh] = {}
static var _glass: StandardMaterial3D
static var _lens: StandardMaterial3D ## Un phare allumé.

var sirens: Array[MeshInstance3D] = [] ## Le bleu, puis le rouge.
var _named: Dictionary[String, MeshInstance3D] = {}
var steer := 0.0 ## De -1, à gauche, à 1, à droite.
var _wheels: Array[Array] = [] ## [nœud, rayon, vrai si elle pivote]
var _roll := 0.0
var _hoop: Node3D
var _rest: Basis
var _size := Vector3.ONE
var _inside: Array[MeshInstance3D] = [] ## Le toit et les portières, vus du siège.
var kind := ""
var _loose: Node3D
var _loose_at: Vector3


static func create(what: String) -> CarBody:
	var car := CarBody.new()
	car.kind = what
	var file: String = FILES[what]
	var model := (load("res://assets/%s.glb" % file) as PackedScene).instantiate() as Node3D
	car.add_child(model)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var name := str(part.name)
		part.visibility_range_end = 90.0 if Game.low_quality else 200.0
		car._named[name] = part
		if name == "Vitres" or name.ends_with("_vitre"):
			part.material_override = glass()
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		var from := part.mesh
		part.mesh = _plain(file + name, from)
		part.set_surface_override_material(0, LowPoly.material())
		for i in from.get_surface_count():
			var stuff := from.surface_get_material(i).resource_name
			if stuff.begins_with("Rampe_LED"): # Les gyrophares, que l'on allume et éteint.
				var lamp := MeshInstance3D.new()
				lamp.mesh = _paintwork(file + stuff, from, i)
				lamp.material_override = _led(stuff.ends_with("Bleue"))
				lamp.scale = Vector3.ONE * 1.004
				part.add_child(lamp)
				car.sirens.append(lamp)
			if PAINTWORK.any(func(word: String) -> bool: return stuff.begins_with(word)):
				var shell := MeshInstance3D.new()
				shell.mesh = _paintwork(file + name, from, i)
				shell.material_override = LowPoly.cloth("res://assets/%s.jpg" % file)
				shell.visibility_range_end = part.visibility_range_end
				part.add_child(shell)
				if name == "Corps" or name.begins_with("Porte_A"):
					var within := MeshInstance3D.new()
					within.mesh = _lining(file + name, from, i, name == "Corps")
					within.material_override = LowPoly.material()
					within.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					within.visible = false
					part.add_child(within)
					car._inside.append(within)
		if name == "Volant":
			car._hoop = part
			car._rest = part.basis
			car._size = part.mesh.get_aabb().size
		elif name.begins_with("Roue"):
			car._wheels.append([part, part.position.y, name.begins_with("Roue_AV")])
	return car


static func _plain(key: String, from: Mesh) -> Mesh:
	if not _shapes.has(key):
		_shapes[key] = LowPoly.repaint(from, "Vielle Porsche" if key.begins_with(FILES[WRECK]) else "Carrosserie")
	return _shapes[key]


static func _paintwork(file: String, from: Mesh, surface: int) -> Mesh:
	var key := file + "peinture"
	if not _shapes.has(key):
		var one := ArrayMesh.new()
		one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, from.surface_get_arrays(surface))
		_shapes[key] = one
	return _shapes[key]


## La carrosserie retournée, en tissu sombre : sans elle, on verrait au travers.
## body : la caisse entière, dont on ne garde que l'habitacle.
static func _lining(file: String, from: Mesh, surface: int, body: bool) -> Mesh:
	var key := file + "dedans"
	if not _shapes.has(key):
		var arrays := from.surface_get_arrays(surface)
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ways: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var turned := PackedInt32Array()
		for i in range(0, order.size(), 3):
			# Seulement l'habitacle : ni le capot, ni les ailes, ni les bas de caisse.
			var middle := (points[order[i]] + points[order[i + 1]] + points[order[i + 2]]) / 3.0
			if not body or (middle.y > 0.45 and absf(middle.z) < 2.0):
				turned.append_array([order[i], order[i + 2], order[i + 1]])
		var tints := PackedColorArray()
		tints.resize(points.size())
		tints.fill(Color("3a3f4a"))
		for i in points.size():
			points[i] -= ways[i] * 0.012
			ways[i] = -ways[i]
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = ways
		arrays[Mesh.ARRAY_COLOR] = tints
		arrays[Mesh.ARRAY_INDEX] = turned
		arrays[Mesh.ARRAY_TANGENT] = null
		arrays[Mesh.ARRAY_TEX_UV] = null
		var one := ArrayMesh.new()
		one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_shapes[key] = one
	return _shapes[key]


static func _led(blue: bool) -> StandardMaterial3D:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("4a86ff") if blue else Color("ff3b30")
	return glow


## Un morceau de la voiture, null si elle n'en a pas de ce nom.
func part(name: String) -> MeshInstance3D:
	return _named.get(name)


## Où se pose une pièce : un repère du modèle.
func pose(name: String) -> Transform3D:
	return (find_child(name, true, false) as Node3D).transform


## Ouvre un capot, une trappe ou une portière : 0 fermé, 1 grand ouvert.
func open(name: String, much: float) -> void:
	var hinge: Array = HINGES[name]
	for piece: String in [name, name + "_vitre"]:
		if _named.has(piece):
			_named[piece].basis = Basis(hinge[0], hinge[1] * much)


## Une portière de devant, à cet angle.
func swing(door: String, angle: float) -> void:
	open(door, angle / absf(HINGES[door][1]))


## Le milieu de chaque phare, dans mon repère : il est à fleur de la carrosserie.
func headlights() -> Array[Vector3]:
	var lamps := _named.get("Phares") as MeshInstance3D
	var found: Array[Vector3] = []
	if lamps == null:
		return found
	for side: float in [1.0, -1.0]:
		var box := AABB()
		for at: Vector3 in lamps.mesh.get_faces():
			var here := lamps.transform * at
			if here.x * side > 0.0:
				box = AABB(here, Vector3.ZERO) if box == AABB() else box.expand(here)
		found.append(Vector3(box.get_center().x, box.get_center().y, box.position.z + box.size.z * 0.3))
	return found


## Le verre de ses phares s'allume avec eux.
func shine(on: bool) -> void:
	if not _named.has("Phares"):
		return
	if _lens == null:
		_lens = StandardMaterial3D.new()
		_lens.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lens.albedo_color = Color("fff6df")
	_named["Phares"].material_override = _lens if on else null


## Je suis dedans, et je regarde par mes yeux.
func from_inside(on: bool) -> void:
	for within in _inside:
		within.visible = on


static func glass() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glass.albedo_color = GLASS
	return _glass


## Avance de tant de mètres, le volant tourné vers wanted.
func roll(meters: float, wanted: float, dt: float) -> void:
	steer = lerpf(steer, clampf(wanted, -1.0, 1.0), minf(1.0, 7.0 * dt))
	_roll += meters
	for wheel in _wheels:
		var turn := Basis(Vector3.UP, -steer * LOCK) if wheel[2] else Basis.IDENTITY
		wheel[0].basis = turn * Basis(Vector3.RIGHT, -fposmod(_roll / wheel[1], TAU))
	_hoop.basis = _rest * Basis(Vector3.UP, steer * WHEEL)


## Où le conducteur pose cette main sur le volant ; side : -1 la gauche, 1 la droite.
func rim(side: float) -> Vector3:
	var turned := clampf(steer * WHEEL, -GRIP, GRIP)
	return Transform3D(_rest * Basis(Vector3.UP, turned), _hoop.position) * Vector3(side * _size.x * 0.47, -0.02, 0.0)


## Une roue arrière de travers, à redresser : elle est renvoyée.
func loosen() -> Node3D:
	for wheel in _wheels:
		if not wheel[2] and wheel[0].position.x < 0.0:
			_loose = wheel[0]
	_loose_at = _loose.position
	_loose.transform = Transform3D(Basis(Vector3.BACK, 0.4), _loose_at + Vector3(-0.14, 0.0, 0.0))
	return _loose


func tighten() -> void:
	_loose.transform = Transform3D(Basis.IDENTITY, _loose_at)
