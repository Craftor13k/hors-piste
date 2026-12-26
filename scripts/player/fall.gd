class_name Fall
extends RefCounted
## Dégâts de chute, selon la vitesse à laquelle on touche le sol. À pied, on tombe
## plus vite que les corps et les skieurs : le même saut doit faire le même mal.

const SAFE := 10.0 ## Sans mal jusqu'à cette vitesse, en m/s : une chute de 2,8 m.
const RATE := 8.0 ## Vie perdue par m/s de plus. Mortel après 14 m.


static func damage(speed: float) -> float:
	return maxf(0.0, speed - SAFE) * RATE


## À pied.
static func landing(speed: float) -> float:
	return maxf(0.0, speed - 13.5) * 5.4
