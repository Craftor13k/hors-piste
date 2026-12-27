class_name JetBody
extends CarBody
## Le jetski du propriétaire du projet (assets/jetski.glb). Le kit neige
## (assets/kit_neige.glb) en fait une motoneige : deux skis à l'avant, qui suivent le
## guidon, et une chenille dont les crampons font le tour des galets.

const JET := "Jetski"
const SLED := "Motoneige"
const KIT := "Kit neige"
const SCALE := 3.1 ## Du modèle au jeu.
const FLOATS := 0.61 ## Hauteur de son milieu, coque posée au sol…
const STANDS := 1.27 ## … ou sur ses skis et sa chenille.
const TURN := 0.55 ## Angle du guidon, à fond.
const SKID := 0.42 ## … et des skis.
const CLEATS := 42
const LOOP := 1.32865482457 * SCALE ## Longueur de la chenille.
const ARC := 0.251327412 ## Le demi-tour autour d'un galet, et le brin du dessus.
const RUN := 0.413
const AXLES := [0.442, 0.029] ## Le galet arrière et le galet avant.
const SEATS := [Vector3(0, 0.30, 0.3), Vector3(0, 0.34, 0.92)] ## Au-dessus de son milieu.

var lift := FLOATS
var _skis: Array[Node3D] = []
var _bogies: Array[Array] = [] ## [galet, rayon]
var _track: MultiMesh
var _shown_at := INF


static func make(sled: bool) -> JetBody:
	var jet := JetBody.new()
	jet.lift = STANDS if sled else FLOATS
	jet._bring("jetski")
	if sled:
		jet._bring("kit_neige")
		jet._lay()
	return jet


func _bring(file: String) -> void:
	var model := (load("res://assets/%s.glb" % file) as PackedScene).instantiate() as Node3D
	model.position.y = lift
	add_child(model)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var name := str(part.name)
		var from := part.mesh
		part.visibility_range_end = 110.0 if Game.low_quality else 320.0
		part.mesh = _flat(file + name, from)
		part.set_surface_override_material(0, LowPoly.material())
		for i in from.get_surface_count():
			if from.surface_get_material(i).resource_name.begins_with("Material"):
				var shell := MeshInstance3D.new()
				shell.mesh = _paintwork(file + name, from, i)
				shell.material_override = LowPoly.cloth("res://assets/%s.jpg" % file)
				shell.visibility_range_end = part.visibility_range_end
				part.add_child(shell)
		if name == "Guidon":
			_hoop = part
			_rest = part.basis
		elif name.begins_with("Ski"):
			_skis.append(part)
		elif name.begins_with("Galet"):
			_bogies.append([part, part.mesh.get_aabb().size.y / 2.0])
		elif name == "Crampon":
			_track = MultiMesh.new()
			_track.transform_format = MultiMesh.TRANSFORM_3D
			_track.mesh = part.mesh
			_track.instance_count = CLEATS
			var belt := MultiMeshInstance3D.new()
			belt.multimesh = _track
			belt.material_override = LowPoly.material()
			belt.visibility_range_end = 60.0
			belt.custom_aabb = AABB(Vector3(-0.5, -1.4, -0.4), Vector3(1.0, 0.9, 2.2))
			model.add_child(belt)
			part.visible = false


static func _flat(key: String, from: Mesh) -> Mesh:
	if not _shapes.has(key):
		_shapes[key] = LowPoly.repaint(from, "Material")
	return _shapes[key]


## Où passe la chenille, à cette distance de son point le plus bas à l'arrière.
static func along(at: float) -> Transform3D:
	var t := fposmod(at, LOOP) / SCALE
	var round := 0.077274066
	var where := Vector2.ZERO ## Vers l'arrière, et vers le haut.
	var turn := 0.0
	if t < ARC:
		var a := t / 0.08
		where = Vector2(AXLES[0] + round * sin(a), -0.323 - round * cos(a))
		turn = PI - a
	elif t < ARC + RUN:
		where = Vector2(AXLES[0] + ARC - t, -0.243)
	elif t < 2.0 * ARC + RUN:
		var a := (t - ARC - RUN) / 0.08
		where = Vector2(AXLES[1] - round * sin(a), -0.323 + round * cos(a))
		turn = -a
	else:
		where = Vector2(AXLES[1] + t - 2.0 * ARC - RUN, -0.403)
		turn = PI
	return Transform3D(Basis(Vector3.RIGHT, turn), Vector3(0, where.y, where.x) * SCALE)


func _lay() -> void:
	if _track == null or _roll == _shown_at:
		return
	_shown_at = _roll
	for i in CLEATS:
		_track.set_instance_transform(i, along(_roll + LOOP * i / CLEATS))


func roll(meters: float, wanted: float, dt: float) -> void:
	steer = lerpf(steer, clampf(wanted, -1.0, 1.0), minf(1.0, 7.0 * dt))
	_roll += meters
	_hoop.basis = _rest * Basis(Vector3.UP, -steer * TURN)
	for ski in _skis:
		ski.basis = Basis(Vector3.UP, -steer * SKID)
	for bogie in _bogies:
		bogie[0].basis = Basis(Vector3.RIGHT, -fposmod(_roll / bogie[1], TAU))
	_lay()


func rim(side: float) -> Vector3:
	return _hoop.transform * Vector3(0.02, 0.17, -side * 0.42) + Vector3.UP * lift


func from_inside(_on: bool) -> void:
	pass


## L'assise de chacun, dans mon repère.
func seat(i: int) -> Vector3:
	return SEATS[i] + Vector3.UP * lift


func lamps() -> Array[Vector3]:
	return [Vector3(0, lift + 0.1, -1.36)]


## Le même en une seule forme, pour en semer plusieurs ou le laisser filer tout seul.
static func solid(sled: bool) -> ArrayMesh:
	var jet := make(sled)
	var plain := SurfaceTool.new()
	var dressed := SurfaceTool.new()
	for tool: SurfaceTool in [plain, dressed]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cloth: Material
	for part: MeshInstance3D in jet.find_children("*", "MeshInstance3D", true, false):
		var at := part.transform
		var up := part.get_parent()
		while up != jet:
			at = (up as Node3D).transform * at
			up = up.get_parent()
		if part.material_override:
			cloth = part.material_override
			dressed.append_from(part.mesh, 0, at)
		elif part.name == &"Crampon":
			for i in CLEATS:
				plain.append_from(part.mesh, 0, at.translated(-part.position) * along(LOOP * i / CLEATS))
		elif part.mesh.get_surface_count() > 0:
			plain.append_from(part.mesh, 0, at)
	var whole := plain.commit()
	dressed.commit(whole)
	whole.surface_set_material(0, LowPoly.material())
	whole.surface_set_material(1, cloth)
	jet.free()
	return whole


## Le kit tout seul, en petit : l'objet tenu ou posé par terre.
static func kit() -> Node3D:
	var hold := Node3D.new()
	var jet := JetBody.new()
	jet._bring("kit_neige")
	jet._shown_at = INF
	jet._lay()
	jet.scale = Vector3.ONE * 0.2
	jet.position.y = 0.05
	hold.add_child(jet)
	return hold
