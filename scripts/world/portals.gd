class_name Portals
extends Node3D
## Pistolet à portails du mode créatif : chaque joueur a un portail orange et un
## portail bleu, reliés. Entrer dans l'un fait sortir par l'autre, avec son élan.
## Tout le monde peut traverser ceux des autres.

const COLORS: Array[Color] = [Color("ff8a1f"), Color("2f9bff")]
const HALF := Vector2(0.72, 1.12) ## Demi-largeur et demi-hauteur.
const REST := 0.45 ## Secondes avant de pouvoir retraverser.
const SWIRL := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec3 tint : source_color;
uniform float linked = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r > 1.0) discard;
	float turn = atan(p.y, p.x);
	float wave = 0.5 + 0.5 * sin(turn * 3.0 + r * 9.0 - TIME * 4.0);
	float rim = smoothstep(0.78, 0.92, r);
	vec3 deep = mix(tint * 0.10, tint * 0.75, wave * r * (0.35 + 0.65 * linked));
	ALBEDO = mix(deep, tint * 1.5 + 0.12, rim);
}"""

var level: Level
var all := {} ## Joueur -> [portail orange, portail bleu], null tant qu'il manque.
var _wait := 0.0
static var _shader: Shader


## at est sur le mur, normal en sort.
func open(peer: int, color: int, at: Vector3, normal: Vector3) -> void:
	if normal.length() < 0.5:
		return
	normal = normal.normalized()
	var pair: Array = all.get_or_add(peer, [null, null])
	var flat := absf(normal.y) > 0.7
	if not flat:
		at = _lift(at, normal)
	var up := Vector3.UP
	if flat:
		# Au sol ou au plafond, il est tourné vers celui qui tire.
		var body := level.body_of(peer)
		up = -body.global_basis.z if body else Vector3.FORWARD
	if pair[color]:
		pair[color].queue_free()
	var node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = HALF * 2.0
	node.mesh = quad
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SWIRL
	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter("tint", COLORS[color])
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_transform = Transform3D(Basis.looking_at(-normal, up), at + normal * 0.03)
	if not Game.low_quality:
		var light := OmniLight3D.new()
		light.light_color = COLORS[color]
		light.light_energy = 1.2
		light.omni_range = 4.0
		light.position.z = 0.5
		node.add_child(light)
	pair[color] = node
	for one: MeshInstance3D in pair:
		if one:
			(one.material_override as ShaderMaterial).set_shader_parameter("linked", 1.0 if pair[0] and pair[1] else 0.0)


## Un portail mural ne s'enfonce ni dans le sol ni dans le plafond.
func _lift(at: Vector3, normal: Vector3) -> Vector3:
	var from := at + normal * 0.25
	var space := get_world_3d().direct_space_state
	var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * HALF.y, 1))
	if not under.is_empty():
		at.y = under.position.y + HALF.y + 0.02
		return at
	var over := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * HALF.y, 1))
	if not over.is_empty():
		at.y = over.position.y - HALF.y - 0.02
	return at


func snapshot() -> Array:
	var list := []
	for peer: int in all:
		for color in 2:
			var node: Node3D = all[peer][color]
			if node:
				list.append([peer, color, node.global_position - node.global_basis.z * 0.03, node.global_basis.z])
	return list


func restore(list: Array) -> void:
	for one: Array in list:
		if not all.has(one[0]) or all[one[0]][one[1]] == null:
			open(one[0], one[1], one[2], one[3])


func _physics_process(dt: float) -> void:
	_wait -= dt
	var player := level.player
	if _wait > 0.0 or all.is_empty() or player == null or player.mode not in [Player.Mode.WALK, Player.Mode.SKI]:
		return
	for pair: Array in all.values():
		if pair[0] and pair[1]:
			for color in 2:
				if _enters(player, pair[color]):
					_cross(player, pair[color], pair[1 - color])
					return


func _enters(player: Player, portal: Node3D) -> bool:
	var normal := portal.global_basis.z
	# Contre un mur il faut avancer vers lui ; au sol ou au plafond, le toucher suffit.
	if absf(normal.y) < 0.7:
		var input := Game.move_vector()
		var wish := player.velocity + player.global_basis * Vector3(input.x, 0, input.y)
		if wish.dot(-normal) < 0.3:
			return false
	for high: float in [0.05, 0.9, 1.7]:
		var spot := portal.to_local(player.global_position + Vector3.UP * high)
		if spot.z > -0.3 and spot.z < 0.52 and Vector2(spot.x / HALF.x, spot.y / HALF.y).length() < 1.0:
			return true
	return false


func _cross(player: Player, from: Node3D, to: Node3D) -> void:
	_wait = REST
	var out := to.global_basis.z
	# Demi-tour autour du portail : ce qui entrait par l'un sort par l'autre.
	var turn := to.global_basis * Basis(Vector3.UP, PI) * from.global_basis.inverse()
	var push := turn * player.velocity
	push += out * maxf(0.0, (4.5 if out.y > 0.7 else 2.0) - push.dot(out))
	var feet := to.global_position + out * 0.6 + Vector3.DOWN * 1.0
	var look := turn * -player.global_basis.z
	if out.y > 0.7:
		feet = to.global_position + Vector3.UP * 0.1
	elif out.y < -0.7:
		feet = to.global_position + Vector3.DOWN * 1.85
	elif absf(from.global_basis.z.y) > 0.7:
		look = out
	var flat := Vector3(look.x, 0, look.z)
	player.warp(feet, atan2(-flat.x, -flat.z) if flat.length() > 0.2 else player.rotation.y, push.limit_length(18.0))
	Sfx.play("pickup", -6.0, 0.5)
