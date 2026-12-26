class_name SunShafts
extends MeshInstance3D
## Rayons de soleil entre les nuages. Pour chaque pixel, on avance dans la brume
## et on regarde si ce point est à l'ombre d'un nuage : la brume éclairée au bord
## des nuages forme des faisceaux, celle dans leur ombre des bandes plus sombres.
## L'ombre vient d'une petite carte vue du ciel, redessinée à chaque image.

const MAP := 256
const SPAN := 1500.0 ## Côté de la zone couverte par la carte, en mètres.
const BASE := 95.0 ## Hauteur du dessous des nuages.
const PRIORITY := 100 ## Ce qui est transparent et proche doit se dessiner après.

## Rouge : à l'ombre. Vert : dans une trouée, là où un faisceau descend.
const MAP_SHADER := "
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform vec4 spots[14];
uniform vec2 center;
uniform float span;
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}
void fragment() {
	vec2 at = center + (UV - 0.5) * span;
	float shade = 0.0;
	float gap = 0.0;
	for (int i = 0; i < 14; i++) {
		vec2 away = at - spots[i].xy;
		float far = length(away * vec2(0.8, 1.15)) / max(spots[i].z, 0.001);
		// Contours en blocs, comme les nuages : autant de trous où passe la lumière.
		vec2 cell = floor(away / 14.0);
		float hole = step(0.66, hash(floor(cell / 2.0) + float(i) * 7.0)) * step(0.25, hash(cell + float(i)));
		float inside = 1.0 - smoothstep(0.85, 1.05, far);
		shade = max(shade, inside * (1.0 - hole));
		gap = max(gap, max(inside * hole, (1.0 - smoothstep(1.0, 1.25, far)) * smoothstep(0.95, 1.05, far) * 0.6));
	}
	COLOR = vec4(shade, gap * (1.0 - shade), 0.0, 1.0);
}
"
const SHADER := "
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D shade_map : filter_linear, repeat_disable;
uniform vec3 sun_dir;
uniform vec2 center;
uniform float span;
uniform float base;
uniform float ground;
const int steps = STEPS;
uniform vec3 warm : source_color = vec3(1.0, 0.94, 0.8);
uniform vec3 cool : source_color = vec3(0.36, 0.47, 0.68);
void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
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
	far = min(far, 460.0);
	// Au-dessus des nuages, il n'y a plus de brume à traverser.
	if (ray.y > 0.001) far = min(far, max(0.0, (base - CAMERA_POSITION_WORLD.y) / ray.y));
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float bright = 0.0;
	float dark = 0.0;
	float before = 0.0;
	for (int i = 0; i < steps; i++) {
		// Des pas plus serrés près de l'œil.
		float share = (float(i) + noise) / float(steps);
		float along = far * share * share;
		vec3 p = CAMERA_POSITION_WORLD + ray * along;
		vec2 foot = p.xz - sun_dir.xz * ((p.y - ground) / sun_dir.y);
		vec2 cloud = textureLod(shade_map, (foot - center) / span + 0.5, 0.0).rg;
		float haze = exp(-max(p.y - ground, 0.0) / 170.0) * (1.0 - smoothstep(base * 0.85, base, p.y));
		float weight = haze * (along - before) * exp(-along / 420.0);
		before = along;
		bright += cloud.g * weight;
		dark += cloud.r * weight;
	}
	// La brume renvoie surtout la lumière vers celui qui regarde le soleil.
	float facing = dot(ray, sun_dir);
	float forward = 0.64 / pow(1.36 - 1.2 * facing, 1.5);
	bright *= 0.045 * (0.5 + 0.35 * forward);
	dark *= 0.003;
	bright = 1.0 - exp(-bright);
	dark = 1.0 - exp(-dark);
	float both = bright + dark;
	ALBEDO = mix(cool, warm, both > 0.0 ? bright / both : 0.0);
	ALPHA = min(both, 0.62);
}
"

var _map := ShaderMaterial.new()
var _material := ShaderMaterial.new()


static func create(parent: Node3D, center: Vector3, sun_dir: Vector3) -> SunShafts:
	var shafts := SunShafts.new()
	var view := SubViewport.new()
	view.size = Vector2i.ONE * (MAP / 2 if Game.low_quality else MAP)
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var paper := ColorRect.new()
	paper.size = view.size
	shafts._map.shader = Shader.new()
	shafts._map.shader.code = MAP_SHADER
	shafts._map.set_shader_parameter("center", Vector2(center.x, center.z))
	shafts._map.set_shader_parameter("span", SPAN)
	paper.material = shafts._map
	view.add_child(paper)
	shafts.add_child(view)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	shafts.mesh = quad
	shafts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shafts.custom_aabb = AABB(Vector3.ONE * -5000, Vector3.ONE * 10000)
	var material := shafts._material
	material.shader = Shader.new()
	material.shader.code = SHADER.replace("STEPS", "12" if Game.low_quality else "28")
	material.render_priority = PRIORITY
	material.set_shader_parameter("shade_map", view.get_texture())
	material.set_shader_parameter("sun_dir", sun_dir)
	material.set_shader_parameter("center", Vector2(center.x, center.z))
	material.set_shader_parameter("span", SPAN)
	material.set_shader_parameter("base", center.y + BASE)
	material.set_shader_parameter("ground", 0.0) # Là où BlockCloud projette les ombres.
	shafts.material_override = material
	parent.add_child(shafts)
	return shafts


func update(spots: PackedVector4Array) -> void:
	_map.set_shader_parameter("spots", spots)