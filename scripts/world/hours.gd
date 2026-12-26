class_name Hours
extends Node
## L'heure qui passe : le soleil monte puis descend, et tout le ciel change de
## couleur avec lui. Doré le matin, bleu la journée, rose le soir.
## Les joueurs d'une même partie ont la même heure (Resort.snapshot).

const DAWN := 7.0
const DUSK := 19.0 ## Le soleil s'arrête là : la nuit est une autre phase.
const PACE := 60.0 ## Secondes réelles pour une heure du jeu.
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
]

var hour := DAWN
var planet: Planet
var clouds: Cumulus
var backdrop: Backdrop
var _env: Environment
var _light: DirectionalLight3D
var _in := 0.0
var _strength := 1.0


static func create(level: Level, env: Environment, light: DirectionalLight3D) -> Hours:
	var hours := Hours.new()
	hours._env = env
	hours._light = light
	hours._strength = 0.38 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0
	level.add_child(hours)
	return hours


## Vers le soleil. Il se lève en face, sur la droite, et passe derrière.
static func way(at: float) -> Vector3:
	var part := inverse_lerp(DAWN, DUSK, at)
	var high := deg_to_rad(lerpf(17.0, 13.0, part) + 28.0 * sin(PI * clampf(part, 0.0, 1.0)))
	var turn := deg_to_rad(lerpf(152.0, -22.0, part))
	return Vector3(sin(turn) * cos(high), sin(high), cos(turn) * cos(high))


## Les couleurs de cette heure-là.
static func palette(at: float) -> Dictionary:
	at = clampf(at, DAWN, DUSK)
	var next := 1
	while next < KEYS.size() - 1 and KEYS[next].at < at:
		next += 1
	var from: Dictionary = KEYS[next - 1]
	var to: Dictionary = KEYS[next]
	var part := smoothstep(0.0, 1.0, inverse_lerp(from.at, to.at, at))
	var out := {}
	for key: String in from:
		out[key] = lerp(from[key], to[key], part)
	return out


func set_hour(at: float) -> void:
	hour = clampf(at, DAWN, DUSK) if is_finite(at) else DAWN
	_paint()


func _process(dt: float) -> void:
	if hour >= DUSK:
		return
	hour = minf(DUSK, hour + dt / PACE)
	_in -= dt
	if _in <= 0.0:
		_in = TICK
		_paint()


func _paint() -> void:
	var now := palette(hour)
	var sun := way(hour)
	var sky := _env.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = now.top
	sky.sky_horizon_color = now.low
	sky.ground_bottom_color = now.low
	sky.ground_horizon_color = now.low
	_env.ambient_light_color = (now.top as Color).lerp(Color("e9f1ff"), 0.72) # À l'ombre, c'est le bleu du ciel qui éclaire.
	_env.fog_light_color = now.fog
	_light.basis = Basis.looking_at(-sun)
	_light.light_color = now.sun
	_light.light_energy = now.energy * _strength
	Daylight.set_sky(_env.ambient_light_color, _env.ambient_light_energy)
	Daylight.set_dome(now.top, now.low)
	Daylight.set_sun(now.sun, _light.light_energy, sun)
	Daylight.refit()
	if planet:
		planet.light_from(sun, (now.low as Color).lerp(now.top, 0.45))
	if clouds:
		clouds.paint(now, sun)
	if backdrop:
		backdrop.paint(now, sun)
