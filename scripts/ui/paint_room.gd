class_name PaintRoom
extends Control
## L'atelier : mon personnage, bras en croix, un pinceau, des fleurs et une roue de couleurs.
## Un rond rouge montre sur lui ce que le pinceau va couvrir. Le pinceau peint la peau ; une
## fleur se pose sur la peau ou, si on le rhabille, sur ses habits. Glisser à côté le tourne.

signal closed

const WIDE := 380.0 ## Le panneau de gauche.
## Le rond rouge, dessiné sur le personnage par-dessus sa matière.
const RING := """shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back, shadows_disabled;
uniform vec3 spot;
uniform vec3 facing;
uniform float radius = 0.0;
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float far = distance(place, spot);
	float thin = max(0.0025, fwidth(far) * 1.5);
	float ring = smoothstep(thin * 1.6, thin * 0.8, abs(far - radius));
	vec3 out_way = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	ALBEDO = vec3(1.0, 0.05, 0.08);
	ALPHA = max(ring, far < radius ? 0.22 : 0.0) * step(0.02, dot(normalize(out_way), facing));
}"""
const ACROSS := Vector2(0.014, 0.1) ## Rayon du pinceau, du plus fin au plus large.

var easel: Easel
var wheel := ColorWheel.create(168)
var _hero: Hero
var _view := SubViewport.new()
var _frame := SubViewportContainer.new()
var _camera := Camera3D.new()
var _ring := ShaderMaterial.new()
var _planting := false ## Des fleurs, à la place du pinceau.
var _kind := 0
var _clad: Button
var _tools: Array[Button] = []
var _kinds: Button
var _ground := TriangleMesh.new() ## Tout ce qu'on voit de lui, là où tient une fleur.
var _owners := PackedVector2Array() ## Pour chacun de ses triangles : le morceau, et l'os.
var _held := -1 ## La fleur que l'on déplace.
var _size := HSlider.new()
var _rub: Button
var _back: Button
var _turn := 0.0
var _tilt := 0.05
var _near := 4.2
var _high := 0.95 ## Hauteur que regarde la caméra.
var _spinning := false
var _painting := false
var _at := Vector2.ZERO
var _fingers: Dictionary[int, Vector2] = {}


func setup(make_button: Callable) -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	var back := ColorRect.new()
	back.color = Color("0c1330")
	back.set_anchors_preset(PRESET_FULL_RECT)
	back.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(back)
	_frame.stretch = true
	_frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_frame.offset_left = WIDE
	_frame.mouse_default_cursor_shape = CURSOR_CROSS
	_frame.gui_input.connect(_on_view)
	add_child(_frame)
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.handle_input_locally = false
	_frame.add_child(_view)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color("1a2450")
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color("c8d4ff")
	air.environment.ambient_light_energy = 0.8
	_view.add_child(air)
	_camera.fov = 32
	_view.add_child(_camera)
	var lamp := DirectionalLight3D.new() # Avec la caméra : aucun côté dans l'ombre.
	lamp.light_color = Color("fff3e0")
	lamp.light_energy = 0.55 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.1
	lamp.rotation_degrees = Vector3(-25, 22, 0)
	_camera.add_child(lamp)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	box.offset_left = 32
	box.offset_top = 20
	box.offset_right = WIDE - 14
	box.offset_bottom = -12
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 7)
	add_child(box)
	_say(box, "Mon atelier", 26, Color("ffc25c"))
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 10)
	box.add_child(tools)
	for i in 2:
		var tool: Button = make_button.call(["Pinceau", "Fleurs"][i], 19)
		tool.custom_minimum_size = Vector2(145, 42)
		tool.pressed.connect(func() -> void: take(i == 1))
		tools.add_child(tool)
		_tools.append(tool)
	box.add_child(wheel)
	wheel.color = Color("d3122b")
	wheel.picked.connect(func(color: Color) -> void:
		_rub.button_pressed = false
		if easel:
			easel.color = color)
	_say(box, "Taille", 18)
	_size.min_value = 0.0
	_size.max_value = 1.0
	_size.step = 0.01
	_size.value = 0.36
	_size.custom_minimum_size = Vector2(300, 26)
	_size.value_changed.connect(func(_much: float) -> void:
		if easel:
			easel.radius = _across())
	box.add_child(_size)
	_kinds = make_button.call("", 18)
	_kinds.custom_minimum_size = Vector2(300, 42)
	_kinds.pressed.connect(func() -> void:
		_kind = (_kind + 1) % Bouquet.KINDS.size()
		_label())
	box.add_child(_kinds)
	_clad = GlowButton.create("Avec ses habits", 18, GlowButton.Kind.SWITCH)
	_clad.custom_minimum_size = Vector2(300, 42)
	_clad.toggled.connect(func(_on: bool) -> void:
		if easel:
			_model())
	box.add_child(_clad)
	_rub = GlowButton.create("Gomme", 19, GlowButton.Kind.SWITCH)
	_rub.custom_minimum_size = Vector2(300, 42)
	_rub.toggled.connect(func(on: bool) -> void:
		if easel:
			easel.erasing = on)
	box.add_child(_rub)
	var acts: Array[Array] = [["Annuler", _undo], ["Tout effacer", _wipe], ["Terminé", close]]
	for act: Array in acts:
		var button: Button = make_button.call(act[0], 19)
		button.custom_minimum_size = Vector2(300, 42)
		button.pressed.connect(act[1])
		box.add_child(button)
		if act[0] == acts[0][0]:
			_back = button
	_say(box, "Glisse à côté du personnage pour le tourner." + ("" if Game.touch else "\nMolette : se rapprocher."), 15)


func _say(box: Control, text: String, size: int, color := Color.WHITE) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.custom_minimum_size.x = 300
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	Fonts.glow(label)
	box.add_child(label)


func _across() -> float:
	return lerpf(ACROSS.x, ACROSS.y, _size.value) if not _planting else lerpf(Bouquet.SIZES.x, Bouquet.SIZES.y, _size.value)


## Le pinceau, ou les fleurs. Le pinceau ne peint que la peau : ses habits s'enlèvent.
func take(flowers: bool) -> void:
	_planting = flowers
	if easel:
		easel.radius = _across()
	_clad.set_pressed_no_signal(flowers and _clad.button_pressed)
	_label()
	if easel:
		_model()


func _label() -> void:
	for i in 2:
		_tools[i].modulate = Color.WHITE if (i == 1) == _planting else Color(1, 1, 1, 0.55)
	_kinds.visible = _planting
	_clad.visible = _planting
	_kinds.text = "Fleur : %s" % Bouquet.KINDS[_kind]


func open() -> void:
	var before := Paints.texture(Game.look[Look.PAINT])
	_ring.shader = Shader.new()
	_ring.shader.code = RING
	_label()
	_model(before.get_image() if before else null)
	easel.blooms = Paints.blooms(Game.look[Look.PAINT])
	_hero._bloom(easel.blooms)
	easel.erasing = _rub.button_pressed
	_turn = 0.0
	_tilt = 0.05
	_near = 4.2
	_high = 0.95
	visible = true


## Le personnage, avec ou sans ses habits, et la même peinture.
func _model(before: Image = null) -> void:
	if _hero:
		_hero.queue_free()
	var look := Net.look(Net.me())
	if not (_planting and _clad.button_pressed):
		for part: Array in Look.PLACES:
			look[part[1]] = 0
	_hero = Hero.create(look)
	_hero.process_mode = Node.PROCESS_MODE_DISABLED # Bras en croix, comme dans son modèle.
	_view.add_child(_hero)
	if easel == null:
		var skin: Array[Mesh] = []
		for part in _hero._skins:
			if str(part.name) in Hero.FLESH:
				skin.append(part.mesh)
		easel = Easel.new(skin, _hero._way)
		easel.resume(before)
	easel.color = wheel.color
	easel.radius = _across()
	for part in _hero._skins:
		var coat := part.get_surface_override_material(0).duplicate() as Material
		if str(part.name) in Hero.FLESH:
			(coat as ShaderMaterial).set_shader_parameter("paint", easel.texture)
			(coat as ShaderMaterial).set_shader_parameter("painted", 1.0)
			(coat as ShaderMaterial).set_shader_parameter("marks", load(Hero.MARKS))
			(coat as ShaderMaterial).set_shader_parameter("marked", 1.0)
		coat.next_pass = _ring
		part.set_surface_override_material(0, coat)
	_hero._bloom(easel.blooms)
	_survey()


## Relève tous les triangles visibles, et l'os qui porte chacun.
func _survey() -> void:
	var corners := PackedVector3Array()
	_owners.clear()
	for part in _hero.pieces():
		var number := Bouquet.PARTS.find(str(part.name))
		if number < 0:
			continue
		for i in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(i)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var each := bones.size() / verts.size()
			var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for t in range(0, order.size(), 3):
				for k in 3:
					corners.append(_hero._way * verts[order[t + k]])
				var from := order[t] * each
				var best := 0
				for k in each:
					if weights[from + k] > weights[from + best]:
						best = k
				var bind := bones[from + best]
				var bone := part.skin.get_bind_bone(bind)
				if bone < 0:
					bone = _hero._bones.find_bone(part.skin.get_bind_name(bind))
				_owners.append(Vector2(number, bone))
	_ground = TriangleMesh.new()
	_ground.create_from_faces(corners)


func _undo() -> void:
	easel.undo()
	_hero._bloom(easel.blooms)


func _wipe() -> void:
	easel.wipe()
	_hero._bloom(easel.blooms)


## Garde la peinture et referme.
func close() -> void:
	if not visible:
		return
	visible = false
	easel.lift()
	easel.refresh()
	Game.look[Look.PAINT] = Paints.keep(easel.image, easel.blooms)
	Game.save_settings()
	_hero.queue_free()
	_hero = null
	easel = null
	closed.emit()


## Pose une fleur, prend celle qui est là pour la déplacer, ou l'enlève à la gomme.
func plant(skin: Dictionary) -> void:
	var near := -1
	var at: Vector3 = _hero._way.affine_inverse() * (skin.position as Vector3)
	for i in easel.blooms.size():
		var gap: float = (easel.blooms[i][Bouquet.AT] as Vector3).distance_to(at) * Hero.TALL
		if gap < easel.blooms[i][Bouquet.SIZE] * 0.6 and (near < 0 or gap < (easel.blooms[near][Bouquet.AT] as Vector3).distance_to(at) * Hero.TALL):
			near = i
	if easel.erasing:
		if near >= 0:
			easel.remember()
			easel.blooms.remove_at(near)
			_hero._bloom(easel.blooms)
		return
	if near < 0 and easel.blooms.size() >= Bouquet.MOST:
		return
	easel.remember()
	if near < 0:
		easel.blooms.append(Bouquet.one(0, 0, at, Vector3.UP, randf() * TAU, _across(), _kind, wheel.color))
		near = easel.blooms.size() - 1
	_held = near
	_carry(skin)


func _carry(skin: Dictionary) -> void:
	var flower := easel.blooms[_held]
	var back := _hero._way.affine_inverse()
	var owner := _owners[skin.face_index]
	flower[Bouquet.PART] = int(owner.x)
	flower[Bouquet.BONE] = int(owner.y)
	flower[Bouquet.AT] = back * (skin.position as Vector3)
	flower[Bouquet.OUT] = (back.basis * (skin.normal as Vector3)).normalized()
	_hero._bloom(easel.blooms)


func _on_view(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click:
		if click.button_index == MOUSE_BUTTON_WHEEL_UP and click.pressed:
			zoom(-0.3, click.position)
		elif click.button_index == MOUSE_BUTTON_WHEEL_DOWN and click.pressed:
			zoom(0.3, click.position)
		elif click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if not click.pressed:
				_painting = false
				_spinning = false
				_held = -1
				easel.lift()
			else:
				_at = click.position
				var skin := _under(_at)
				if click.button_index == MOUSE_BUTTON_LEFT and not skin.is_empty():
					if _planting:
						plant(skin)
					else:
						_painting = true
						easel.touch(skin.position, skin.normal)
				else:
					_spinning = true
	elif event is InputEventScreenTouch:
		if event.pressed:
			_fingers[event.index] = event.position
		else:
			_fingers.erase(event.index)
	elif event is InputEventScreenDrag and _fingers.size() == 2:
		# Deux doigts : se rapprocher et monter.
		var other: Vector2 = _fingers[_fingers.keys().filter(func(one: int) -> bool: return one != event.index)[0]]
		zoom((_fingers.get(event.index, event.position).distance_to(other) - event.position.distance_to(other)) * 0.008, _at)
		_high = clampf(_high + event.relative.y * 0.0012 * _near, 0.1, 1.8)
		_fingers[event.index] = event.position
		_painting = false
		_held = -1
		easel.lift()
	elif event is InputEventMouseMotion:
		_at = event.position
		if _spinning and _fingers.size() < 2:
			_turn -= event.relative.x * 0.009
			_tilt = clampf(_tilt + event.relative.y * 0.006, -1.2, 1.2)
	_frame.accept_event()


## Se rapproche de ce que montre la souris.
func zoom(much: float, at: Vector2) -> void:
	var before := _near
	_near = clampf(_near + much, 1.3, 5.0)
	var lift := (0.5 - at.y / maxf(_frame.size.y, 1.0)) * tan(deg_to_rad(_camera.fov / 2.0)) * 2.0
	_high = clampf(_high + lift * (before - _near), 0.1, 1.8)


## Où ce point de l'écran touche le personnage : sa peau, ou tout ce qu'on voit de lui
## quand on pose des fleurs.
func _under(at: Vector2) -> Dictionary:
	if easel == null:
		return {}
	var from := _camera.project_ray_origin(at)
	var way := _camera.project_ray_normal(at)
	return _ground.intersect_ray(from, way) if _planting else easel.hit(from, way)


func _process(dt: float) -> void:
	if not visible or easel == null:
		return
	var way := Basis.from_euler(Vector3(-_tilt, _turn + PI, 0)) * Vector3.BACK
	_camera.look_at_from_position(Vector3(0, _high, 0) + way * _near, Vector3(0, _high, 0))
	var skin := _under(_at)
	var shown := not skin.is_empty() and not _spinning
	_ring.set_shader_parameter("radius", (easel.radius if _held < 0 else float(easel.blooms[_held][Bouquet.SIZE])) if shown else 0.0)
	if shown:
		_ring.set_shader_parameter("spot", skin.position)
		_ring.set_shader_parameter("facing", skin.normal)
		if _painting:
			easel.drag(skin.position, skin.normal)
		elif _held >= 0:
			_carry(skin)
	easel.refresh()
	_back.disabled = not easel.can_undo()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
