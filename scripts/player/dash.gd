class_name Dash
extends RefCounted
## La touche « Tab » : au sol, une roulade ; en l'air, un dash, une seule fois avant
## de retoucher le sol. La roulade part encore plus vite que le dash, mais s'arrête bien
## avant : elle jaillit, puis finit sa galipette.

enum { NONE, ROLL, DASH }

const ROLL_SPEED := 60.0 ## Au départ…
const ROLL_FADE := 0.05 ## … et ce qu'il faut de secondes pour en perdre les deux tiers.
const ROLL_LAST := 4.0
const ROLL_TIME := 0.42
const DASH_SPEED := 55.0
const DASH_TIME := 0.24
const REST := 0.5 ## Secondes entre deux roulades.

var kind := NONE
var way := Vector3.ZERO
var _time := 0.0
var _rest := 0.0
var _spent := false ## Déjà fait pendant ce saut.


## À chaque image, même au repos.
func wait(dt: float, grounded: bool) -> void:
	_rest -= dt
	if grounded and kind == NONE:
		_spent = false


## Part dans cette direction. Faux si c'est trop tôt.
func start(toward: Vector3, grounded: bool) -> bool:
	if kind != NONE or (_rest > 0.0 if grounded else _spent):
		return false
	kind = ROLL if grounded else DASH
	way = Vector3(toward.x, 0, toward.z).normalized()
	_time = 0.0
	_spent = not grounded
	return true


func stop() -> void:
	if kind == ROLL:
		_rest = REST
	kind = NONE


## Où l'on en est, de 0 à 1.
func part() -> float:
	return clampf(_time / length(kind), 0.0, 1.0)


static func length(what: int) -> float:
	return ROLL_TIME if what == ROLL else DASH_TIME


## Avance d'une image. Renvoie la vitesse à plat.
func step(dt: float) -> Vector3:
	# La moyenne sur cette image : à cette allure, un instant suffirait à fausser la distance.
	var fast := ROLL_LAST + ROLL_SPEED * ROLL_FADE * (exp(-_time / ROLL_FADE) - exp(-(_time + dt) / ROLL_FADE)) / dt if kind == ROLL else DASH_SPEED
	_time += dt
	if _time >= length(kind):
		stop()
	return way * fast
