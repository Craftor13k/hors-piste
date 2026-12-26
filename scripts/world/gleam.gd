class_name Gleam
extends Node3D
## Un objet précieux posé au sol : un contour jaune et orange, et des étincelles.

const EDGE := """shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;
varying float way;

void vertex() {
	way = VERTEX.x;
	// Le contour garde presque la même épaisseur à l'écran, de près comme de loin.
	float far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += NORMAL * clamp(far * 0.0038, 0.007, 0.07);
}

void fragment() {
	float wave = 0.5 + 0.5 * sin(way * 6.0 + TIME * 2.4);
	float glint = pow(0.5 + 0.5 * cos(way * 4.0 + TIME * 3.6), 24.0);
	ALBEDO = mix(vec3(1.0, 0.22, 0.0), vec3(1.0, 0.66, 0.02), wave) * (1.35 + 0.3 * sin(TIME * 3.6)) + vec3(1.0, 0.8, 0.35) * glint;
}"""

static var _skin: ShaderMaterial
var _light: OmniLight3D


## mesh : l'enveloppe lisse de l'objet. Le reste se place autour d'elle.
static func create(mesh: Mesh) -> Gleam:
	var gleam := Gleam.new()
	if _skin == null:
		var shader := Shader.new()
		shader.code = EDGE
		_skin = ShaderMaterial.new()
		_skin.shader = shader
	var edge := MeshInstance3D.new()
	edge.mesh = mesh
	edge.material_override = _skin
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gleam.add_child(edge)
	var box := mesh.get_aabb()
	var stars := Fx.sparkle(gleam, 26, box.size * 0.5 + Vector3.ONE * 0.07)
	(stars.mesh as QuadMesh).size = Vector2.ONE * 0.3
	stars.position = box.get_center()
	if not Game.low_quality:
		gleam._light = OmniLight3D.new()
		gleam._light.light_color = Color("ffa02a")
		gleam._light.omni_range = 2.6
		gleam._light.position = box.get_center()
		gleam.add_child(gleam._light)
	return gleam


func _process(_dt: float) -> void:
	if _light:
		_light.light_energy = 0.9 + 0.35 * sin(Time.get_ticks_msec() * 0.0036)
