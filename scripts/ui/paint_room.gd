class_name PaintRoom
extends Control
## L'atelier : mon personnage, bras en croix et sans accessoires, un pinceau et une roue de
## couleurs. Peindre commence sur lui ; glisser à côté le fait tourner.

signal closed

const WIDE := 380.0 ## Le panneau de gauche.
const ACROSS := Vector2(0.014, 0.1) ## Rayon du pinceau, du plus fin au plus large.

var easel: Easel
var wheel := ColorWheel.create(236)
var _hero: Hero
var _view := SubViewport.new()
var _frame := SubViewportContainer.new()
var _camera := Camera3D.new()
var _brush := Node3D.new()
var _hairs: MeshInstance3D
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
	_view.add_child(_brush)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	box.offset_left = 32
	box.offset_top = 20
	box.offset_right = WIDE - 14
	box.offset_bottom = -12
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 9)
	add_child(box)
	_say(box, "Peindre mon skin", 26, Color("ffc25c"))
	box.add_child(wheel)
	wheel.color = Color("d3122b")
	wheel.picked.connect(func(color: Color) -> void:
		_rub.button_pressed = false
		if easel:
			easel.color = color
		_make_brush())
	_say(box, "Taille du pinceau", 18)
	_size.min_value = 0.0
	_size.max_value = 1.0
	_size.step = 0.01
	_size.value = 0.36
	_size.custom_minimum_size = Vector2(300, 26)
	_size.value_changed.connect(func(_much: float) -> void:
		if easel:
			easel.radius = _across()
		_make_brush())
	box.add_child(_size)
	_rub = GlowButton.create("Gomme", 19, GlowButton.Kind.SWITCH)
	_rub.custom_minimum_size = Vector2(300, 44)
	_rub.toggled.connect(func(on: bool) -> void:
		if easel:
			easel.erasing = on
		_make_brush())
	box.add_child(_rub)
	var acts: Array[Array] = [["Annuler le dernier coup", func() -> void: easel.undo()], ["Tout effacer", func() -> void: easel.wipe()], ["Terminé", close]]
	for act: Array in acts:
		var button: Button = make_button.call(act[0], 19)
		button.custom_minimum_size = Vector2(300, 44)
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
	return lerpf(ACROSS.x, ACROSS.y, _size.value)


func open() -> void:
	var look := Net.look(Net.me())
	for part: Array in Look.PLACES:
		look[part[1]] = 0
	_hero = Hero.create(look)
	_hero.process_mode = Node.PROCESS_MODE_DISABLED # Bras en croix, comme dans son modèle.
	_view.add_child(_hero)
	var skin: Array[Mesh] = []
	for part in _hero._skins:
		if str(part.name) in Hero.FLESH:
			skin.append(part.mesh)
	easel = Easel.new(skin, _hero._way)
	var before := Paints.texture(Game.look[Look.PAINT])
	if before:
		easel.resume(before.get_image())
	for part in _hero._skins:
		if str(part.name) in Hero.FLESH:
			var coat := _hero._fabric(str(part.name)).duplicate() as ShaderMaterial
			coat.set_shader_parameter("paint", easel.texture)
			coat.set_shader_parameter("painted", 1.0)
			part.set_surface_override_material(0, coat)
	easel.color = wheel.color
	easel.radius = _across()
	easel.erasing = _rub.button_pressed
	_turn = 0.0
	_tilt = 0.05
	_near = 4.2
	_high = 0.95
	_make_brush()
	visible = true


## Garde la peinture et referme.
func close() -> void:
	if not visible:
		return
	visible = false
	easel.lift()
	easel.refresh()
	Game.look[Look.PAINT] = Paints.keep(easel.image)
	Game.save_settings()
	_hero.queue_free()
	_hero = null
	easel = null
	closed.emit()


## Un manche, une virole, et des poils de la couleur choisie.
func _make_brush() -> void:
	for old in _brush.get_children():
		old.queue_free()
	if easel == null:
		return
	var r := easel.radius
	var stick := LowPoly.new()
	stick.cyl(r * 0.62, r * 0.62, 0.05, Vector3(0, r * 1.9 + 0.025, 0), Color("c9b06a"), 10)
	stick.cyl(0.006, minf(r * 0.5, 0.02), 0.34, Vector3(0, r * 1.9 + 0.22, 0), Color("7a4a26"), 8)
	stick.node(_brush)
	var hair := LowPoly.new()
	var tint := Color("f0c0c8") if easel.erasing else easel.color
	hair.cyl(r * 0.62, r * 0.8, r * 1.1, Vector3(0, r * 1.35, 0), tint.darkened(0.12), 10)
	hair.cyl(r * 0.8, r * 0.45, r * 0.8, Vector3(0, r * 0.4, 0), tint, 10)
	_hairs = hair.node(_brush)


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
				easel.lift()
			else:
				_at = click.position
				var skin := _under(_at)
				if click.button_index == MOUSE_BUTTON_LEFT and not skin.is_empty():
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


func _under(at: Vector2) -> Dictionary:
	return easel.hit(_camera.project_ray_origin(at), _camera.project_ray_normal(at)) if easel else {}


func _process(dt: float) -> void:
	if not visible or easel == null:
		return
	var way := Basis.from_euler(Vector3(-_tilt, _turn + PI, 0)) * Vector3.BACK
	_camera.look_at_from_position(Vector3(0, _high, 0) + way * _near, Vector3(0, _high, 0))
	var skin := _under(_at)
	_brush.visible = not skin.is_empty() and not _spinning
	if _brush.visible:
		if _painting:
			easel.drag(skin.position, skin.normal, dt)
		_hold(skin.position, skin.normal)
	easel.settle(dt)
	_back.disabled = not easel.can_undo()


## Le pinceau penche vers la main, et ses poils s'écrasent et traînent derrière.
func _hold(at: Vector3, out: Vector3) -> void:
	var lean := (out + _camera.basis.x * 0.45 + _camera.basis.y * 0.35 + _camera.basis.z * 0.5).normalized()
	_brush.transform = Transform3D(Basis(Quaternion(Vector3.UP, lean)), at if not easel.down else easel.tip.lerp(at, 0.6))
	if _hairs:
		var drag := _brush.basis.inverse() * easel.bend
		var flat := easel.press if easel.down else 0.0
		_hairs.transform = Transform3D(Basis(Vector3(1.0 + 0.35 * flat, 0, 0), Vector3(drag.x / easel.radius * 0.4, 1.0 - 0.25 * flat, drag.z / easel.radius * 0.4), Vector3(0, 0, 1.0 + 0.35 * flat)), Vector3(-drag.x, 0, -drag.z) * 0.7)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
