class_name Parquet
extends MeshInstance3D
## Un parquet ciré : la pièce, les lampes et les gens s'y reflètent.
##
## Une vitre posée un rien au-dessus des planches. Pour chaque pixel, on suit le
## rayon réfléchi dans l'image déjà dessinée, jusqu'à ce qu'il touche quelque chose.
## Ce qui est hors de l'image n'a donc pas de reflet : il s'efface en douceur.

const LIFT := 0.004 ## Sous les tapis.
const PRIORITY := Ink.PRIORITY + 1 ## Le sang et la poussière passent par-dessus.

const SHADER := "
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform int steps = 26;
uniform float plank = 0.65;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// L'inverse de la distance ; zéro pour le ciel.
float near(vec2 at, mat4 back) {
	float raw = textureLod(depth_map, at, 0.0).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return (back * vec4(vec3(at, raw) * 2.0 - 1.0, 1.0)).w;
#else
	return (back * vec4(at * 2.0 - 1.0, raw, 1.0)).w;
#endif
}

vec2 spot(vec3 at, mat4 lens) {
	vec4 flat_at = lens * vec4(at, 1.0);
	return flat_at.xy / flat_at.w * 0.5 + 0.5;
}

void fragment() {
	vec3 look = normalize(VERTEX);
	// Chaque planche penche d'un rien, et le vernis ondule.
	float row = floor(world.x / plank);
	float tilt = fract(sin(row * 12.9898) * 43758.5453) - 0.5;
	vec2 wave = vec2(tilt * 0.012 + 0.004 * sin(world.x * 21.0 + world.z * 1.7), 0.003 * sin(world.z * 3.1 + row * 2.0));
	vec3 normal = normalize((VIEW_MATRIX * vec4(wave.x, 1.0, wave.y, 0.0)).xyz);
	vec3 ray = reflect(look, normal);
	vec3 at = VERTEX + normal * 0.01;
	float stride = 0.06;
	vec2 last = SCREEN_UV;
	bool hit = false;
	for (int i = 0; i < steps; i++) {
		at += ray * stride;
		if (at.z > -0.05) {
			break;
		}
		vec2 uv = spot(at, PROJECTION_MATRIX);
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			break;
		}
		float behind = -at.z - 1.0 / max(near(uv, INV_PROJECTION_MATRIX), 0.00001);
		if (behind > 0.0 && behind < stride * 1.6 + 0.08) {
			// Trouvé : on revient au plus près de la surface.
			float back = stride;
			for (int k = 0; k < 5; k++) {
				back *= 0.5;
				vec3 test = at - ray * back;
				if (-test.z - 1.0 / max(near(spot(test, PROJECTION_MATRIX), INV_PROJECTION_MATRIX), 0.00001) > 0.0) {
					at = test;
				}
			}
			last = spot(at, PROJECTION_MATRIX);
			hit = true;
			break;
		}
		stride *= 1.2;
	}
	float graze = pow(1.0 - clamp(dot(normal, -look), 0.0, 1.0), 3.0);
	vec2 rim = smoothstep(vec2(0.0), vec2(0.1), last) * smoothstep(vec2(0.0), vec2(0.1), 1.0 - last);
	ALBEDO = textureLod(screen, last, 0.0).rgb * vec3(1.0, 0.94, 0.86);
	// Un cinquième de reflet, à peine plus au ras du sol.
	ALPHA = hit ? rim.x * rim.y * (0.18 + 0.05 * graze) * (0.9 + 0.2 * tilt) : 0.0;
}
"

static var _shader: Shader


## tiles : le milieu de chaque dalle, à hauteur du plancher. plank : largeur d'une planche.
static func create(parent: Node, tiles: Array[Vector3], size: Vector2, wide: float) -> Parquet:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var floor_ := Parquet.new()
	var lp := LowPoly.new()
	for at in tiles:
		var x := Vector3(size.x / 2.0, 0, 0)
		var z := Vector3(0, 0, size.y / 2.0)
		lp.quad(at - x - z, at + x - z, at + x + z, at - x + z, at + Vector3.DOWN, Color.WHITE)
	floor_.mesh = lp.commit()
	var skin := ShaderMaterial.new()
	skin.shader = _shader
	skin.render_priority = PRIORITY
	skin.set_shader_parameter("steps", 14 if Game.low_quality else 26)
	skin.set_shader_parameter("plank", wide)
	floor_.material_override = skin
	floor_.position.y = LIFT
	floor_.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(floor_)
	return floor_
