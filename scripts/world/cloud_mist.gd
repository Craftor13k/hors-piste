class_name CloudMist
extends MeshInstance3D
## Ce qu'on voit à l'intérieur d'un nuage : une brume épaisse où défilent des
## volutes. Un rectangle plein écran, absent tant qu'on est dehors.

const SHADER := "
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 bright : source_color;
uniform vec3 dark : source_color;
uniform float thick = 0.0;
void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}
float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}
float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 low = vec4(hash(i), hash(i + vec3(1, 0, 0)), hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)));
	vec4 top = vec4(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)));
	vec4 both = mix(low, top, f.z);
	vec2 line = mix(both.xz, both.yw, f.x);
	return mix(line.x, line.y, f.y);
}
void fragment() {
	float raw = texture(depth_map, SCREEN_UV).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, raw) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 end = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	vec3 ray = end - CAMERA_POSITION_WORLD;
	float far = length(ray);
	ray /= far;
	// Deux rideaux de volutes, accrochés au monde : on les traverse.
	vec3 near_at = CAMERA_POSITION_WORLD + ray * 9.0;
	vec3 far_at = CAMERA_POSITION_WORLD + ray * 24.0;
	float curl = 0.6 * noise(near_at * 0.23 + vec3(TIME * 0.15, 0.0, 0.0)) + 0.4 * noise(far_at * 0.12 - vec3(TIME * 0.1, 0.0, 0.0));
	float veil = 1.0 - exp(-far * (0.04 + 0.12 * curl) * thick);
	ALBEDO = mix(dark, bright, 0.5 * smoothstep(0.42, 0.46, curl) + 0.5 * smoothstep(0.56, 0.60, curl + 0.25 * ray.y));
	ALPHA = veil * smoothstep(0.0, 0.7, thick) * 0.96;
}
"

static var _shader: Shader

var thick := 0.0
var _skin := ShaderMaterial.new()


static func create(parent: Node3D) -> CloudMist:
	var mist := CloudMist.new()
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	mist._skin.shader = _shader
	mist._skin.render_priority = SunShafts.PRIORITY + 2
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	mist.mesh = quad
	mist.material_override = mist._skin
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.custom_aabb = AABB(Vector3.ONE * -5000, Vector3.ONE * 10000)
	mist.visible = false
	parent.add_child(mist)
	return mist


func paint(now: Dictionary) -> void:
	_skin.set_shader_parameter("bright", (now.lit as Color).lerp(now.mid, 0.35))
	_skin.set_shader_parameter("dark", (now.mid as Color).lerp(now.soft, 0.6))


func show_depth(depth: float) -> void:
	thick = depth
	visible = depth > 0.01
	if visible:
		_skin.set_shader_parameter("thick", depth)
