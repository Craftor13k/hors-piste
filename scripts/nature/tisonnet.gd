class_name Tisonnet
extends Node3D
## Un petit bélier de braise, créature du projet : une toison de charbon où couve le
## feu, deux cornes enroulées qui rougeoient. Il suit celui qui l'a fait sortir, et
## il éclaire autour de lui.

const NEAR := 1.9 ## Il s'arrête à cette distance.
const LOST := 13.0 ## Au-delà, il rejoint son ami d'un bond.

var owner_peer := 0
var light := OmniLight3D.new()
var _legs: Array[Node3D] = []
var _body := Node3D.new()
var _step := 0.0
var _time := randf() * 10.0
var _astray := 0.0
var _fall := 0.0

static var _meshes: Array[Mesh] = []


static func create(peer: int) -> Tisonnet:
	var it := Tisonnet.new()
	it.owner_peer = peer
	_model()
	it.add_child(it._body)
	for i in 2:
		it._show(it._body, _meshes[i], i == 1)
	for i in 4:
		var leg := Node3D.new()
		leg.position = Vector3(0.095 * (-1 if i % 2 == 0 else 1), 0.24, -0.13 if i < 2 else 0.13)
		it.add_child(leg)
		it._show(leg, _meshes[2], false)
		it._show(leg, _meshes[3], true)
		it._legs.append(leg)
	it.light.light_color = Color("ff9a4a")
	it.light.omni_range = 7.0
	it.light.omni_attenuation = 1.2
	it.light.light_energy = 1.5
	it.light.position.y = 0.7
	it.add_child(it.light)
	Fx.embers(it, Vector3(0, 0.5, 0.05))
	return it


func _show(parent: Node3D, mesh: Mesh, glows: bool) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	if glows:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)


static func _model() -> void:
	if not _meshes.is_empty():
		return
	var coal := Color("2b2831")
	var cream := Color("ecd6b8")
	var body := Sculpt.new()
	var glow := Sculpt.new()
	# La toison : des boulets de charbon serrés, et le feu dans leurs creux.
	glow.egg(Vector3(0.158, 0.15, 0.215), Vector3(0, 0.37, 0.02), Color("ff7a1f"))
	for row in 5:
		var along := (row - 2) / 2.0
		var girth := sqrt(1.0 - along * along * 0.72)
		var many := 8 if row in [1, 2, 3] else 6
		for i in many:
			var a := TAU * (i + 0.5 * (row % 2)) / many
			var at := Vector3(sin(a) * 0.145 * girth, 0.37 + cos(a) * 0.137 * girth, 0.02 + along * 0.19)
			body.rock(0.062 + 0.008 * LowPoly.rand(row, i), at, coal.lightened(0.09 * LowPoly.rand(i, row, 3)), i + row)
	body.rock(0.055, Vector3(0, 0.42, 0.27), coal.lightened(0.05), 2.0)
	# La tête, penchée en avant.
	body.egg(Vector3(0.092, 0.088, 0.105), Vector3(0, 0.47, -0.27), cream)
	body.egg(Vector3(0.056, 0.044, 0.05), Vector3(0, 0.44, -0.355), cream.lightened(0.25))
	body.egg(Vector3(0.022, 0.015, 0.014), Vector3(0, 0.462, -0.4), Color("3b2a2c"))
	body.rock(0.066, Vector3(0, 0.545, -0.235), coal, 1.0, Vector3(1.2, 0.8, 1.0))
	for side: float in [-1.0, 1.0]:
		body.egg(Vector3(0.02, 0.026, 0.012), Vector3(side * 0.045, 0.492, -0.353), Color("1c1418"))
		body.egg(Vector3(0.007, 0.008, 0.005), Vector3(side * 0.04, 0.501, -0.364), Color.WHITE)
		body.egg(Vector3(0.045, 0.017, 0.026), Vector3(side * 0.115, 0.45, -0.24), cream.darkened(0.12), Vector3(0, 0, -0.35 * side))
		# La corne : un tour et quart, de plus en plus fine.
		var horn := []
		var tip := []
		for k in 12:
			var a := 0.5 + k * 0.62
			var wide := 0.078 - k * 0.0042
			var at := Vector3(side * (0.088 + k * 0.0052), 0.515 + cos(a) * wide - 0.03, -0.225 + sin(a) * wide)
			(horn if k < 9 else tip).append([at, lerpf(0.026, 0.007, k / 11.0)])
			if k == 8:
				tip.append([at, lerpf(0.026, 0.007, k / 11.0)])
		body.tube(horn, Color("8d5a34"))
		glow.tube(tip, Color("ffb04a"))
	# Le poitrail de laine claire.
	body.rock(0.07, Vector3(0, 0.37, -0.2), Color("4a3a3c"), 4.0)
	var leg := Sculpt.new()
	leg.cyl(0.032, 0.026, 0.2, Vector3(0, -0.1, 0), coal.lightened(0.12))
	var hoof := Sculpt.new()
	hoof.cyl(0.03, 0.036, 0.045, Vector3(0, -0.217, 0), Color("ff8a2c"))
	_meshes = [body.commit(), glow.commit("glow"), leg.commit(), hoof.commit("glow")]


## Où le toucher.
func middle() -> Vector3:
	return global_position + Vector3.UP * 0.38


## Avance d'une image vers son ami ; null s'il n'est plus là.
func follow(friend: Node3D, dt: float) -> void:
	_time += dt
	light.light_energy = 1.45 + 0.2 * sin(_time * 7.0) + 0.12 * sin(_time * 12.7)
	var pace := 0.0
	if friend:
		var to := friend.global_position - global_position
		var away := Vector2(to.x, to.z).length()
		_astray = _astray + dt if away > LOST or absf(to.y) > 2.4 else 0.0
		if _astray > 1.2:
			_rejoin(friend)
			return
		if away > NEAR:
			pace = minf(8.5, 1.2 + (away - NEAR) * 1.7)
			_go(Vector3(to.x, 0, to.z).normalized(), pace * dt)
		if away > 0.5:
			rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, 7.0 * dt))
	_settle(dt)
	_step += dt * (4.0 + pace * 2.6)
	var swing := minf(0.75, pace * 0.2)
	for i in 4:
		_legs[i].rotation.x = sin(_step + (PI if i in [1, 2] else 0.0)) * swing
	# Il trottine, ou respire.
	_body.position.y = absf(sin(_step)) * 0.05 * minf(1.0, pace * 0.4) + 0.006 * sin(_time * 2.4)
	_body.rotation.z = sin(_step) * 0.05 * minf(1.0, pace * 0.4)


## Droit devant, sinon en longeant l'obstacle.
func _go(way: Vector3, far: float) -> void:
	for turn: float in [0.0, 0.8, -0.8, 1.5, -1.5]:
		var toward := way.rotated(Vector3.UP, turn)
		if _ray(global_position + Vector3.UP * 0.45, global_position + Vector3.UP * 0.45 + toward * (far + 0.3)).is_empty():
			global_position += toward * far
			return


func _settle(dt: float) -> void:
	var hit := _ray(global_position + Vector3.UP * 0.7, global_position + Vector3.DOWN * 0.6)
	if hit.is_empty():
		_fall += 16.0 * dt
		global_position.y -= _fall * dt
	else:
		_fall = 0.0
		global_position.y = lerpf(global_position.y, hit.position.y, minf(1.0, 16.0 * dt))


func _rejoin(friend: Node3D) -> void:
	_astray = 0.0
	_fall = 0.0
	Fx.burst(get_parent(), position)
	global_position = friend.global_position + friend.global_basis.z * 1.0 + Vector3.UP * 0.2
	Fx.burst(get_parent(), position)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
