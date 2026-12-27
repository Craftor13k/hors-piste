extends NightLand
## Chez le père Fouettard, tout en haut : il dort. On entre sans bruit, on le ligote, et le
## vrai Père Noël le porte jusqu'à son traîneau retrouvé.

const HOUSE := Vector3(0, 0, -30)
const SIZE := Vector3(16, 4.2, 20) ## La maison, dedans.
const DOOR := 2.4
const BED := Vector3(-4.6, 0, -36.4)
const SLEIGH := Vector3(13, 0, -6)
const KNOTS := 5 ## Tours de corde…
const CALM := 0.9 ## … et le temps à laisser entre deux, en secondes.
const HUSH := 0.09 ## Ce que son sommeil regagne par seconde.
## Jouets qui couinent, à enjamber ou à passer accroupi.
const TOYS: Array[Vector2] = [Vector2(-1.2, -23.6), Vector2(1.6, -25.2), Vector2(-0.4, -27.4), Vector2(3.4, -28.2), Vector2(-3.6, -30.6), Vector2(0.4, -31.2), Vector2(-1.8, -33.2), Vector2(2.6, -34.0), Vector2(-6.2, -32.6), Vector2(-2.6, -36.6)]

var ogre: Noel
var stirring := 0.0 ## De 0, il ronfle, à 1, il se réveille.
var knots := 0
var tied := false
var loaded := false
var _sleigh: Sleigh
var _seats: Array[Seat] = []
var _bed: Interactable
var _load: Interactable
var _rope: Node3D
var _last_knot := -9999
var _squeaked: Dictionary[int, int] = {}
var _away := 0.0
var _tick := 0
var _going := false
var _snore: Label3D


func tune() -> String:
	return "horreur" if not tied else "calme"


func land(x: float, z: float) -> float:
	return LowPoly.surface(_height, Vector2(-90, -100), 5.0, x, z)


static func _height(x: float, z: float) -> float:
	var out := maxf(0.0, Vector2(x, (z + 14.0) * 0.9).length() - 40.0)
	return -out * 0.55 + sin(x * 0.4 + z * 0.3) * minf(1.0, out * 0.1) * 0.8


func spawn() -> Transform3D:
	return Transform3D(Basis.IDENTITY, ground(Vector3(0, 0, 12)) + Vector3.UP * 0.1)


func status() -> String:
	if tied:
		return ""
	return "Son sommeil : %s" % "● ● ● ● ●".substr(0, maxi(0, 5 - int(stirring * 5.0)) * 2)


func _ready() -> void:
	_air(Vector3(0, -60, -30), Vector3(-28, 200, 0), 0.005)
	LowPoly.terrain(self, _height, Vector2(-90, -100), Vector2(90, 60), 5.0, _snow)
	_house()
	_yard()
	var spots: Array[Transform3D] = []
	for i in 130:
		var a := TAU * LowPoly.rand(i, 1)
		var far := 32.0 + 40.0 * LowPoly.rand(i, 2)
		var at := ground(Vector3(cos(a) * far, 0, -14.0 + sin(a) * far * 0.95))
		if absf(at.x) < 8.0 and at.z > 0.0 or at.z > 55.0 or at.z < -95.0:
			continue
		spots.append(Transform3D(Basis(Vector3.UP, i).scaled(Vector3.ONE * (0.8 + LowPoly.rand(i, 3))), at))
	LowPoly.forest(self, spots)
	_sleigh = Sleigh.create()
	add_child(_sleigh)
	_sleigh.position = ground(SLEIGH) + Vector3.UP * 0.05
	_sleigh.gait(Reindeer.Gait.STAND)
	LowPoly.solid_box(self, Vector3(2.6, 1.6, 8.6), _sleigh.position + Vector3.UP * 0.8)
	_seats = seats_of(_sleigh)
	for seat in _seats:
		seat.enabled = false
	_load = Interactable.create(self, _sleigh.position + Vector3(-1.6, 1.2, 2.6), "Charger le père Fouettard", func() -> void: Net.request("load"), 4.5, Vector3(1.6, 2.6, 4.0))
	_load.enabled = false
	_finish()
	saint.position = ground(Vector3(2.5, 0, 14))
	ogre = Noel.new()
	add_child(ogre)
	ogre.transform = Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, PI / 2), BED + Vector3(0, 1.0, 1.5))


## Les trois banquettes, et le plancher derrière la hotte.
static func seats_of(sleigh: Sleigh) -> Array[Seat]:
	var all: Array[Seat] = []
	for i in 3:
		all.append(Seat.add(sleigh, sleigh.seat(i, 0), 1.24))
	all.append(Seat.add(sleigh, Sleigh.DECK, 1.24))
	for seat in all:
		seat.moving = true
		seat.reach = 5.5
		seat.prompt = "Monter dans le traîneau"
	return all


func _wall(size: Vector3, at: Vector3, color: Color) -> void:
	_props.at(HOUSE).box(size, at, color)
	LowPoly.solid_box(self, size, HOUSE + at)


func _house() -> void:
	var wood := Color("4a3040")
	var half := SIZE / 2
	var lp := _props.at(HOUSE)
	lp.box(Vector3(SIZE.x + 0.6, 0.12, SIZE.z + 0.6), Vector3(0, 0.0, 0), Color("5b3d2e"))
	LowPoly.solid_box(self, Vector3(SIZE.x + 0.6, 0.3, SIZE.z + 0.6), HOUSE + Vector3(0, -0.09, 0))
	for i in 20:
		lp.box(Vector3(SIZE.x, 0.02, 0.05), Vector3(0, 0.07, -half.z + 0.5 + i), Color("3c271d"))
	_wall(Vector3(SIZE.x + 0.4, SIZE.y, 0.3), Vector3(0, half.y, -half.z), wood)
	for side: float in [-1.0, 1.0]:
		_wall(Vector3(0.3, SIZE.y, SIZE.z), Vector3(side * half.x, half.y, 0), wood)
		_wall(Vector3(half.x - DOOR / 2, SIZE.y, 0.3), Vector3(side * (half.x + DOOR / 2) / 2, half.y, half.z), wood)
	_wall(Vector3(DOOR, SIZE.y - 2.9, 0.3), Vector3(0, 2.9 + (SIZE.y - 2.9) / 2, half.z), wood)
	# La cloison de sa chambre, ouverte au milieu.
	for side: float in [-1.0, 1.0]:
		_wall(Vector3(half.x - 1.5, SIZE.y, 0.24), Vector3(side * (half.x + 1.5) / 2, half.y, 1.0), wood.lightened(0.08))
	lp = _props.at(HOUSE)
	lp.box(Vector3(SIZE.x + 0.4, 0.2, SIZE.z + 0.4), Vector3(0, SIZE.y + 0.1, 0), Color("2c1d22"))
	lp.roof(SIZE.x + 3.0, 7.0, SIZE.z + 2.6, Vector3(0, SIZE.y + 3.6, 0), Color("2c1d2a"))
	lp.roof(SIZE.x + 3.4, 7.0, SIZE.z + 2.0, Vector3(0, SIZE.y + 4.0, 0), Scenery.SNOW)
	lp.box(Vector3(1.3, 4.0, 1.3), Vector3(5, SIZE.y + 6.0, -4), Color("5a5f6c"))
	Fx.smoke(self, HOUSE + Vector3(5, SIZE.y + 8.4, -4))
	for side: float in [-4.6, 4.6]:
		_glow.at(HOUSE).box(Vector3(1.6, 1.5, 0.1), Vector3(side, 2.1, half.z + 0.16), Color("b0405a"))
		_props.at(HOUSE).box(Vector3(0.1, 1.5, 0.2), Vector3(side, 2.1, half.z + 0.18), Color("20141a"))
		_props.box(Vector3(1.6, 0.1, 0.2), Vector3(side, 2.1, half.z + 0.18), Color("20141a"))
	# Le salon : une table, des étagères de jouets volés, la cheminée.
	lp = _props.at(HOUSE)
	lp.box(Vector3(2.4, 0.12, 1.3), Vector3(4.6, 1.0, 5.6), Color("6b4632"))
	for leg: Vector2 in [Vector2(-1, -0.5), Vector2(1, -0.5), Vector2(-1, 0.5), Vector2(1, 0.5)]:
		lp.box(Vector3(0.12, 1.0, 0.12), Vector3(4.6 + leg.x, 0.5, 5.6 + leg.y), Color("4b2f22"))
	LowPoly.solid_box(self, Vector3(2.4, 1.1, 1.3), HOUSE + Vector3(4.6, 0.55, 5.6))
	var gifts: Array[Color] = [Color("c22f3a"), Color("3f8fd2"), Color("58a65c"), Color("e0ad45"), Color("a45bb8")]
	for y in 3:
		lp.box(Vector3(0.7, 0.08, 6.0), Vector3(-7.4, 0.7 + y * 1.0, 5.4), Color("6b4632"))
		for i in 6:
			Scenery.gift(_props.at(HOUSE + Vector3(-7.4, 0.74 + y, 3.0 + i * 0.95), 0.3 * i), 0.34 + 0.14 * LowPoly.rand(i, y), gifts[(i + y * 2) % 5], Color("f4ecdc"))
	lp = _props.at(HOUSE)
	lp.box(Vector3(1.0, 2.2, 2.6), Vector3(7.3, 1.1, 4.0), Color("5a5f6c"))
	lp.box(Vector3(0.3, 1.2, 1.4), Vector3(6.75, 0.7, 4.0), Color("14100f"))
	_glow.at(HOUSE).ball(0.3, Vector3(6.65, 0.35, 4.0), Color("ff7a2a"), Vector3(1, 0.7, 1.6))
	bulb(HOUSE + Vector3(5.6, 1.2, 4.0), Color("ff8a3c"), 3.4, 14)
	# Sa chambre : le lit, un tapis, la lune par la fenêtre.
	lp = _props.at(BED)
	lp.box(Vector3(3.0, 0.7, 4.6), Vector3(0, 0.35, 0), Color("5b3426"))
	lp.box(Vector3(2.8, 0.3, 4.4), Vector3(0, 0.8, 0), Color("d8d2c6"))
	lp.box(Vector3(3.2, 2.2, 0.2), Vector3(0, 1.1, -2.3), Color("4b2a20"))
	lp.box(Vector3(1.8, 0.24, 0.8), Vector3(0, 1.05, -1.7), Color("f4ecdc"))
	lp.box(Vector3(3.4, 0.03, 3.0), Vector3(3.6, 0.09, 0.6), Color("7a2430"))
	LowPoly.solid_box(self, Vector3(3.0, 1.0, 4.6), BED + Vector3.UP * 0.5)
	bulb(HOUSE + Vector3(2.0, 3.2, -5.6), Color("8fa8ff"), 2.6, 13)
	_glow.at(HOUSE).ball(0.16, Vector3(2.0, 3.5, -5.6), Color("a9bcff"))
	var hook := HOUSE + Vector3(7.5, 1.7, -0.4)
	_props.at(hook).box(Vector3(0.3, 0.1, 0.1), Vector3.ZERO, Color("8b949e"))
	loot.add("Corde", HOUSE + Vector3(4.6, 1.2, 5.6))
	loot.add("Corde", HOUSE + Vector3(6.4, 0.25, 8.4))
	for i in TOYS.size(): # Canards de bain et ours : tous couinent.
		var toy := _props.at(Vector3(TOYS[i].x, 0.08, TOYS[i].y), i * 1.7)
		var tint := gifts[i % 5]
		toy.ball(0.2, Vector3(0, 0.17, 0), tint, Vector3(1, 0.85, 1.3))
		toy.ball(0.13, Vector3(0, 0.4, -0.14), tint.lightened(0.12))
		toy.cyl(0.0, 0.05, 0.12, Vector3(0, 0.39, -0.29), Color("ff9a3c"), 5, Vector3(-PI / 2, 0, 0))
	_bed = Interactable.create(self, BED + Vector3(0.6, 1.4, 0.2), "Ligoter le père Fouettard", func() -> void: Net.request("tie"), 3.4, Vector3(3.2, 1.3, 4.0))
	_snore = Label3D.new()
	_snore.text = "Z z z"
	_snore.font_size = 72
	_snore.pixel_size = 0.006
	_snore.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_snore.position = BED + Vector3(0, 2.4, -1.4)
	add_child(_snore)
	Fonts.raise(_snore)


func _yard() -> void:
	for side: float in [-4.0, 4.0]:
		Scenery.lamp_post(_put(side, -14), _glow.at(ground(Vector3(side, 0, -14))), true)
		bulb(Vector3(side * 0.9, 2.6, -14), Color("ffc27a"), 1.6, 12)
	for i in 5:
		Scenery.fence(_put(-22.0 + i * 11.0, 24.0), 9.0)
	Scenery.log_pile(_put(-11, -16, 0.4))
	Scenery.signpost(_put(3.4, 4, -0.3))
	bulb(ground(SLEIGH) + Vector3(-3, 3, 0), Color("ffb347"), 1.6, 12)


func begin() -> void:
	super()
	Game.objective("Entrer chez le père Fouettard, trouver une corde et le ligoter sans le réveiller")
	Game.say("« Il dort… Accroupis-toi, gamin, et gare aux jouets : ils couinent. »")
	Game.noise_made.connect(_heard)


## Ce que je fais comme bruit, dedans.
func _heard(where: Vector3, radius: float) -> void:
	if not tied and _inside(where):
		Net.request("noise", [where, radius])


static func _inside(at: Vector3) -> bool:
	return absf(at.x - HOUSE.x) < SIZE.x / 2 + 1.0 and absf(at.z - HOUSE.z) < SIZE.z / 2 + 1.0


## Hôte : combien ce bruit le dérange. Au pied du lit, courir le réveille aussitôt.
static func harm(where: Vector3, radius: float) -> float:
	var gap := where.distance_to(BED)
	return 0.0 if radius < 2.5 else clampf(radius / maxf(3.0, gap) - 0.35, 0.0, 1.0) * 0.45


func on_request(sender: int, what: String, args: Array) -> void:
	if downed.has(sender):
		return
	match what:
		"noise":
			if not tied and args.size() == 2 and Vehicles._fine(args[0]) and args[1] is float and not Net.is_creative(sender) and not Net.is_vanished(sender) and _inside(args[0]):
				_stir(harm(args[0], minf(args[1], 25.0)))
		"tie":
			if tied or spot(sender).distance_to(BED) > 5.0:
				return
			if not armed(sender, "Corde"):
				Net.event("no_rope", [sender])
				return
			var now := Time.get_ticks_msec()
			if now - _last_knot < CALM * 1000.0 and not Net.is_creative(sender) and not Game.fast:
				_stir(0.22)
				if stirring <= 0.0: # Il vient de se réveiller.
					return
			_last_knot = now
			Net.event("knot", [knots + 1])
			if knots >= KNOTS:
				if loot.held(sender, "Corde") >= 0:
					loot.spend(loot.held(sender, "Corde"))
				Net.event("tied")
		"load":
			if tied and not loaded and saint.global_position.distance_to(_sleigh.position) < 12.0:
				Net.event("loaded")
			elif tied and not loaded:
				Net.event("wait", [sender])
		_:
			super(sender, what, args)


func _stir(much: float) -> void:
	stirring = minf(1.0, stirring + much)
	if stirring >= 1.0:
		stirring = 0.0
		Net.event("woken")
	else:
		Net.event("stir", [stirring])


func on_event(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	match what:
		"stir":
			if args[0] > stirring + 0.12 or args[0] > 0.6:
				Game.say("Il remue…" if args[0] < 0.6 else "Il va se réveiller ! Plus un bruit.")
			stirring = args[0]
		"no_rope":
			if args[0] == Net.me():
				Game.say("Il faut une corde. Il y en a une dans son salon.")
		"wait":
			if args[0] == Net.me():
				Game.say("Le Père Noël le porte : attends qu'il arrive.")
		"woken":
			stirring = 0.0
			knots = 0
			if _inside(player.global_position) and player.mode in [Player.Mode.WALK, Player.Mode.SKI] and not Net.is_creative(Net.me()):
				player.shake(1.0)
				player.place(spawn())
				Game.say("« QUI EST LÀ ?! » Il te jette dehors par le fond de la culotte… et retourne se coucher.")
			else:
				Game.say("« QUI EST LÀ ?! » Il fait le tour de la maison… et se recouche.")
		"knot":
			knots = args[0]
			Game.say("Un tour de corde… %d sur %d. Doucement." % [knots, KNOTS])
		"tied":
			_tie()
			Game.say("LIGOTÉ ! « Laisse, gamin, je le porte. Mon traîneau est dehors ! »")
			Game.objective("Rejoindre le traîneau avec le Père Noël, et y charger le père Fouettard")
		"loaded":
			_stow()
			Game.say("« Ho hisse ! En voiture, tout le monde ! »")
			Game.objective("Monter dans le traîneau")


## Des tours de corde autour de lui, et sur l'épaule du Père Noël.
func _tie() -> void:
	tied = true
	_bed.enabled = false
	_load.enabled = true
	_snore.visible = false
	bind(ogre)
	ogre.reparent(saint, false)
	ogre.transform = Transform3D(Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, PI / 2).scaled(Vector3.ONE * 0.8), Vector3(-1.0, 1.72, 0.34))


static func bind(who: Noel) -> void:
	var lp := LowPoly.new()
	for i in 6:
		var y := 0.75 + i * 0.2
		for k in 12:
			var a := TAU * k / 12.0
			var b := TAU * (k + 1) / 12.0
			lp.rod(Vector3(cos(a) * 0.5, y, sin(a) * 0.44), Vector3(cos(b) * 0.5, y + 0.02, sin(b) * 0.44), 0.07, Color("c9a063"))
	lp.node(who)
	who.cuff()


func _stow() -> void:
	loaded = true
	_load.enabled = false
	for seat in _seats:
		seat.enabled = true
	ogre.reparent(_sleigh, false)
	hang(ogre)


## Attaché à l'arrière du traîneau, les pieds devant.
static func hang(who: Noel) -> void:
	who.transform = Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -PI / 2).scaled(Vector3.ONE * 0.8), Vector3(0, 0.9, 4.9))


func snapshot() -> Dictionary:
	return super().merged({"knots": knots, "tied": tied, "loaded": loaded, "stirring": stirring})


func restore(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	var now: Dictionary = args[0]
	if now.is_empty():
		return
	knots = now.knots
	stirring = now.stirring
	if now.tied and not tied:
		_tie()
	if now.loaded and not loaded:
		_stow()


func _physics_process(dt: float) -> void:
	_count_down(dt)
	_tick += 1
	if player == null:
		return
	if stirring > 0.0:
		stirring = maxf(0.0, stirring - HUSH * dt)
	if not tied and not player.crouching and player.is_on_floor() and not Net.is_creative(Net.me()):
		var here := Vector2(player.global_position.x, player.global_position.z)
		for i in TOYS.size():
			if here.distance_to(TOYS[i]) < 0.5 and Time.get_ticks_msec() - _squeaked.get(i, -9999) > 1500:
				_squeaked[i] = Time.get_ticks_msec()
				Game.say("COUIC !")
				Game.noise(player.global_position, 13.0)
	if loaded and not _going and player.mode == Player.Mode.SIT:
		_going = true
		Game.say("« Accrochez-vous ! »")
		Net.ready_for("tour")


func _process(dt: float) -> void:
	if player == null:
		return
	if loaded:
		if saint.get_parent() == self:
			saint.reparent(_sleigh, false)
		saint.transform = Transform3D(Basis.IDENTITY, Sleigh.DRIVER + Vector3.DOWN * saint.figure.seat_height())
		saint.figure.act("conduite", dt)
	else:
		_wing.visible = false
		var body := body_of(leader())
		if body == null:
			return
		if not tied and _inside(body.feet()): # Trop lourd pour ce plancher : il attend dehors.
			saint.follow(null, dt)
		elif saint.free:
			saint.follow(_porch(body), dt)
		saint.position.y = 0.06 if _inside(saint.position) else land(saint.position.x, saint.position.z)
	if not tied:
		var beat := sin(Time.get_ticks_msec() * 0.0021)
		ogre.position.y = BED.y + 1.0 + 0.03 * beat + 0.12 * stirring * sin(Time.get_ticks_msec() * 0.03)
		_snore.modulate.a = 0.5 + 0.5 * beat
		_snore.position.y = BED.y + 2.4 + 0.2 * beat


## De la chambre à dehors, il passe par les portes et non à travers les murs.
func _porch(body: Node3D) -> Node3D:
	if _guide == null:
		_guide = Avatar3D.new()
		add_child(_guide)
	var goal: Vector3 = body.feet()
	var here := saint.position
	var stops: Array[Vector3] = [HOUSE + Vector3(0, 0, -1.6), HOUSE + Vector3(0, 0, 3.0), HOUSE + Vector3(0, 0, 8.0), HOUSE + Vector3(0, 0, 13.0)]
	var from := _room(here)
	var to := _room(goal)
	if from != to:
		goal = stops[from * 2 + (1 if here.distance_to(stops[from * 2]) < 2.1 else 0)] if from < to else stops[to * 2 + 1 - (1 if here.distance_to(stops[to * 2 + 1]) < 2.1 else 0)]
		goal += (goal - here).normalized() * 1.7 # Il s'arrête un peu avant : on vise plus loin.
	_guide.position = goal
	return _guide


var _guide: Avatar3D


## 0 la chambre, 1 le salon, 2 dehors.
static func _room(at: Vector3) -> int:
	if absf(at.x - HOUSE.x) > SIZE.x / 2 or at.z > HOUSE.z + SIZE.z / 2 or at.z < HOUSE.z - SIZE.z / 2:
		return 2
	return 0 if at.z < HOUSE.z + 1.0 else 1


## Un simple repère que le Père Noël peut suivre.
class Avatar3D extends Node3D:
	func feet() -> Vector3:
		return global_position
