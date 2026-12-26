class_name SunShafts
extends MeshInstance3D
## Rayons de soleil entre les nuages. Pour chaque pixel, on avance dans la brume
## et on regarde si le soleil y arrive : la brume éclairée par une trouée forme des
## faisceaux, celle dans l'ombre d'un nuage des bandes plus sombres.
##
## Une petite carte donne l'épaisseur des nuages vus depuis le soleil : leurs vraies
## boules y sont projetées, donc un trou entre deux boules laisse vraiment passer un
## rayon, qui bouge et se ferme avec elles.

const MAP := 384
const SPAN := 2100.0 ## Côté de la zone couverte par la carte, en mètres.
const BASE := 95.0 ## Hauteur du dessous des nuages.
const PRIORITY := 100 ## Ce qui est transparent et proche doit se dessiner après.

## Carte : rouge = épaisseur traversée ; vert = proche d'un nuage, où la brume est
## assez contrastée pour qu'on voie les faisceaux ; bleu = voiles trop fins pour être
## dessinés, qui découpent la lumière en rais.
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
uniform float power = 1.0;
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
	far = min(far, 620.0);
	// Au-dessus des nuages, il n'y a plus de brume à traverser.
	if (ray.y > 0.001) far = min(far, max(0.0, (base - CAMERA_POSITION_WORLD.y) / ray.y));
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float bright = 0.0;
	float dark = 0.0;
	float before = 0.0;
	for (int i = 0; i < steps; i++) {
		// Des pas plus serrés près de l'œil.
		float share = (float(i) + noise) / float(steps);
		float along = far * share * sqrt(share);
		vec3 p = CAMERA_POSITION_WORLD + ray * along;
		vec2 up = p.xz + sun_dir.xz * ((base - p.y) / sun_dir.y);
		vec3 cloud = textureLod(shade_map, (up - center) / span + 0.5, 0.0).rgb;
		// La lumière qui reste après le nuage décroît vite, sans s'arrêter net.
		float through = exp(-6.0 * cloud.r);
		float veil = smoothstep(0.44, 0.66, cloud.b);
		float haze = exp(-max(p.y - ground, 0.0) / 150.0) * (1.0 - smoothstep(base * 0.8, base, p.y));
		float weight = haze * (along - before) * exp(-along / 480.0);
		before = along;
		bright += cloud.g * through * (0.04 + 0.96 * veil) * weight;
		dark += (1.0 - through * (0.45 + 0.55 * veil) - 0.3) * weight * cloud.g;
	}
	// La brume renvoie surtout la lumière vers celui qui regarde le soleil : deux
	// lobes, un large et un serré autour de lui.
	float facing = dot(ray, sun_dir);
	float wide = 0.75 / pow(1.25 - facing, 1.5);
	float tight = 0.36 / pow(1.64 - 1.6 * facing, 1.5);
	bright *= 0.0085 * power * (0.3 + 0.7 * wide + 0.6 * tight);
	dark = max(dark, 0.0) * 0.0038 * (0.6 + 0.4 * power);
	bright = 1.0 - exp(-bright);
	dark = 1.0 - exp(-dark);
	float both = bright + dark;
	ALBEDO = mix(cool, warm, both > 0.0 ? bright / both : 0.0);
	// Un grain minuscule efface les marches de couleur du dégradé.
	ALPHA = clamp(min(both, 0.5) + (noise - 0.5) / 160.0, 0.0, 1.0);
}
"

static var _dot: GradientTexture2D
static var _veil: ImageTexture

var _material := ShaderMaterial.new()
var _view := SubViewport.new()
var _center := Vector2.ZERO
var _base := BASE
var _ground := 0.0
var _sun := Vector3.UP
var _marks: Array[MultiMeshInstance2D] = [] ## Un par nuage : ses boules.
var _halos: Array[Sprite2D] = []


static func create(parent: Node3D, center: Vector3, sun_dir: Vector3) -> SunShafts:
	var shafts := SunShafts.new()
	shafts._sun = sun_dir
	shafts._center = Vector2(center.x, center.z)
	shafts._base = center.y + BASE
	if _dot == null:
		_dot = GradientTexture2D.new()
		_dot.gradient = Gradient.new()
		_dot.gradient.set_color(0, Color.WHITE)
		_dot.gradient.set_color(1, Color.BLACK)
		_dot.gradient.add_point(0.55, Color(0.62, 0.62, 0.62))
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 64
		_dot.height = 64
	var view := shafts._view
	view.size = Vector2i.ONE * (MAP / 2 if Game.low_quality else MAP)
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var paper := ColorRect.new()
	paper.color = Color.BLACK
	paper.size = view.size
	view.add_child(paper)
	if _veil == null:
		var noise := FastNoiseLite.new()
		noise.seed = 12
		noise.frequency = 0.1
		noise.fractal_octaves = 2
		_veil = ImageTexture.create_from_image(noise.get_seamless_image(256, 256))
	var veil := TextureRect.new()
	veil.texture = _veil
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.size = view.size
	veil.modulate = Color(0, 0, 1)
	view.add_child(veil)
	shafts.add_child(view)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	shafts.mesh = quad
	shafts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shafts.custom_aabb = AABB(Vector3.ONE * -5000, Vector3.ONE * 10000)
	var material := shafts._material
	material.shader = Shader.new()
	material.shader.code = SHADER.replace("STEPS", "14" if Game.low_quality else ("56" if Game.quality == Quality.Mode.ULTRA else "32"))
	material.render_priority = PRIORITY
	material.set_shader_parameter("ground", shafts._ground)
	material.set_shader_parameter("sun_dir", sun_dir)
	shafts.fit(material)
	shafts.material_override = material
	parent.add_child(shafts)
	Quality.extra(shafts)
	return shafts


## Au repos, la carte n'est plus dessinée : vide, elle ne fait ni rayon ni ombre.
func rest(on: bool) -> void:
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED if on else SubViewport.UPDATE_ALWAYS


## Donne la carte à une matière, avec de quoi s'y repérer.
func fit(skin: ShaderMaterial) -> void:
	skin.set_shader_parameter("shade_map", _view.get_texture())
	skin.set_shader_parameter("center", _center)
	skin.set_shader_parameter("span", SPAN)
	skin.set_shader_parameter("base", _base)


## Le soleil a bougé : les boules ne se projettent plus au même endroit.
func aim(sun_dir: Vector3, now: Dictionary, clouds: Array[Dictionary]) -> void:
	_sun = sun_dir
	_material.set_shader_parameter("sun_dir", sun_dir)
	_material.set_shader_parameter("power", now.beam)
	_material.set_shader_parameter("warm", (now.sun as Color).lerp(Color.WHITE, 0.35))
	_material.set_shader_parameter("cool", (now.deep as Color).lerp(now.top, 0.4).darkened(0.1))
	if _marks.is_empty():
		for cloud in clouds:
			_mark(cloud)
	var slide := Vector2(_sun.x, _sun.z) / _sun.y
	for i in clouds.size():
		var turn: Basis = Basis(Vector3.UP, clouds[i].node.rotation.y)
		var puffs: Array = clouds[i].puffs
		for k in puffs.size():
			var at := turn * Vector3(puffs[k].x, puffs[k].y, puffs[k].z)
			_marks[i].multimesh.set_instance_transform_2d(k, Transform2D(0.0, Vector2.ONE * puffs[k].w * 2.0, 0.0, Vector2(at.x, at.z) - slide * at.y))


func _mark(cloud: Dictionary) -> void:
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var halo := Sprite2D.new()
	halo.texture = _dot
	halo.material = add
	halo.modulate = Color(0, 0.55, 0)
	_view.add_child(halo)
	_halos.append(halo)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_2D
	multi.mesh = QuadMesh.new()
	multi.instance_count = cloud.puffs.size()
	var marks := MultiMeshInstance2D.new()
	marks.multimesh = multi
	marks.texture = _dot
	marks.material = add
	marks.modulate = Color(0.3, 0, 0)
	_view.add_child(marks)
	_marks.append(marks)


func update(clouds: Array[Dictionary]) -> void:
	var scale_to := _view.size.x / SPAN
	var slide := Vector2(_sun.x, _sun.z) / _sun.y
	for i in _marks.size():
		var node: MeshInstance3D = clouds[i].node
		var at := Vector2(node.position.x, node.position.z) - slide * (node.position.y - _base)
		at = (at - _center) * scale_to + Vector2(_view.size) / 2.0
		_marks[i].position = at
		_marks[i].scale = Vector2(node.scale.x, node.scale.z) * scale_to
		_marks[i].visible = node.visible
		_halos[i].position = at
		_halos[i].scale = Vector2.ONE * clouds[i].wide * 3.2 / _dot.width * scale_to * node.scale.z
		_halos[i].visible = node.visible
