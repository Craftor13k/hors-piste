class_name Fireflies
extends Node3D
## Des essaims de lucioles, la nuit : elles clignotent et éclairent la neige autour
## d'elles. On les attrape avec un bocal ; l'hôte décide, et elles reviennent un
## peu plus tard. Leur danse est faite par un shader.

const GLOW := Color("d8ff6a")
const REACH := 4.5 ## Distance à laquelle on peut les attraper.
const WIDE := 1.5 ## Rayon visé autour d'un essaim.
const AWAY := 90.0 ## Secondes avant qu'un essaim attrapé revienne.
const LIGHTS := 3 ## Vraies lumières, données aux essaims les plus proches.

## Donnée de chaque luciole : quatre nombres au hasard.
const CODE := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 glow : source_color;
uniform float roam = 1.3; // Rayon de la danse.
uniform float spark = 0.16; // Taille du halo d'une luciole.
varying float pulse;

void vertex() {
	vec4 own = INSTANCE_CUSTOM;
	vec3 at = vec3(
		sin(TIME * (0.4 + own.x * 0.5) + own.y * 40.0) + 0.35 * sin(TIME * 1.5 + own.z * 30.0),
		0.55 * sin(TIME * (0.5 + own.z * 0.5) + own.x * 50.0),
		cos(TIME * (0.35 + own.y * 0.5) + own.z * 60.0) + 0.35 * cos(TIME * 1.7 + own.x * 35.0)) * roam;
	pulse = 0.25 + 0.75 * pow(0.5 + 0.5 * sin(TIME * (1.5 + own.x * 1.4) + own.w * 6.283), 2.0);
	float size = spark * length(MODEL_MATRIX[0].xyz) * (0.7 + 0.6 * own.w);
	vec3 seen = (MODELVIEW_MATRIX * vec4(at, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(seen + vec3(VERTEX.xy * size, 0.0), 1.0);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = (glow * pow(max(0.0, 1.0 - d), 2.4) * 1.1 + vec3(1.0, 1.0, 0.72) * smoothstep(0.26, 0.05, d) * 2.2) * pulse;
}"""

static var _shader: Shader

var level: Level ## Null dans le décor du menu : on ne les attrape pas.
var swarms: Array[Dictionary] = [] ## {at, node, pool, away}
var _lights: Array[OmniLight3D] = []
var _time := 0.0


## spots : le milieu de chaque essaim, le même chez tous les joueurs.
static func create(parent: Node3D, spots: Array[Vector3]) -> Fireflies:
	var all := Fireflies.new()
	all.level = parent as Level
	for spot in spots:
		var node := cloud(all, 12 if Game.low_quality else 20, 1.25, 0.34)
		node.position = spot
		all.swarms.append({"at": spot, "node": node, "pool": _pool(all, spot), "away": 0.0})
	for i in 1 if Game.low_quality else LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = GLOW
		light.omni_range = 7.0
		light.light_energy = 0.0
		all.add_child(light)
		all._lights.append(light)
	parent.add_child(all)
	return all


## Un nuage de lucioles : dans l'air, ou en petit dans un bocal.
static func cloud(parent: Node3D, count: int, roam: float, spark: float) -> MultiMeshInstance3D:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter("glow", GLOW)
	material.set_shader_parameter("roam", roam)
	material.set_shader_parameter("spark", spark)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = QuadMesh.new()
	multi.instance_count = count
	for i in count:
		multi.set_instance_transform(i, Transform3D.IDENTITY)
		multi.set_instance_custom_data(i, Color(LowPoly.rand(i, 1), LowPoly.rand(i, 2), LowPoly.rand(i, 3), LowPoly.rand(i, 4)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -roam * 1.6, Vector3.ONE * roam * 3.2)
	parent.add_child(node)
	return node


static var _pool_skin: StandardMaterial3D


## Leur lueur sur la neige, visible de loin même sans vraie lumière.
static func _pool(parent: Node3D, spot: Vector3) -> MeshInstance3D:
	if _pool_skin == null:
		_pool_skin = Fx._puff_material().duplicate()
		_pool_skin.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		_pool_skin.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_pool_skin.albedo_color = Color(GLOW, 0.13)
		_pool_skin.vertex_color_use_as_albedo = false
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 8.0
	plane.material = _pool_skin
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = Vector3(spot.x, spot.y - 1.05, spot.z)
	parent.add_child(node)
	return node


func _process(dt: float) -> void:
	_time += dt
	for swarm in swarms:
		if swarm.away <= 0.0:
			continue
		swarm.away -= dt
		if swarm.away <= 0.0:
			swarm.away = 0.0
			swarm.node.position = swarm.at
			swarm.node.scale = Vector3.ONE * 0.01
			swarm.node.visible = true
			swarm.pool.visible = true
			create_tween().tween_property(swarm.node, "scale", Vector3.ONE, 2.5)
	_shine(dt)


## Les lampes vont d'un essaim à l'autre, éteintes pendant le trajet.
func _shine(dt: float) -> void:
	var view := get_viewport().get_camera_3d()
	if view == null:
		return
	var eye := view.global_position
	var near := range(swarms.size()).filter(func(i: int) -> bool: return swarms[i].away <= 0.0)
	near.sort_custom(func(a: int, b: int) -> bool: return swarms[a].at.distance_squared_to(eye) < swarms[b].at.distance_squared_to(eye))
	near.resize(mini(near.size(), _lights.size()))
	var busy := _lights.map(func(light: OmniLight3D) -> int: return light.get_meta("swarm", -1))
	for light in _lights:
		var mine: int = light.get_meta("swarm", -1)
		if mine in near:
			var beat := 0.72 + 0.2 * sin(_time * 1.9 + mine) + 0.08 * sin(_time * 5.3 + mine * 2.0)
			light.light_energy = move_toward(light.light_energy, 1.9 * beat, 2.5 * dt)
			continue
		light.light_energy = move_toward(light.light_energy, 0.0, 3.0 * dt)
		if light.light_energy > 0.01:
			continue
		for i: int in near:
			if i not in busy:
				light.set_meta("swarm", i)
				light.position = swarms[i].at
				busy.append(i)
				break


# --- Attraper -----------------------------------------------------------------------

## L'essaim que désigne ce regard, -1 s'il n'y en a pas à portée.
func aimed(from: Vector3, way: Vector3) -> int:
	var best := -1
	var least := WIDE
	for i in swarms.size():
		var to: Vector3 = swarms[i].at - from
		var gap := (to - way * maxf(0.0, to.dot(way))).length()
		if swarms[i].away <= 0.0 and to.length() < REACH and gap < least:
			best = i
			least = gap
	return best


## Hôte. Renvoie vrai si la demande concernait les lucioles.
func request(sender: int, what: String, args: Array) -> bool:
	if what != "catch":
		return false
	var i: Variant = args[0] if args.size() == 1 else null
	var body := level.body_of(sender)
	var jar := level.loot.held(sender, Game.JAR)
	if i is int and i >= 0 and i < swarms.size() and swarms[i].away <= 0.0 and jar >= 0 and body and not level.downed.has(sender):
		if body.global_position.distance_to(swarms[i].at) < REACH + 3.0:
			Net.event("caught", [i, jar, sender])
	return true


## Elles filent dans le bocal, qui s'allume.
func event(what: String, args: Array) -> bool:
	if what != "caught":
		return false
	var swarm := swarms[args[0]]
	swarm.away = AWAY
	swarm.pool.visible = false
	var node: Node3D = swarm.node
	var body := level.body_of(args[2])
	var goal: Vector3 = body.global_position + Vector3.UP * 1.25 - body.global_basis.z * 0.5 if body else swarm.at
	var flight := create_tween().set_parallel()
	flight.tween_property(node, "position", goal, 0.55).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	flight.tween_property(node, "scale", Vector3.ONE * 0.05, 0.55)
	flight.chain().tween_callback(node.hide)
	level.loot.change(args[1], Game.LIT_JAR)
	return true


func snapshot() -> Array:
	return swarms.map(func(swarm: Dictionary) -> float: return swarm.away)


func restore(list: Array) -> void:
	for i in mini(list.size(), swarms.size()):
		swarms[i].away = list[i]
		swarms[i].node.visible = list[i] <= 0.0
		swarms[i].pool.visible = list[i] <= 0.0
