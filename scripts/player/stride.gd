class_name Stride
extends RefCounted
## La marche, la course, le saut et le recul, avec les mêmes nombres que Minecraft.
##
## Il calcule vingt fois par seconde : chaque « temps » donne un déplacement, fait
## d'un trait, puis freiné. Nous dessinons soixante images par seconde : un temps en
## dure donc trois. Les vitesses d'ici sont en mètres par temps ; celles du joueur,
## en mètres par seconde.

const BEAT := 3 ## Images par temps.
const RATE := 20.0 ## Temps par seconde.
const PULL := 0.08 ## Gravité.
const FALL_DRAG := 0.98
const AIR := 0.91 ## Ce qui reste de l'élan à chaque temps, en l'air…
const GROUND := 0.6 * AIR ## … et les pieds au sol.
const JUMP := 0.42
const LEAP := 0.2 ## Élan qu'un saut ajoute quand on court.
const PACE := 0.1
const SPRINT := 1.3
const SNEAK := 0.3
const STEER := 0.02 ## Poussée en l'air ; 0.026 en courant.
const INPUT := 0.98
const KNOCK := 0.4 ## Recul d'un coup.
const KNOCK_MORE := 0.5 ## Ce qu'y ajoute un coup chargé donné en courant.
const BRAKE := 0.6 ## Ce que garde de son élan celui qui vient de le donner.

## Vitesses atteintes, en m/s : 4,3 en marchant, 5,6 en courant, 1,3 accroupi.
const WALK_SPEED := INPUT * PACE / (1.0 - GROUND) * RATE
const RUN_SPEED := WALK_SPEED * SPRINT
const SNEAK_SPEED := WALK_SPEED * SNEAK


## Un temps. wish : direction voulue, dans le monde, de longueur 1 au plus.
## grounded : les pieds au sol au départ ; before : l'étaient-ils au temps d'avant.
static func step(speed: Vector3, wish: Vector3, grounded: bool, before: bool, sprint: bool, leap: bool, ahead: Vector3, factor := 1.0) -> Vector3:
	var v := speed / RATE
	var drag := GROUND if before else AIR
	v = Vector3(v.x * drag, (v.y - PULL) * FALL_DRAG, v.z * drag)
	if grounded and not leap:
		v.y = -PULL * FALL_DRAG
	if leap:
		v.y = JUMP
		if sprint:
			v += ahead * LEAP
	v += wish * INPUT * factor * (PACE if grounded else STEER) * (SPRINT if sprint else 1.0)
	return v * RATE


## L'élan d'un corps tué par ce coup, en m/s.
static func hurl(push: Vector3) -> Vector3:
	var flat := Vector3(push.x, 0, push.z)
	return Vector3.ZERO if flat.is_zero_approx() else flat * 12.0 + Vector3.UP * 2.8


## La vitesse après un coup. push : direction du coup, longue comme sa force. Un coup
## donné en courant compte pour deux.
static func knock(speed: Vector3, push: Vector3, grounded: bool) -> Vector3:
	var v := speed / RATE
	var flat := Vector3(push.x, 0, push.z)
	var left := minf(flat.length(), KNOCK + KNOCK_MORE)
	for most: float in [KNOCK, KNOCK_MORE]:
		var force := minf(left, most)
		left -= force
		if force > 0.001:
			v = Vector3(v.x / 2.0, minf(KNOCK, v.y / 2.0 + force) if grounded else v.y, v.z / 2.0) + flat.normalized() * force
	return v * RATE
