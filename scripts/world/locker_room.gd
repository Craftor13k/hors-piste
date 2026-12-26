extends Level
## Le vestiaire : on retire son équipement, puis on sort dans la nuit.

var removed := 0
var _exit: Interactable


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
	room.node(self)
	glow.node(self, Vector3.ZERO, "glow")
	LowPoly.solid_box(self, Vector3(9, 0.2, 9), Vector3(0, -0.1, 0))
	LowPoly.solid_box(self, Vector3(9, 0.2, 9), Vector3(0, 3.1, 0))
	LowPoly.solid_box(self, Vector3(2.6, 0.6, 0.6), Vector3(0, 0.3, 0))
	LowPoly.solid_box(self, Vector3(0.7, 2.4, 7.5), Vector3(-4.05, 1.2, 0))
	_gear("Ranger les skis", Vector3(-3.4, 1.2, -1.5))
	_gear("Enlever les chaussures de ski", Vector3(0.6, 0.85, 0))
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


func _gear(text: String, at: Vector3) -> void:
	var marker := LowPoly.new()
	marker.ball(0.08, Vector3.ZERO, Color("ffd76a"))
	var it := Interactable.create(self, at, text, Callable(), 3.0, Vector3.ONE * 0.75)
	marker.node(it, Vector3.ZERO, "glow")
	it.action = func() -> void:
		it.enabled = false
		it.visible = false
		removed += 1
		Game.objective("Enlever l'équipement (%d/3)" % removed)
		if removed == 3:
			Game.objective("Sortir")
			Game.say("…C'est bien calme, d'un coup.")


func begin() -> void:
	Fx.drift(player, Color("c4b9aa"), 1.9, 24, 0.24).position.y = 0.24 # La poussière du plancher.
	player.set_mode(Player.Mode.WALK)
	Game.objective("Enlever l'équipement (0/3)")


func _leave() -> void:
	if removed < 3 and not Net.is_creative(Net.me()):
		Game.say("Je ne vais pas sortir avec tout mon équipement.")
	else:
		Net.ready_for("night")
