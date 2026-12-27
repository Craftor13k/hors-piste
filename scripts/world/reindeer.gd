class_name Reindeer
extends Node3D
## Un renne du propriétaire du projet (assets/renne.glb), avec son harnais. Son unique
## animation enchaîne le galop, le trot et l'arrêt : on n'en rejoue que le morceau voulu.
## Il regarde vers -Z, les sabots à l'origine.

enum Gait { STAND, TROT, GALLOP }

const MODEL := "res://assets/renne.glb"
const CLIP := "renne"
const SIZE := 1.5
const FRAME := 1.0 / 24.0
## Pour chaque allure : la première et la dernière image de sa boucle.
const LOOPS := {Gait.TROT: Vector2(145, 163), Gait.GALLOP: Vector2(1, 25)}
const STILL := 191.0 ## L'image où il est arrêté.

static var _scene: PackedScene
static var _harness: Mesh

var gait := Gait.GALLOP
var pace := 1.0
var _at := randf()
var _moves: AnimationPlayer
var _turn := randi() % 4


static func create(harnessed := true) -> Reindeer:
	var one := Reindeer.new()
	if _scene == null:
		_scene = load(MODEL)
	var model := _scene.instantiate() as Node3D
	model.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * SIZE), Vector3.ZERO)
	one.add_child(model)
	one._moves = model.find_child("AnimationPlayer", true, false)
	one._moves.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.extra_cull_margin = 0.6
		if part.name == &"Peau":
			part.material_override = LowPoly.cloth("res://assets/renne.jpg")
			continue
		part.visible = harnessed
		if _harness == null:
			_harness = LowPoly.repaint(part.mesh)
		part.mesh = _harness
		part.set_surface_override_material(0, LowPoly.material())
	return one


func _ready() -> void:
	_pose()


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	_at = fposmod(_at + dt * pace * (1.3 if gait == Gait.GALLOP else 1.0), 1.0)
	var eyes := get_viewport().get_camera_3d()
	if eyes and eyes.global_position.distance_squared_to(global_position) > 2500.0 and (Engine.get_process_frames() + _turn) % 4 != 0:
		return
	_pose()


func _pose() -> void:
	var frame := STILL
	if LOOPS.has(gait):
		frame = lerpf(LOOPS[gait].x, LOOPS[gait].y, _at)
	if _moves.current_animation != CLIP:
		_moves.play(CLIP)
	_moves.seek(frame * FRAME, true)
