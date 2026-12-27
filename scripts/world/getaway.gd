extends "res://scripts/world/resort.gd"
## La fuite, juste après le chalet : le village sous la lune, la Vieille Porsche devant
## le garage. On roule jusqu'aux jetskis, on monte soi-même un kit neige, on vole un
## deltaplane dans la remise, puis on passe le col en motoneige.

const GARAGE := Vector3(15, 0, -393) ## La voiture, à côté du chalet.
const SHED := Vector3(30, 0, -327) ## La remise aux deltaplanes.
const FLEET := 5 ## Jetskis et kits : deux places chacun.
const PASS := 2.0 ## Passé cette ligne (z), on bascule de l'autre côté de la montagne.

var _sleigh: Sleigh ## Le père Fouettard nous cherche, de là-haut.
var _orbit := 0.0
var _step := -1
var _told := 0.0


func _init() -> void:
	super()
	night = true


func tune() -> String:
	return "chasse"


func spawn() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), ground(GARAGE + Vector3(3.0, 0, -1.5)) + Vector3.UP * 0.1)


func _ready() -> void:
	super()
	if _watcher:
		_watcher.queue_free()
		_watcher = null
	offered.append(Game.GLIDER)
	for i in FLEET - 1: # Le premier est déjà dans la neige, à côté du premier jetski.
		loot.add(JetBody.KIT, ground(_berth(i + 1) + Vector3(2.0, 0, 0.6)) + Vector3.UP * 0.16)
	_sleigh = Sleigh.create(2)
	add_child(_sleigh)
	var driver := Noel.new()
	_sleigh.drive(driver)
	driver.position += Noel.PERCH
	driver.drive()
	_fly(0.0)


## Le décor de la station, plus la remise et le col.
func _village() -> void:
	super()
	_shed()
	_gate()


## La place du jetski numéro i, en rang au bord du village.
func _berth(i: int) -> Vector3:
	return JETTY + Vector3(0, 0, -i * 4.2)


func _shed() -> void:
	var at := ground(SHED)
	var lp := _put(SHED.x, SHED.z, -PI / 2)
	var wood := Color("6e4a30")
	lp.box(Vector3(6.4, 0.16, 3.2), Vector3(0, 0.08, 0), wood.darkened(0.2))
	for row in 6:
		lp.box(Vector3(6.4, 0.42, 0.14), Vector3(0, 0.36 + row * 0.44, -1.5), wood if row % 2 == 0 else wood.lightened(0.07))
	for side: float in [-3.1, 3.1]:
		for row in 6:
			lp.box(Vector3(0.14, 0.42, 3.0), Vector3(side, 0.36 + row * 0.44, 0), wood.darkened(0.08 * (row % 2)))
		lp.box(Vector3(0.18, 2.9, 0.18), Vector3(side, 1.45, 1.5), wood.darkened(0.35))
	lp.roof(3.8, 1.0, 7.0, Vector3(0, 2.85, 0), Color("4a3022"))
	lp.roof(4.1, 1.0, 6.7, Vector3(0, 3.05, 0), Scenery.SNOW)
	var turn := Basis(Vector3.UP, -PI / 2)
	LowPoly.solid_box(self, Vector3(0.3, 3, 6.4), at + turn * Vector3(0, 1.5, -1.5))
	for side: float in [-3.1, 3.1]:
		LowPoly.solid_box(self, Vector3(3.0, 3, 0.3), at + turn * Vector3(side, 1.5, 0))
	for i in 5: # Pliés, pendus au mur du fond.
		var wing := Loot.prop(Game.GLIDER)
		add_child(wing)
		wing.scale *= 2.2
		wing.global_transform = Transform3D(turn * Basis(Vector3.BACK, PI / 2) * Basis.from_scale(wing.scale), at + turn * Vector3(-2.4 + i * 1.2, 1.5, -1.2))
	bulb(at + turn * Vector3(0, 2.5, 0.6), Color("ffb347"), 2.0, 9)
	_label("REMISE", at + turn * Vector3(0, 2.75, 1.62), 0.006)
	(get_child(-1) as Label3D).rotation.y = -PI / 2
	Interactable.create(self, at + turn * Vector3(0, 1.3, -0.9), "Voler un deltaplane", _steal, 3.6, Vector3(1.4, 2.4, 6.0))


## Le col : deux mâts, une banderole, et la pente qui repart de l'autre côté.
func _gate() -> void:
	var lp := _put(0, 0)
	for side: float in [-9.0, 9.0]:
		lp.cyl(0.16, 0.22, 5.6, Vector3(side, 2.8, 0), Color("3a2a20"), 7)
		_glow.at(ground(Vector3(side, 0, 0))).ball(0.28, Vector3(0, 5.8, 0), Color("ffb347"))
		bulb(ground(Vector3(side, 0, -1)) + Vector3.UP * 5.0, Color("ffb347"), 2.0, 14)
	lp.box(Vector3(18.4, 1.0, 0.14), Vector3(0, 4.9, 0), Color("7a2430"))
	_label("COL  ·  VERS LA VALLÉE", ground(Vector3.ZERO) + Vector3(0, 4.92, -0.1), 0.0085)
	(get_child(-1) as Label3D).rotation.y = PI


func _steal() -> void:
	if Game.items.has(Game.GLIDER):
		Game.say("Tu en as déjà un.")
		return
	Net.request("help", [Game.GLIDER])
	Game.say("Volé ! Il se porte à la place du plastron.")


func begin() -> void:
	breeze.snow = Fx.snowfall(player)
	player.set_mode(player.standing())
	player.cold = true
	if Net.is_host() and vehicles.all.is_empty():
		Net.event("parked", [1, Game.VEHICLES.find("Vieille Porsche"), ground(GARAGE) + Vector3.UP * 0.1, PI])
		for i in FLEET:
			Net.event("parked", [2 + i, Game.VEHICLES.find(JetBody.JET), ground(_berth(i)) + Vector3.UP * 0.1, PI / 2])
	Game.say("La voiture a tenu jusqu'ici ! Il selle déjà ses rennes. Roule jusqu'aux jetskis, au milieu du village.")
	_guide_me()


## Dit quoi faire, selon ce que l'on a : le jeu, lui, ne donne rien.
func _guide_me() -> void:
	var on_sled: bool = player.vehicle != null and player.vehicle.kind == JetBody.SLED
	var built := vehicles.all.values().any(func(v: Vehicle) -> bool: return v.kind == JetBody.SLED)
	var next := 0
	if built or on_sled:
		next = 2 if not Game.items.has(Game.GLIDER) else (4 if on_sled else 3)
	elif player.global_position.distance_to(ground(JETTY)) < 24.0 or Game.items.has(JetBody.KIT):
		next = 1
	if next != _step:
		_step = next
		Game.objective(["Conduire la Vieille Porsche jusqu'aux jetskis du village", "Ramasser un kit neige et le monter sur un jetski", "Voler un deltaplane dans la remise", "Monter sur une motoneige", "Remonter la piste et passer le col"][next])


func _update_night(p: Vector3) -> void:
	_guide_me()
	_told -= get_physics_process_delta_time()
	if p.z > PASS and _told <= 0.0:
		_told = 3.0
		_cross()


## Au col. Chacun doit avoir de quoi descendre, et tout le monde passe ensemble.
func _cross() -> void:
	if not Net.is_creative(Net.me()):
		if player.vehicle == null or player.vehicle.kind != JetBody.SLED:
			Game.say("À pied ou en voiture, la descente te tuerait : il te faut une motoneige.")
			return
		if not Game.items.has(Game.GLIDER):
			Game.say("Sans deltaplane, tu finirais dans les rochers : il y en a dans la remise du village.")
			return
	Net.ready_for("descent")


func _fly(dt: float) -> void:
	_orbit += dt * 0.16
	var at := Vector3(cos(_orbit) * 58.0, 46.0 + sin(_orbit * 2.3) * 6.0, -330.0 + sin(_orbit) * 74.0)
	var way := Vector3(-sin(_orbit) * 58.0, cos(_orbit * 2.3) * 2.0, cos(_orbit) * 74.0)
	_sleigh.global_transform = Transform3D(Basis.looking_at(way), at)
	_sleigh.gait(Reindeer.Gait.GALLOP, 1.0)


func _process(dt: float) -> void:
	_fly(dt)
