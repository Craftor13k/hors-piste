class_name Ribbon
extends MeshInstance3D
## Traînée de vent : un ruban pâle qui suit un point de son parent, ondule et
## s'efface derrière lui.

const LIFE := 0.9
const TURMOIL := 0.7 ## Dérive des vieux points, en m/s.
const CLOSE := 9.0 ## Plus près de l'œil, le ruban s'efface au lieu de barrer la vue.

static var _skins: Dictionary[bool, StandardMaterial3D] = {}

var strength := 1.0 ## 0 : aucun nouveau point.
var tip := Vector3.ZERO ## Le point suivi, dans le repère du parent.
var tint := Color(0.93, 0.97, 1.0, 0.6)
var _width := 0.2
var _life := LIFE
var _day := false
var _points: Array[Array] = [] ## [endroit, dérive, âge, force]
var _strip := ImmediateMesh.new()
var _count := 0


## day : au soleil, il lui faut des bords bleus pour se voir sur la neige.
static func create(parent: Node3D, at: Vector3, width: float, life := LIFE, day := false) -> Ribbon:
	var ribbon := Ribbon.new()
	ribbon.tip = at
	ribbon._width = width
	ribbon._life = life
	ribbon._day = day
	parent.add_child(ribbon)
	return ribbon


static func skin(day: bool) -> StandardMaterial3D:
	if _skins.has(day):
		return _skins[day]
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_fog = day
	material.render_priority = SunShafts.PRIORITY + 1 if day else 0
	# Des bords fondus : c'est de l'air, pas du tissu.
	var rim := Color(0.3, 0.52, 0.92) if day else Color(0.86, 0.93, 1.0)
	var across := Gradient.new()
	across.offsets = PackedFloat32Array([0.0, 0.3, 0.45, 0.55, 0.7, 1.0])
	across.colors = PackedColorArray([Color(rim, 0.0), Color(rim, 0.6), Color.WHITE, Color.WHITE, Color(rim, 0.6), Color(rim, 0.0)])
	var soft := GradientTexture2D.new()
	soft.gradient = across
	soft.width = 32
	soft.height = 1
	material.albedo_texture = soft
	_skins[day] = material
	return material


func _ready() -> void:
	top_level = true
	mesh = _strip
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = skin(_day)


## Oublie le ruban, par exemple après une téléportation.
func cut() -> void:
	_points.clear()
	_strip.clear_surfaces()


func length() -> int:
	return _points.size()


func _physics_process(dt: float) -> void:
	for point in _points:
		point[0] += point[1] * dt
		point[2] += dt
	while not _points.is_empty() and _points[0][2] > _life:
		_points.pop_front()
	var parent := get_parent() as Node3D
	if not is_visible_in_tree():
		cut()
		return
	global_transform = Transform3D.IDENTITY
	var here := parent.global_transform * tip
	var last: Vector3 = _points[-1][0] if not _points.is_empty() else here
	if last.distance_to(here) > 12.0:
		cut()
	_count += 1
	if strength > 0.0 and (_points.is_empty() or last.distance_to(here) > 0.03) and not (Game.low_quality and _count % 2 == 0):
		var drift := Vector3(sin(_count * 0.21 + _width * 90.0), cos(_count * 0.17), sin(_count * 0.13)) * TURMOIL * _width * 3.0
		_points.append([here, drift, 0.0, strength])
	_draw_strip(here)


## Le ruban fait toujours face à la caméra ; il est plus large au milieu.
func _draw_strip(here: Vector3) -> void:
	_strip.clear_surfaces()
	var view := get_viewport().get_camera_3d()
	if view == null or _points.size() < 3:
		return
	_strip.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _points.size():
		var at: Vector3 = _points[i][0]
		var next: Vector3 = _points[i + 1][0] if i + 1 < _points.size() else here
		var before: Vector3 = _points[i - 1][0] if i > 0 else at
		var side := (next - before).cross(view.global_position - at).normalized()
		var age: float = _points[i][2] / _life
		var breadth := side * _width * (0.35 + 1.05 * sin(PI * clampf(age * 1.15, 0.0, 1.0)))
		var near := smoothstep(0.6, CLOSE, at.distance_to(view.global_position))
		_strip.surface_set_color(Color(tint, tint.a * _points[i][3] * (1.0 - age) * minf(1.0, age * 7.0 + 0.15) * near))
		_strip.surface_set_uv(Vector2(0.0, 0.5))
		_strip.surface_add_vertex(at + breadth)
		_strip.surface_set_uv(Vector2(1.0, 0.5))
		_strip.surface_add_vertex(at - breadth)
	_strip.surface_end()
