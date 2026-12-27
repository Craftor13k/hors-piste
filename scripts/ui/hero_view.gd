class_name HeroView
extends SubViewportContainer
## Mon personnage, à droite du menu pause. Un clic ouvre le vestiaire ; glisser le
## fait tourner.

signal clicked

const SPIN := 0.011 ## Radians par pixel.
const STILL := 8.0 ## En dessous, en pixels, c'est un clic et non un glissement.
const FACE := PI + 0.35 ## Tourné vers nous, de trois quarts.

const MIDDLE := 0.93 ## Hauteur de son milieu, du bas des chaussures au haut du bonnet.

var figure: Figure
var greeting := true ## Survolé, il salue et s'entoure de lumière.
var turn := 0.0
var _speed := 0.0
var _held := false
var _slid := 0.0
var armored := false ## Avec l'armure qu'on porte.
var near := 26.0 ## Champ de la caméra : plus petit, on le voit de plus près.
var _view := SubViewport.new()


func _ready() -> void:
	stretch = true
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	visible = false
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.handle_input_locally = false
	add_child(_view)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_CLEAR_COLOR
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color("a9bcf0")
	air.environment.ambient_light_energy = 0.75
	_view.add_child(air)
	var lamp := DirectionalLight3D.new()
	lamp.light_color = Color("fff0d8")
	lamp.light_energy = 0.55 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.3
	lamp.rotation_degrees = Vector3(-32, 28, 0)
	_view.add_child(lamp)
	var camera := Camera3D.new()
	camera.fov = near
	# Dans l'inventaire, sa tête dépasse du cadre ; ailleurs, il est au milieu.
	camera.position = Vector3(0, 1.08 if armored else MIDDLE, 5.4)
	_view.add_child(camera)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			turn = 0.0
			_speed = 0.0
			dress())


func dress() -> void:
	if figure:
		figure.queue_free()
	figure = Figure.dressed(Net.look(Net.me()))
	_view.add_child(figure)


## Une autre tenue : le même personnage, reteint.
func dye() -> void:
	if figure is Hero:
		(figure as Hero).dye(Net.look(Net.me()))
	else:
		dress()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_held = true
			_slid = 0.0
			_speed = 0.0
		elif _held:
			_held = false
			if _slid < STILL:
				clicked.emit()
		accept_event()
	elif motion and _held:
		_slid += absf(motion.relative.x)
		if _slid >= STILL:
			spin(motion.relative.x)
		accept_event()


func spin(pixels: float) -> void:
	turn += pixels * SPIN
	_speed = pixels * SPIN * 30.0


func _process(dt: float) -> void:
	if not is_visible_in_tree() or figure == null:
		_held = false
		return
	if not _held: # Lancé, il tourne encore un peu.
		turn += _speed * dt
	_speed = lerpf(_speed, 0.0, minf(1.0, 4.0 * dt))
	figure.rotation.y = FACE + turn
	if armored:
		figure.wear(Game.worn())
	var hot := greeting and not _held and not Game.touch and Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position())
	figure.outline(hot)
	figure.greet(hot, dt)
