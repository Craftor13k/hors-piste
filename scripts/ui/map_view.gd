class_name MapView
extends Control
## La carte : le niveau vu d'en haut, en vrai. Dehors, on voit tout ; dedans, l'étage
## où l'on est, coupé au-dessus de la tête. Chaque joueur y est sa propre tête : un clic
## donne son nom. Un clic dans le vide pose un marqueur, un clic dessus l'enlève.
## Les marqueurs restent sur ma carte : personne d'autre ne les voit.

const EDGE := Vector2(90, 74) ## Marge autour de la carte.
const NEAR := 24.0 ## Hauteur de terrain montrée au plus près, en mètres…
const FAR := 420.0 ## … et au plus loin.
const HEAD := 64.0
const PIN := 15.0
const STILL := 7.0 ## En dessous, en pixels, c'est un clic et non un glissement.
const FRESH := 0.4 ## Secondes entre deux photos du terrain.
const MOST := 40 ## Marqueurs.
const SECRET := 1 << 4 ## La couche de celui que la carte ne montre pas.
const TONES: Array[Color] = [Color("ffd24a"), Color("ff5a52"), Color("58d68a"), Color("5ab4ff"), Color("d38bff"), Color("ff9c3f")]
const OUTLINE := "
shader_type canvas_item;
uniform float hot = 0.0;
void fragment() {
	vec4 face = texture(TEXTURE, UV);
	float near = 0.0;
	for (int i = 0; i < 16; i++) {
		float turn = float(i) * 0.3927;
		near = max(near, texture(TEXTURE, UV + vec2(cos(turn), sin(turn)) * 0.05).a);
	}
	vec4 rim = vec4(1.0, 1.0, 1.0, near * hot);
	COLOR = mix(rim, vec4(face.rgb, 1.0), face.a);
}
"

static var marks: Dictionary[String, Array] = {} ## Par phase : [endroit, couleur].
static var _shader: Shader

var opened := false
var player: Player
var center := Vector2.ZERO ## Au milieu de la carte, en mètres (x, z).
var span := 150.0
var faces: Dictionary[int, TextureRect] = {}
var named: Array[int] = [] ## Ceux dont on a demandé le nom.
var _view := SubViewport.new()
var _camera := Camera3D.new()
var _photo := TextureRect.new()
var _pins := Control.new()
var _hint := Label.new()
var _bar := HBoxContainer.new()
var _age := 0.0
var _held := false
var _slid := 0.0
var _touching := {} ## Doigts posés, pour zoomer à deux.


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	visible = false
	mouse_filter = MOUSE_FILTER_STOP
	_view.msaa_3d = Viewport.MSAA_DISABLED if Game.low_quality else Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.rotation.x = -PI / 2
	_camera.far = 600.0
	_camera.cull_mask &= ~SECRET
	_camera.near = 0.05
	_camera.environment = Environment.new()
	_camera.environment.background_mode = Environment.BG_COLOR
	_camera.environment.background_color = Color("0c1430")
	_camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_camera.environment.ambient_light_color = Color("cfdcff")
	_camera.environment.ambient_light_energy = 0.9
	_view.add_child(_camera)
	_photo.texture = _view.get_texture()
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_photo)
	_pins.mouse_filter = MOUSE_FILTER_IGNORE
	_pins.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_pins.draw.connect(_draw_pins)
	add_child(_pins)
	_hint.add_theme_font_size_override("font_size", 19)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.mouse_filter = MOUSE_FILTER_IGNORE
	Fonts.glow(_hint)
	add_child(_hint)
	_bar.add_theme_constant_override("separation", 10)
	for spec: Array in [["-", _zoom.bind(1.35)], ["+", _zoom.bind(0.74)], ["Moi", _find_me], ["Fermer", close]]:
		var button := GlowButton.create(spec[0], 22, GlowButton.Kind.BOX)
		button.custom_minimum_size = Vector2(58 if spec[0].length() == 1 else 120, 46)
		button.focus_mode = FOCUS_NONE
		button.pressed.connect(spec[1])
		_bar.add_child(button)
	add_child(_bar)


func _level() -> Level:
	return player.level if is_instance_valid(player) else get_tree().get_first_node_in_group("descent") as Level


func usable() -> bool:
	return _level() != null


func open() -> void:
	if opened or not usable():
		return
	opened = true
	visible = true
	named.clear()
	span = 150.0 if _level().breeze else 60.0
	_find_me()
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close(grab := true) -> void:
	if not opened:
		return
	opened = false
	visible = false
	_held = false
	_touching.clear()
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for face: TextureRect in faces.values():
		face.queue_free()
	faces.clear()
	Game.ui_open = false
	if not Game.touch and grab:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func frame() -> Rect2:
	return Rect2(EDGE, (size - EDGE * 2.0).max(Vector2.ONE * 40.0))


func to_map(at: Vector3) -> Vector2:
	var box := frame()
	return box.get_center() + (Vector2(at.x, at.z) - center) * box.size.y / span


func to_world(at: Vector2) -> Vector2:
	var box := frame()
	return center + (at - box.get_center()) * span / box.size.y


## Ceux que je vois : jamais un joueur sous la cape ni caché, sauf si je le suis aussi.
func shown() -> Array[int]:
	var list: Array[int] = []
	var level := _level()
	if level == null:
		return list
	for peer in Net.peers():
		if peer != Net.me() and not Net.is_vanished(Net.me()):
			var body := level.body_of(peer) as Avatar
			if Net.is_vanished(peer) or (body and body.invisible):
				continue
		if (peer == Net.me() or Net.known(peer)) and level.spot(peer).is_finite():
			list.append(peer)
	return list


func _spot(peer: int) -> Vector3:
	if peer == Net.me() and is_instance_valid(player):
		return player.global_position
	return _level().spot(peer)


func _find_me() -> void:
	var at := _spot(Net.me())
	if at.is_finite():
		center = Vector2(at.x, at.z)
	_age = 0.0


func _zoom(much: float, around := Vector2.INF) -> void:
	var before := to_world(around) if around.is_finite() else center
	span = clampf(span * much, NEAR, FAR)
	if around.is_finite():
		center += before - to_world(around)
	_age = 0.0


func _process(dt: float) -> void:
	if not opened:
		return
	if not usable():
		close(false)
		return
	var box := frame()
	_photo.position = box.position
	_photo.size = box.size
	var fine := Vector2i(box.size * (0.7 if Game.low_quality else 1.0))
	if _view.size != fine:
		_view.size = fine
		_age = 0.0
	_bar.position = Vector2(box.end.x - _bar.size.x - 12, box.end.y - _bar.size.y - 12)
	_hint.position = Vector2(0, box.end.y + 14)
	_hint.size.x = size.x
	_hint.text = "Toucher : poser un marqueur, ou lire un nom  ·  Glisser : se déplacer  ·  Deux doigts : zoomer" if Game.touch else "Clic : poser ou enlever un marqueur, lire un nom  ·  Glisser : se déplacer  ·  Molette : zoomer  ·  %s : fermer" % Controls.name_of("map")
	_age -= dt
	if _age <= 0.0:
		_age = FRESH
		_shoot()
	_place_faces()
	queue_redraw()
	_pins.queue_redraw()


## Une photo du terrain, d'en haut.
func _shoot() -> void:
	var me := _spot(Net.me())
	var over := 2.25 # Sous le plafond.
	if _level().breeze:
		over = 95.0 + absf(center.y - me.z) * 0.55
	var hunter: Variant = _level().get("santa") # À nous de l'entendre venir.
	if hunter is Node3D:
		for part: VisualInstance3D in hunter.find_children("*", "VisualInstance3D", true, false):
			if not part is Light3D:
				part.layers = SECRET
	_camera.size = span
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.position = Vector3(center.x, (me.y if me.is_finite() else 0.0) + over, center.y)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## La photo d'une tête, prise une seule fois.
func _face(peer: int) -> TextureRect:
	var booth := SubViewport.new()
	booth.size = Vector2i.ONE * 160
	booth.own_world_3d = true
	booth.transparent_bg = true
	booth.msaa_3d = Viewport.MSAA_4X
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_CLEAR_COLOR
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color("dfe6ff")
	air.environment.ambient_light_energy = 0.95
	booth.add_child(air)
	var figure := Figure.dressed(Net.look(peer))
	figure.rotation.y = PI + 0.25
	booth.add_child(figure)
	var camera := Camera3D.new()
	camera.fov = 14.0
	booth.add_child(camera)
	var face := TextureRect.new()
	face.add_child(booth)
	face.texture = booth.get_texture()
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.size = Vector2.ONE * HEAD
	face.mouse_filter = MOUSE_FILTER_STOP
	face.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	if _shader == null:
		_shader = Shader.new()
		_shader.code = OUTLINE
	var skin := ShaderMaterial.new()
	skin.shader = _shader
	face.material = skin
	face.mouse_entered.connect(func() -> void: skin.set_shader_parameter("hot", 1.0))
	face.mouse_exited.connect(func() -> void: skin.set_shader_parameter("hot", 0.0))
	face.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click and click.button_index == MOUSE_BUTTON_LEFT:
			if click.pressed:
				name_of(peer)
			face.accept_event())
	add_child(face)
	move_child(face, _pins.get_index())
	camera.position = Vector3(0, figure.head().global_position.y + 0.2, 4.6)
	return face


## Montre son nom, ou le cache.
func name_of(peer: int) -> void:
	if named.has(peer):
		named.erase(peer)
	else:
		named.append(peer)


func _place_faces() -> void:
	var here := shown()
	for peer: int in faces.keys():
		if peer not in here:
			faces[peer].queue_free()
			faces.erase(peer)
			named.erase(peer)
	var box := frame()
	for peer in here:
		if not faces.has(peer):
			faces[peer] = _face(peer)
		var at := to_map(_spot(peer))
		# Hors du cadre, la tête attend au bord : on sait dans quelle direction chercher.
		at = at.clamp(box.position + Vector2.ONE * HEAD * 0.5, box.end - Vector2.ONE * HEAD * 0.5)
		faces[peer].position = at - Vector2.ONE * HEAD * 0.5


func _my_marks() -> Array:
	if not marks.has(Net.phase):
		marks[Net.phase] = []
	return marks[Net.phase]


func _mark_at(at: Vector2) -> int:
	var list := _my_marks()
	for i in range(list.size() - 1, -1, -1):
		if at.distance_to(to_map(Vector3(list[i][0].x, 0, list[i][0].y)) + Vector2(0, -PIN)) < PIN * 1.3:
			return i
	return -1


## Un clic sur la carte : un marqueur apparaît, ou celui qui est là disparaît.
func press(at: Vector2) -> void:
	if not frame().has_point(at):
		return
	var list := _my_marks()
	var old := _mark_at(at)
	if old >= 0:
		list.remove_at(old)
	elif list.size() < MOST:
		var used: int = list[-1][1] + 1 if not list.is_empty() else 0
		list.append([to_world(at), used % TONES.size()])


func _gui_input(event: InputEvent) -> void:
	accept_event()
	var click := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if click and click.pressed and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_zoom(0.85 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1.18, click.position)
	elif click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_held = true
			_slid = 0.0
		elif _held:
			_held = false
			if _slid < STILL:
				press(click.position)
	elif motion and _held and _touching.size() < 2:
		_slid += motion.relative.length()
		if _slid >= STILL:
			center -= motion.relative * span / frame().size.y
			_age = minf(_age, 0.05)


## Deux doigts qui s'écartent rapprochent la carte.
func _input(event: InputEvent) -> void:
	if not opened:
		return
	var touch := event as InputEventScreenTouch
	var drag := event as InputEventScreenDrag
	if touch:
		if touch.pressed:
			_touching[touch.index] = touch.position
		else:
			_touching.erase(touch.index)
	elif drag and _touching.has(drag.index):
		if _touching.size() == 2:
			var before: float = (_touching.values()[0] as Vector2).distance_to(_touching.values()[1])
			_touching[drag.index] = drag.position
			var after: float = (_touching.values()[0] as Vector2).distance_to(_touching.values()[1])
			_slid = STILL
			if before > 1.0 and after > 1.0:
				_zoom(before / after)
		else:
			_touching[drag.index] = drag.position


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.12, 0.82))
	var box := frame().grow(5.0)
	draw_rect(box, GlowButton.plate())
	draw_rect(box, Color(GlowButton.PALE, 0.55), false, 2.0)


func _draw_pins() -> void:
	var box := frame()
	var font := Fonts.body()
	Fonts.halo(_pins, Fonts.title(), Vector2(box.position.x, box.position.y - 20), "CARTE", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, GlowButton.RED)
	Fonts.write(_pins, Fonts.title(), Vector2(box.position.x, box.position.y - 20), "CARTE", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, GlowButton.PALE)
	for mark: Array in _my_marks():
		var at := to_map(Vector3(mark[0].x, 0, mark[0].y))
		if not box.has_point(at):
			continue
		var tone: Color = TONES[mark[1]]
		_pins.draw_circle(at, 4.0, Color(0, 0, 0, 0.35))
		_pins.draw_colored_polygon([at, at + Vector2(-PIN * 0.72, -PIN * 1.15), at + Vector2(PIN * 0.72, -PIN * 1.15)], tone.darkened(0.12))
		_pins.draw_circle(at + Vector2(0, -PIN * 1.5), PIN * 0.86, tone)
		_pins.draw_circle(at + Vector2(0, -PIN * 1.5), PIN * 0.36, Color.WHITE)
	for peer: int in faces:
		var middle := faces[peer].position + Vector2.ONE * HEAD * 0.5
		if peer == Net.me() and is_instance_valid(player): # De quel côté je regarde.
			var way := -player.camera.global_basis.z
			var to := Vector2(way.x, way.z).normalized()
			var tip := middle + to * HEAD * 0.72
			_pins.draw_colored_polygon([tip, tip - to * 13.0 + to.orthogonal() * 9.0, tip - to * 13.0 - to.orthogonal() * 9.0], GlowButton.RED)
		if named.has(peer):
			var at := middle + Vector2(-160, HEAD * 0.5 + 20)
			Fonts.halo(_pins, font, at, Net.title(peer), HORIZONTAL_ALIGNMENT_CENTER, 320, 22, Color.BLACK)
			Fonts.write(_pins, font, at, Net.title(peer), HORIZONTAL_ALIGNMENT_CENTER, 320, 22)
