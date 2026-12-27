class_name Hours
extends Node
## L'heure qui passe : le soleil monte puis descend, et tout le ciel change de
## couleur avec lui. Doré le matin, bleu la journée, rose le soir, puis la nuit, sa lune
## et ses étoiles, jusqu'au matin suivant. Une journée entière dure douze minutes.
## Les joueurs d'une même partie ont la même heure (Resort.snapshot).

const DAWN := 7.0
const DUSK := 19.0
const DARK := 19.9 ## Le soleil laisse sa place à la lune…
const PALE := 6.1 ## … et la reprend.
const PACE := 30.0 ## Secondes réelles pour une heure du jeu.
static var MOON := Basis.from_euler(Vector3(deg_to_rad(-28), deg_to_rad(160), 0)).z
const TICK := 0.5 ## Les couleurs n'ont pas besoin de suivre chaque image.

## Pour chaque heure : le ciel, le soleil, puis les nuages. « glow » est la couleur du
## moment, posée seulement là où le soleil frappe ; le reste du nuage garde les siennes.
const KEYS := [
	{"at": 7.0, "top": Color("3f86dc"), "low": Color("ffdca6"), "fog": Color("f3dcc4"), "sun": Color("ffc27a"), "energy": 0.78,
		"lit": Color("fff6e4"), "glow": Color("ffcf6e"), "mid": Color("e3dcee"), "soft": Color("b3bfe6"), "deep": Color("8497d6"), "beam": 1.5},
	{"at": 8.6, "top": Color("2b80e4"), "low": Color("e6e9e0"), "fog": Color("dfe6ea"), "sun": Color("ffdda6"), "energy": 0.84,
		"lit": Color("fffaf0"), "glow": Color("ffe3a0"), "mid": Color("dbeaf9"), "soft": Color("a9d0f2"), "deep": Color("7daee6"), "beam": 1.1},
	{"at": 10.5, "top": Color("187fe8"), "low": Color("b5e4fb"), "fog": Color("cfe4f6"), "sun": Color("ffeccb"), "energy": 0.85,
		"lit": Color("ffffff"), "glow": Color("fffdf2"), "mid": Color("d2f1fd"), "soft": Color("9bdaf8"), "deep": Color("68bdf2"), "beam": 0.5},
	{"at": 15.5, "top": Color("1f7ce2"), "low": Color("bfe3f8"), "fog": Color("d2e3f3"), "sun": Color("ffe8c0"), "energy": 0.85,
		"lit": Color("ffffff"), "glow": Color("fff4d8"), "mid": Color("d6eefb"), "soft": Color("a2d4f5"), "deep": Color("72b4ec"), "beam": 0.6},
	{"at": 17.6, "top": Color("3b62c2"), "low": Color("ffc79c"), "fog": Color("eccabc"), "sun": Color("ffac6c"), "energy": 0.78,
		"lit": Color("fff1ea"), "glow": Color("ffb27c"), "mid": Color("e8cfe4"), "soft": Color("b3a5da"), "deep": Color("8088cc"), "beam": 1.45},
	{"at": 19.0, "top": Color("3a4ba6"), "low": Color("ff9fae"), "fog": Color("dfadc4"), "sun": Color("ff8f80"), "energy": 0.68,
		"lit": Color("ffe6ea"), "glow": Color("ff8fa6"), "mid": Color("dfb0d8"), "soft": Color("a88acb"), "deep": Color("6d6cba"), "beam": 1.5},
	{"at": 19.9, "top": Color("16235c"), "low": Color("57508e"), "fog": Color("4a4a80"), "sun": Color("8a86c8"), "energy": 0.12,
		"lit": Color("8d90c8"), "glow": Color("a58cc0"), "mid": Color("6d70ae"), "soft": Color("4d5594"), "deep": Color("36407c"), "beam": 0.0},
	{"at": 21.0, "top": Color("060b1f"), "low": Color("1d2c58"), "fog": Color("16224a"), "sun": Color("8db8ff"), "energy": 0.75,
		"lit": Color("5a72ac"), "glow": Color("839ac8"), "mid": Color("485d93"), "soft": Color("364a7a"), "deep": Color("1b2951"), "beam": 0.0},
	{"at": 29.0, "top": Color("060b1f"), "low": Color("1d2c58"), "fog": Color("16224a"), "sun": Color("8db8ff"), "energy": 0.75,
		"lit": Color("5a72ac"), "glow": Color("839ac8"), "mid": Color("485d93"), "soft": Color("364a7a"), "deep": Color("1b2951"), "beam": 0.0},
	{"at": 30.1, "top": Color("22408c"), "low": Color("b08fae"), "fog": Color("8a7ca4"), "sun": Color("c89ab0"), "energy": 0.12,
		"lit": Color("c8b4d4"), "glow": Color("e0a8a8"), "mid": Color("9a92c0"), "soft": Color("7480b4"), "deep": Color("56669e"), "beam": 0.0},
]

var hour := DAWN
var planet: Planet
var clouds: Cumulus
var backdrop: Backdrop
var _env: Environment
var _light: DirectionalLight3D
var lamps: MeshInstance3D ## Ce qui s'allume le soir.
var _in := 0.0
var _night: Node3D
var _veils: Array[StandardMaterial3D] = []


static func create(level: Level, env: Environment, light: DirectionalLight3D) -> Hours:
	var hours := Hours.new()
	hours._env = env
	hours._light = light
	level.add_child(hours)
	return hours


## Vers le soleil. Il se lève en face, sur la droite, et passe derrière. La nuit, vers la lune.
static func way(at: float) -> Vector3:
	if at >= DARK or at < PALE:
		return MOON
	var part := inverse_lerp(DAWN, DUSK, at)
	var high := deg_to_rad(lerpf(17.0, 13.0, part) + 28.0 * sin(PI * clampf(part, 0.0, 1.0)))
	var turn := deg_to_rad(lerpf(152.0, -22.0, part))
	return Vector3(sin(turn) * cos(high), sin(high), cos(turn) * cos(high))


## Les couleurs de cette heure-là.
static func palette(at: float) -> Dictionary:
	at = fposmod(at - DAWN, 24.0) + DAWN
	var next := 1
	while next < KEYS.size() and KEYS[next].at < at:
		next += 1
	var from: Dictionary = KEYS[next - 1]
	var to: Dictionary = KEYS[next % KEYS.size()]
	var part := smoothstep(0.0, 1.0, inverse_lerp(from.at, to.at if to.at > from.at else to.at + 24.0, at))
	var out := {}
	for key: String in from:
		out[key] = lerp(from[key], to[key], part)
	return out


## De combien il fait nuit : 0 le jour, 1 la nuit noire.
static func gloom(at: float) -> float:
	at = fposmod(at - DAWN, 24.0) + DAWN
	return smoothstep(DUSK + 0.3, 21.0, at) * (1.0 - smoothstep(29.0, 30.6, at))


func set_hour(at: float) -> void:
	hour = fposmod(at, 24.0) if is_finite(at) else DAWN
	_paint()


func _process(dt: float) -> void:
	hour = fposmod(hour + dt / PACE, 24.0)
	_in -= dt
	if _in <= 0.0:
		_in = TICK
		_paint()


## La lune, son halo et les étoiles, qui se montrent peu à peu.
func _stars(dark: float) -> void:
	if _night == null:
		if dark <= 0.0:
			return
		_night = Node3D.new()
		get_parent().add_child(_night)
		Scenery.night_sky(_night, MOON, planet.position if planet else Vector3.ZERO)
		for part: MeshInstance3D in _night.find_children("*", "MeshInstance3D", true, false):
			var veil := (part.get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
			veil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			part.material_override = veil
			_veils.append(veil)
	_night.visible = dark > 0.0
	for veil in _veils:
		veil.albedo_color.a = dark


func _paint() -> void:
	var now := palette(hour)
	var sun := way(hour)
	var sky := _env.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = now.top
	sky.sky_horizon_color = now.low
	sky.ground_bottom_color = now.low
	sky.ground_horizon_color = now.low
	var dark := gloom(hour)
	# À l'ombre, c'est le bleu du ciel qui éclaire.
	_env.ambient_light_color = (now.top as Color).lerp(Color("e9f1ff"), 0.72).lerp(Color("5c6f9c"), dark)
	_env.fog_density = lerpf(0.0009, 0.0024, dark)
	_stars(dark)
	var level := get_parent() as Level
	if level and level.breeze:
		level.breeze.dim(dark)
	if lamps:
		lamps.set_surface_override_material(0, LowPoly.material("glow") if dark > 0.35 else null)
	_env.fog_light_color = now.fog
	_light.basis = Basis.looking_at(-sun)
	_light.light_color = now.sun
	Quality.shine(_light, now.energy)
	Daylight.set_sky(_env.ambient_light_color, _env.ambient_light_energy)
	Daylight.set_dome(now.top, now.low)
	Daylight.set_sun(now.sun, _light.light_energy, sun)
	Daylight.refit()
	if planet:
		planet.day(1.0 - dark)
		planet.light_from(sun, (now.low as Color).lerp(now.top, 0.45))
	if clouds:
		clouds.paint(now, sun)
	if backdrop:
		backdrop.paint(now, sun)
