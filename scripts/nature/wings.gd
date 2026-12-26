class_name Wings
extends RefCounted
## Ce qui vole avec des ailes : une nuée tient en un seul maillage répété, et un
## shader fait battre les ailes, qui s'étendent le long de X. L'avant est -Z.
## Donnée de chaque animal : phase du battement, ampleur, angle au repos.

const CODE := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float root = 0.06; // Demi-largeur du corps, qui ne bouge pas.
uniform float joint = 0.45; // Longueur du bras ; au-delà, la main suit en retard.
//DAYLIGHT

void vertex() {
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
	float side = sign(VERTEX.x);
	float wide = max(abs(VERTEX.x) - root, 0.0);
	float arm = min(wide, joint);
	float a = INSTANCE_CUSTOM.z + sin(INSTANCE_CUSTOM.x) * INSTANCE_CUSTOM.y;
	float b = a + sin(INSTANCE_CUSTOM.x - 1.0) * INSTANCE_CUSTOM.y * 0.6 - INSTANCE_CUSTOM.z * 0.6;
	VERTEX.x = side * (min(abs(VERTEX.x), root) + cos(a) * arm + cos(b) * (wide - arm));
	VERTEX.y += sin(a) * arm + sin(b) * (wide - arm);
	float lift = (wide > 0.0 ? a : 0.0) * side;
	NORMAL.xy = mat2(vec2(cos(lift), sin(lift)), vec2(-sin(lift), cos(lift))) * NORMAL.xy;
}

void fragment() {
	ALBEDO = COLOR.rgb * daylight(FRONT_FACING ? NORMAL : -NORMAL, VIEW_MATRIX);
}"""

static var _shader: Shader


static func skin(root: float, joint: float) -> ShaderMaterial:
	if _shader == null:
		_shader = Daylight.shader(CODE)
	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter("root", root)
	material.set_shader_parameter("joint", joint)
	Daylight.fit.call_deferred(material) # Le décor n'a peut-être pas encore de soleil.
	return material


## Une nuée de count animaux de la même forme, à placer un par un. Chacun a sa
## teinte, blanche au départ : sans elle, un navigateur les dessine tout noirs.
static func flock(parent: Node3D, shape: LowPoly, count: int, material: ShaderMaterial) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.use_colors = true
	multi.mesh = shape.commit()
	multi.instance_count = count
	for i in count:
		multi.set_instance_color(i, Color.WHITE)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -3000.0, Vector3.ONE * 6000.0)
	parent.add_child(node)
	return multi


## Une plume, une aile ou une queue : le même triangle vu des deux côtés.
static func blade(lp: LowPoly, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var flat := (c - a).cross(b - a).y >= 0.0
	lp.triangle(a, b if flat else c, c if flat else b, color)


## Les mêmes plumes à droite et à gauche.
static func pair(lp: LowPoly, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var flip := Vector3(-1, 1, 1)
	blade(lp, a, b, c, color)
	blade(lp, a * flip, b * flip, c * flip, color)
