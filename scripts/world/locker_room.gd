extends Level
## Le vestiaire : on retire son équipement, puis on sort dans la nuit.

var removed := 0
var _exit: Interactable
var _racked: Array[Node3D] = [] ## Les skis posés au râtelier.
var _skis_off := false ## Les miens sont posés, ici ou ailleurs.
var _had_skis := false


func spawn() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 3.2))


func _ready() -> void:
	sky(Color("202833"), Color("5a6470"), 0.5, Color.BLACK, 0.0)
	bulb(Vector3(0, 2.6, 1.2), Color("ffdca0"), 1.7, 9)
	bulb(Vector3(0, 2.6, -2.6), Color("ffc98a"), 1.2, 7)
	var room := LowPoly.new()
	var glow := LowPoly.new()
	for i in 15:
		room.box(Vector3(0.6, 0.2, 9), Vector3(-4.2 + i * 0.6, -0.1, 0), Color("8a6a4c") if i % 2 == 0 else Color("7d5e42"))
	room.box(Vector3(9, 0.2, 9), Vector3(0, 3.1, 0), Color("a88c6a"))
	for i in 5:
		room.box(Vector3(9, 0.22, 0.24), Vector3(0, 2.92, -3.8 + i * 1.9), Scenery.DARK)
	for side: float in [-1.0, 1.0]:
		for row in 7:
			var tone := Color("b98d5e") if row % 2 == 0 else Color("ab7f52")
			room.box(Vector3(0.2, 0.44, 9), Vector3(side * 4.5, 0.22 + row * 0.44, 0), tone)
			room.box(Vector3(9, 0.44, 0.2), Vector3(0, 0.22 + row * 0.44, side * 4.5), tone.darkened(0.06))
		LowPoly.solid_box(self, Vector3(0.4, 4, 9), Vector3(side * 4.6, 2, 0))
		LowPoly.solid_box(self, Vector3(9, 4, 0.4), Vector3(0, 2, side * 4.6))
	Seat.add(self, Vector3(0, 0.55, 0), 2.5)
	_lockers(room)
	_right_wall(room, glow)
	# Banc central, bottes et flaques de neige fondue.
	room.box(Vector3(2.6, 0.1, 0.6), Vector3(0, 0.5, 0), Color("8a5a38"))
	for side: float in [-1.0, 1.0]:
		room.box(Vector3(0.12, 0.5, 0.5), Vector3(side * 1.1, 0.25, 0), Color("3a2a20"))
	for i in 5:
		for foot: float in [-0.09, 0.09]:
			var at := Vector3(-0.95 + i * 0.42 + foot, 0.0, 0.52)
			room.box(Vector3(0.13, 0.34, 0.16), at + Vector3(0, 0.19, 0), Resort.COATS[i])
			room.box(Vector3(0.14, 0.1, 0.32), at + Vector3(0, 0.05, 0.07), Color("23262e"))
	for i in 8:
		room.rock(0.12 + 0.12 * LowPoly.rand(i), Vector3(LowPoly.rand(i, 1) * 5 - 2.5, 0.01, 3.6 - 3.0 * LowPoly.rand(i, 2)), Scenery.SNOW, i, Vector3(1.6, 0.25, 1.3))
	# Porte de sortie.
	room.box(Vector3(1.8, 2.5, 0.1), Vector3(0, 1.25, -4.38), Scenery.DARK)
	for i in 4:
		room.box(Vector3(0.34, 2.2, 0.08), Vector3(-0.54 + i * 0.36, 1.12, -4.32), Color("6e4427") if i % 2 == 0 else Color("7a4d2d"))
	room.ball(0.06, Vector3(0.5, 1.1, -4.24), Color("d8b45a"))
	glow.box(Vector3(0.9, 0.24, 0.05), Vector3(0, 2.68, -4.34), Color("3fc46a"))
	for x: float in [-1.6, 1.6]:
		glow.cyl(0.09, 0.14, 0.12, Vector3(x, 2.75, 0.4), Color("ffe3b0"), 7)
	_jars(room)
	room.at(Vector3.ZERO)
	room.node(self)
	glow.node(self, Vector3.ZERO, "glow")
	LowPoly.solid_box(self, Vector3(9, 0.2, 9), Vector3(0, -0.1, 0))
	LowPoly.solid_box(self, Vector3(9, 0.2, 9), Vector3(0, 3.1, 0))
	LowPoly.solid_box(self, Vector3(2.6, 0.6, 0.6), Vector3(0, 0.3, 0))
	LowPoly.solid_box(self, Vector3(0.7, 2.4, 7.5), Vector3(-4.05, 1.2, 0))
	Parquet.create(self, [Vector3.ZERO], Vector2.ONE * 9.0, 0.6)
	Interactable.create(self, Vector3(4.0, 0.9, 3.0), "Poser les skis au râtelier", _rack, 3.0, Vector3(0.7, 1.7, 2.6))
	_gear("Enlever les chaussures de ski", Vector3(0.6, 0.85, 0), _no_skis_on)
	_gear("Poser le casque et le masque", Vector3(-3.4, 1.4, 1.5))
	_exit = Interactable.create(self, Vector3(0, 1.3, -4.25), "Sortir", _leave, 3.0, Vector3(1.8, 2.5, 0.3))
	_exit.auto = true


const Resort := preload("res://scripts/world/resort.gd")


func _lockers(room: LowPoly) -> void:
	for i in 7:
		var z := -3.2 + i * 1.05
		var tint := Color("4f7f95") if i % 2 == 0 else Color("41697d")
		room.box(Vector3(0.6, 2.1, 0.98), Vector3(-4.05, 1.05, z), tint.darkened(0.2))
		room.box(Vector3(0.05, 1.9, 0.86), Vector3(-3.73, 1.05, z), tint)
		for k in 3:
			room.box(Vector3(0.03, 0.03, 0.5), Vector3(-3.7, 1.72 - k * 0.08, z), tint.darkened(0.4))
		room.box(Vector3(0.06, 0.16, 0.05), Vector3(-3.68, 1.05, z + 0.32), Color("d5dbe2"))
		var helmet := Resort.COATS[(i * 2) % 6]
		room.ball(0.19, Vector3(-4.05, 2.24, z), helmet, Vector3(1.1, 0.85, 1))
		room.box(Vector3(0.12, 0.1, 0.3), Vector3(-3.88, 2.2, z), Color("20242c"))


func _right_wall(room: LowPoly, glow: LowPoly) -> void:
	room.box(Vector3(0.08, 0.14, 6.5), Vector3(4.36, 2.05, -0.4), Scenery.DARK)
	for i in 8:
		var z := -3.3 + i * 0.8
		var tint := Resort.COATS[i % 6].darkened(0.1)
		room.cyl(0.12, 0.27, 0.95, Vector3(4.18, 1.5, z), tint, 7)
		for side: float in [-0.2, 0.2]:
			room.cyl(0.07, 0.06, 0.65, Vector3(4.16, 1.55, z + side), tint.darkened(0.15), 6, Vector3(side * 1.2, 0, 0))
	room.xf = Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(4.1, 0, 3.0))
	Scenery.ski_rack(room)
	for spec: Array in [[Vector3(-2.6, 0, -4.4), 0, 1.0], [Vector3(2.7, 0, -4.4), 1, 2.0]]:
		Scenery.wall_decor(room.at(spec[0]), glow.at(spec[0]), spec[1], spec[2])
	for x: float in [-2.6, 2.6]:
		Scenery.wall_decor(room.at(Vector3(x, 0, 4.4), PI), glow.at(Vector3(x, 0, 4.4), PI), 2, x)
	room.at(Vector3.ZERO)
	glow.at(Vector3.ZERO)


## Des bocaux vides à emporter : dehors, ils se remplissent de lucioles.
func _jars(room: LowPoly) -> void:
	var at := Vector3(3.1, 0, -3.75)
	room.at(at)
	room.box(Vector3(2.1, 0.08, 0.62), Vector3(0, 0.82, 0), Color("8a5a38"))
	room.box(Vector3(1.9, 0.06, 0.5), Vector3(0, 0.3, 0), Color("7a4d2d"))
	for x: float in [-0.95, 0.95]:
		room.box(Vector3(0.1, 0.8, 0.56), Vector3(x, 0.4, 0), Color("3a2a20"))
	LowPoly.solid_box(self, Vector3(2.1, 0.86, 0.62), at + Vector3.UP * 0.43)
	for i in 6:
		loot.add(Game.JAR, at + Vector3(-0.8 + i * 0.32, 1.04, 0.06 * (1 - 2 * (i % 2))))


func _no_skis_on() -> bool:
	if Game.slots[Game.GEAR + 3] == Game.SKIS:
		Game.say("D'abord les skis : ils sont encore à tes pieds.")
		return false
	return true


## D'abord les retirer de ses pieds, puis les poser.
func _rack() -> void:
	var feet := Game.GEAR + 3
	if Game.slots[feet] == Game.SKIS:
		if not Game.has_room():
			Game.say("Ton sac est plein : fais de la place pour retirer tes skis.")
			return
		Game.swap_slots(Game.slots.find(""), feet)
		Game.say("Skis retirés. Agis encore pour les poser.")
	elif Game.items.has(Game.SKIS):
		Net.request("rack")
	else:
		Game.say("Tu n'as plus de skis.")


func on_request(sender: int, what: String, args: Array) -> void:
	if loot.request(sender, what, args):
		return
	var index := loot.held(sender, Game.SKIS)
	if what == "rack" and index >= 0:
		loot.spend(index)
		Net.event("racked", [_racked.size() + 1])


func on_event(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	if what == "racked":
		_show_rack(args[0])


## Autant de paires contre le râtelier que de joueurs passés par là.
func _show_rack(count: int) -> void:
	while _racked.size() < count:
		var pair := Loot.prop(Game.SKIS)
		var i := _racked.size()
		# Debout, les spatules en haut, devant celles de la station.
		pair.transform = Transform3D(Basis(Vector3.UP, -PI / 2) * Basis.from_euler(Vector3(-0.12, 0, 0)) * Basis(Vector3.BACK, -PI / 2), Vector3(3.72 - 0.05 * (i / 6), 0.72, 2.1 + 0.36 * (i % 6)))
		add_child(pair)
		_racked.append(pair)


func snapshot() -> Dictionary:
	return super().merged({"racked": _racked.size()})


func restore(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	_show_rack(args[0].get("racked", 0))


func _physics_process(dt: float) -> void:
	_count_down(dt)
	if _skis_off:
		return
	if Game.items.has(Game.SKIS):
		_had_skis = true
	elif _had_skis:
		_skis_off = true
		_done()


func _done() -> void:
	removed += 1
	Game.objective("Enlever l'équipement (%d/3)" % removed)
	if removed == 3:
		Game.objective("Sortir")
		Game.say("…C'est bien calme, d'un coup.")


func _gear(text: String, at: Vector3, ready := func() -> bool: return true) -> void:
	var marker := LowPoly.new()
	marker.ball(0.08, Vector3.ZERO, Color("ffd76a"))
	var it := Interactable.create(self, at, text, Callable(), 3.0, Vector3.ONE * 0.75)
	marker.node(it, Vector3.ZERO, "glow")
	it.action = func() -> void:
		if ready.call():
			it.enabled = false
			it.visible = false
			_done()


func begin() -> void:
	Fx.drift(player, Color("e2d8c8"), 2.1, 80, 0.55).position.y = 0.24 # La poussière du plancher.
	player.wear_quietly()
	player.set_mode(Player.Mode.WALK)
	Game.objective("Enlever l'équipement (0/3)")
	if not Game.items.has(Game.SKIS): # Arrivé à pied : il n'a rien à poser.
		_skis_off = true
		_done()
	Game.say("Retire tes skis et pose-les au râtelier.  Prends un bocal : ça pourrait servir.")


func _leave() -> void:
	if removed < 3 and not Net.is_creative(Net.me()):
		Game.say("Je ne vais pas sortir avec tout mon équipement.")
	else:
		Net.ready_for("night")
