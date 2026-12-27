class_name Seat
extends Interactable
## Un banc, un siège : on le vise et on « Agit » pour s'y asseoir. Bouger ou sauter
## relève. Il peut avancer (le télésiège) : on avance avec lui.

const APART := 0.62 ## Entre deux personnes assises.
const HIP := 0.78 ## Des pieds de la figure à ce qui la porte, quand elle est assise.

var moving := false ## Le télésiège l'emporte.
var _wide := 0.6


## at : le milieu de l'assise. On y regarde vers -Z, tourné de yaw.
static func add(parent: Node, at: Vector3, wide: float, yaw := 0.0) -> Seat:
	var seat := Seat.new()
	seat._wide = wide
	seat.prompt = "S'asseoir"
	seat.reach = 3.2
	seat.position = at
	seat.rotation.y = yaw
	seat.collision_layer = LAYER
	seat.collision_mask = 0
	seat.monitoring = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	seat.size = Vector3(wide, 0.5, 0.7)
	box.size = seat.size
	shape.shape = box
	seat.add_child(shape)
	seat.add_to_group("interactable")
	parent.add_child(seat)
	seat.action = seat._sit
	return seat


## Les places, dans le repère du siège.
func places() -> Array[Vector3]:
	var count := maxi(1, int((_wide + 0.05) / APART))
	var all: Array[Vector3] = []
	for i in count:
		all.append(Vector3((i - (count - 1) / 2.0) * APART, 0, 0))
	return all


func _sit() -> void:
	var player: Player
	for node in get_tree().get_nodes_in_group("players"):
		if node is Player:
			player = node
	if player == null:
		return
	# La place libre la plus proche de l'endroit visé.
	var line := player.sight_line()
	var aim := to_local(line[0] + line[1] * line[0].distance_to(global_position))
	var best := Vector3.INF
	for spot in places():
		var taken := get_tree().get_nodes_in_group("avatars").any(func(other: Avatar) -> bool: return other.mode == Player.Mode.SIT and other.feet().distance_to(feet_at(spot)) < 0.45)
		if not taken and (best == Vector3.INF or absf(aim.x - spot.x) < absf(aim.x - best.x)):
			best = spot
	if best == Vector3.INF:
		Game.say("Il n'y a plus de place.")
	else:
		player.sit(self, best)


## Où sont les pieds de la figure assise à cette place.
func feet_at(spot: Vector3) -> Vector3:
	return to_global(spot) - Vector3.UP * HIP


## Où l'on se relève : devant le siège.
func front(spot: Vector3) -> Vector3:
	return to_global(spot + Vector3(0, 0, -0.75))
