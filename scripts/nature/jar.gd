class_name Jar
extends Node3D
## Un bocal en verre. Rempli de lucioles, il éclaire tout autour de lui.

const REACH := 9.0

## Le verre : presque rien de face, clair sur les bords et là où il brille.
const GLASS := """shader_type spatial;
render_mode unshaded, depth_draw_never;
//DAYLIGHT

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), edge) * (0.25 + daylight(NORMAL, VIEW_MATRIX));
	ALPHA = clamp(COLOR.a * 0.8 + edge * 0.6, 0.0, 1.0);
}"""

static var _glass: ArrayMesh
static var _skin: ShaderMaterial

var light: OmniLight3D ## Null s'il est vide.
var _time := randf() * 10.0


static func create(lit: bool) -> Jar:
	var jar := Jar.new()
	var lp := LowPoly.new()
	lp.tone = 0.08
	lp.cyl(0.074, 0.078, 0.034, Vector3(0, 0.117, 0), Color("d9a441"), 12)
	lp.cyl(0.082, 0.082, 0.01, Vector3(0, 0.099, 0), Color("a87426"), 12)
	for i in 3: # Trois trous dans le couvercle, pour l'air.
		var turn := TAU * i / 3.0
		lp.cyl(0.009, 0.009, 0.004, Vector3(sin(turn) * 0.034, 0.135, cos(turn) * 0.034), Color("4a3312"), 5)
	# Une brindille et deux feuilles, au fond.
	lp.rod(Vector3(-0.05, -0.088, 0.02), Vector3(0.045, 0.02, -0.03), 0.008, Color("7a5230"))
	for leaf: Array in [[Vector3(0.0, -0.035, -0.005), 0.4], [Vector3(0.03, 0.0, -0.022), 2.2]]:
		var out := Vector3(cos(leaf[1]), 0.35, sin(leaf[1])) * 0.045
		var side := Vector3(-sin(leaf[1]), 0.0, cos(leaf[1])) * 0.014
		for face: float in [1.0, -1.0]:
			lp.triangle(leaf[0], leaf[0] + out * 0.5 + side * face, leaf[0] + out, Color("6fae4a"))
			lp.triangle(leaf[0], leaf[0] + out, leaf[0] + out * 0.5 + side * face, Color("5b9640"))
	lp.node(jar)
	var glass := MeshInstance3D.new()
	glass.mesh = _body()
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jar.add_child(glass)
	if lit:
		Fireflies.cloud(jar, 14, 0.04, 0.062)
		jar.light = OmniLight3D.new()
		jar.light.light_color = Fireflies.GLOW.lerp(Color.WHITE, 0.12)
		jar.light.omni_range = REACH
		jar.light.omni_attenuation = 1.2
		jar.add_child(jar.light)
		jar._process(0.0)
	return jar


## Le verre : un tour de potier de douze faces, et deux longs reflets.
static func _body() -> ArrayMesh:
	if _glass:
		return _glass
	var lp := LowPoly.new()
	lp.tone = 0.05
	var profile := [Vector2(0.0, -0.1), Vector2(0.078, -0.1), Vector2(0.088, -0.086), Vector2(0.088, 0.048), Vector2(0.071, 0.082), Vector2(0.071, 0.096)]
	for k in profile.size() - 1:
		var low: Vector2 = profile[k]
		var high: Vector2 = profile[k + 1]
		for i in 12:
			var a := Vector3(sin(TAU * i / 12.0), 0, cos(TAU * i / 12.0))
			var b := Vector3(sin(TAU * (i + 1) / 12.0), 0, cos(TAU * (i + 1) / 12.0))
			var shine := i in [1, 2, 7] and k == 2
			var color := Color(1, 1, 1, 0.45) if shine else Color(0.72, 0.9, 1.0, 0.22)
			lp.quad(a * low.x + Vector3.UP * low.y, b * low.x + Vector3.UP * low.y, b * high.x + Vector3.UP * high.y, a * high.x + Vector3.UP * high.y, Vector3.ZERO, color)
	_glass = lp.commit()
	_skin = ShaderMaterial.new()
	_skin.shader = Daylight.shader(GLASS)
	_glass.surface_set_material(0, _skin)
	return _glass


func _ready() -> void:
	Daylight.fit.call_deferred(_skin)


func _process(dt: float) -> void:
	if light:
		_time += dt
		light.light_energy = 1.7 + 0.22 * sin(_time * 1.9) + 0.12 * sin(_time * 5.1)
