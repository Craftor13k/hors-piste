class_name Interactable
extends Area3D
## Objet ou porte que le joueur doit viser avec le viseur pour interagir.

const LAYER := 8

var prompt := ""
var action: Callable
var reach := 2.6
var enabled := true:
	set(value):
		enabled = value
		collision_layer = LAYER if value else 0


## size : boîte à viser, centrée sur pos.
static func create(parent: Node, pos: Vector3, text: String, on_use: Callable, distance := 2.6, size := Vector3.ONE * 0.8, yaw := 0.0) -> Interactable:
	var it := Interactable.new()
	it.prompt = text
	it.action = on_use
	it.reach = distance
	it.position = pos
	it.rotation.y = yaw
	it.collision_layer = LAYER
	it.collision_mask = 0
	it.monitoring = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	it.add_child(shape)
	it.add_to_group("interactable")
	parent.add_child(it)
	return it


func use() -> void:
	if enabled:
		action.call()
