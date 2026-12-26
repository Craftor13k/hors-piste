class_name Orb
extends Node3D
## L'orbe de capture : trois pétales de métal miroir, enroulés en spirale et cerclés
## d'or, qui s'ouvrent pour laisser sortir une créature ou l'enfermer. La gemme du
## dessus luit quand l'orbe est habitée. Dessin et nom sont des créations du projet.

const RADIUS := 0.1
const PETALS := 3
const TWIST := 1.15 ## Radians dont un pétale tourne d'un pôle à l'autre.
const HURL := 13.0 ## Mètres par seconde.

static var _petal: ArrayMesh
static var _trim: ArrayMesh
static var _inside: ArrayMesh

var full := true
var _hinges: Array[Node3D] = []


static func create(inhabited: bool) -> Orb:
	var orb := Orb.new()
	orb.full = inhabited
	_model()
	for i in PETALS:
		var hinge := Node3D.new()
		hinge.position.y = -RADIUS
		hinge.rotation.y = TAU * i / PETALS
		orb.add_child(hinge)
		var leaf := Node3D.new()
		hinge.add_child(leaf)
		orb._hinges.append(leaf)
		for spec: Array in [[_petal, "orb"], [_trim, "gold"]]:
			orb._part(leaf, spec[0], spec[1])
	orb._part(orb, _inside, "dark").scale = Vector3.ONE * 0.9
	# Le chaton d'or et sa gemme.
	var ring := TorusMesh.new()
	ring.inner_radius = 0.016
	ring.outer_radius = 0.03
	ring.rings = 24
	ring.ring_segments = 10
	orb._part(orb, ring, "gold").position.y = RADIUS * 0.985
	var gem := SphereMesh.new()
	gem.radius = 0.019
	gem.height = 0.03
	gem.radial_segments = 16
	gem.rings = 8
	orb._part(orb, gem, "gem" if inhabited else "glass").position.y = RADIUS * 1.03
	return orb


func _part(parent: Node3D, mesh: Mesh, look: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = Rifle.skin(look)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


## Un point de la sphère, vu de sa charnière : u le long de l'équateur, v du pôle
## du bas (0) à celui du haut (1).
static func _at(u: float, v: float, radius := RADIUS) -> Vector3:
	var turn := u * TAU / PETALS + (v - 0.5) * TWIST
	var up := v * PI
	return Vector3(sin(turn) * sin(up), -cos(up), cos(turn) * sin(up)) * radius + Vector3.UP * RADIUS


static func _model() -> void:
	if _petal:
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wide := 12
	var tall := 20
	for j in tall + 1:
		for i in wide + 1:
			var at := _at(float(i) / wide - 0.5, float(j) / tall)
			tool.set_color(Color.WHITE)
			tool.set_normal((at - Vector3.UP * RADIUS).normalized())
			tool.add_vertex(at)
	for j in tall:
		for i in wide:
			var a := j * (wide + 1) + i
			for k: int in [a, a + wide + 1, a + 1, a + 1, a + wide + 1, a + wide + 2]:
				tool.add_index(k)
	_petal = tool.commit()
	# Un jonc d'or le long du bord : lisse, il suit la spirale.
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around := 8
	for j in 27:
		var v := lerpf(0.03, 0.97, j / 26.0)
		var here := _at(-0.5, v)
		var out := (here - Vector3.UP * RADIUS).normalized()
		var side := out.cross((_at(-0.5, v + 0.01) - here).normalized())
		for i in around + 1:
			var normal := out * cos(TAU * i / around) + side * sin(TAU * i / around)
			tool.set_color(Color.WHITE)
			tool.set_normal(normal)
			tool.add_vertex(here + normal * 0.0042)
	for j in 26:
		for i in around:
			var a := j * (around + 1) + i
			for k: int in [a, a + 1, a + around + 1, a + 1, a + around + 2, a + around + 1]:
				tool.add_index(k)
	_trim = tool.commit()
	var core := SphereMesh.new()
	core.radius = RADIUS
	core.height = RADIUS * 2.0
	core.radial_segments = 24
	core.rings = 12
	_inside = ArrayMesh.new()
	_inside.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, core.get_mesh_arrays())


func _ready() -> void:
	Rifle.adapt.call_deferred(self)


## Les pétales s'écartent, puis se referment.
func open() -> void:
	for leaf in _hinges:
		var tween := create_tween()
		tween.tween_property(leaf, "rotation:x", 0.95, 0.14).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tween.tween_interval(0.35)
		tween.tween_property(leaf, "rotation:x", 0.0, 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
