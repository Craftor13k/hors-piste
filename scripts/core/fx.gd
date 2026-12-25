class_name Fx
extends RefCounted
## Particules : gerbes de neige, buée, fumée, flocons.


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
	p.amount = maxi(1, amount / 2 if Game.low_quality else amount)
	p.lifetime = lifetime
	p.color = color
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p


static var _puff: StandardMaterial3D
static var _chunk: StandardMaterial3D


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


static func _chunk_material() -> StandardMaterial3D:
	if _chunk == null:
		_chunk = StandardMaterial3D.new()
		_chunk.vertex_color_use_as_albedo = true
		_chunk.emission_enabled = true
		_chunk.emission = Color(0.12, 0.14, 0.2)
	return _chunk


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
		bits.explosiveness = 1.0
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
