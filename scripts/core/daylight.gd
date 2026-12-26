class_name Daylight
extends RefCounted
## La lumière du lieu, pour les matières qui s'éclairent elles-mêmes : le ciel, et
## le soleil ou la lune.
##
## Un navigateur reste figé trois secondes, à la première ouverture, pour chaque
## matière que le moteur éclaire. Le décor partage donc la sienne (LowPoly.LIT), et
## les petites choses qui ont leur propre shader s'éclairent ainsi, presque pour
## rien. Elles ne reçoivent ni ombre ni lampe.

const CODE := """
uniform vec3 sun_way = vec3(0.4, 0.8, 0.4); // Vers lui, dans le repère du monde.
uniform vec3 sun_light = vec3(0.7);
uniform vec3 sky_light = vec3(0.4);

vec3 daylight(vec3 normal, mat4 view) {
	vec3 toward = normalize((view * vec4(sun_way, 0.0)).xyz);
	return sky_light + sun_light * max(dot(normal, toward), 0.0);
}
"""

## Dans un navigateur, même ce qui mériterait l'éclairage du moteur s'en passe.
static var frugal := OS.has_feature("web")
static var dome: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## Couleurs du ciel, en haut puis à l'horizon.
static var _fitted: Array[WeakRef] = [] ## À raccorder quand l'heure tourne.
static var _way := Vector3.UP
static var _sun := Vector3.ZERO
static var _sky := Vector3.ONE * 0.5


## Le décor pose d'abord son ciel, puis son soleil s'il en a un.
static func set_sky(color: Color, energy: float) -> void:
	_sky = counted(color) * energy
	_sun = Vector3.ZERO


static func set_dome(top: Color, low: Color) -> void:
	dome = [counted(top), counted(low)]


static func set_sun(color: Color, energy: float, way: Vector3) -> void:
	_sun = counted(color) * energy
	_way = way


## Un shader où « //DAYLIGHT » devient la fonction daylight.
static func shader(code: String) -> Shader:
	var made := Shader.new()
	made.code = code.replace("//DAYLIGHT", CODE)
	return made


## Accorde une matière au lieu, à refaire quand on en change.
static func fit(skin: ShaderMaterial) -> void:
	if not _fitted.any(func(one: WeakRef) -> bool: return one.get_ref() == skin):
		_fitted.append(weakref(skin))
	_light(skin)


## L'heure a changé : tout ce qui était accordé l'est de nouveau.
static func refit() -> void:
	_fitted = _fitted.filter(func(one: WeakRef) -> bool: return one.get_ref() != null)
	for one in _fitted:
		_light(one.get_ref())


static func _light(skin: ShaderMaterial) -> void:
	skin.set_shader_parameter("sun_way", _way)
	skin.set_shader_parameter("sun_light", _sun)
	skin.set_shader_parameter("sky_light", _sky)


## Clarté du lieu à l'ombre, de 0 à 1.
static func shade() -> float:
	return clampf((_sky.x + _sky.y + _sky.z) / 3.0, 0.0, 1.0)


## Le moteur des navigateurs calcule avec les couleurs telles qu'on les écrit.
static func counted(color: Color) -> Vector3:
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		color = color.srgb_to_linear()
	return Vector3(color.r, color.g, color.b)
