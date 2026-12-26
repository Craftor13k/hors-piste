class_name Ball
extends Node3D
## La Ball : un modèle du propriétaire du projet, préparé par tools/modeles.py. Lancée,
## elle joue son animation : le couvercle bascule sur sa charnière dans un éclair,
## puis se referme.

const MODEL := "res://assets/ball.glb"
const RADIUS := 0.1
const HURL := 13.0 ## Mètres par seconde.
const START := 0.4 ## Le début de l'animation est immobile.
const FLASH := 0.27 ## L'éclair part quand le couvercle se décolle.

static var _model: PackedScene ## Gardé : ses matières sont déjà posées.

var opening := false
var _player: AnimationPlayer
var _lid: Node3D


static func create() -> Ball:
	var ball := Ball.new()
	var shape: Node3D = _scene().instantiate()
	shape.position.y = RADIUS
	shape.rotation.y = PI # Le bouton devant, vers -Z.
	ball.add_child(shape)
	ball._player = shape.find_children("*", "AnimationPlayer", true, false)[0]
	ball._lid = shape.find_child("Couvercle", true, false)
	for part: MeshInstance3D in shape.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ball


static func _scene() -> PackedScene:
	if _model == null:
		_model = load(MODEL)
		var shape := _model.instantiate()
		for part: MeshInstance3D in shape.find_children("*", "MeshInstance3D", true, false):
			for i in part.mesh.get_surface_count():
				part.mesh.surface_set_material(i, Rifle.skin(part.mesh.surface_get_material(i).resource_name.get_slice("_", 0)))
		shape.free()
	return _model


func _ready() -> void:
	Rifle.adapt.call_deferred(self)


func open() -> void:
	if opening:
		return
	opening = true
	_player.play("ouverture")
	_player.seek(START, true)
	_player.animation_finished.connect(func(_name: StringName) -> void: opening = false, CONNECT_ONE_SHOT)
	var globe := MeshInstance3D.new()
	var round := SphereMesh.new()
	round.radius = RADIUS
	round.height = RADIUS * 2.0
	var skin := StandardMaterial3D.new()
	skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	skin.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	skin.albedo_color = Color(0.55, 0.95, 1.0, 0.0)
	round.material = skin
	globe.mesh = round
	globe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	globe.position.y = RADIUS
	add_child(globe)
	var tween := create_tween()
	tween.tween_interval(FLASH - 0.05)
	tween.tween_property(skin, "albedo_color:a", 0.9, 0.05)
	tween.tween_property(globe, "scale", Vector3.ONE * 3.2, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(skin, "albedo_color:a", 0.0, 0.3)
	tween.tween_callback(globe.queue_free)
