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
var has_bag := false ## Pas de joueur à pied, mais un inventaire (descente).
var snowy := false ## Dehors, dans la neige : on peut y skier.

const MAX_CORPSES := 12
const RESPAWN := 60.0 ## Secondes à terre avant de revenir tout seul.

var corpses: Dictionary[String, Corpse] = {}
var downed: Dictionary[int, Corpse] = {} ## Joueurs à terre, à réanimer.
var loot := Loot.new()
var portals := Portals.new()
var vehicles := Vehicles.new()
var gravity := GravityGun.new()
var shots := Shots.new()
var breeze: Breeze ## Dehors seulement.
var fireflies: Fireflies ## Dehors, la nuit.
var _deaths: Dictionary[int, int] = {}
var _dying: Dictionary[int, bool] = {}
var _stains: Array[Corpse] = [] ## Sang laissé par ceux qui se sont relevés.
var dark := false ## Lumière coupée : on ne voit que ce qu'on éclaire.
var bare := false ## Ni barre d'objets ni vie à l'écran : on n'y joue pas encore.
var offered: Array[String] = [] ## Ce dont chacun peut se servir ici, un exemplaire par joueur.
var flyable := false ## On peut y sauter dans le vide et ouvrir son deltaplane.
var lent := false ## Le Père Noël prête une aile à qui n'en a pas.
var landings: Landings ## Où l'on peut se laisser tomber.
var belted := false ## Sur un siège, on ne se lève pas : on saute, en s'accroupissant deux fois.
var _wiping := false
var _down_for: Dictionary[int, float] = {}
var _left_behind := 0 ## Corps abandonnés jusqu'ici.


func _init() -> void:
	loot.level = self
	add_child(loot)
	portals.level = self
	add_child(portals)
	vehicles.level = self
	add_child(vehicles)
	gravity.level = self
	add_child(gravity)
	shots.level = self
	add_child(shots)


func on_request(sender: int, what: String, args: Array) -> void:
	if fireflies and fireflies.request(sender, what, args):
		return
	if not loot.request(sender, what, args):
		vehicles.request(sender, what, args)


func on_event(_sender: int, what: String, args: Array) -> void:
	if what == "wipe":
		_wake_all(args[0])
	elif what == "respawn":
		_respawn(args[0], args[1])
	elif fireflies and fireflies.event(what, args):
		return
	elif not loot.event(what, args):
		vehicles.event(what, args)


## Ce que doit savoir un joueur qui arrive en cours de partie.
func snapshot() -> Dictionary:
	var bodies := []
	for id in corpses:
		var corpse := corpses[id]
		if corpse.torso() and corpse.peer != 0:
			bodies.append([id, corpse.peer, corpse.torso().global_position, corpse.waiting()])
	return {"chances": Game.chances, "loot": loot.snapshot(), "bodies": bodies, "portals": portals.snapshot(), "vehicles": vehicles.snapshot(), "swarms": fireflies.snapshot() if fireflies else []}


## Reçu à l'arrivée, ou d'un nouvel hôte : peut être appliqué plusieurs fois.
func restore(_sender: int, _what: String, args: Array) -> void:
	var now: Dictionary = args[0]
	if now.is_empty():
		return
	Game.chances = now.chances
	loot.restore(now.loot)
	portals.restore(now.portals)
	vehicles.restore(now.vehicles)
	if fireflies:
		fireflies.restore(now.swarms)
	for body: Array in now.bodies:
		if corpses.has(body[0]):
			continue
		var corpse := Corpse.drop(self, body[0], body[1], Transform3D(Basis.IDENTITY, body[2] - Vector3.UP * 0.9), Vector3.ZERO)
		corpses[body[0]] = corpse
		_deaths[body[1]] = maxi(_deaths.get(body[1], 0), int(str(body[0]).get_slice(":", 1)))
		if body[3]:
			downed[body[1]] = corpse
		else:
			corpse.split()


## Ce joueur vient de devenir l'hôte.
func take_over() -> void:
	pass


func on_peer_left(peer: int) -> void:
	if Net.is_host() and not loot.carried(peer).is_empty():
		Net.event("returned", [peer])
	downed.erase(peer)
	_check_wipe()


## La musique de cette phase, voir Jukebox.
func tune() -> String:
	return "calme"


func spawn() -> Transform3D:
	return Transform3D.IDENTITY


func begin() -> void:
	pass


## La place réservée à ce joueur : [siège, endroit], [] s'il choisit la sienne.
func berth(_peer: int) -> Array:
	return []


## Assis : ce que « Agir » propose à la place de « Se lever », "" pour rien…
func seated_prompt() -> String:
	return ""


## … et ce qu'il fait.
func seated_use() -> void:
	pass


## Sur un siège où l'on est attaché : deux fois accroupi.
func leap() -> void:
	pass


## Décale les joueurs pour qu'ils n'apparaissent pas les uns dans les autres.
func spawn_offset(slot: int) -> Vector3:
	# Dehors, les suivants se rangent derrière ; à l'intérieur, ils s'écartent d'eux-mêmes.
	return Vector3([0.0, 1.3, -1.3, 2.6][slot % 4], 0, slot / 4 % 8 * 1.6 if snowy else 0.0)


## Objet pris dans l'inventaire créatif : il est déjà au bout de la souris.
func conjure(item: String) -> void:
	Net.request("conjure", [Game.ITEMS.find(item)])


## Toute une case sortie de l'inventaire : elle tombe devant soi.
func throw_away(slot: int) -> void:
	if player == null or player.mode not in [Player.Mode.WALK, Player.Mode.SKI]:
		return
	var item := Game.slots[slot]
	var mine := loot.carried(Net.me()).filter(func(index: int) -> bool: return loot.things[index].item == item)
	for index: int in mine.slice(0, Game.count_in(slot)):
		Net.request("throw", [index, player.throw_point()])


## Passant à portée de poing : [sorte, numéro, position], [] s'il n'y en a pas.
func npc_facing(_from: Player) -> Array:
	return []


## Où se tiennent ceux qu'on ne peut pas traverser, autres que les joueurs.
func solids(_near: Vector3) -> Array:
	return []


## Mon obus vient d'exploser ici.
func blast(_at: Vector3) -> void:
	pass


## Ce que le gravity gun peut prendre de plus dans cette phase : [sorte, clé,
## repère, boîte dans ce repère]. limp : aussi ceux qui sont renversés.
func grabbable(_limp := false) -> Array:
	return []


## Ce qu'on voit d'une de ces prises, null si elle n'est plus là.
func held(_kind: int, _key: Variant) -> Node3D:
	return null


## Rapproche une de ces prises de goal. Renvoie son centre, INF si elle n'est plus là.
func tow(_kind: int, _key: Variant, _goal: Vector3, _dt: float) -> Vector3:
	return Vector3.INF


## Cette prise est lâchée ici, avec cet élan.
func toss(_kind: int, _key: Variant, _at: Vector3, _push: Vector3) -> void:
	pass


## Hôte : une balle de sniper touche une de ces choses, propres à la phase.
func shot(_kind: int, _key: Variant, _spot: Vector3, _push: Vector3) -> void:
	pass


## Où se trouve un joueur, pour le chat de proximité. INF si on ne le sait pas.
func spot(peer: int) -> Vector3:
	var body := body_of(peer)
	return body.global_position if body else Vector3.INF


## Peut-il se servir de cet objet ? En survie, il faut l'avoir sur soi.
func armed(peer: int, item: String) -> bool:
	return Net.is_creative(peer) or loot.held(peer, item) >= 0


func peer_of(node: Node3D) -> int:
	return (node as Avatar).peer if node is Avatar else Net.me()


func body_of(peer: int) -> Node3D:
	for node in get_tree().get_nodes_in_group("players"):
		if peer_of(node) == peer and not node.is_queued_for_deletion():
			return node
	return null


## Quelqu'un meurt : il reste à terre, ses objets autour de lui, jusqu'à ce
## qu'un autre joueur le réanime. Appelé chez tous les joueurs.
func death(peer: int, push: Vector3, delay := 0.0) -> void:
	if downed.has(peer) or _dying.has(peer) or Net.is_vanished(peer):
		return
	if delay > 0.0 and not Game.fast:
		_dying[peer] = true
		await get_tree().create_timer(delay, false).timeout
		_dying.erase(peer)
		if not is_inside_tree():
			return
		if Net.is_creative(peer): # Passé en créatif juste à temps.
			if peer == Net.me():
				player.set_mode(player.standing())
			return
	var body := body_of(peer)
	if body == null:
		return
	_deaths[peer] = _deaths.get(peer, 0) + 1
	var id := "%d:%d" % [peer, _deaths[peer]]
	var at := Transform3D(Basis(Vector3.UP, body.rotation.y), body.feet())
	var corpse := Corpse.drop(self, id, peer, at, push)
	corpses[id] = corpse
	downed[peer] = corpse
	_tidy()
	if peer == Net.me():
		player.die(corpse)
	else:
		(body as Avatar).mode = Player.Mode.DEAD
		Game.say("%s est à terre ! Va le réanimer." % Net.title(peer))
	if Net.is_host():
		_check_wipe()


## Les corps les plus anciens disparaissent, jamais ceux des joueurs à réanimer.
func _tidy() -> void:
	for old: String in corpses.keys():
		if corpses.size() > MAX_CORPSES and not downed.values().has(corpses[old]):
			corpses[old].queue_free()
			corpses.erase(old)


## Relevé : il ne reste de ce corps que son sang.
func _leave_stain(corpse: Corpse) -> void:
	corpses.erase(corpse.id)
	corpse.vacate()
	_stains.append(corpse)
	if _stains.size() > MAX_CORPSES:
		_stains.pop_front().queue_free()


## Revenu tout seul : son corps reste, coupé en deux.
func _leave_body(corpse: Corpse) -> void:
	if corpse.peer == 0: # Un passant peut mourir plusieurs fois.
		corpses.erase(corpse.id)
		_left_behind += 1
		corpse.id += "+%d" % _left_behind
		corpses[corpse.id] = corpse
	corpse.split()


func _floor_below(at: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 400.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return at if hit.is_empty() else hit.position


## Réanimé par un autre joueur, à l'endroit où se trouve son corps.
func revive(peer: int) -> void:
	if not downed.has(peer):
		return
	var corpse := downed[peer]
	downed.erase(peer)
	var at := _floor_below(corpse.torso().global_position)
	_leave_stain(corpse)
	if peer == Net.me():
		player.rise(at)


## À terre depuis une minute : on revient tout seul au départ. Chacun compte, pour
## qu'un nouvel hôte continue ; l'hôte décide. À appeler à chaque image.
func _count_down(dt: float) -> void:
	for peer: int in _down_for.keys():
		if not downed.has(peer):
			_down_for.erase(peer)
	for peer in downed:
		_down_for[peer] = _down_for.get(peer, 0.0) + dt
		if _down_for[peer] >= RESPAWN and Net.is_host() and not _wiping:
			_down_for[peer] = 0.0
			Net.event("respawn", [peer, _chances_after()])
			return
	Game.back_in = RESPAWN - _down_for[Net.me()] if downed.has(Net.me()) and Net.crew().size() > 1 else -1.0


## Ce qu'il reste de chances quand quelqu'un revient tout seul.
func _chances_after() -> int:
	return Game.chances


func _respawn(peer: int, chances: int) -> void:
	if not downed.has(peer):
		return
	Game.chances = chances
	_down_for.erase(peer)
	var corpse := downed[peer]
	downed.erase(peer)
	_leave_body(corpse)
	if peer == Net.me():
		_start_again()
		Game.say("Tu reviens au départ.")
	else:
		Game.say("%s revient au départ." % Net.title(peer))


func _start_again() -> void:
	var back := spawn()
	back.origin += back.basis * spawn_offset(Net.slot(Net.me()))
	player.rise(back.origin)
	player.place(back)
	Game.health = Game.MAX_HEALTH


func all_down() -> bool:
	return Net.crew().all(func(peer: int) -> bool: return downed.has(peer))


## Hôte : quand plus personne n'est debout, tout le monde repart du départ.
func _check_wipe() -> void:
	if not Net.is_host() or _wiping or not needs_player or not all_down():
		return
	_wiping = true
	if not Game.fast:
		await get_tree().create_timer(3.5, false).timeout
	_wiping = false
	if is_inside_tree() and all_down():
		wiped()


## À surcharger pour faire payer cette défaite.
func wiped() -> void:
	Net.event("wipe", [Game.chances])


func _wake_all(chances: int) -> void:
	Game.chances = chances
	var before: Array[Corpse] = []
	before.assign(downed.values())
	var mine := downed.has(Net.me())
	downed.clear()
	for corpse in before:
		_leave_body(corpse)
	if mine:
		_start_again()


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
	Daylight.set_sky(env.ambient_light_color, env.ambient_light_energy)
	Daylight.set_dome(top, horizon)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = fog_density > 0.0
	env.fog_light_color = fog
	env.fog_density = fog_density
	env.fog_sky_affect = 0.25
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.95
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.16
	var world := WorldEnvironment.new()
	world.environment = env
	world.add_to_group(Quality.SKY)
	env.set_meta("dedans", not snowy)
	Quality.sky(env)
	add_child(world)
	var ink := Ink.new()
	Quality.extra(ink)
	add_child(ink)
	return env


func sun(color: Color, energy: float, angles: Vector3) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.light_color = color
	Quality.shine(light, energy)
	light.rotation_degrees = angles
	Daylight.set_sun(color, light.light_energy, light.basis.z)
	light.add_to_group(Quality.SUN)
	Quality.sun(light)
	add_child(light)
	return light


func bulb(pos: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.add_to_group(Quality.LAMP)
	Quality.lamp(light)
	add_child(light)
	return light
