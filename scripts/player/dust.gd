class_name Dust
extends Node3D
## La poussière que soulèvent les pieds d'un joueur : une traînée quand il court ou
## glisse, un nuage quand il saute, retombe ou s'élance. Dehors, c'est de la neige.

const SNOW := Color("8597b4") ## Bien plus sombre que la neige, sinon on ne la verrait pas.
const EARTH := Color("b39a78")

var snowy := false
var _run: CPUParticles3D
var _slide: CPUParticles3D
var _was_sliding := false
var _air := 0.0 ## Depuis quand les pieds ne touchent plus rien.


func _ready() -> void:
	_run = Fx.dust(self, 40, 1.0, 0.62)
	_slide = Fx.dust(self, 70, 1.3, 0.85)
	_slide.position.z = -0.5 # On glisse les pieds devant.


## À chaque image. running et sliding ne comptent que les pieds au sol.
func follow(running: bool, sliding: bool, grounded := true) -> void:
	# Une bosse les décolle un instant : couper la traînée l'effacerait en entier.
	_air = 0.0 if grounded else _air + get_process_delta_time()
	grounded = _air < 0.15
	_run.emitting = running and grounded and not sliding
	_slide.emitting = sliding and grounded
	if sliding and not _was_sliding:
		puff(1.0)
	_was_sliding = sliding
	_run.color = tint()
	_slide.color = tint()


## Assortie au sol, et sombre dans le noir : elle ne brille pas.
func tint() -> Color:
	var bright := minf(1.0, 0.2 + 1.7 * Daylight.shade())
	var shown := Daylight.counted(SNOW if snowy else EARTH) * bright
	return Color(shown.x, shown.y, shown.z)


## Un nuage en couronne autour des pieds ; force de 0 à 1.
func puff(force: float) -> void:
	if not is_visible_in_tree():
		return
	var ring := Fx.dust(get_parent().get_parent(), int(16 + 20 * force), 1.1, 0.8)
	ring.add_to_group("puffs")
	ring.color = tint()
	ring.global_position = global_position + Vector3.UP * 0.08
	ring.direction = Vector3.RIGHT
	ring.spread = 180.0
	ring.flatness = 0.85
	ring.initial_velocity_min = 0.7 + 0.8 * force
	ring.initial_velocity_max = 1.3 + 1.9 * force
	ring.damping_min = 1.5
	ring.damping_max = 3.0
	ring.one_shot = true
	ring.explosiveness = Fx.BURST
	ring.emitting = true
	ring.finished.connect(ring.queue_free)
