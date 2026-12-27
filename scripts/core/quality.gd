class_name Quality
extends RefCounted
## Les trois modes de détails : Minimum, Moyen et Ultra.
##
## - Minimum : pour les appareils lents. Image calculée plus petite, sans ombres, sans
##   encrage ni crayon, sans rien de décoratif dans l'air.
## - Moyen : le jeu tel qu'il est pensé, allégé sur téléphone et dans un navigateur.
## - Ultra : tout, sans compter. Sur PC, il passe au moteur de rendu « Forward+ », qui sait
##   faire l'ombre des recoins, la lumière qui rebondit et la brume éclairée. Ce moteur se
##   choisit au lancement : il faut donc relancer le jeu (voir needs_restart).
##
## Ce qui fait partie du jeu (ennemis, objets, messages, distance de vue) ne change jamais.

enum Mode { LOW, MEDIUM, ULTRA }

const NAMES: Array[String] = ["Minimum", "Moyen", "Ultra"]
const RENDERER := "user://rendu.cfg" ## Lu par Godot avant de démarrer, voir project.godot.

## Groupes de ce qui se règle sans recharger le décor.
const EXTRA := &"superflu"
const SKY := &"ciel"
const SUN := &"soleil"
const LAMP := &"lampe"


static func weak_device() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web")


## Le moteur le plus complet tourne.
static func rich() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


## Peut-on changer de moteur de rendu ? Seulement dans l'application pour PC.
static func can_be_rich() -> bool:
	return not weak_device() and DisplayServer.get_name() != "headless"


## Il manque une partie du rendu Ultra tant que le jeu n'est pas relancé.
static func needs_restart() -> bool:
	return can_be_rich() and Game.quality == Mode.ULTRA and not rich()


## Le moteur à utiliser au prochain lancement.
static func choose_renderer(mode: Mode) -> void:
	if not can_be_rich():
		return
	if mode == Mode.ULTRA:
		var file := ConfigFile.new()
		file.set_value("rendering", "renderer/rendering_method", "forward_plus")
		file.save(RENDERER)
	elif FileAccess.file_exists(RENDERER):
		DirAccess.remove_absolute(RENDERER)


## Applique le mode à tout ce qui est déjà là.
static func apply(tree: SceneTree) -> void:
	LowPoly.refresh()
	screen(tree.root)
	for node in tree.get_nodes_in_group(SKY):
		sky((node as WorldEnvironment).environment)
	for node in tree.get_nodes_in_group(SUN):
		sun(node)
	for node in tree.get_nodes_in_group(LAMP):
		lamp(node)
	for node in tree.get_nodes_in_group(EXTRA):
		_show(node)


static func screen(view: Viewport) -> void:
	var ultra := Game.quality == Mode.ULTRA
	var low := Game.quality == Mode.LOW
	view.msaa_3d = Viewport.MSAA_DISABLED if low else (Viewport.MSAA_4X if ultra else Viewport.MSAA_2X)
	# En Ultra sur PC, l'image est calculée plus grande que l'écran : plus un trait ne scintille.
	view.scaling_3d_scale = (0.6 if weak_device() else 0.7) if low else (1.5 if ultra and not weak_device() else 1.0)
	view.use_debanding = ultra
	view.positional_shadow_atlas_size = 8192 if ultra and not weak_device() else (4096 if ultra or not weak_device() else 2048)
	view.mesh_lod_threshold = 4.0 if low else (0.5 if ultra else 1.0)
	RenderingServer.directional_shadow_atlas_set_size(8192 if ultra and not weak_device() else (4096 if ultra or not weak_device() else 2048), not ultra)
	var soft := RenderingServer.SHADOW_QUALITY_SOFT_ULTRA if ultra else RenderingServer.SHADOW_QUALITY_SOFT_LOW
	RenderingServer.directional_soft_shadow_filter_set_quality(soft)
	RenderingServer.positional_soft_shadow_filter_set_quality(soft)


static func sky(env: Environment) -> void:
	env.glow_enabled = not Game.low_quality
	var full := Game.quality == Mode.ULTRA and rich()
	env.ssao_enabled = full
	env.ssil_enabled = full
	# Une brume que les lampes éclairent. Dehors, elle ternirait les montagnes.
	env.volumetric_fog_enabled = full and env.get_meta("dedans", false)
	var ultra := Game.quality == Mode.ULTRA
	env.glow_intensity = 0.8 if ultra else 0.55
	env.glow_bloom = 0.07 if ultra else 0.04
	if not full:
		return
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.8
	env.ssao_light_affect = 0.12
	env.ssil_radius = 6.0
	env.ssil_intensity = 1.6
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_ULTRA, false, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_HIGH, false, 0.5, 4, 50.0, 300.0)
	RenderingServer.environment_set_volumetric_fog_volume_size(128, 128)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_length = 60.0
	env.volumetric_fog_albedo = Color("c8d6f0")
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0


## Le moteur des navigateurs additionne plus fort une lumière qui fait des ombres.
static func share(shadows: bool) -> float:
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return 1.0
	return 0.38 if shadows else 1.0


## La force voulue pour le soleil, avant cette correction, est dans « force ».
static func shine(light: DirectionalLight3D, energy: float) -> void:
	light.set_meta("force", energy)
	light.light_energy = energy * share(Game.quality != Mode.LOW)


static func sun(light: DirectionalLight3D) -> void:
	var ultra := Game.quality == Mode.ULTRA
	light.shadow_enabled = Game.quality != Mode.LOW
	shine(light, light.get_meta("force", light.light_energy))
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if Game.low_quality else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	light.directional_shadow_max_distance = 55 if Game.low_quality else (220 if ultra else 130)
	light.directional_shadow_blend_splits = ultra
	light.light_volumetric_fog_energy = 0.25


## En Ultra, les lampes font de vraies ombres.
static func lamp(light: OmniLight3D) -> void:
	light.shadow_enabled = Game.quality == Mode.ULTRA
	light.light_volumetric_fog_energy = 2.5
	light.shadow_bias = 0.06
	light.distance_fade_enabled = light.shadow_enabled
	light.distance_fade_begin = 90.0
	light.distance_fade_shadow = 26.0
	light.distance_fade_length = 8.0


## Décor dont on se passe en mode Minimum.
static func extra(node: Node3D) -> void:
	node.add_to_group(EXTRA)
	_show(node)


static func _show(node: Node3D) -> void:
	var on := Game.quality != Mode.LOW and (Game.cartoon or not node is Ink)
	node.visible = on
	node.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if node is SunShafts:
		(node as SunShafts).rest(not on)
