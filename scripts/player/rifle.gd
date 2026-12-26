class_name Rifle
extends Node3D
## Le sniper, sculpté par tools/sniper.py : un métal miroir où se reflète ce qui
## l'entoure, un éclat qui le parcourt, et une culasse qui coulisse à chaque tir.

##
## Le Sniper Lotus a les mêmes gestes ; son modèle vient du propriétaire du projet, allégé
## par tools/modeles.py.

const MODELS := {Game.SNIPER: "res://assets/sniper.glb", Game.LOTUS: "res://assets/lotus.glb"}
const AXIS := Vector3(0, 0.044, -0.003) ## Où tourne et glisse la culasse.
const LENGTH := 1.23
## Couleur, part de miroir, lumière propre de chaque matière du modèle.
const LOOKS := {
	"metal": [Color(0.80, 0.86, 0.95), 1.0, 0.0],
	"gold": [Color(1.0, 0.58, 0.16), 0.95, 0.0],
	"glass": [Color(0.12, 0.22, 0.46), 1.0, 0.0],
	"dark": [Color(0.075, 0.085, 0.108), 0.2, 0.0],
	"rubber": [Color(0.028, 0.028, 0.034), 0.05, 0.0],
	"glow": [Color(1.0, 0.40, 0.05), 0.0, 1.0],
	"givre": [Color(0.03, 0.62, 0.60), 0.35, 0.0], # Celles-ci pour la Ball.
	"nuit": [Color(0.045, 0.075, 0.24), 0.45, 0.0],
	"glace": [Color(0.25, 0.85, 1.0), 0.1, 0.8],
}
## Le miroir mélange un studio imaginaire, qui donne ses lignes nettes au chrome, et
## l'image déjà dessinée derrière l'arme (SCREEN), sauf sur téléphone. Dans un
## navigateur (WEB), il se passe de cette image et s'éclaire lui-même.
const CODE := """shader_type spatial;
render_mode depth_draw_always;
//DAYLIGHT
uniform vec3 tint : source_color;
uniform float mirror = 1.0;
uniform float ember = 0.0;
uniform float bright = 1.0; // Clarté du lieu : la nuit, le studio s'éteint.
//SCREEN uniform sampler2D around : hint_screen_texture, filter_linear_mipmap, repeat_disable;
varying vec3 spot;

void vertex() {
	spot = VERTEX;
}

vec3 studio(vec3 r) {
	vec3 above = mix(vec3(1.0, 0.98, 0.95), vec3(0.13, 0.27, 0.52), smoothstep(0.0, 0.7, r.y));
	vec3 below = mix(vec3(0.05, 0.055, 0.08), vec3(0.50, 0.55, 0.64), smoothstep(-0.05, -0.85, r.y));
	float ridge = r.y + 0.035 * sin(r.x * 7.0 + r.z * 4.0) + 0.02 * sin(r.z * 13.0);
	vec3 seen = mix(below, above, smoothstep(-0.02, 0.02, ridge));
	float lamp = smoothstep(0.10, 0.05, abs(r.x * 0.9 - r.z * 0.4 + 0.25)) + smoothstep(0.07, 0.03, abs(r.x * 0.9 - r.z * 0.4 - 0.45));
	return seen + vec3(1.1, 1.05, 1.0) * lamp * smoothstep(0.15, 0.4, r.y);
}

void fragment() {
	vec3 bounce = reflect(-VIEW, NORMAL);
	vec3 seen = studio((INV_VIEW_MATRIX * vec4(bounce, 0.0)).xyz) * bright;
	//SCREEN vec2 at = SCREEN_UV + vec2(bounce.x, -bounce.y) * 0.32;
	//SCREEN at = 1.0 - abs(1.0 - mod(at, 2.0));
	//SCREEN seen = mix(seen, textureLod(around, at, 1.5).rgb * 1.15, 0.5);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	float shade = mix(1.0, COLOR.r, 0.9);
	// L'éclat file de la crosse vers le bout du canon.
	float sweep = mix(0.75, -1.35, fract(TIME * 0.27));
	float shine = smoothstep(0.075, 0.0, abs(spot.x + spot.y * 0.6 - sweep));
	ALBEDO = tint * mix(1.0, 0.3, mirror) * shade;
	METALLIC = mix(0.1, 0.9, mirror);
	ROUGHNESS = mix(0.55, 0.16, mirror);
	SPECULAR = 0.5;
	EMISSION = seen * mix(tint, vec3(1.0), edge) * mix(mirror * 0.62, 0.5, edge * step(0.01, mirror)) * shade;
	EMISSION += vec3(1.0, 0.93, 0.8) * shine * (0.03 + 0.75 * mirror) * (0.35 + 0.65 * bright);
	EMISSION += tint * ember * (1.9 + 0.5 * sin(TIME * 2.6 + spot.x * 5.0));
	//WEB vec3 toward = normalize((VIEW_MATRIX * vec4(sun_way, 0.0)).xyz);
	//WEB float spark = pow(max(dot(NORMAL, normalize(VIEW + toward)), 0.0), mix(14.0, 160.0, mirror)) * mix(0.12, 1.6, mirror);
	//WEB vec3 veil = sky_light * mix(0.2, 0.7, edge) * (0.55 + 0.45 * bounce.y);
	//WEB ALBEDO = ALBEDO * daylight(NORMAL, VIEW_MATRIX) * 1.5 + EMISSION * mix(vec3(1.25), sky_light * 3.2, 0.5) + sun_light * spark + veil;
}"""

static var _meshes: Dictionary[String, Mesh] = {} ## Corps, Culasse, Coque de chacun.
static var _scales: StandardMaterial3D ## Les couleurs du Sniper Lotus, hors navigateur.
static var _rings: Dictionary[String, Vector3] = {} ## Où est la culasse de chacun.
var kind: String
static var _skins: Dictionary[String, ShaderMaterial] = {}
var _bolt: MeshInstance3D
var _case: CPUParticles3D


## Une des trois formes du modèle, habillée des matières du jeu.
static func shape(name: String, what := Game.SNIPER) -> Mesh:
	if not _meshes.has(what + name):
		var scene := (load(MODELS[what]) as PackedScene).instantiate()
		for piece: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			for i in piece.mesh.get_surface_count():
				var look := piece.mesh.surface_get_material(i).resource_name
				# La coque ne fait que l'ombre : elle prend la matière du décor.
				piece.mesh.surface_set_material(i, skin(look) if LOOKS.has(look) else LowPoly.material())
			_meshes[what + str(piece.name)] = piece.mesh
			if piece.name == "Culasse":
				_rings[what] = AXIS if what == Game.SNIPER else piece.position
		scene.free()
	return _meshes[what + name]


## Dans un navigateur, une matière de plus le figerait : celle du décor suffit.
static func scales() -> Material:
	if Daylight.frugal:
		return LowPoly.cloth("res://assets/lotus.jpg")
	if _scales == null:
		_scales = StandardMaterial3D.new()
		_scales.albedo_texture = load("res://assets/lotus.jpg")
		_scales.normal_enabled = true
		_scales.normal_texture = load("res://assets/lotus_relief.jpg")
		_scales.metallic = 0.25
		_scales.roughness = 0.42
		_scales.emission_enabled = true
		_scales.emission = Color.BLACK
		_scales.emission_texture = load("res://assets/lotus_lueur.jpg")
		_scales.emission_energy_multiplier = 1.5
	return _scales


static func skin(look: String) -> ShaderMaterial:
	if not _skins.has(look):
		var spec: Array = LOOKS[look]
		var code := CODE
		if Daylight.frugal:
			code = CODE.replace("//WEB ", "").replace("render_mode ", "render_mode unshaded, ")
		elif spec[1] > 0.5 and not Game.touch: # Un téléphone recopie trop lentement l'image.
			code = CODE.replace("//SCREEN ", "")
		var made := ShaderMaterial.new()
		made.shader = Daylight.shader(code)
		made.set_shader_parameter("tint", spec[0])
		made.set_shader_parameter("mirror", spec[1])
		made.set_shader_parameter("ember", spec[2])
		_skins[look] = made
	return _skins[look]


func _init(what := Game.SNIPER) -> void:
	kind = what
	for name: String in ["Corps", "Culasse", "Coque"]:
		var part := MeshInstance3D.new()
		part.mesh = shape(name, kind)
		if kind == Game.LOTUS and name != "Coque":
			part.material_override = scales()
		# Le métal se dessine comme une vitre : c'est la coque, simple, qui fait l'ombre.
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if name == "Coque" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
	_bolt = get_child(1)
	_bolt.position = _rings[kind]


func _ready() -> void:
	adapt.call_deferred(self)


## Le studio s'accorde à la lumière du lieu.
static func adapt(thing: Node3D) -> void:
	if not is_instance_valid(thing) or not thing.is_inside_tree():
		return
	var world := thing.get_world_3d()
	var env := world.environment if world else null
	var bright := 0.8
	if env:
		bright = clampf(env.ambient_light_color.get_luminance() * env.ambient_light_energy * 2.6, 0.1, 1.0)
	for look in _skins:
		_skins[look].set_shader_parameter("bright", bright)
		Daylight.fit(_skins[look])


## Après un tir : la poignée se lève, la culasse recule et jette l'étui, puis revient.
func cycle() -> void:
	if not is_inside_tree():
		return
	var tween := create_tween()
	tween.tween_interval(0.3)
	tween.tween_property(_bolt, "rotation:x", 1.05, 0.14)
	tween.tween_property(_bolt, "position:x", _rings[kind].x + 0.085, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(_eject)
	tween.tween_interval(0.08)
	tween.tween_property(_bolt, "position:x", _rings[kind].x, 0.16)
	tween.tween_property(_bolt, "rotation:x", 0.0, 0.14)


func _eject() -> void:
	if _case == null:
		var brass := CylinderMesh.new()
		brass.top_radius = 0.005
		brass.bottom_radius = 0.007
		brass.height = 0.055
		brass.radial_segments = 10
		brass.rings = 1
		brass.material = skin("gold")
		_case = Fx._particles(self, 1, 0.9, 0.02, Color.WHITE)
		_case.mesh = brass
		_case.position = Vector3(0.0, 0.045, -0.02)
		_case.one_shot = true
		_case.explosiveness = Fx.BURST
		_case.direction = Vector3(0.25, 0.9, -1.0)
		_case.spread = 8.0
		_case.initial_velocity_min = 1.8
		_case.initial_velocity_max = 2.3
		_case.angular_velocity_min = 500.0
		_case.angular_velocity_max = 900.0
		_case.gravity = Vector3(0, -9.8, 0)
	_case.restart()
