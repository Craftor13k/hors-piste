class_name Fx
extends RefCounted
## Particules : gerbes de neige, buée, fumée, flocons.

## Tout part d'un coup, ou presque : à 1, Godot laisse les particules au centre du décor.
const BURST := 0.95


static func _particles(parent: Node3D, amount: int, lifetime: float, size: float, color: Color, soft := false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	if soft:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size
		quad.material = _puff_material()
		p.mesh = quad
	else:
		var chunk := BoxMesh.new()
		chunk.size = Vector3.ONE * size
		chunk.material = _chunk_material()
		p.mesh = chunk
	p.amount = maxi(1, amount / 4 if Game.quality == Quality.Mode.LOW else (amount / 2 if Game.low_quality else amount))
	p.lifetime = lifetime
	p.color = color
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p


static var _puff: StandardMaterial3D
static var _chunk: ShaderMaterial


static func _puff_material() -> StandardMaterial3D:
	if _puff == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 0.9))
		gradient.set_color(1, Color(1, 1, 1, 0))
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(0.95, 0.5)
		texture.width = 32
		texture.height = 32
		_puff = StandardMaterial3D.new()
		_puff.albedo_texture = texture
		_puff.vertex_color_use_as_albedo = true
		_puff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_puff.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_puff.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		# Sans cela, les particules en attente (taille nulle) s'affichent en grand.
		_puff.billboard_keep_scale = true
	return _puff


## Flocons et éclats. Ils ne marquent pas leur distance : l'encrage (Ink) ferait de
## chaque flocon un point noir.
const CHUNK := """shader_type spatial;
render_mode unshaded, depth_draw_never;
//DAYLIGHT
void fragment() {
	ALBEDO = COLOR.rgb * (0.45 + 0.65 * daylight(NORMAL, VIEW_MATRIX));
	ALPHA = COLOR.a;
}"""


static func _chunk_material() -> ShaderMaterial:
	if _chunk == null:
		_chunk = ShaderMaterial.new()
		_chunk.shader = Daylight.shader(CHUNK)
	Daylight.fit(_chunk)
	return _chunk


static var _star: StandardMaterial3D


## Une étoile à quatre branches, dessinée par le code.
static func _star_material() -> StandardMaterial3D:
	if _star == null:
		var picture := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for x in 64:
			for y in 64:
				var a := absf(x - 31.5) / 32.0
				var b := absf(y - 31.5) / 32.0
				var arms := pow(1.0 - a, 2.0) * exp(-b * 30.0) + pow(1.0 - b, 2.0) * exp(-a * 30.0)
				picture.set_pixel(x, y, Color(1, 1, 1, clampf(arms + exp(-(a * a + b * b) * 34.0), 0.0, 1.0)))
		_star = _puff_material().duplicate()
		_star.albedo_texture = ImageTexture.create_from_image(picture)
		_star.disable_fog = true
	return _star


## Étincelles jaunes et orange qui naissent et s'éteignent sur place.
static func sparkle(parent: Node3D, amount: int, half: Vector3, lifetime := 0.9) -> CPUParticles3D:
	var p := _particles(parent, amount, lifetime, 0.2, Color.WHITE, true)
	(p.mesh as QuadMesh).material = _star_material()
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = half
	p.local_coords = true
	p.gravity = Vector3.ZERO
	p.angle_min = -25.0
	p.angle_max = 25.0
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.0
	p.lifetime_randomness = 0.4
	var life := Curve.new()
	life.add_point(Vector2(0, 0))
	life.add_point(Vector2(0.3, 1))
	life.add_point(Vector2(1, 0))
	p.scale_amount_curve = life
	var colors := Gradient.new()
	colors.set_color(0, Color(1.7, 0.5, 0.02))
	colors.set_color(1, Color(2.0, 1.75, 0.6))
	colors.add_point(0.6, Color(1.9, 1.05, 0.06))
	p.color_initial_ramp = colors
	return p


const AROUND := 0.6


## Coup critique : des étoiles et des éclats rouges jaillissent de la cible.
static func critical(parent: Node3D, at: Vector3) -> void:
	var stars := sparkle(parent, 30, Vector3.ZERO, 0.8)
	stars.scale_amount_min = 1.4
	stars.scale_amount_max = 3.2
	stars.initial_velocity_min = 1.2
	stars.initial_velocity_max = 3.4
	var reds := Gradient.new()
	reds.set_color(0, Color(1.7, 0.02, 0.03))
	reds.set_color(1, Color(2.0, 0.28, 0.22))
	stars.color_initial_ramp = reds
	var bits := _particles(parent, 26, 0.75, 0.08, Color("ff1f1a"))
	bits.scale_amount_curve = _shrink()
	bits.initial_velocity_min = 2.5
	bits.initial_velocity_max = 5.5
	bits.gravity = Vector3(0, -9, 0)
	for p: CPUParticles3D in [stars, bits]:
		p.add_to_group("critical")
		# Autour du corps : dedans, il les cacherait.
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
		p.emission_sphere_radius = AROUND
		p.global_position = at
		p.direction = Vector3.UP
		p.spread = 100
		p.one_shot = true
		p.explosiveness = BURST
		p.emitting = true
		p.finished.connect(p.queue_free)


static func _shrink() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	return curve


static func _fade(peak: float) -> Gradient:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, peak))
	gradient.set_color(1, Color(1, 1, 1, 0))
	return gradient


## Neige soulevée par les skis ou la motoneige ; activer avec emitting.
static func spray(parent: Node3D, amount := 22, power := 1.0) -> CPUParticles3D:
	var p := _particles(parent, amount, 0.7, 0.075 * power, Color("f4faff"))
	p.position = Vector3(0, 0.08, 0.5)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.28 * power, 0.02, 0.3)
	p.direction = Vector3(0, 0.75, 0.65)
	p.spread = 38
	p.initial_velocity_min = 1.4 * power
	p.initial_velocity_max = 3.4 * power
	p.gravity = Vector3(0, -7, 0)
	p.scale_amount_curve = _shrink()
	p.emitting = false
	return p


## Lambeaux de nuage arrachés par une aile.
static func wisps(parent: Node3D) -> CPUParticles3D:
	var p := _particles(parent, 26, 1.3, 2.4, Color("dbe6ff"), true)
	p.position = Vector3(0, 2.2, 1.5)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(4.6, 0.3, 0.4)
	p.direction = Vector3.BACK
	p.spread = 12
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 2.0
	p.gravity = Vector3.ZERO
	p.color_ramp = _fade(0.5)
	p.emitting = false
	return p


## Explosion de neige unique, qui se supprime toute seule.
static func burst(parent: Node3D, pos: Vector3) -> void:
	var p := _particles(parent, 30, 0.9, 0.11, Color("f4faff"))
	p.position = pos + Vector3.UP * 0.4
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 75
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -9, 0)
	p.scale_amount_curve = _shrink()
	p.emitting = true
	p.finished.connect(p.queue_free)


## Explosion d'une motoneige : éclair, flammes, fumée noire et neige.
static func explosion(parent: Node3D, pos: Vector3) -> void:
	burst(parent, pos)
	for spec: Array in [[44, 0.9, 0.24, Color("ff9a2e"), 13.0], [26, 1.3, 0.2, Color("2a2e36"), 9.0]]:
		var bits := _particles(parent, spec[0], spec[1], spec[2], spec[3])
		bits.position = pos + Vector3.UP * 0.6
		bits.one_shot = true
		bits.explosiveness = BURST
		bits.direction = Vector3.UP
		bits.spread = 85
		bits.initial_velocity_min = 3.0
		bits.initial_velocity_max = spec[4]
		bits.gravity = Vector3(0, -11, 0)
		bits.scale_amount_curve = _shrink()
		bits.emitting = true
		bits.finished.connect(bits.queue_free)
	var cloud := _particles(parent, 18, 2.2, 2.6, Color("3c3f49"), true)
	cloud.position = pos + Vector3.UP
	cloud.one_shot = true
	cloud.explosiveness = 0.9
	cloud.direction = Vector3.UP
	cloud.spread = 60
	cloud.initial_velocity_min = 1.0
	cloud.initial_velocity_max = 3.5
	cloud.gravity = Vector3(0, 1.2, 0)
	cloud.color_ramp = _fade(0.8)
	cloud.emitting = true
	cloud.finished.connect(cloud.queue_free)
	var flash := OmniLight3D.new()
	flash.light_color = Color("ffab4a")
	flash.light_energy = 14.0
	flash.omni_range = 26
	flash.position = pos + Vector3.UP * 2.0
	parent.add_child(flash)
	var tween := flash.create_tween()
	tween.tween_property(flash, "light_energy", 0.0, 0.7)
	tween.tween_callback(flash.queue_free)


## Buée d'une expiration ; relancer avec restart().
static func breath(parent: Node3D, pos: Vector3) -> CPUParticles3D:
	var p := _particles(parent, 14, 1.7, 0.34, Color(0.86, 0.92, 1.0, 1.0), true)
	p.position = pos
	p.one_shot = true
	p.explosiveness = 0.55
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.03
	p.direction = Vector3(0, 0.12, -1)
	p.spread = 14
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 0.8
	p.gravity = Vector3(0, 0.16, 0)
	var grow := Curve.new()
	grow.max_value = 2.0
	grow.add_point(Vector2(0, 0.2))
	grow.add_point(Vector2(1, 1.5))
	p.scale_amount_curve = grow
	p.color_ramp = _fade(0.16)
	p.emitting = false
	return p


## Poussière au ras du sol, qui gonfle et s'efface ; activer avec emitting.
static func dust(parent: Node3D, amount: int, lifetime: float, size: float) -> CPUParticles3D:
	var p := _particles(parent, amount, lifetime, size, Color.WHITE, true)
	p.position.y = 0.08
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.2, 0.03, 0.2)
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.9
	p.gravity = Vector3(0, 0.15, 0)
	p.angle_max = 360.0
	p.scale_amount_min = 0.6
	p.lifetime_randomness = 0.3
	var grow := Curve.new()
	grow.max_value = 2.0
	grow.add_point(Vector2(0, 0.8))
	grow.add_point(Vector2(1, 1.8))
	p.scale_amount_curve = grow
	# Franche d'abord, comme dans une bande dessinée, puis elle se dissipe.
	var ramp := _fade(1.0)
	ramp.add_point(0.5, Color(1, 1, 1, 0.8))
	p.color_ramp = ramp
	p.emitting = false
	return p


static func smoke(parent: Node3D, pos: Vector3) -> CPUParticles3D:
	var p := _particles(parent, 16, 6.0, 1.5, Color("cfd6e2"), true)
	p.position = pos
	p.direction = Vector3(0.25, 1, 0)
	p.spread = 9
	p.initial_velocity_min = 0.7
	p.initial_velocity_max = 1.2
	p.gravity = Vector3(0.12, 0.05, 0)
	p.color_ramp = _fade(0.3)
	p.preprocess = 6.0
	return p


static func embers(parent: Node3D, pos: Vector3) -> CPUParticles3D:
	var p := _particles(parent, 14, 1.4, 0.05, Color("ffb03a"))
	p.position = pos
	p.direction = Vector3.UP
	p.spread = 22
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 0.4, 0)
	p.scale_amount_curve = _shrink()
	return p


## Poudreuse que le vent fait courir au ras du sol ; activer avec emitting.
static func powder(parent: Node3D) -> CPUParticles3D:
	var p := _particles(parent, 60, 1.9, 1.0, Color("eaf4ff"), true)
	var quad := p.mesh as QuadMesh
	quad.size = Vector2(3.4, 0.5)
	quad.material = _puff_material().duplicate()
	# De près, on verrait des taches au lieu d'un voile.
	quad.material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	quad.material.distance_fade_min_distance = 2.0
	quad.material.distance_fade_max_distance = 8.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(15, 0.1, 16)
	p.direction = Vector3.RIGHT
	p.spread = 2
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 9.0
	p.gravity = Vector3(0, 0.08, 0)
	p.scale_amount_min = 0.5
	var grow := Curve.new()
	grow.max_value = 2.0
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.5))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.35, Color(1, 1, 1, 0.3))
	p.color_ramp = fade
	p.emitting = false
	return p


## De grandes nuées qui rampent au sol : de la neige dehors, de la poussière dedans.
static func drift(parent: Node3D, color: Color, wide: float, amount: int, solid: float) -> CPUParticles3D:
	var p := _particles(parent, amount, 7.0, 1.0, color, true)
	var quad := p.mesh as QuadMesh
	quad.size = Vector2(wide, wide * 0.42)
	# Blanches et bleutées mêlées : sur la neige, une nuée toute blanche ne se voit pas.
	p.color = Color.WHITE
	var tones := Gradient.new()
	tones.set_color(0, color)
	tones.set_color(1, color.darkened(0.25).lerp(Color("7fa0d6"), 0.6 if color.b >= color.r else 0.0))
	p.color_initial_ramp = tones
	quad.material = _puff_material().duplicate()
	quad.material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	quad.material.distance_fade_min_distance = 0.8
	quad.material.distance_fade_max_distance = wide * 1.3
	# Elles se fondent dans le sol au lieu d'y être tranchées net.
	quad.material.proximity_fade_enabled = true
	quad.material.proximity_fade_distance = wide * 0.07
	p.preprocess = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(wide * 2.3, wide * 0.05, wide * 2.3)
	p.direction = Vector3.RIGHT
	p.spread = 14
	p.initial_velocity_min = wide * 0.1
	p.initial_velocity_max = wide * 0.35
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var grow := Curve.new()
	grow.max_value = 2.0
	grow.add_point(Vector2(0, 0.6))
	grow.add_point(Vector2(1, 1.5))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, solid))
	fade.add_point(0.7, Color(1, 1, 1, solid))
	p.color_ramp = fade
	return p


static func snowfall(parent: Node3D, amount := 220) -> CPUParticles3D:
	var p := _particles(parent, amount, 5.0, 0.05, Color.WHITE)
	p.preprocess = 5.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(18, 1, 18)
	p.position.y = 9
	p.direction = Vector3(0.3, -1, 0)
	p.gravity = Vector3(0, -0.6, 0)
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.2
	return p
