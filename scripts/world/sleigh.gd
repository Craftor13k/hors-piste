class_name Sleigh
extends Node3D
## Le grand traîneau du propriétaire du projet (assets/traineau.glb) : ses six rennes, ses
## rênes, ses lanternes, trois banquettes et, à l'arrière, une hotte pleine de cadeaux que
## l'on prend un par un. Il avance vers -Z, les patins à l'origine.

const MODEL := "res://assets/traineau.glb"
const DRIVER := Vector3(0, 1.96, -2.32) ## L'assise du cocher.
const DECK := Vector3(0, 2.2, 3.86) ## Le plancher, derrière la hotte.
const GIFTS := 32
const PLACES := "ABCDEF"
const LEATHER := Color("3a2418")

static var _scene: PackedScene
static var _shapes: Dictionary[String, Mesh] = {}

var herd: Array[Reindeer] = []
var left := GIFTS ## Cadeaux dans la hotte.
var _gifts: Array[MeshInstance3D] = []
var _model: Node3D
var _coach: Node3D


## deer : combien de rennes, de deux en deux à partir du traîneau.
static func create(deer := 6) -> Sleigh:
	var one := Sleigh.new()
	if _scene == null:
		_scene = load(MODEL)
	one._model = _scene.instantiate()
	one.add_child(one._model)
	for part: MeshInstance3D in one._model.find_children("*", "MeshInstance3D", true, false):
		var name := str(part.name)
		if name == "Hotte":
			part.material_override = LowPoly.cloth("res://assets/hotte.jpg")
			continue
		if not _shapes.has(name):
			_shapes[name] = LowPoly.repaint(part.mesh)
		part.mesh = _shapes[name]
		part.set_surface_override_material(0, LowPoly.material("glow" if name == "Lanternes" else "lit"))
		if name.begins_with("Cadeau"):
			one._gifts.append(part)
	one._harness(deer)
	return one


func _harness(deer: int) -> void:
	var reins := LowPoly.new()
	for i in deer:
		var one := Reindeer.create()
		one.position = spot("Renne_" + PLACES[i])
		add_child(one)
		herd.append(one)
	# De chaque côté, les guides passent sur l'avant du traîneau puis de dos en dos.
	for side in 2:
		var last := spot("Repos_droite" if side == 1 else "Repos_gauche")
		var x := -1.0 if side == 1 else 1.0
		reins.rod(DRIVER + Vector3(x * 0.28, 0.55, -0.62), last, 0.03, LEATHER)
		for i in range(side, deer, 2):
			var at := herd[i].position
			for out: float in [-0.33, 0.33]: # Les traits, le long de ses flancs.
				reins.rod(Vector3(at.x + out, 1.12, at.z + 1.0), Vector3(x * 0.7 if i < 2 else at.x + out, 1.26 if i < 2 else 1.12, -3.44 if i < 2 else herd[i - 2].position.z - 0.45), 0.035, LEATHER)
			var neck := at + Vector3(-x * 0.16, 1.72, -0.45)
			reins.rod(last, neck, 0.025, LEATHER)
			last = neck
	if deer > 0:
		reins.node(self)


func spot(name: String) -> Vector3:
	return (_model.find_child(name, true, false) as Node3D).position


## Une place de passager : banquette de 0 à 2, side : -1 à gauche, 1 à droite, 0 au milieu.
func seat(bench: int, side := 0) -> Vector3:
	return spot("Anchor_Bench_%02d_%s" % [bench + 1, ["Right", "Center", "Left"][1 - side]])


## Assoit le cocher ; son animation tient déjà les rênes.
func drive(who: Node3D) -> void:
	_coach = who
	add_child(who)
	who.position = DRIVER


func gait(how: Reindeer.Gait, pace := 1.0) -> void:
	for one in herd:
		one.gait = how
		one.pace = pace


## Vide la hotte jusqu'à n'y laisser que tant de cadeaux ; ceux du dessus partent d'abord.
func leave(count: int) -> void:
	left = clampi(count, 0, GIFTS)
	for i in _gifts.size():
		_gifts[i].visible = i < left


## La couleur du prochain cadeau, pour celui qu'on a en main.
func next_gift() -> Mesh:
	return _gifts[clampi(left - 1, 0, GIFTS - 1)].mesh
