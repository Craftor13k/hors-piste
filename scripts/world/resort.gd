extends Level
## La station : bondée et ensoleillée le jour, déserte sous la lune.

const LODGE := Vector3(-20, 0, -306)
const LIFT := Vector3(24, 0, -290)
const CHALET := Vector3(26, 0, -402)
const JETTY := Vector3(21, 0, -316) ## Un jetski garé là, en plein village.
const RACK := Vector3(3.4, 0, -8.0) ## Des skis pour tous, au départ de la piste.
const SLOPE_END := -260.0
const RUNS_BEFORE_CLOSING := 2
const GRID_FROM := Vector2(-90, -460)
const GRID_STEP := 5.0
const KNOCK_SPEED := 3.0
const CEILING := 320.0 ## Altitude maximale en vol, au-dessus des nuages.
const COATS: Array[Color] = [Color("e2483d"), Color("3f8fd2"), Color("f0b62e"), Color("58a65c"), Color("a45bb8"), Color("f07fa8")]
## Petits chalets : position (x, z) et orientation de la façade en degrés.
const COTTAGES: Array[Vector3] = [Vector3(-33, -346, 90), Vector3(34, -340, -90), Vector3(-32, -386, 75), Vector3(-4, -419, 0)]

## Sortes de passants : promeneurs, skieurs, vidéaste. Leur nombre au plus.
enum { WALKER, SKIER, GUIDE }
const COUNTS: Array[int] = [38, 28, 1]

var night := false
var runs := 0
var closed := false
var _on_slope := true
var _elapsed := 0.0
var _skiers: Array[Dictionary] = []
var _crowd: Array[Dictionary] = []
var _guides: Array[Dictionary] = []
var _talk: Interactable
## Vie des passants blessés, comme celle d'un joueur. L'hôte la décide.
var _life: Dictionary[Vector2i, float] = {}
var _npc_for: Dictionary[String, float] = {} ## Depuis quand chaque passant est à terre.
var _hit_at: Dictionary[Vector2i, int] = {}
var _punched: Dictionary[int, int] = {} ## Dernier coup de chaque joueur.
var lift: Chairlift
var _lift_told := 0.0
var _riding := false ## Je suis sur un siège, en pleine montée.
var _watcher: Figure
var hours: Hours ## Le jour seulement.
var _ski_tracks: SnowTracks
var _foot_tracks: SnowTracks
var _props := LowPoly.new()
var _glow := LowPoly.new()


static func height(x: float, z: float) -> float:
	var t := clampf(-z / 260.0, 0.0, 1.0)
	var slope := 60.0 * pow(1.0 - t, 1.3)
	var bumps := sin(x * 0.3) * sin(z * 0.21) * 0.35 * (1.0 - t)
	var bank := maxf(0.0, absf(x) - 40.0)
	return slope + bumps + bank * 0.55 + (sin(x * 0.7 + z * 0.4) * 0.9 if bank > 2.0 else 0.0)


func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, LowPoly.surface(height, GRID_FROM, GRID_STEP, p.x, p.z), p.z)


func spawn() -> Transform3D:
	if night:
		return Transform3D(Basis.IDENTITY, ground(LODGE + Vector3(11, 0, 5)) + Vector3.UP * 0.1).looking_at(CHALET * Vector3(1, 0, 1) + Vector3.UP * 0.1)
	return Transform3D(Basis.IDENTITY, ground(Vector3(0, 0, -4)) + Vector3.UP * 0.3)


func _ready() -> void:
	snowy = true
	var snow := LowPoly.terrain(self, height, GRID_FROM, Vector2(90, 40), GRID_STEP, _tint)
	_ski_tracks = SnowTracks.create(self, "skis", 2600)
	_foot_tracks = SnowTracks.create(self, "feet", 500)
	_nature()
	_slope_props()
	_lodge()
	_lift()
	_chalet_outside()
	for c in COTTAGES:
		Scenery.cabin(self, ground(Vector3(c.x, 0, c.y)), Vector3(8, 3.4, 7), Color("8f5f3d").lerp(Color("a8794f"), LowPoly.rand(c.x)), false, deg_to_rad(c.z))
	_village()
	breeze = Breeze.create(self, func(x: float, z: float) -> float: return ground(Vector3(x, 0, z)).y, not night)
	Birds.create(self, night)
	if night:
		fireflies = Fireflies.create(self, _swarms())
	else:
		Butterflies.create(self, ground)
	if night:
		sky(Color("060b1f"), Color("1d2c58"), 0.42, Color("16224a"), 0.0042)
		var moon := sun(Color("8db8ff"), 0.75, Vector3(-28, 160, 0))
		var planet := Vector3(-0.50, 0.40, -0.77)
		Scenery.night_sky(self, moon.basis.z, planet)
		Planet.create(self, planet, 23.0, moon.basis.z, Color("1d2c58"), 0.4)
		Scenery.mountains(self, Vector3(0, 0, -210), 430.0, 18, Color("3a4870"))
		Scenery.clouds(self, Vector3(0, 0, -210), moon.basis.z, 8, false, Color("7f9acf"), Color("1d2c58"))
		Backdrop.create(self, Cumulus.night(Color("5a72ac"), Color("1d2c58")), moon.basis.z, 0.55)
		_watcher = Noel.new()
		_watcher.position = ground(Vector3(-6, 0, -392))
		add_child(_watcher)
	else:
		var env := sky(Color("2f78d8"), Color("bfe0fa"), 0.42, Color("cfe4f6"), 0.0009)
		var light := sun(Color("ffeccb"), 0.85, Vector3(-38, 38, 0))
		hours = Hours.create(self, env, light)
		hours.planet = Planet.create(self, Vector3(-0.42, 0.45, -0.79), 27.0, light.basis.z, Color("9cc4f0"), 0.12)
		hours.planet.day()
		Scenery.mountains(self, Vector3(0, 0, -210), 430.0, 18)
		hours.clouds = Scenery.clouds(self, Vector3(0, 40, -210), Hours.way(Hours.DAWN), 14, true)
		hours.clouds.shade(snow, Color("4a64a0"))
		hours.backdrop = Backdrop.create(self, Hours.palette(Hours.DAWN), Hours.way(Hours.DAWN))
		hours.set_hour(Hours.DAWN)
		_people()
	_props.node(self)
	var lamps := _glow.node(self, Vector3.ZERO, "glow" if night else "lit")
	if hours:
		hours.lamps = lamps


func _tint(x: float, z: float) -> Color:
	var groomed := absf(x) < 36.0 and z > SLOPE_END
	var base := Color("eef5fc") if groomed else Color("e2ecf7")
	if absf(x) > 41.0:
		base = Color("cfdeee")
	return base.darkened(0.05 * LowPoly.rand(x, z))


func begin() -> void:
	breeze.snow = Fx.snowfall(player)
	if Net.is_host() and vehicles.all.is_empty(): # Son kit neige l'attend dans la neige, à côté.
		Net.event("parked", [1, Game.VEHICLES.find(JetBody.JET), ground(JETTY) + Vector3.UP * 0.1, 0.5])
	if night:
		player.set_mode(Player.Mode.WALK)
		player.cold = true
		Game.objective("Trouver quelqu'un")
		Game.say("Il fait déjà nuit ? Et… où est passé tout le monde ?")
	else:
		player.set_mode(player.standing())
		Game.objective("Prendre des skis au râtelier, puis profiter de la descente !")
		Game.say("Bienvenue ! Des skis t'attendent au râtelier, à ta droite.")


## Au râtelier du départ : une paire par personne.
func _take_skis() -> void:
	if Game.items.has(Game.SKIS):
		Game.say("Tu as déjà tes skis : chausse-les dans l'inventaire, à la place des bottes.")
		return
	Net.request("help", [Game.SKIS])
	Game.objective("Profite de la descente !")
	Game.say("Gauche/droite : tourner.  Arrière : freiner.\nLes skis se retirent dans l'inventaire.")


## Un passant que personne n'a réanimé revient lui aussi au bout d'une minute.
func _count_down(dt: float) -> void:
	super(dt)
	for id: String in corpses.keys():
		var corpse := corpses[id]
		if corpse.npc.is_empty():
			_npc_for.erase(id)
			continue
		_npc_for[id] = _npc_for.get(id, 0.0) + dt
		if _npc_for[id] >= RESPAWN and Net.is_host():
			_npc_for.erase(id)
			Net.event("npc_back", corpse.npc)


func _come_back(kind: int, i: int) -> void:
	var corpse: Corpse = corpses.get("npc:%d:%d" % [kind, i])
	if corpse == null:
		return
	_leave_body(corpse)
	_life.erase(Vector2i(kind, i))
	if i < _list(kind).size(): # Moins de passants sur téléphone.
		var who := _list(kind)[i]
		if kind == SKIER:
			who.z = -12.0
		else:
			who.goal = who.home
		_stand(kind, i, who, ground(Vector3(who.lane, 0, -12.0) if kind == SKIER else who.home))
	if kind == GUIDE and _talk:
		_talk.enabled = true


# --- Décor --------------------------------------------------------------------

func _put(x: float, z: float, yaw := 0.0, size := 1.0) -> LowPoly:
	return _props.at(ground(Vector3(x, 0, z)), yaw, size)


func _label(text: String, at: Vector3, size: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = size
	label.position = at
	add_child(label)
	Fonts.raise(label)


func _nature() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 24
	var spots: Array[Transform3D] = []
	while spots.size() < 460:
		var x := rng.randf_range(-86, 86)
		var z := rng.randf_range(-455, 30)
		if absf(x) < 41.5 and z > -434.0:
			continue
		spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.9, 2.0)), ground(Vector3(x, 0, z))))
	# Quelques bosquets au bord de la piste.
	for i in 34:
		var side := -1.0 if i % 2 == 0 else 1.0
		var spot := Vector3(side * rng.randf_range(36.5, 40), 0, rng.randf_range(-250, -12))
		spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 1.0)), ground(spot)))
	LowPoly.forest(self, spots)
	for i in 70:
		var x := (-1.0 if i % 2 == 0 else 1.0) * rng.randf_range(36, 62)
		_put(x, rng.randf_range(-430, 20), rng.randf() * TAU).rock(rng.randf_range(0.5, 2.6), Vector3(0, 0.2, 0), Color("6f7788").lerp(Color("8a7d74"), rng.randf()), i, Vector3(1.2, 0.85, 1.0))
	var tufts: Array[Array] = [[], [], []]
	for i in 130:
		var x := rng.randf_range(-44, 44)
		var z := rng.randf_range(-425, 10)
		if absf(x) > 31.0 or z < -268.0:
			tufts[i % 3].append(Transform3D(Basis(Vector3.UP, i).scaled(Vector3.ONE * rng.randf_range(0.8, 1.5)), ground(Vector3(x, 0, z))))
	for i in 3:
		var blades := LowPoly.new()
		Scenery.grass(blades, i)
		var list: Array[Transform3D] = []
		list.assign(tufts[i])
		LowPoly.scatter(self, blades.commit("grass"), list)


## Où dansent les lucioles : au hasard dans le village, mais loin les unes des
## autres, et pareil chez tout le monde.
func _swarms() -> Array[Vector3]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1789
	var spots: Array[Vector3] = [ground(Vector3(-15.5, 0, -361.5)) + Vector3.UP * 1.1] # Près de la tente.
	for i in 400:
		var at := Vector3(rng.randf_range(-35, 35), 0, rng.randf_range(-412, -278))
		if spots.size() < 11 and _is_free(at) and spots.all(func(spot: Vector3) -> bool: return Vector2(spot.x - at.x, spot.z - at.z).length() > 19.0):
			spots.append(ground(at) + Vector3.UP * rng.randf_range(1.0, 1.35))
	return spots


## Jalons, portes de slalom, canons à neige, panneaux et arche de départ.
func _slope_props() -> void:
	for i in 24:
		for side: float in [-1.0, 1.0]:
			var lp := _put(side * 34.0, -10.0 - i * 10.5)
			var color := Color("e8752a") if i % 2 == 0 else Color("d23c36")
			lp.cyl(0.04, 0.05, 1.7, Vector3(0, 0.85, 0), color, 5)
			lp.box(Vector3(0.5, 0.3, 0.03), Vector3(0.25, 1.5, 0), color)
	for i in 9:
		var x := (6.0 if i % 2 == 0 else -6.0) + 16.0
		var z := -45.0 - i * 21.0
		var color := Color("d23c36") if i % 2 == 0 else Color("2d7fd1")
		for side: float in [-1.3, 1.3]:
			_put(x + side, z).cyl(0.035, 0.035, 1.8, Vector3(0, 0.9, 0), color, 5)
		_put(x, z).box(Vector3(2.6, 0.5, 0.03), Vector3(0, 1.35, 0), color)
	for i in 5:
		var side := -1.0 if i % 2 == 0 else 1.0
		Scenery.cannon(_put(side * 35.0, -40.0 - i * 45.0, -side * PI / 2))
	if not night:
		offered.append(Game.SKIS)
		Scenery.ski_rack(_put(RACK.x, RACK.z, -0.5))
		Interactable.create(self, ground(RACK) + Vector3.UP, "Prendre des skis", _take_skis, 3.5, Vector3(2.7, 2.0, 1.2))
	Scenery.signpost(_put(-7, -9))
	Scenery.signpost(_put(9, -272, 0.4))
	var arch := _put(0, -14)
	for side: float in [-7.0, 7.0]:
		arch.cyl(0.14, 0.2, 5.0, Vector3(side, 2.5, 0), Color("2d3a5a"), 7)
	arch.box(Vector3(14.4, 1.1, 0.12), Vector3(0, 4.6, 0), Color("ff7a1a"))
	arch.box(Vector3(14.4, 0.16, 0.14), Vector3(0, 4.0, 0), Scenery.SNOW)
	_label("DÉPART", ground(Vector3(0, 0, -14)) + Vector3(0, 4.62, 0.08), 0.011)


func _village() -> void:
	for i in 8:
		var at := ground(Vector3(-9.0 if i % 2 == 0 else 12.0, 0, -276.0 - i * 15.0))
		var on := night and i % 3 != 1
		Scenery.lamp_post(_props.at(at), _glow.at(at), on)
		if on:
			bulb(at + Vector3(0.6, 2.6, 0), Color("ffc27a"), 1.3, 9)
	for p: Vector3 in [Vector3(-12, -287, 0.3), Vector3(-7, -322, 1.7), Vector3(15, -318, -1.2), Vector3(-22, -330, 0.0)]:
		Scenery.bench(_put(p.x, p.y, p.z))
		Seat.add(self, ground(Vector3(p.x, 0, p.y)) + Vector3.UP * 0.52, 1.5, p.z)
	var cloths := [Color("d23c36"), Color("2d7fd1"), Color("f0b62e"), Color("2f9e5a")]
	for i in 6:
		var place := Vector3(-30.0 + (i % 3) * 5.0, 0, -322.0 - (i / 3) * 5.5)
		Scenery.table(_put(place.x, place.z, 0.2 * i), cloths[i % 4])
		for side: float in [-0.75, 0.75]:
			Seat.add(self, ground(place) + Basis(Vector3.UP, 0.2 * i) * Vector3(0, 0.49, side), 1.8, 0.2 * i + (PI if side < 0.0 else 0.0))
	for i in 3:
		var at := Vector3(30, 0, -306.0 - i * 6.0)
		Scenery.stall(_put(at.x, at.z, -PI / 2), cloths[i])
		LowPoly.solid_box(self, Vector3(2.2, 3, 3.2), ground(at) + Vector3.UP * 1.5)
	for p: Vector3 in [Vector3(-11, -298.5, 0), Vector3(14, -286, 0.5), Vector3(-26, -297, 0)]:
		Scenery.ski_rack(_put(p.x, p.y, p.z))
	for p: Vector3 in [Vector3(-14, -340, 0.6), Vector3(20, -330, 2.5), Vector3(-21, -372, 1.2)]:
		Scenery.snowman(_put(p.x, p.y, p.z))
	for p: Vector3 in [Vector3(-27, -352, 0.0), Vector3(32, -352, 0.7), Vector3(16, -408, 0.2)]:
		Scenery.log_pile(_put(p.x, p.y, p.z))
	for p: Vector3 in [Vector3(-26, -362, 0), Vector3(30, -365, 0.2), Vector3(10, -414, 0)]:
		Scenery.fence(_put(p.x, p.y, p.z), 9.0)
	var fire := ground(Vector3(-18, 0, -356))
	# La nuit, le feu est éteint : les flammes ne sont pas ajoutées au décor.
	Scenery.campfire(_props.at(fire), LowPoly.new() if night else _glow.at(fire))
	Scenery.tent(_put(-24, -360, 0.8), Color("d8662c"))
	loot.add(Game.JAR, ground(Vector3(-25, 0, -322)) + Basis(Vector3.UP, 0.2) * Vector3(0.62, 1.0, 0.12)) # Sur une table.
	loot.add(Game.BALL, ground(Vector3(-30, 0, -322)) + Vector3(0.62, 1.0, 0.12)) # Oubliée sur celle d'à côté.
	loot.add(JetBody.KIT, ground(JETTY + Vector3(2.6, 0, 0.6)) + Vector3.UP * 0.16)
	if not night:
		bulb(fire + Vector3.UP, Color("ff9a3c"), 2.0, 8)
		Fx.embers(self, fire + Vector3.UP * 0.6)
	for i in 26:
		_put(-36.0 + 72.0 * LowPoly.rand(i, 31), -276.0 - 145.0 * LowPoly.rand(i, 32), i).rock(0.35 + 0.8 * LowPoly.rand(i, 33), Vector3.ZERO, Scenery.SNOW, i, Vector3(1.6, 0.5, 1.2))


func _lodge() -> void:
	var at := ground(LODGE)
	Scenery.cabin(self, at, Vector3(14, 4.2, 9), Color("a87447"), false)
	_props.at(at).box(Vector3(4.6, 0.9, 0.12), Vector3(0, 3.3, 4.75), Color("2d3a5a"))
	_label("VESTIAIRES", at + Vector3(0, 3.3, 4.83), 0.0072)
	Interactable.create(self, at + Vector3(0, 1.3, 4.8), "Entrer au vestiaire", _enter_lodge, 4.0, Vector3(2.0, 2.6, 0.5)).auto = true


func _enter_lodge() -> void:
	if closed or Net.is_creative(Net.me()): # En créatif, aucune porte ne résiste.
		Net.ready_for("locker")
	elif night:
		Game.say("Fermé à clé. De l'intérieur.")
	else:
		Game.say("Encore une descente avant la fermeture !")


func _lift() -> void:
	var at := ground(LIFT)
	var lp := _props.at(at)
	lp.box(Vector3(5, 3, 4), Vector3(0, 1.5, 0), Color("3d7fa8"))
	lp.box(Vector3(5.1, 0.35, 4.1), Vector3(0, 0.9, 0), Color("f0f5fa"))
	lp.roof(4.8, 1.2, 5.8, Vector3(0, 3.6, 0), Color("2d5a78"))
	lp.roof(5.2, 1.2, 5.5, Vector3(0, 3.85, 0), Scenery.SNOW)
	lp.box(Vector3(0.1, 0.9, 2.0), Vector3(-2.55, 1.9, 0), Color("9fd0e8")) # La guérite de la cabine de commande.
	LowPoly.solid_box(self, Vector3(5, 4, 4), at + Vector3(0, 2, 0))
	lift = Chairlift.create(self, LIFT.x + 12.0, func(x: float, z: float) -> float: return ground(Vector3(x, 0, z)).y)


func _is_free(p: Vector3) -> bool:
	for spot: Vector3 in [Vector3(LODGE.x, LODGE.z, 11), Vector3(LIFT.x, LIFT.z, 6), Vector3(CHALET.x, CHALET.z, 11), Vector3(LIFT.x + 12.0, Chairlift.LOW, 8), Vector3(30, -312, 9)]:
		if Vector2(p.x - spot.x, p.z - spot.y).length() < spot.z:
			return false
	for c in COTTAGES:
		if Vector2(p.x - c.x, p.z - c.y).length() < 8.5:
			return false
	return true


func _list(kind: int) -> Array[Dictionary]:
	return [_crowd, _skiers, _guides][kind]


## Le même personnage pour tous les joueurs, debout ou à terre.
func _dressed(kind: int, i: int) -> Figure:
	var f: Figure
	if kind == SKIER:
		f = Folk.create(Folk.SKIERS[i % Folk.SKIERS.size()], true)
	else:
		f = Folk.create(Folk.WALKERS[i % Folk.WALKERS.size()] if kind == WALKER else "homme")
	f.ground = ground
	return f


## Ajoute un passant debout ; who garde son but et son allure.
func _stand(kind: int, i: int, who: Dictionary, at: Vector3) -> void:
	var f := _dressed(kind, i)
	f.position = at
	who.node = f
	f.crashed.connect(func(speed: float) -> void:
		if Net.is_host() and Fall.damage(speed) > 0.0:
			_wound(Vector2i(kind, i), Fall.damage(speed), _where(f), Vector3.ZERO))
	add_child(f)
	if kind == SKIER:
		(f as Folk).glide(randf() * 3.0)
		who.spray = Fx.spray(f, 14)
		who.spray.position.z = 0.7


func _people() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 18 if Game.low_quality else 28:
		_skiers.append({"lane": rng.randf_range(-28, 28), "z": rng.randf_range(-255, -12), "speed": rng.randf_range(6, 11), "sway": rng.randf() * TAU})
		_stand(SKIER, i, _skiers[i], Vector3.ZERO)
	for i in 24 if Game.low_quality else 38:
		var home := Vector3(rng.randf_range(-32, 32), 0, rng.randf_range(-390, -274))
		while not _is_free(home):
			home = Vector3(rng.randf_range(-32, 32), 0, rng.randf_range(-390, -274))
		_crowd.append({"home": home, "goal": home, "speed": rng.randf_range(0.8, 1.5)})
		_stand(WALKER, i, _crowd[i], ground(home))
	var post := Vector3(-8, 0, -284)
	_guides.append({"home": post, "goal": post, "speed": 1.2})
	_stand(GUIDE, 0, _guides[0], ground(post))
	_guides[0].node.rotation.y = PI
	_talk = Interactable.create(self, ground(post) + Vector3.UP, "Parler au vidéaste",
		func() -> void: Game.say("« Ce soir je filme le vieux chalet, là-bas. Il paraît qu'on y entend des grelots… »"), 3.5, Vector3(0.9, 2.0, 0.9))


func _chalet_outside() -> void:
	var at := ground(CHALET)
	Scenery.cabin(self, at, Vector3(12, 8.6, 10), Color("5e3f2c"), night, 0.0, 2)
	if not night:
		return
	bulb(at + Vector3(0, 2.4, 7), Color("ffb347"), 3.0, 18)
	for i in 8:
		var p := ground(LODGE.lerp(CHALET, 0.2 + i * 0.1) + Vector3(-1.5, 0, 6))
		_props.at(p).cyl(0.05, 0.08, 1.4, Vector3(0, 0.7, 0), Color("2a1d16"), 5)
		_props.box(Vector3(0.3, 0.04, 0.3), Vector3(0, 1.4, 0), Color("2a1d16"))
		_props.cyl(0.02, 0.22, 0.16, Vector3(0, 1.78, 0), Color("2a1d16"), 6)
		_glow.at(p).ball(0.12, Vector3(0, 1.56, 0), Color("ffb347"))
		if i % 2 == 0:
			bulb(p + Vector3.UP * 1.6, Color("ffa347"), 1.0, 6)
	Interactable.create(self, at + Vector3(0, 1.3, 5.3), "Entrer dans le chalet", func() -> void: Net.ready_for("chalet"), 4.0, Vector3(2.0, 2.6, 0.5)).auto = true


# --- Déroulement ----------------------------------------------------------------

func on_request(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	if what == "close" and not closed:
		Net.event("close")
	elif what.begins_with("npc_") and not night and not downed.has(sender):
		_judge(sender, what, args)


# --- Passants : ils ont une vie, saignent et se réaniment comme les joueurs ------

func _is_npc(kind: Variant, i: Variant) -> bool:
	return kind is int and i is int and kind >= 0 and kind < COUNTS.size() and i >= 0 and i < COUNTS[kind]


## Hôte. Les passants ne sont pas exactement au même endroit chez tout le monde :
## celui qui frappe dit où il voit sa victime, et tous la remettent là.
func _judge(sender: int, what: String, args: Array) -> void:
	var body := body_of(sender)
	if body == null:
		return
	var now := Time.get_ticks_msec()
	match what:
		"npc_hit":
			if args.size() < 4 or not _is_npc(args[0], args[1]) or not Vehicles._fine(args[2]) or not Vehicles._fine(args[3]):
				return
			if body.global_position.distance_to(args[2]) > 6.0:
				return
			var blow := Punch.read(args, 4)
			var amount := minf(blow[0], Punch.most(now - _punched.get(sender, -9999), blow[1]))
			_punched[sender] = now
			_wound(Vector2i(args[0], args[1]), amount, args[2], (args[3] as Vector3).limit_length(Punch.MAX_PUSH), blow[1])
		"npc_blast":
			var burst: Array = vehicles.bursts.get(sender, [])
			if args.size() != 1 or not args[0] is Array or burst.is_empty() or now - burst[1] > 5000:
				return
			vehicles.bursts.erase(sender) # Une explosion ne sert qu'une fois.
			for one: Variant in args[0]:
				if not one is Array or one.size() != 3 or not _is_npc(one[0], one[1]) or not Vehicles._fine(one[2]):
					continue
				var away: Vector3 = one[2] + Vector3.UP * 0.9 - burst[0]
				if away.length() < Vehicles.BLAST + 1.0 and _life.get(Vector2i(one[0], one[1]), 100.0) > 0.0:
					Net.event("npc", [one[0], one[1], 0.0, one[2], Vector3(away.x, 0, away.z).limit_length(1.0) * 6.0 + Vector3.UP * 5.0])
		"npc_up":
			if args.size() == 2 and _is_npc(args[0], args[1]):
				var corpse: Corpse = corpses.get("npc:%d:%d" % args)
				if corpse and corpse.torso().global_position.distance_to(body.global_position) < 6.0:
					Net.event("npc_up", args)


## Hôte : ce passant perd de la vie. Au calme, elle revient, comme pour un joueur.
func _wound(key: Vector2i, amount: float, at: Vector3, push: Vector3, critical := false) -> void:
	if _life.get(key, 100.0) <= 0.0:
		return
	var now := Time.get_ticks_msec()
	var rested := maxf(0.0, (now - _hit_at.get(key, now) - Game.REST) / 1000.0)
	_hit_at[key] = now
	var left := maxf(0.0, minf(100.0, _life.get(key, 100.0) + 3.0 * rested) - amount)
	Net.event("npc", [key.x, key.y, left, at, push if left > 0.0 else Stride.hurl(push), critical])


func shot(kind: int, key: Variant, spot: Vector3, push: Vector3) -> void:
	if kind == GravityGun.NPC and _is_npc(key.x, key.y) and not night:
		_wound(key, Shots.HEAD if spot.y - ground(spot).y > Shots.FACE else Shots.BODY, ground(spot), push)


func npc_facing(from: Player) -> Array:
	var best := []
	for kind in COUNTS.size():
		var list := _list(kind)
		for i in list.size():
			var figure: Figure = list[i].node
			if figure == null or figure.down or not from.can_hit(figure.position, figure.position + Vector3.UP * 1.6):
				continue
			if best.is_empty() or figure.position.distance_to(from.global_position) < best[2].distance_to(from.global_position):
				best = [kind, i, figure.position]
	return best


func solids(near: Vector3) -> Array:
	var list := []
	for kind in COUNTS.size():
		for who in _list(kind):
			var figure: Figure = who.node
			if figure and not figure.down and not _towed(who) and figure.position.distance_squared_to(near) < 9.0:
				list.append(figure.position)
	return list


## Un joueur ou un véhicule barre-t-il le passage à ce passant ? way : où il va.
func _blocked(at: Vector3, way: Vector3, reach: float) -> Node3D:
	for node in get_tree().get_nodes_in_group("players"):
		if node.mode not in [Player.Mode.WALK, Player.Mode.SKI, Player.Mode.SIT] or Net.is_vanished(peer_of(node)) or (node is Player and (node as Player).flying):
			continue
		var to: Vector3 = node.global_position - at
		if absf(to.y) < 1.6 and Vector2(to.x, to.z).length() < reach and Vector3(to.x, 0, to.z).dot(way) > 0.0:
			return node
	for v: Vehicle in vehicles.all.values():
		if v.global_position.distance_to(at) > reach + v.spec.size.z:
			continue
		var far := 0.0
		while far < reach:
			far = minf(reach, far + 1.0)
			if v.push_out(at + way.normalized() * far) != Vector3.ZERO:
				return v
	return null


func blast(at: Vector3) -> void:
	var caught := []
	for kind in COUNTS.size():
		var list := _list(kind)
		for i in list.size():
			var figure: Figure = list[i].node
			if figure and (_where(figure) + Vector3.UP * 0.9).distance_to(at) < Vehicles.BLAST:
				caught.append([kind, i, _where(figure)])
	if not caught.is_empty():
		Net.request("npc_blast", [caught])


## Ses pieds, même s'il est en train de tomber.
func _where(figure: Figure) -> Vector3:
	return _floor_below(figure.body().global_position) if figure.body() else figure.position


func _strike(kind: int, i: int, left: float, at: Vector3, push: Vector3) -> void:
	_life[Vector2i(kind, i)] = left
	var list := _list(kind)
	var who: Dictionary = list[i] if i < list.size() else {} # Moins de passants sur téléphone.
	var figure: Figure = who.get("node")
	if left > 0.0:
		if figure and not figure.down:
			_bring(kind, who, at)
			figure.redden()
			if not push.is_zero_approx():
				who.speeding = Stride.knock(Vector3.ZERO, push, true)
				who.beat = 0
		return
	var id := "npc:%d:%d" % [kind, i]
	if corpses.has(id):
		return
	var turn := figure.rotation.y if figure else 0.0
	if figure:
		figure.queue_free()
		who.node = null
	if kind == GUIDE and _talk:
		_talk.enabled = false
	corpses[id] = Corpse.drop_npc(self, id, [kind, i], _dressed(kind, i), Transform3D(Basis(Vector3.UP, turn), at), push)
	corpses[id].figure.redden()
	_tidy()


func _bring(kind: int, who: Dictionary, at: Vector3) -> void:
	who.node.position = ground(at)
	if kind == SKIER:
		who.z = at.z
		who.lane = at.x - sin(who.sway) * 4.0


func _get_up(kind: int, i: int) -> void:
	var corpse: Corpse = corpses.get("npc:%d:%d" % [kind, i])
	if corpse == null:
		return
	var at := ground(corpse.torso().global_position)
	_leave_stain(corpse)
	_life[Vector2i(kind, i)] = 50.0
	if i < _list(kind).size():
		_stand(kind, i, _list(kind)[i], at)
		_bring(kind, _list(kind)[i], at)
	if kind == GUIDE and _talk:
		_talk.enabled = true


## Repoussé par un coup, comme un joueur. Vrai tant que l'élan dure.
func _recoil(kind: int, who: Dictionary, dt: float) -> bool:
	var speed: Vector3 = who.get("speeding", Vector3.ZERO)
	if speed == Vector3.ZERO:
		return false
	var to: Vector3 = who.node.position + speed * dt
	var landed := to.y <= ground(to).y and speed.y <= 0.0
	_bring(kind, who, to)
	if not landed:
		who.node.position.y = maxf(to.y, who.node.position.y)
	who.beat += 1
	if who.beat % Stride.BEAT == 0:
		speed = Stride.step(speed, Vector3.ZERO, landed, landed, false, false, Vector3.ZERO)
	who.speeding = Vector3.ZERO if landed and Vector2(speed.x, speed.z).length() < 0.4 else speed
	return true


func snapshot() -> Dictionary:
	var now := super()
	now.npcs = []
	for key in _life:
		var corpse: Corpse = corpses.get("npc:%d:%d" % [key.x, key.y])
		now.npcs.append([key.x, key.y, _life[key], corpse.torso().global_position - Vector3.UP * 0.9 if corpse else Vector3.INF])
	if hours:
		now.hour = hours.hour
	now.lift = lift.clock
	return now


func restore(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	if hours and args[0].has("hour"):
		hours.set_hour(float(args[0].hour))
	lift.clock = args[0].get("lift", lift.clock)
	for one: Array in args[0].get("npcs", []):
		_life[Vector2i(one[0], one[1])] = one[2]
		if one[2] > 0.0:
			_get_up(one[0], one[1])
			_life[Vector2i(one[0], one[1])] = one[2]
		elif one[3].is_finite():
			_strike(one[0], one[1], 0.0, one[3], Vector3.ZERO)
		elif one[1] < _list(one[0]).size() and _list(one[0])[one[1]].node:
			_list(one[0])[one[1]].node.queue_free() # Son corps a déjà disparu.
			_list(one[0])[one[1]].node = null


func on_event(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	if what == "npc":
		if args.size() > 5 and args[5]:
			Fx.critical(self, args[3] + Vector3.UP * 1.1)
		_strike(args[0], args[1], args[2], args[3], args[4])
	elif what == "npc_up":
		_get_up(args[0], args[1])
	elif what == "npc_back":
		_come_back(args[0], args[1])
	elif what == "lift":
		if absf(angle_difference(lift.clock / Chairlift.lap() * TAU, args[0] / Chairlift.lap() * TAU)) > 0.01:
			lift.clock = args[0]
	elif what == "close" and not closed:
		closed = true
		Game.objective("Rentrer au vestiaire (grand bâtiment en bois)")
		Game.say("« Mesdames et messieurs, les vestiaires sont ouverts. Le télésiège tourne encore pour les courageux. »")


func on_told(_sender: int, what: String, args: Array) -> void:
	if what == "knock" and args.size() == 3:
		if not args[2] is Vector3 or not _is_npc(int(args[0]), args[1]):
			return
		var list := _list(int(args[0]))
		if args[1] < list.size() and list[args[1]].node:
			_knock(list[args[1]].node, args[2])


func _knock(figure: Figure, impulse: Vector3) -> void:
	figure.knock(impulse)
	Fx.burst(self, figure.position)


## Percuter quelqu'un à ski le projette ; il se relèvera tout seul.
func _bump() -> void:
	if player.mode != Player.Mode.SKI or player.ski_speed < KNOCK_SPEED or Net.is_vanished(Net.me()):
		return
	var p := player.global_position
	for node in get_tree().get_nodes_in_group("avatars"):
		var other := node as Avatar
		var away := other.global_position - p
		if not other.can_fall() or absf(away.y) > 1.6 or Vector2(away.x, away.z).length() > 1.0:
			continue
		Net.share("bump", [other.peer, player.velocity * 0.8 + Vector3(away.x, 0, away.z).normalized() * 1.5 + Vector3.UP * (1.6 + player.ski_speed * 0.16)], true)
		player.ski_speed *= 0.72
		player.shake(0.8)
	for kind in COUNTS.size():
		var list := _list(kind)
		for i in list.size():
			var figure: Figure = list[i].node
			if figure == null:
				continue
			var away := figure.position - p
			if figure.down or absf(away.y) > 1.6 or Vector2(away.x, away.z).length() > 1.0:
				continue
			var impulse := player.velocity * 0.8 + Vector3(away.x, 0, away.z).normalized() * 1.5 + Vector3.UP * (1.6 + player.ski_speed * 0.16)
			_knock(figure, impulse)
			Net.tell("knock", [kind, i, impulse])
			player.ski_speed *= 0.72
			player.shake(0.8)


# --- Gravity gun : tous les passants peuvent être pris ----------------------------

func grabbable(limp := false) -> Array:
	var list := []
	for kind in COUNTS.size():
		var people := _list(kind)
		for i in people.size():
			var figure: Figure = people[i].node
			if figure and not figure.down:
				list.append([GravityGun.NPC, Vector2i(kind, i), figure.global_transform, AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 1.8, 0.8))])
			elif limp and figure and figure.limp():
				list.append_array(GravityGun.limbs(GravityGun.NPC, Vector2i(kind, i), figure))
	return list


## Le passant que désigne cette clé, debout ou renversé, {} s'il n'y est plus ou se relève.
func _person(kind: int, key: Variant) -> Dictionary:
	if kind != GravityGun.NPC or not _is_npc(key.x, key.y) or key.y >= _list(key.x).size():
		return {}
	var who := _list(key.x)[key.y]
	return who if who.node and (not who.node.down or who.node.limp()) else {}


func held(kind: int, key: Variant) -> Node3D:
	return _person(kind, key).get("node")


func tow(kind: int, key: Variant, goal: Vector3, dt: float) -> Vector3:
	var who := _person(kind, key)
	if who.is_empty():
		return Vector3.INF
	var figure: Figure = who.node
	if figure.limp():
		figure.haul(goal, GravityGun.FLING)
		return figure.body().global_position
	var feet := goal - Vector3.UP * 0.9
	feet = Vector3(clampf(feet.x, -84.0, 84.0), maxf(feet.y, ground(feet).y), clampf(feet.z, -448.0, 32.0))
	who.towed = Time.get_ticks_msec()
	figure.position = figure.position.lerp(feet, minf(1.0, 10.0 * dt))
	figure.rotation.z = 0.0
	figure.dangle()
	return figure.position + Vector3.UP * 0.9


func toss(kind: int, key: Variant, at: Vector3, push: Vector3) -> void:
	var who := _person(kind, key)
	if who.is_empty():
		return
	who.towed = -9999
	if who.node.limp():
		who.node.fling(push)
	else:
		who.node.position = at - Vector3.UP * 0.9
		who.node.knock(push + Vector3.UP * 0.5)
	if key.x != SKIER: # Il ne retraverse pas toute la station pour rentrer chez lui.
		who.home = Vector3(at.x, 0, at.z)
		who.goal = who.home


func _towed(who: Dictionary) -> bool:
	return Time.get_ticks_msec() - who.get("towed", -9999) < 300


## Renversés par un véhicule ou une glissade. Vrai si quelqu'un est tombé.
## Celui que ce véhicule lancé touche est renversé.
func run_down(v: Vehicle, push: Vector3) -> void:
	for kind in COUNTS.size():
		var list := _list(kind)
		for i in list.size():
			var figure: Figure = list[i].node
			if figure and not figure.down and not _towed(list[i]) and v.push_out(figure.position) != Vector3.ZERO:
				_knock(figure, push)
				Net.tell("knock", [kind, i, push])


## Un véhicule lent ou garé écarte les passants : personne ne le traverse.
func _make_way() -> void:
	for v: Vehicle in vehicles.all.values():
		if absf(v.speed) >= Vehicles.HARSH:
			continue
		for kind in COUNTS.size():
			for who in _list(kind):
				var figure: Figure = who.node
				if figure == null or figure.down or _towed(who):
					continue
				var out := v.push_out(figure.position)
				if out == Vector3.ZERO:
					continue
				figure.position = ground(figure.position + out)
				if kind == SKIER:
					who.lane += out.x
					who.z += out.z


func run_over(at: Vector3, push: Vector3, reach: float) -> bool:
	var fallen := false
	for kind in COUNTS.size():
		var list := _list(kind)
		for i in list.size():
			var figure: Figure = list[i].node
			if figure == null:
				continue
			var away := figure.position - at
			if not figure.down and absf(away.y) < 1.6 and Vector2(away.x, away.z).length() < reach:
				_knock(figure, push)
				Net.tell("knock", [kind, i, push])
				fallen = true
	return fallen


func _physics_process(dt: float) -> void:
	if player == null or not player.is_inside_tree():
		return
	_count_down(dt)
	# En véhicule, c'est lui qu'on retient, et il a droit à plus de place.
	var driving := player.vehicle != null and player.seat == 0
	var body: Node3D = player.vehicle if driving else player
	var wide := 84.0 if driving or Net.is_creative(Net.me()) else 46.0
	var p := body.global_position
	if player.vehicle == null or driving:
		body.global_position = Vector3(clampf(p.x, -wide, wide), minf(p.y, CEILING), clampf(p.z, -450.0 if wide > 46.0 else -428.0, 34.0 if wide > 46.0 else 15.0))
		if p.y < height(p.x, p.z) - 3.0:
			body.global_position.y = height(p.x, p.z) + 0.5
	p = player.global_position
	for node in get_tree().get_nodes_in_group("players"):
		if (node is Player and not (node as Player).is_on_floor()) or node.mode not in [Player.Mode.WALK, Player.Mode.SKI] or Net.is_vanished(peer_of(node)):
			continue
		if absf(node.global_position.y - ground(node.global_position).y) > 0.8:
			continue
		var tracks := _ski_tracks if node.mode == Player.Mode.SKI else _foot_tracks
		tracks.follow(node.get_instance_id(), ground(node.global_position))
	if night:
		_update_night(p)
	else:
		_update_day(dt, p)


func _update_night(p: Vector3) -> void:
	if _watcher == null:
		return
	_watcher.look_at(Vector3(p.x, _watcher.position.y, p.z))
	if _watcher.position.distance_to(p) < 48.0:
		Fx.burst(self, _watcher.position)
		_watcher.queue_free()
		_watcher = null
		Game.objective("Aller vers la lumière du chalet")
		Game.say("Il y avait quelqu'un, là… Vite, le chalet est éclairé.")


## Le télésiège avance ; l'hôte rappelle de temps en temps où il en est.
func _turn_lift(dt: float) -> void:
	lift.move(dt)
	_lift_told -= dt
	if Net.is_host() and _lift_told <= 0.0:
		_lift_told = 10.0
		Net.event("lift", [lift.clock])
	if player.mode == Player.Mode.SIT and lift.seats.has(player.bench):
		var z := player.global_position.z
		if not _riding and z > -200.0 and z < -100.0:
			_riding = true
		elif _riding and Chairlift.docked(z) and z > -100.0:
			_riding = false
			Game.say("Te voilà en haut : avance ou saute pour quitter le siège !")
	else:
		_riding = false
		if player.global_position.z > -60.0 and not _on_slope:
			_on_slope = true
			Game.objective("Skier, puis rentrer au vestiaire quand tu veux" if closed else "Descendre la piste")


func _update_day(dt: float, p: Vector3) -> void:
	_elapsed += dt
	if _on_slope and p.z < SLOPE_END:
		_on_slope = false
		runs += 1
		if closed:
			Game.objective("Rentrer au vestiaire, ou reprendre le télésiège")
		elif runs >= RUNS_BEFORE_CLOSING:
			Net.request("close")
		elif not closed:
			Game.objective("Reprendre le télésiège : assieds-toi sur un siège")
			Game.say("Belle descente ! On remonte ?")
	if not closed and not _on_slope and _elapsed > 150.0:
		Net.request("close")
	_bump()
	for i in _skiers.size():
		_move_skier(i, dt, p)
	for c in _crowd:
		_move_walker(WALKER, c, dt)
	for c in _guides:
		_move_walker(GUIDE, c, dt)
		if c.node and _talk:
			_talk.position = c.node.position + Vector3.UP
	_make_way()
	_turn_lift(dt)


func _move_skier(i: int, dt: float, p: Vector3) -> void:
	var s := _skiers[i]
	var node: Figure = s.node
	if node == null:
		return
	var spray: CPUParticles3D = s.spray
	if node.down or _towed(s):
		spray.emitting = false
		# Il reprendra sa descente là où il s'est relevé.
		s.z = node.position.z
		s.lane = node.position.x - sin(s.sway) * 4.0
		return
	if _recoil(SKIER, s, dt):
		return
	# Il contourne ceux qui sont sur son chemin, et s'arrête s'il n'a pas pu.
	var ahead := _blocked(node.position, Vector3.FORWARD, 9.0)
	if ahead and absf(ahead.global_position.x - node.position.x) < (4.5 if ahead is Vehicle else 1.8):
		s.lane += (1.0 if node.position.x > ahead.global_position.x else -1.0) * 5.0 * dt
	if _blocked(node.position, Vector3.FORWARD, 0.8):
		spray.emitting = false
		node.position = ground(Vector3(s.lane + sin(s.sway) * 4.0, 0, s.z))
		return
	s.z -= s.speed * dt
	(node as Folk).glide(dt)
	if s.z < -268.0:
		s.z = -12.0
		s.lane = clampf(s.lane, -28.0, 28.0)
	s.sway += dt * 1.3
	node.position = ground(Vector3(s.lane + sin(s.sway) * 4.0, 0, s.z))
	node.rotation.y = lerp_angle(node.rotation.y, -cos(s.sway) * 0.6, minf(1.0, 6.0 * dt))
	node.rotation.z = -cos(s.sway) * 0.14
	spray.emitting = node.position.distance_to(p) < 60.0
	_ski_tracks.follow(i, node.position)


func _move_walker(kind: int, c: Dictionary, dt: float) -> void:
	var node: Figure = c.node
	if node == null or node.down or _towed(c) or _recoil(kind, c, dt):
		return
	var to: Vector3 = c.goal - node.position
	to.y = 0
	if to.length() < 0.4:
		node.walk(dt, 0.0)
		if kind == WALKER and randf() < 0.3 * dt:
			var goal: Vector3 = c.home + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
			if _is_free(goal):
				c.goal = goal
	elif _blocked(node.position, to, 0.75):
		node.walk(dt, 0.0) # Quelqu'un est devant : il attend, puis va ailleurs.
		if randf() < 0.8 * dt:
			c.goal = c.home + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
			if not _is_free(c.goal):
				c.goal = c.home
	else:
		node.position = ground(node.position + to.normalized() * c.speed * dt)
		node.rotation.y = lerp_angle(node.rotation.y, atan2(-to.x, -to.z), minf(1.0, 6.0 * dt))
		node.walk(dt, c.speed)
