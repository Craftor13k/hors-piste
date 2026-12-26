class_name Punch
extends RefCounted
## Le coup de poing : sa portée, sa charge et ce qu'il fait.
##
## On peut toujours taper, mais la charge repart de zéro à chaque coup : taper vite
## fait peu de dégâts, attendre que la barre soit pleine en fait bien plus.

const REACH := 3.0 ## Du joueur à sa cible, en mètres.
const WIDE := 0.6 ## Le regard peut passer à côté du corps, de tant de mètres.
const FULL := 0.6 ## Secondes pour charger entièrement un coup.
const DAMAGE := 10.0 ## Vie retirée par un coup chargé, sur 100.
const WEAK := 0.2 ## Part qui reste sans aucune charge.
const CRITICAL := 1.5 ## En redescendant d'un saut.
const MAX_PUSH := Stride.KNOCK + Stride.KNOCK_MORE
const LATE := 150 ## Millisecondes de retard du réseau pardonnées.


static func damage(charge: float, critical: bool) -> float:
	return DAMAGE * lerpf(WEAK, 1.0, charge * charge) * (CRITICAL if critical else 1.0)


## Recul donné à la cible, à lire avec Stride.knock. way : de moi vers elle.
static func push(way: Vector3, sprinting: bool) -> Vector3:
	return Vector3(way.x, 0, way.z).normalized() * (MAX_PUSH if sprinting else Stride.KNOCK)


## [dégâts, critique] lus dans un message reçu, ramenés à ce qui est possible.
## Sans eux, c'est un coup chargé ordinaire.
static func read(args: Array, from: int) -> Array:
	if args.size() < from + 2 or not args[from] is float or not is_finite(args[from]) or not args[from + 1] is bool:
		return [DAMAGE, false]
	return [clampf(args[from], 0.0, damage(1.0, args[from + 1])), args[from + 1]]


## Dégâts au plus permis si le coup précédent date de tant de millisecondes.
static func most(since: int, critical: bool) -> float:
	return damage(clampf((since + LATE) / (FULL * 1000.0), 0.0, 1.0), critical)
