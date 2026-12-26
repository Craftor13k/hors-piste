class_name Pets
extends Node3D
## Les créatures sorties de leur orbe. L'hôte dit quand elles sortent et quand elles
## sont capturées ; leurs pas, chacun les calcule : elles suivent leur ami.

const MOST := 12
const GRASP := 0.85 ## Une orbe vide qui passe à cette distance capture.

var level: Level
var list: Dictionary[int, Tisonnet] = {}
var _last := 0


## Hôte : le numéro de la prochaine.
func next_id() -> int:
	return maxi(_last, 0 if list.is_empty() else list.keys().max()) + 1


## Celle que touche une orbe à cet endroit, -1 s'il n'y en a pas.
func near(at: Vector3) -> int:
	for id in list:
		if list[id].middle().distance_to(at) < GRASP:
			return id
	return -1


func release(id: int, peer: int, at: Vector3, quiet := false) -> void:
	if list.has(id):
		return
	_last = maxi(_last, id)
	var pet := Tisonnet.create(peer)
	add_child(pet)
	pet.global_position = at
	list[id] = pet
	if not quiet:
		_flash(at)
		pet.scale = Vector3.ONE * 0.05
		create_tween().tween_property(pet, "scale", Vector3.ONE, 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## Aspirée dans l'orbe.
func take(id: int, into: Vector3) -> void:
	var pet: Tisonnet = list.get(id)
	if pet == null:
		return
	list.erase(id)
	_flash(pet.middle())
	var tween := create_tween().set_parallel()
	tween.tween_property(pet, "scale", Vector3.ONE * 0.03, 0.32).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(pet, "global_position", into, 0.32).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(pet.queue_free)


## Un globe de lumière qui enfle et s'éteint, et des étincelles.
func _flash(at: Vector3) -> void:
	var globe := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	var skin := StandardMaterial3D.new()
	skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	skin.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	skin.albedo_color = Color(1.0, 0.72, 0.35, 0.8)
	ball.material = skin
	globe.mesh = ball
	globe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(globe)
	globe.global_position = at
	globe.scale = Vector3.ONE * 0.1
	var tween := create_tween().set_parallel()
	tween.tween_property(globe, "scale", Vector3.ONE * 1.9, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(skin, "albedo_color:a", 0.0, 0.4)
	tween.chain().tween_callback(globe.queue_free)
	Fx.burst(self, at)


func snapshot() -> Array:
	return list.keys().map(func(id: int) -> Array: return [id, list[id].owner_peer, list[id].global_position])


func restore(all: Array) -> void:
	var there := all.map(func(one: Array) -> int: return one[0])
	for id: int in list.keys():
		if id not in there:
			list[id].queue_free()
			list.erase(id)
	for one: Array in all:
		release(one[0], one[1], one[2], true)


func _physics_process(dt: float) -> void:
	for id in list:
		var pet := list[id]
		var friend := level.body_of(pet.owner_peer)
		if friend and (Net.is_vanished(pet.owner_peer) or level.downed.has(pet.owner_peer)):
			friend = null
		pet.follow(friend, dt)
