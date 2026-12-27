extends NightLand
## L'évasion : le toit de la prison, les sirènes, un vol en deltaplane jusqu'à une voiture,
## et la police à nos trousses dans le parc d'une villa. Semée, elle laisse la route du
## télésiège, au pied de la montagne.

const ROOF := 26.0
const JAIL := Vector3(0, 0, -800)
const START := Vector3(0, 0, -688) ## Les voitures garées, le long de la route.
const VILLA := Vector3(0, 0, -520)
const GATE := Vector3(0, 0, -352) ## Le portail du domaine, fermé tant qu'on est suivi.
const BARN := Vector3(-78, 0, -470) ## La grange où se cacher.
const LIFT_X := 0.0
const CARS: Array[String] = ["Porsche 911", "Ferrari F40", "Ancienne Porsche", "Lamborghini Huracan", "Ferrari 458 Italia", "Porsche 911"]
const COPS := 3
const SPEED := 20.0 ## m/s de la police ; un peu plus quand elle est loin derrière.
const SIGHT := 58.0 ## Au-delà, elle nous perd de vue…
const ESCAPE := 5.0 ## … et pendant ce temps-là, elle abandonne.
const BUST := 3.0 ## Rattrapé, et presque arrêté, pendant ce temps : pris.
const CRUMB := 2.0 ## Mètres entre deux points de la piste qu'elle suit.
## Haies du parc : centre (x, z), longueur, vrai si elles vont d'est en ouest.
const HEDGES: Array[Array] = [[-34, -600, 40, true], [34, -600, 40, true], [-60, -560, 44, false], [60, -560, 44, false], [-30, -455, 34, true], [30, -455, 34, true], [-58, -425, 40, false], [58, -425, 40, false], [0, -415, 46, true]]

var lift: Chairlift
var chased := false ## La police est lancée.
var lost := false ## Semée !
var _patrol: Array[CarBody] = []
var _lamps: Array[OmniLight3D] = []
var _goals: Array[Transform3D] = []
var _trail := PackedVector3Array() ## Hôte : la piste de celui qu'on poursuit.
var _reached: Array[float] = [] ## Où en est chaque voiture sur cette piste, en points.
var _prey := 0
var _far_for := 0.0
var _near_for := 0.0
var _rest := 0.0 ## La police reprend ses esprits.
var _tick := 0
var _clock := 0.0
var _alarms: Array[OmniLight3D] = [] ## Les sirènes du toit.
var _barrier: StaticBody3D
var _bars: Node3D
var _step := -1
var _going := false


func tune() -> String:
	return "chasse" if not lost else "calme"


func land(x: float, z: float) -> float:
	return LowPoly.surface(_height, Vector2(-126, -870), 6.0, x, z)


static func _height(x: float, z: float) -> float:
	var up := 60.0 * pow(clampf((z + 260.0) / 260.0, 0.0, 1.0), 1.3)
	var bank := maxf(0.0, absf(x) - 96.0)
	return up + bank * 0.7 + (sin(x * 0.5 + z * 0.3) * 0.8 if bank > 2.0 else 0.0)


func spawn() -> Transform3D:
	if chased:
		return Transform3D(Basis(Vector3.UP, PI), ground(START + Vector3(4, 0, -4)) + Vector3.UP * 0.1)
	return Transform3D(Basis(Vector3.UP, PI), JAIL + Vector3(0, ROOF + 0.15, 10))


func status() -> String:
	return "" if lost else ("La police te cherche" if _far_for > 0.5 else ("POLICE !" if chased else ""))


func _ready() -> void:
	flyable = true
	lent = true
	_air(Vector3(0, 0, -430))
	LowPoly.terrain(self, _height, Vector2(-126, -870), Vector2(126, 30), 6.0, _tint)
	_jail()
	_estate()
	_gate()
	lift = Chairlift.create(self, LIFT_X, land)
	_woods()
	for i in COPS:
		var car := CarBody.create(CarBody.POLICE)
		add_child(car)
		car.transform = _post(i)
		_goals.append(car.transform)
		_patrol.append(car)
		_reached.append(-1.0)
		_lamps.append(bulb(Vector3.ZERO, Color("4a7dff"), 3.0, 16))
		_lamps[i].reparent(car, false)
		_lamps[i].position = Vector3(0, 2.4, 0)
	_finish()
	saint.position = JAIL + Vector3(2.5, ROOF, 11)
	saint.rotation.y = PI


## Là où chaque voiture de police attend, au pied de la prison.
func _post(i: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), ground(Vector3(-9.0 + i * 9.0, 0, -752.0 - 4.0 * (i % 2))))


## La route : du parking à la villa, tout autour d'elle, puis jusqu'au portail.
static func on_road(x: float, z: float) -> bool:
	if z > -745.0 and z < -622.0 and absf(x) < 8.0:
		return true
	if z > -400.0 and z < -290.0 and absf(x) < 8.0:
		return true
	var ring := Vector2(x / 1.0, (z - VILLA.z) / 1.12).length()
	return absf(ring - 84.0) < 7.0 or absf(ring - 47.0) < 6.0


func _tint(x: float, z: float) -> Color:
	return Color("8f98ab").darkened(0.08 * LowPoly.rand(x, z)) if on_road(x, z) else _snow(x, z)


func _jail() -> void:
	var stone := Color("6b7385")
	var lp := _props.at(JAIL)
	lp.box(Vector3(56, ROOF, 34), Vector3(0, ROOF / 2, 0), stone)
	for floor_ in 3:
		lp.box(Vector3(56.6, 0.6, 34.6), Vector3(0, 7.0 + floor_ * 7.0, 0), stone.darkened(0.25))
		for i in 13:
			for side: float in [-1.0, 1.0]:
				lp.box(Vector3(1.6, 2.0, 0.2), Vector3(-24 + i * 4.0, 4.0 + floor_ * 7.0, side * 17.05), Color("1c222e"))
				lp.box(Vector3(0.12, 2.0, 0.3), Vector3(-24 + i * 4.0, 4.0 + floor_ * 7.0, side * 17.1), stone.lightened(0.2))
	for side: float in [-1.0, 1.0]:
		lp.box(Vector3(56, 0.7, 0.5), Vector3(0, ROOF + 0.35, side * 16.75), stone.darkened(0.15))
		lp.box(Vector3(0.5, 0.7, 34), Vector3(side * 27.75, ROOF + 0.35, 0), stone.darkened(0.15))
	lp.box(Vector3(55, 0.12, 33), Vector3(0, ROOF + 0.03, 0), Color("dfe8f4"))
	for z: float in [-5.0, 5.0]: # L'aire d'hélicoptère, et des traces de pas balayées.
		lp.box(Vector3(9, 0.05, 0.5), Vector3(0, ROOF + 0.1, z), Color("e8b52e"))
	for x: float in [-4.5, 4.5]:
		lp.box(Vector3(0.5, 0.05, 10), Vector3(x, ROOF + 0.1, 0), Color("e8b52e"))
	for x: float in [-1.4, 1.4]:
		lp.box(Vector3(0.6, 0.05, 5), Vector3(x, ROOF + 0.1, 0), Color("c9d2de"))
	lp.box(Vector3(2.4, 0.05, 0.6), Vector3(0, ROOF + 0.1, 0), Color("c9d2de"))
	for x: float in [-7.0, 7.0]: # Les caméras qui nous ont vus.
		lp.cyl(0.08, 0.1, 2.6, Vector3(x, ROOF + 1.3, 15.8), stone.darkened(0.4), 6)
		lp.box(Vector3(0.34, 0.3, 0.7), Vector3(x, ROOF + 2.7, 15.6), Color("d8dee6"), Vector3(0.3, -0.3 * signf(x), 0))
		_glow.at(JAIL).ball(0.07, Vector3(x, ROOF + 2.72, 15.2), Color("ff4538"))
	lp.box(Vector3(3.0, 2.4, 3.0), Vector3(-12, ROOF + 1.2, -6), stone.lightened(0.08)) # L'édicule de l'échelle.
	for x: float in [10.0, 17.0]:
		lp.cyl(0.7, 0.7, 2.2, Vector3(x, ROOF + 1.1, -8), Color("8b949e"), 10)
	LowPoly.solid_box(self, Vector3(56, ROOF, 34), JAIL + Vector3.UP * ROOF / 2)
	LowPoly.solid_box(self, Vector3(3, 2.4, 3), JAIL + Vector3(-12, ROOF + 1.2, -6))
	for x: float in [-26.0, 26.0]:
		for z: float in [-15.0, 15.0]:
			lp.cyl(0.1, 0.12, 2.2, Vector3(x, ROOF + 1.1, z), stone.darkened(0.4), 6)
			_glow.at(JAIL).ball(0.32, Vector3(x, ROOF + 2.4, z), Color("ff4538"))
	for x: float in [-18.0, 18.0]:
		_alarms.append(bulb(JAIL + Vector3(x, ROOF + 3.0, 12), Color("ff4538"), 4.0, 26))
	_sign("PRISON", JAIL + Vector3(0, ROOF - 2.6, 17.4), 0.0, 0.03)
	# Le mur d'enceinte, ouvert sur la route.
	for side: float in [-1.0, 1.0]:
		_put(side * 34.0, -748).box(Vector3(50, 5, 1), Vector3(0, 2.5, 0), stone.darkened(0.1))
		LowPoly.solid_box(self, Vector3(50, 5, 1), ground(Vector3(side * 34, 0, -748)) + Vector3.UP * 2.5)



## La villa, ses haies, sa fontaine, sa piscine et la grange.
func _estate() -> void:
	var cream := Color("e8dcc4")
	var at := ground(VILLA)
	var lp := _props.at(at)
	var glow := _glow.at(at)
	lp.box(Vector3(34, 9, 18), Vector3(0, 4.5, 0), cream)
	lp.box(Vector3(35, 0.7, 19), Vector3(0, 0.35, 0), Color("a99a82"))
	lp.box(Vector3(35, 0.5, 19), Vector3(0, 9.2, 0), Color("a99a82"))
	lp.roof(38, 6.0, 20, Vector3(0, 12.4, 0), Color("8a3f36"))
	lp.roof(39, 6.0, 19, Vector3(0, 12.9, 0), Scenery.SNOW)
	for face: float in [-1.0, 1.0]:
		for i in 7:
			for y: float in [2.6, 6.6]:
				if i == 3 and y < 3.0:
					continue
				var x := -13.5 + i * 4.5
				glow.box(Vector3(1.6, 2.1, 0.1), Vector3(x, y, face * 9.06), Color("ffd27a") if (i + int(y)) % 3 else Color("46597a"))
				lp.box(Vector3(2.0, 0.2, 0.3), Vector3(x, y + 1.15, face * 9.1), Color("a99a82"))
				lp.box(Vector3(0.1, 2.1, 0.2), Vector3(x, y, face * 9.1), Color("6b5a44"))
		lp.box(Vector3(2.6, 3.6, 0.3), Vector3(0, 1.8, face * 9.1), Color("5a3a28"))
		for x: float in [-4.5, -2.4, 2.4, 4.5]:
			lp.cyl(0.32, 0.38, 6.0, Vector3(x, 3.0, face * 11.4), Color("f4ecdc"), 10)
		lp.box(Vector3(11, 0.6, 3.6), Vector3(0, 6.2, face * 10.9), Color("f4ecdc"))
	LowPoly.solid_box(self, Vector3(35, 12, 23), at + Vector3.UP * 6)
	for x: float in [-10.0, 0.0, 10.0]:
		bulb(at + Vector3(x, 4.0, -13), Color("ffcf86"), 1.8, 14)
		bulb(at + Vector3(x, 4.0, 13), Color("ffcf86"), 1.8, 14)
	# Une fontaine devant, une piscine gelée derrière.
	var fountain := _put(0, -564)
	fountain.cyl(4.2, 4.4, 0.9, Vector3(0, 0.45, 0), Color("b9b2a4"), 16)
	fountain.cyl(3.8, 3.8, 0.1, Vector3(0, 0.92, 0), Color("a8d4ec"), 16)
	fountain.cyl(0.4, 0.6, 2.4, Vector3(0, 1.6, 0), Color("cfc8ba"), 8)
	fountain.cyl(1.7, 0.6, 0.5, Vector3(0, 2.8, 0), Color("cfc8ba"), 12)
	LowPoly.solid_box(self, Vector3(7.4, 3, 7.4), ground(Vector3(0, 0, -564)) + Vector3.UP * 1.5)
	var pool := _put(0, -482)
	pool.box(Vector3(17, 0.3, 9), Vector3(0, 0.1, 0), Color("cfc8ba"))
	pool.box(Vector3(15.4, 0.12, 7.4), Vector3(0, 0.22, 0), Color("7fc4e0"))
	for hedge in HEDGES:
		var size := Vector3(hedge[2], 2.6, 1.8) if hedge[3] else Vector3(1.8, 2.6, hedge[2])
		var spot := ground(Vector3(hedge[0], 0, hedge[1]))
		_props.at(spot).box(size, Vector3(0, 1.3, 0), Color("2f5a40"))
		_props.box(size * Vector3(1.03, 0.12, 1.1), Vector3(0, 2.66, 0), Scenery.SNOW)
		LowPoly.solid_box(self, size, spot + Vector3.UP * 1.3)
	# La grange, ouverte des deux côtés : on s'y cache avec la voiture.
	var barn := ground(BARN)
	var red := Color("8c3a30")
	lp = _props.at(barn)
	for side: float in [-1.0, 1.0]:
		lp.box(Vector3(0.4, 5.0, 17), Vector3(side * 5.0, 2.5, 0), red)
		LowPoly.solid_box(self, Vector3(0.6, 5, 17), barn + Vector3(side * 5.0, 2.5, 0))
	lp.roof(12.4, 3.4, 18.4, Vector3(0, 6.6, 0), red.darkened(0.35))
	lp.roof(12.8, 3.4, 18.0, Vector3(0, 6.9, 0), Scenery.SNOW)
	for i in 4:
		lp.box(Vector3(1.6, 1.1, 1.2), Vector3(3.9, 0.55, -6.0 + i * 1.4), Color("d8b45a"))
	bulb(barn + Vector3(0, 4.4, 0), Color("ffb347"), 1.4, 11)
	_sign("GRANGE", barn + Vector3(0, 5.4, 8.8), 0.0, 0.012)
	for i in 14: # Les lampadaires de la route.
		var a := TAU * i / 14.0
		var x := cos(a) * 93.0
		var z := VILLA.z + sin(a) * 93.0 * 1.12
		Scenery.lamp_post(_put(x, z, -a), _glow.at(ground(Vector3(x, 0, z)), -a), true)
	for i in 6:
		for side: float in [-10.0, 10.0]:
			var z := -735.0 + i * 20.0
			Scenery.lamp_post(_put(side, z, 0.0 if side < 0.0 else PI), _glow.at(ground(Vector3(side, 0, z)), 0.0 if side < 0.0 else PI), i % 2 == 0)
	for i in 4:
		bulb(ground(Vector3(-9, 0, -730.0 + i * 32.0)) + Vector3.UP * 2.6, Color("ffc27a"), 1.6, 13)


func _gate() -> void:
	var at := ground(GATE)
	var lp := _props.at(at)
	var stone := Color("a99a82")
	for side: float in [-1.0, 1.0]:
		lp.box(Vector3(2.0, 5.4, 2.0), Vector3(side * 9.0, 2.7, 0), stone)
		lp.ball(1.0, Vector3(side * 9.0, 6.0, 0), Color("f4ecdc"))
		lp.box(Vector3(96, 3.4, 0.9), Vector3(side * 58.0, 1.7, 0), stone.darkened(0.1))
		lp.box(Vector3(96, 0.3, 1.1), Vector3(side * 58.0, 3.5, 0), Scenery.SNOW)
		LowPoly.solid_box(self, Vector3(97, 5, 1.2), at + Vector3(side * 57.5, 2.5, 0))
		bulb(at + Vector3(side * 8.0, 4.0, -2), Color("ffcf86"), 1.8, 12)
	var bars := LowPoly.new()
	for i in 23:
		bars.box(Vector3(0.14, 4.2, 0.14), Vector3(-7.7 + i * 0.7, 2.1, 0), Color("23262e"))
	for y: float in [0.4, 3.6]:
		bars.box(Vector3(16, 0.18, 0.2), Vector3(0, y, 0), Color("23262e"))
	_bars = bars.node(self)
	_bars.position = at
	_barrier = LowPoly.solid_box(self, Vector3(16.4, 5, 0.6), at + Vector3.UP * 2.5)
	_sign("TÉLÉSIÈGE  ↑", at + Vector3(0, 5.0, -0.4), PI, 0.012)


func _woods() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 26
	var spots: Array[Transform3D] = []
	for i in 620:
		var x := rng.randf_range(-122, 122)
		var z := rng.randf_range(-862, 24)
		var road := false
		for near: Vector2 in [Vector2.ZERO, Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
			road = road or on_road(x + near.x, z + near.y)
		var park := Vector2(x, (z - VILLA.z) / 1.12).length() < 78.0
		if road or (park and i % 5 > 0) or Vector2(x, z - VILLA.z).length() < 40.0 or (absf(x) < 36.0 and z < -735.0) or Vector2(x - BARN.x, z - BARN.z).length() < 15.0 or (absf(x) < 14.0 and z > -300.0) or absf(z - GATE.z) < 4.0 or (absf(x) < 18.0 and z < -610.0):
			continue
		spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.8)), ground(Vector3(x, 0, z))))
	LowPoly.forest(self, spots)


func begin() -> void:
	super()
	if Net.is_host() and vehicles.all.is_empty():
		for i in CARS.size():
			Net.event("parked", [1 + i, Game.VEHICLES.find(CARS[i]), ground(START + Vector3(-5.5 if i % 2 == 0 else 5.5, 0, (i / 2) * 9.0)) + Vector3.UP * 0.1, PI])
	for i in CARS.size():
		landings.add(_top_of.bind(1 + i), 2.6, _drop_in.bind(1 + i))
	Game.say("Les caméras ont vu le Père Noël : les sirènes hurlent ! « Vite, prends une aile, gamin… et vise une voiture, en bas ! »")


## Le toit d'une voiture où il reste une place.
func _top_of(id: int) -> Vector3:
	var car: Vehicle = vehicles.all.get(id)
	return car.global_position + Vector3.UP * float(car.spec.size.y) if car and car.riders.has(0) else Vector3.INF


func _drop_in(id: int) -> void:
	player.global_position = _top_of(id)
	player.set_mode(player.standing())
	Net.request("ride", [id])
	Game.say("En plein dedans ! Démarre, ils arrivent !")


func snapshot() -> Dictionary:
	return super().merged({"chased": chased, "lost": lost, "patrol": _goals, "lift": lift.clock})


func restore(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	var now: Dictionary = args[0]
	if now.is_empty():
		return
	chased = now.chased
	if now.lost and not lost:
		_shake_off()
	_goals.assign(now.patrol)
	lift.clock = now.lift


func on_event(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	match what:
		"chase":
			chased = true
			Game.say("La police démarre ! Sème-la dans le parc de la villa.")
		"patrol":
			_goals.assign(args[0])
			_far_for = args[1]
		"lift":
			if absf(angle_difference(lift.clock / Chairlift.lap() * TAU, args[0] / Chairlift.lap() * TAU)) > 0.01:
				lift.clock = args[0]
		"shaken":
			_shake_off()
			Game.say("Semés ! Le portail du nord s'ouvre : file au télésiège.")
		"busted":
			_busted(args[0])


func _shake_off() -> void:
	lost = true
	_barrier.queue_free()
	create_tween().tween_property(_bars, "position:y", _bars.position.y - 4.6, 2.0)


## Repris : on s'échappe encore, depuis les voitures.
func _busted(peer: int) -> void:
	Game.say("La police t'a coincé ! Tu lui files entre les doigts : reprends une voiture." if peer == Net.me() else "%s s'est fait coincer !" % Net.title(peer))
	if peer != Net.me():
		return
	player.set_mode(player.standing())
	player.place(spawn())
	player.shake(1.0)


func _physics_process(dt: float) -> void:
	_count_down(dt)
	_clock += dt
	_tick += 1
	if player == null:
		return
	lift.move(dt)
	if Net.is_host() and _tick % 600 == 0:
		Net.event("lift", [lift.clock])
	if Net.is_host():
		_hunt(dt)
	_guide_me()
	if player.mode == Player.Mode.SIT and is_instance_valid(player.bench) and player.bench.moving and player.global_position.z > -225.0 and not _going:
		_going = true
		Game.objective("Le télésiège monte chez le père Fouettard…")
		Net.ready_for("den")


func _guide_me() -> void:
	var next := 0
	if lost:
		next = 4 if _going else 3
	elif player.vehicle and player.vehicle.kind != Vehicle.WING:
		next = 2
	elif player.global_position.y < ROOF - 4.0:
		next = 1
	if next != _step:
		_step = next
		if next < 4:
			Game.objective(["Sauter du toit, ouvrir le deltaplane, puis se laisser tomber dans une voiture", "Monter dans une voiture", "Semer la police dans le parc de la villa", "Passer le portail du nord et s'asseoir sur le télésiège"][next])


# --- La police ----------------------------------------------------------------

## Hôte : elle suit nos traces, et abandonne si elle nous perd assez longtemps.
func _hunt(dt: float) -> void:
	if lost:
		return
	var free: Array[int] = []
	for peer in Net.crew():
		var body := body_of(peer)
		if body and not downed.has(peer) and not Net.is_vanished(peer) and body.global_position.y - land(body.global_position.x, body.global_position.z) < 3.5:
			free.append(peer)
	if free.is_empty():
		return
	if not chased:
		Net.event("chase")
	_rest -= dt
	if _rest > 0.0:
		return
	var lead := _goals[0].origin
	var prey := _prey
	if not free.has(prey) or _tick % 60 == 0: # Le plus proche de la première voiture.
		free.sort_custom(func(a: int, b: int) -> bool: return spot(a).distance_squared_to(lead) < spot(b).distance_squared_to(lead))
		prey = free[0]
	if prey != _prey:
		_prey = prey
		_trail = _way_to(spot(prey))
		for i in COPS:
			_reached[i] = -float(i) * 4.0
	var here := spot(_prey)
	if _trail.is_empty() or _trail[-1].distance_to(here) > CRUMB:
		_trail.append(here)
	var least := INF
	for i in COPS:
		var behind := maxf(0.0, _trail.size() - 1 - i * 4.0 - 1.5 - _reached[i]) * CRUMB
		var pace := (SPEED + clampf((behind - 25.0) * 0.12, 0.0, 5.0)) if behind > 1.0 else 0.0
		_reached[i] = minf(_reached[i] + pace * dt / CRUMB, maxf(_reached[i], _trail.size() - 1 - i * 4.0 - 1.0))
		if _reached[i] >= 0.0:
			var k := clampi(int(_reached[i]), 0, _trail.size() - 1)
			var to := _trail[mini(k + 1, _trail.size() - 1)]
			var at := ground(_trail[k].lerp(to, _reached[i] - floorf(_reached[i])))
			var ahead := _trail[mini(k + 3, _trail.size() - 1)] - at
			ahead.y = 0.0
			var turn := _goals[i].basis
			if ahead.length() > 0.5:
				turn = turn.slerp(Basis.looking_at(ahead), minf(1.0, 7.0 * dt)).orthonormalized()
			_goals[i] = Transform3D(turn, at)
		least = minf(least, _goals[i].origin.distance_to(here))
	var hidden := Vector2(here.x - BARN.x, here.z - BARN.z).length() < 9.0 and least > 18.0
	var gone := free.all(func(peer: int) -> bool: return _goals.all(func(cop: Transform3D) -> bool: return cop.origin.distance_to(spot(peer)) > SIGHT))
	_far_for = _far_for + dt if gone or hidden else maxf(0.0, _far_for - dt * 2.0)
	var riding := vehicles.seat_of(_prey)
	if riding.is_empty(): # À pied, personne ne sème une voiture.
		_far_for = minf(_far_for, 0.4)
	elif _far_for > ESCAPE:
		Net.event("shaken")
		return
	var slow := riding.is_empty() or absf((vehicles.all[riding[0]] as Vehicle).speed) < 4.0
	_near_for = _near_for + dt if least < 6.5 and slow else maxf(0.0, _near_for - dt)
	if _near_for > BUST and not Net.is_creative(_prey):
		_near_for = 0.0
		_rest = 6.0
		var caught := _prey
		_prey = 0
		_trail.clear()
		for i in COPS:
			_goals[i] = _post(i)
		Net.event("busted", [caught])
	if _tick % 4 == 0:
		Net.stream("patrol", [_goals, _far_for])


## De la première voiture jusqu'à nous, au plus court ; ensuite, on suit les traces.
func _way_to(goal: Vector3) -> PackedVector3Array:
	var way := PackedVector3Array()
	var from := _goals[0].origin
	var long := from.distance_to(goal)
	for i in int(long / CRUMB):
		way.append(from.lerp(goal, i * CRUMB / long))
	return way


func _process(dt: float) -> void:
	var blue := fmod(_clock, 0.6) < 0.3
	for i in _alarms.size():
		_alarms[i].light_color = Color("4a7dff") if blue == (i % 2 == 0) else Color("ff4538")
	for i in _patrol.size():
		var car := _patrol[i]
		var before := car.position
		car.transform = car.transform.interpolate_with(_goals[i], minf(1.0, 12.0 * dt)) if car.position.distance_to(_goals[i].origin) < 25.0 else _goals[i]
		car.roll(before.distance_to(car.position), 0.0, dt)
		for k in car.sirens.size():
			car.sirens[k].visible = (k % 2 == 0) == blue and not lost
		_lamps[i].visible = not lost
		_lamps[i].light_color = Color("4a7dff") if blue else Color("ff4538")
	if player:
		_tag_along(dt)
