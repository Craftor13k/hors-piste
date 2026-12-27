class_name Ink
extends MeshInstance3D
## L'encrage : un trait noir autour de tout, comme dans une bande dessinée.
##
## On compare la distance de chaque pixel à celle de ses voisins. Sur une surface
## plane, l'inverse de la distance varie régulièrement : un écart trahit une arête
## (trait fin) ou le bord d'un objet (trait franc). Au loin, l'encre pâlit : une
## forêt entière deviendrait noire.

## Dessiné après tout ce qui est opaque, avant ce qui est transparent.
const PRIORITY := -120

const SHADER := "
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 ink : source_color = vec3(0.012, 0.014, 0.03);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// L'inverse de la distance ; zéro pour le ciel.
float near(vec2 at, mat4 back) {
	float raw = texture(depth_map, at).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return (back * vec4(vec3(at, raw) * 2.0 - 1.0, 1.0)).w;
#else
	return (back * vec4(at * 2.0 - 1.0, raw, 1.0)).w;
#endif
}

void fragment() {
	// La même épaisseur à l'œil sur tous les écrans.
	float thick = max(1.0, VIEWPORT_SIZE.y / 800.0);
	vec2 step_x = vec2(thick / VIEWPORT_SIZE.x, 0.0);
	vec2 step_y = vec2(0.0, thick / VIEWPORT_SIZE.y);
	float here = near(SCREEN_UV, INV_PROJECTION_MATRIX);
	float left = near(SCREEN_UV - step_x, INV_PROJECTION_MATRIX);
	float right = near(SCREEN_UV + step_x, INV_PROJECTION_MATRIX);
	float up = near(SCREEN_UV - step_y, INV_PROJECTION_MATRIX);
	float down = near(SCREEN_UV + step_y, INV_PROJECTION_MATRIX);
	float most = max(here, max(max(left, right), max(up, down)));
	float bend = max(abs(left + right - 2.0 * here), abs(up + down - 2.0 * here)) / max(most, 0.00001);
	// Mesuré en largeurs de pixel, l'écart ne dépend ni du zoom ni de l'écran.
	float unit = thick * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	bend /= unit;
	// Un sol vu de très biais fuit si vite que le moindre pli y ferait un trait.
	float lean = max(min(abs(left - here), abs(right - here)), min(abs(up - here), abs(down - here))) / max(most, 0.00001) / unit;
	bend /= 1.0 + 0.6 * lean;
	float far = 1.0 / max(most, 0.00001);
	float edge = smoothstep(10.0, 22.0, bend) * mix(1.0, 0.3, smoothstep(35.0, 220.0, far));
	float fold = smoothstep(0.9, 1.7, bend) * 0.7 * (1.0 - smoothstep(14.0, 55.0, far));
	ALBEDO = ink;
	ALPHA = max(edge, fold);
}
"

static var _skin: ShaderMaterial


func _init() -> void:
	if _skin == null:
		_skin = ShaderMaterial.new()
		_skin.shader = Shader.new()
		_skin.shader.code = SHADER
		_skin.render_priority = PRIORITY
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	mesh = quad
	material_override = _skin
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Game.styled.connect(func() -> void: Quality.extra(self))
	custom_aabb = AABB(Vector3.ONE * -5000, Vector3.ONE * 10000)
