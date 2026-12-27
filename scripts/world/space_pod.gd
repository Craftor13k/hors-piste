class_name SpacePod
extends Level
## Le POD : là où l'on se réveille en lançant le jeu. On y marche, on prend la manette, et
## l'on choisit sa planète par le hublot. La jaune mène aux aventures ; la bleue refuse
## tout le monde. Le modèle est celui du propriétaire du projet (assets/pod.glb).

signal adventure(name: String)

enum Stage { WALK, PILOT, MENU }

const VIEW := Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0.9976, 0.0698), Vector3(0, -0.0698, 0.9976)), Vector3(0, 1.72, 0.78)) ## Devant la manette.
const FOV := 70.0
const GOLD := Vector3(-0.225, 0.06, -1.0)
const BLUE := Vector3(0.238, 0.0, -1.0)
const GOLD_WIDE := 5.5
const BLUE_WIDE := 8.6
const SUN := Vector3(-0.75, 0.55, 0.5)
const LIT := {"V11 • Amorces ambre": Color("ffc078"), "V11 • Témoin azur": Color("6fe0ff")} ## Ce qui brille tout seul.
const CHROME := "V11 • Chrome miroir"
## Des parois de chrome, qui reflètent la cabine : le sol sombre, les deux rampes du
## plafond, et la nuit bleue du hublot.
const WALLS := "
shader_type spatial;
render_mode unshaded;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 way = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
	float up = way.y + 0.05 * sin(way.z * 5.0 + way.x * 3.0);
	vec3 seen = mix(vec3(0.07, 0.08, 0.12), vec3(0.40, 0.37, 0.38), smoothstep(-0.7, 0.05, up));
	seen = mix(seen, vec3(0.74, 0.67, 0.60), smoothstep(0.0, 0.75, up));
	float roof = smoothstep(0.15, 0.5, up);
	float strip = abs(abs(way.x / max(up, 0.05)) - 0.32);
	seen += vec3(1.0, 0.80, 0.52) * roof * (exp(-strip * 9.0) * 0.55 + smoothstep(0.05, 0.03, strip) * 0.5);
	seen += vec3(0.03, 0.08, 0.18) * smoothstep(0.75, 0.98, -way.z);
	seen += vec3(0.75, 0.32, 0.12) * exp(-abs(up + 0.28) * 14.0) * 0.35; // Les tuyaux de cuivre.
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(seen, vec3(0.80, 0.78, 0.80), edge * 0.35);
	if (!OUTPUT_IS_SRGB) {
		ALBEDO = pow(ALBEDO, vec3(1.7));
	}
}"

var stage := Stage.WALK
var aimed := "" ## « jaune », « bleue », ou rien.
var gold: GoldPlanet
var blue: Planet
var glitch := Glitch.new()
var menu := Adventures.new()
var stand := GlowButton.create("Lâcher la manette", 22, GlowButton.Kind.BOX)
var _eye := Camera3D.new()
var _ring := MeshInstance3D.new() ## Le contour de la bleue.
var _panel := CanvasLayer.new()
var _white := 0.0
var _red := 0.0
var _pad: Interactable
var _tween: Tween


func spawn() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0, 0.06, 2.7))


func _init() -> void:
	super()
	bare = true


func _ready() -> void:
	var env := sky(Color("03040c"), Color("070a1c"), 0.62, Color.BLACK, 0.0)
	env.ambient_light_color = Color("aab6d8")
	Daylight.set_sky(env.ambient_light_color, env.ambient_light_energy)
	sun(Color("ffe6bd"), 0.9, Vector3(-28, 208, 0))
	bulb(Vector3(0, 2.75, 1.9), Color("ffd6a0"), 1.5, 6.5)
	bulb(Vector3(0, 2.6, -0.5), Color("ffc98a"), 0.9, 4.5)
	_cabin()
	_space()
	_solid()
	_pad = Interactable.create(self, Vector3(0, 1.4, -0.25), "Prendre la manette", take, 3.8, Vector3(2.2, 2.6, 0.7)) # Le hublot la désigne aussi.
	add_child(_eye)
	_eye.far = 1500
	_eye.near = 0.05
	_panel.layer = 2
	add_child(_panel)
	_panel.add_child(glitch)
	stand.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	stand.position = Vector2(-150, -76)
	stand.pressed.connect(leave)
	stand.focus_mode = Control.FOCUS_NONE
	_panel.add_child(stand)
	_panel.add_child(menu)
	menu.chosen.connect(func(name: String) -> void: adventure.emit(name))
	menu.left.connect(_come_back)
	stand.visible = false
	menu.visible = false


func _exit_tree() -> void:
	if stage != Stage.WALK:
		Game.ui_open = false


## L'intérieur du modèle : ses couleurs unies d'un seul tenant, ce qui brille, et le chrome.
func _cabin() -> void:
	var model := (load("res://assets/pod.glb") as PackedScene).instantiate()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.name == &"Dehors": # On ne voit jamais le POD de l'extérieur.
			continue
		if part.name == &"Hublot":
			var pane := MeshInstance3D.new()
			pane.mesh = part.mesh
			pane.position = part.position
			var glass := StandardMaterial3D.new()
			glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.albedo_color = Color(0.55, 0.75, 1.0, 0.02)
			pane.material_override = glass
			add_child(pane)
			continue
		var plain := ArrayMesh.new()
		for i in part.mesh.get_surface_count():
			var stuff := part.mesh.surface_get_material(i) as BaseMaterial3D
			var arrays := part.mesh.surface_get_arrays(i)
			if LIT.has(stuff.resource_name) or stuff.resource_name == CHROME:
				var one := ArrayMesh.new()
				one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				var alone := MeshInstance3D.new()
				alone.mesh = one
				alone.position = part.position
				alone.material_override = _chrome() if stuff.resource_name == CHROME else _bright(LIT[stuff.resource_name])
				add_child(alone)
			else:
				plain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				plain.surface_set_material(plain.get_surface_count() - 1, stuff)
		var shell := MeshInstance3D.new()
		shell.name = part.name
		shell.mesh = LowPoly.repaint(plain)
		shell.material_override = LowPoly.material()
		shell.position = part.position
		add_child(shell)
	model.free()


static func _chrome() -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = Shader.new()
	made.shader.code = WALLS
	return made


static func _bright(color: Color) -> StandardMaterial3D:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = color
	return glow


## Le vide : des étoiles, deux nébuleuses, et les deux planètes.
func _space() -> void:
	var dome := Scenery.Dome.new()
	add_child(dome)
	var stars := LowPoly.new()
	stars.tone = 0.6
	for i in 420:
		var way := Vector3(LowPoly.rand(i, 1) - 0.5, LowPoly.rand(i, 2) - 0.5, -0.05 - 0.6 * LowPoly.rand(i, 3)).normalized()
		var tint := Color("dcebff").lerp(Color("ffdcb0"), LowPoly.rand(i, 4))
		stars.box(Vector3.ONE * (1.3 + 3.4 * pow(LowPoly.rand(i, 5), 4.0)), way * 1000.0, tint, Vector3(i, i * 2, 0))
	stars.node(dome, Vector3.ZERO, "sky")
	Scenery._halo(dome, Vector3(-260, 240, -990), 1100.0, Color(0.05, 0.02, 0.11))
	Scenery._halo(dome, Vector3(330, -230, -990), 1200.0, Color(0.01, 0.04, 0.09))
	gold = GoldPlanet.create(self, GOLD, GOLD_WIDE, SUN)
	blue = Planet.create(self, BLUE, BLUE_WIDE, SUN, Color.BLACK, 0.0)
	var size := Planet.FAR * tan(deg_to_rad(BLUE_WIDE))
	var torus := TorusMesh.new()
	torus.inner_radius = size * 1.045
	torus.outer_radius = size * 1.095
	torus.rings = 72
	torus.ring_segments = 4
	_ring.mesh = torus
	var red := _bright(Color("ff2233"))
	red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.material_override = red
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.transform = Transform3D(Basis.looking_at(BLUE.normalized()) * Basis(Vector3.RIGHT, PI / 2), BLUE.normalized() * (Planet.FAR - 12.0))
	_ring.visible = false
	dome.add_child(_ring)


## Le sol, les parois et le pied de la manette.
func _solid() -> void:
	LowPoly.solid_box(self, Vector3(6, 0.4, 7), Vector3(0, -0.16, 1.2))
	for side: float in [-1.0, 1.0]:
		LowPoly.solid_box(self, Vector3(0.6, 4, 7), Vector3(side * 2.1, 1.6, 1.2))
	LowPoly.solid_box(self, Vector3(6, 4, 0.6), Vector3(0, 1.6, -1.5))
	LowPoly.solid_box(self, Vector3(6, 4, 0.6), Vector3(0, 1.6, 3.95))
	LowPoly.solid_box(self, Vector3(6, 0.4, 7), Vector3(0, 3.3, 1.2))
	LowPoly.solid_box(self, Vector3(1.62, 0.95, 0.72), Vector3(0, 0.47, -0.1))


# --- Aux commandes ------------------------------------------------------------------

## Devant la manette : la souris est libre, et vise les planètes.
func take() -> void:
	if stage != Stage.WALK or player == null:
		return
	stage = Stage.PILOT
	_pad.enabled = false
	Game.ui_open = true
	Game.prompt_changed.emit("")
	player.set_mode(Player.Mode.FROZEN)
	player.figure.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var from := get_viewport().get_camera_3d()
	_eye.global_transform = from.global_transform
	_eye.fov = from.fov
	_eye.make_current()
	_glide(VIEW, FOV, 0.7)
	stand.visible = true


## On se relève, et l'on marche de nouveau.
func leave() -> void:
	if stage != Stage.PILOT:
		return
	stage = Stage.WALK
	stand.visible = false
	if _tween:
		_tween.kill()
	_aim("")
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	player.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.06, 0.95)))
	player.figure.visible = true
	player.set_mode(Player.Mode.WALK)
	player.camera.make_current()
	Game.ui_open = false
	_pad.enabled = true
	if not Game.touch and not Game.on_web: # Un navigateur la rend à Main, quand il veut bien.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _glide(to: Transform3D, fov: float, seconds: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_eye, "transform", to, seconds)
	_tween.tween_property(_eye, "fov", fov, seconds)


## La planète que désigne ce point de l'écran.
func planet_at(point: Vector2) -> String:
	var way := _eye.project_ray_normal(point)
	if gold.under(way):
		return "jaune"
	return "bleue" if way.angle_to(BLUE) < deg_to_rad(BLUE_WIDE * 1.06) else ""


func _aim(what: String) -> void:
	aimed = what
	glitch.on = what == "bleue"
	if stage != Stage.MENU:
		Input.set_default_cursor_shape({"jaune": Input.CURSOR_POINTING_HAND, "bleue": Input.CURSOR_FORBIDDEN}.get(what, Input.CURSOR_ARROW))


func _process(dt: float) -> void:
	var resting := stage != Stage.PILOT or get_tree().paused
	if resting:
		if not aimed.is_empty():
			_aim("")
	else:
		var there := planet_at(get_meta("vise", get_viewport().get_mouse_position()))
		if there != aimed:
			_aim(there)
	_white = move_toward(_white, 1.0 if aimed == "jaune" else 0.0, dt * 7.0)
	_red = move_toward(_red, 1.0 if aimed == "bleue" else 0.0, dt * 7.0)
	gold.outline(_white)
	_ring.visible = _red > 0.0
	(_ring.material_override as StandardMaterial3D).albedo_color.a = _red
	if glitch.on:
		var center := _eye.global_position + BLUE.normalized() * Planet.FAR
		glitch.middle = _eye.unproject_position(center)
		glitch.reach = glitch.middle.distance_to(_eye.unproject_position(center + _eye.global_basis.y * Planet.FAR * tan(deg_to_rad(BLUE_WIDE))))


func _unhandled_input(event: InputEvent) -> void:
	if stage == Stage.WALK:
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if stage == Stage.MENU:
			_come_back()
		else:
			leave()
		return
	var click := event as InputEventMouseButton
	if stage == Stage.PILOT and click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		if planet_at(click.position) == "jaune":
			travel()


## Vers la planète des aventures : elle remplit le hublot, puis montre son menu.
func travel() -> void:
	stage = Stage.MENU
	stand.visible = false
	_aim("")
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_glide(Transform3D(Basis.looking_at(GOLD + Vector3(0.03, 0, 0)), Vector3(-0.1, 1.79, -1.3)), 17.0, 0.0 if Game.fast else 0.9)
	await _tween.finished
	if stage == Stage.MENU:
		menu.visible = true
		if not Game.touch:
			menu.cards[0].grab_focus()


func _come_back() -> void:
	menu.visible = false
	stage = Stage.PILOT
	stand.visible = true
	_glide(VIEW, FOV, 0.6)


func tune() -> String:
	return "calme"
