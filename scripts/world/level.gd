class_name Level
extends Node3D
## Base de toutes les phases. Une phase se construit dans _ready() et change
## de phase par Net.ready_for() (tout le monde) ou Net.travel() (hôte).
##
## Messages réseau, à surcharger au besoin :
##   on_event(sender, what, args)    décision de l'hôte, reçue par tous
##   on_request(sender, what, args)  demande d'un joueur, reçue par l'hôte
##   on_told(sender, what, args)     effet sans enjeu, reçu par les autres

var player: Player ## Null pour les phases sans joueur à pied (descente).
var needs_player := true
var skiing := false ## Les autres joueurs portent des skis.


const MAX_CORPSES := 8

var corpses: Dictionary[int, Corpse] = {}
var _deaths := 0


func spawn() -> Transform3D:
	return Transform3D.IDENTITY


func begin() -> void:
	pass


## Décale les joueurs pour qu'ils n'apparaissent pas les uns dans les autres.
func spawn_offset(slot: int) -> Vector3:
	return Vector3([0.0, 1.3, -1.3, 2.6][slot], 0, 0)


## Objet demandé dans l'inventaire créatif.
func conjure(item: String) -> void:
	Game.add_item(item)


func peer_of(node: Node3D) -> int:
	return (node as Avatar).peer if node is Avatar else Net.me()


func body_of(peer: int) -> Node3D:
	for node in get_tree().get_nodes_in_group("players"):
		if peer_of(node) == peer and not node.is_queued_for_deletion():
			return node
	return null


## Quelqu'un meurt : son cadavre reste au sol, et il réapparaît au départ.
## Appelé chez tous les joueurs, dans le même ordre : les numéros concordent.
func death(peer: int, push: Vector3, delay := 0.0) -> void:
	_deaths += 1
	var number := _deaths
	if delay > 0.0 and not Game.fast:
		await get_tree().create_timer(delay, false).timeout
		if not is_inside_tree():
			return
	var body := body_of(peer)
	if body == null:
		return
	var at := Transform3D(Basis(Vector3.UP, body.rotation.y), body.feet())
	corpses[number] = Corpse.drop(self, number, Net.look(peer), skiing, at, push)
	if corpses.size() > MAX_CORPSES:
		var oldest: int = corpses.keys().min()
		corpses[oldest].queue_free()
		corpses.erase(oldest)
	Sfx.play("thump", -2.0, 0.7)
	if peer != Net.me():
		return
	player.die(corpses[number])
	if not Game.fast:
		await get_tree().create_timer(1.8, false).timeout
		if not is_inside_tree():
			return
	var back := spawn()
	back.origin += back.basis * spawn_offset(Net.slot(peer))
	player.set_mode(Player.Mode.SKI if skiing else Player.Mode.WALK)
	player.place(back)


func sky(top: Color, horizon: Color, ambient: float, fog: Color, fog_density: float) -> Environment:
	var material := ProceduralSkyMaterial.new()
	material.sky_top_color = top
	material.sky_horizon_color = horizon
	material.ground_bottom_color = horizon
	material.ground_horizon_color = horizon
	material.sun_angle_max = 9
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = material
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = horizon.lerp(Color.WHITE, 0.3)
	env.ambient_light_energy = ambient * (0.85 if Game.on_web else 1.0)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = fog_density > 0.0
	env.fog_light_color = fog
	env.fog_density = fog_density
	env.fog_sky_affect = 0.25
	env.glow_enabled = not Game.low_quality
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.95
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.16
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	return env


func sun(color: Color, energy: float, angles: Vector3) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.light_color = color
	# Le moteur des navigateurs additionne les lumières plus fort.
	light.light_energy = energy * (0.45 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0)
	light.rotation_degrees = angles
	light.shadow_enabled = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if Game.low_quality else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	light.directional_shadow_max_distance = 55 if Game.low_quality else 130
	add_child(light)
	return light


func bulb(pos: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	add_child(light)
	return light
