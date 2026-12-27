class_name Beams
extends Node3D
## Les phares d'un véhicule : de vraies lampes, assez fortes pour éclairer seules une
## route dans la nuit noire, leur halo, et les feux rouges derrière. Elles brillent vers
## -Z. Rien n'est calculé tant qu'elles sont éteintes.

signal flicked(on: bool)

const REACH := 95.0
const WARM := Color("fff0d2")
const REAR := Color("ff2a1a")

static var _halo: ImageTexture
static var _veils: Dictionary[Color, StandardMaterial3D] = {}

var on := false:
	set(value):
		if value != on:
			on = value
			_show()
			flicked.emit(on)
var _front: Array[Vector3] = []
var _back: Array[Vector3] = []


## front et back : où sont les lampes, dans mon repère.
static func create(front: Array[Vector3], back: Array[Vector3] = []) -> Beams:
	var beams := Beams.new()
	beams._front = front
	beams._back = back
	return beams


func _show() -> void:
	visible = on
	if not on or get_child_count() > 0:
		return
	var middle := Vector3.ZERO
	for at in _front:
		middle += at / _front.size()
		_flare(at + Vector3.FORWARD * 0.05, 0.75, WARM)
	for at in _back:
		_flare(at + Vector3.BACK * 0.05, 0.4, REAR)
	# Une longue portée devant, et une lueur large au ras du capot.
	var light := Game.low_quality or Game.on_web
	_spot(middle + Vector3.FORWARD * 0.6, REACH, 27.0, 40.0, -0.03, not light)
	if not light:
		_spot(middle + Vector3.FORWARD * 0.6, 34.0, 52.0, 4.5, -0.12, false)


func _spot(at: Vector3, reach: float, wide: float, power: float, tilt: float, shadows: bool) -> void:
	var spot := SpotLight3D.new()
	spot.position = at
	spot.rotation.x = tilt
	spot.light_color = WARM
	spot.light_energy = power
	spot.spot_range = reach
	spot.spot_attenuation = 1.15 # La lumière faiblit avec la distance, comme une vraie.
	spot.spot_angle = wide
	spot.spot_angle_attenuation = 0.75
	spot.shadow_enabled = shadows
	spot.shadow_bias = 0.08
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = 130.0
	spot.distance_fade_length = 40.0
	add_child(spot)


func _flare(at: Vector3, size: float, tint: Color) -> void:
	if _halo == null:
		var fade := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var far := clampf(1.0 - Vector2(x - 31.5, y - 31.5).length() / 31.5, 0.0, 1.0)
				fade.set_pixel(x, y, Color(1, 1, 1, clampf(pow(far, 2.4) + smoothstep(0.72, 0.86, far), 0.0, 1.0)))
		_halo = ImageTexture.create_from_image(fade)
	if not _veils.has(tint):
		var veil := StandardMaterial3D.new()
		veil.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		veil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		veil.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		veil.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		veil.albedo_texture = _halo
		veil.albedo_color = tint
		veil.disable_fog = true
		_veils[tint] = veil
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var shown := MeshInstance3D.new()
	shown.mesh = quad
	shown.material_override = _veils[tint]
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.position = at
	add_child(shown)
