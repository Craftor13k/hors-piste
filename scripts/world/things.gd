class_name Things
extends RefCounted
## Les petits objets du chalet et de la prison : leur forme, et leur image dans
## l'inventaire, qui est cette même forme vue de trois quarts.

const ALL: Array[String] = ["Marteau", "Pince coupante", "Tournevis", "Pile", "Bidon d'essence", "Bougie", "Batterie", "Clé à molette", "Clé de voiture", "Manivelle", "Engrenage", "Carotte", "Boule de Noël", Game.GLIDER, Game.TORN,
	"Cuillère", "Oreiller", "Linge", "Perruque", Game.COP, "Corde", Game.GIFT]

static var _icons: Dictionary[String, Array] = {}


static func has(item: String) -> bool:
	return item in ALL


static func build(item: String, lp: LowPoly) -> void:
	var steel := Color("aab3bd")
	var wood := Color("a5794a")
	match item:
		"Marteau":
			lp.box(Vector3(0.62, 0.055, 0.06), Vector3(0.05, 0, 0), wood)
			lp.box(Vector3(0.12, 0.11, 0.3), Vector3(-0.27, 0, 0), steel)
			lp.box(Vector3(0.1, 0.05, 0.14), Vector3(-0.27, 0.02, 0.2), steel.darkened(0.2), Vector3(0.3, 0, 0))
		"Pince coupante":
			for side: float in [-1.0, 1.0]:
				lp.box(Vector3(0.36, 0.045, 0.055), Vector3(0.2, 0, side * 0.075), Color("d8453a"), Vector3(0, side * 0.2, 0))
				lp.box(Vector3(0.2, 0.05, 0.07), Vector3(-0.12, 0, side * 0.035), steel, Vector3(0, side * 0.12, 0))
			lp.cyl(0.05, 0.05, 0.07, Vector3(-0.0, 0, 0), Color("4d555e"), 7)
		"Tournevis":
			lp.cyl(0.05, 0.06, 0.24, Vector3(0.18, 0, 0), Color("f0b62e"), 7, Vector3(0, 0, PI / 2))
			lp.cyl(0.02, 0.02, 0.34, Vector3(-0.1, 0, 0), steel, 6, Vector3(0, 0, PI / 2))
			lp.box(Vector3(0.05, 0.014, 0.05), Vector3(-0.28, 0, 0), steel)
		"Pile":
			lp.cyl(0.085, 0.085, 0.28, Vector3(0.02, 0, 0), Color("22262f"), 9, Vector3(0, 0, PI / 2))
			lp.cyl(0.088, 0.088, 0.1, Vector3(-0.1, 0, 0), Color("d99a3a"), 9, Vector3(0, 0, PI / 2))
			lp.cyl(0.03, 0.03, 0.04, Vector3(-0.17, 0, 0), steel, 7, Vector3(0, 0, PI / 2))
		"Bidon d'essence":
			lp.graft("bidon_essence", Transform3D(Basis.from_scale(Vector3.ONE * 0.9), Vector3(0, -0.08, 0)))
		"Bougie":
			lp.graft("bougie", Transform3D(Basis(Vector3.BACK, PI / 2).scaled(Vector3.ONE * 3.6), Vector3(0.18, 0, 0))) # Agrandie : on ne la verrait pas.
		"Batterie":
			lp.graft("batterie", Transform3D(Basis.from_scale(Vector3.ONE * 1.2), Vector3(0, -0.05, 0)))
		"Clé à molette":
			lp.graft("cle_molette", Transform3D(Basis(Vector3.UP, PI / 2).scaled(Vector3.ONE * 1.5), Vector3.ZERO))
		"Clé de voiture":
			lp.graft("cle_voiture", Transform3D(Basis(Vector3.UP, PI / 2).scaled(Vector3.ONE * 4.2), Vector3.ZERO))
		"Manivelle":
			lp.rod(Vector3(-0.22, 0, 0), Vector3(-0.02, 0, 0), 0.05, Color("7d868f"))
			lp.rod(Vector3(-0.02, 0, 0), Vector3(-0.02, 0.26, 0), 0.05, Color("7d868f"))
			lp.rod(Vector3(-0.02, 0.26, 0), Vector3(0.22, 0.26, 0), 0.065, wood)
		"Engrenage":
			lp.xf = Transform3D(Basis(Vector3.RIGHT, -PI / 2 + 0.25), Vector3.ZERO)
			load("res://scripts/world/chalet.gd").gear(lp, 0.22)
			lp.xf = Transform3D.IDENTITY
		"Carotte":
			lp.cyl(0.085, 0.015, 0.42, Vector3(0, 0, 0), Color("f08a2c"), 8, Vector3(0, 0, -PI / 2))
			for i in 3:
				lp.box(Vector3(0.2, 0.025, 0.03), Vector3(-0.28, 0.02, (i - 1) * 0.05), Color("4f9a4a"), Vector3(0, (i - 1) * 0.35, -0.2))
		"Boule de Noël":
			lp.ball(0.17, Vector3(0, 0.05, 0), Color("d8343c"))
			lp.cyl(0.05, 0.05, 0.05, Vector3(0, 0.22, 0), Color("e3bf4d"), 7)
			lp.cyl(0.173, 0.173, 0.035, Vector3(0, 0.05, 0), Color("ffe9a0"), 12)
		Game.GLIDER, Game.TORN: # L'aile pliée, sanglée à son harnais.
			var cloth := Color("ff7a1a") if item == Game.GLIDER else Color("a8562a")
			for i in 4:
				lp.box(Vector3(0.62 - 0.08 * i, 0.05, 0.13), Vector3(0, 0.03 * i, (i - 1.5) * 0.1), cloth if i % 2 == 0 else Color("1fc7b6"), Vector3(0.1 * (i - 1), 0, 0))
			for x: float in [-0.18, 0.18]:
				lp.box(Vector3(0.05, 0.18, 0.44), Vector3(x, 0.03, 0), Color("22262f"))
			lp.rod(Vector3(-0.38, 0.0, 0), Vector3(0.38, 0.0, 0), 0.04, steel)
			if item == Game.TORN:
				lp.box(Vector3(0.16, 0.02, 0.2), Vector3(0.34, 0.1, 0.12), Color("1fc7b6"), Vector3(0.5, 0.6, 0.4))
				lp.box(Vector3(0.14, 0.02, 0.16), Vector3(-0.32, 0.14, -0.1), cloth, Vector3(-0.6, 0.4, -0.5))
		"Cuillère":
			lp.box(Vector3(0.34, 0.025, 0.04), Vector3(0.08, 0, 0), steel)
			lp.ball(0.075, Vector3(-0.15, 0, 0), steel, Vector3(1.3, 0.35, 0.9))
		"Oreiller":
			lp.ball(0.24, Vector3(0, 0.04, 0), Color("eef2f6"), Vector3(1.25, 0.45, 0.85))
			lp.box(Vector3(0.36, 0.05, 0.24), Vector3(0, 0.1, 0), Color("dfe5ec"))
		"Linge":
			for i in 3:
				lp.box(Vector3(0.46, 0.06, 0.34), Vector3(0.01 * i, 0.06 * i, 0), Color("b9c7d8") if i % 2 == 0 else Color("d5dfea"))
		"Perruque": # La serpillière.
			for i in 9:
				var a := TAU * i / 9.0
				lp.rod(Vector3(0, 0.12, 0), Vector3(cos(a) * 0.2, -0.06, sin(a) * 0.2), 0.055, Color("6b4a2e") if i % 2 == 0 else Color("7d5a3a"))
			lp.ball(0.09, Vector3(0, 0.12, 0), Color("5e402c"))
		Game.COP:
			lp.box(Vector3(0.46, 0.1, 0.34), Vector3(0, 0.02, 0.04), Color("27479b"))
			lp.box(Vector3(0.05, 0.03, 0.3), Vector3(0, 0.08, 0.05), Color("f0d060"))
			lp.cyl(0.17, 0.15, 0.09, Vector3(0, 0.14, -0.04), Color("1d3478"), 12)
			lp.cyl(0.2, 0.17, 0.05, Vector3(0, 0.2, -0.04), Color("27479b"), 12)
			lp.box(Vector3(0.26, 0.02, 0.12), Vector3(0, 0.1, 0.14), Color("14171d"))
			lp.ball(0.035, Vector3(0, 0.17, 0.12), Color("f0d060"))
		Game.GIFT:
			Scenery.gift(lp, 0.36, Color("c22f3a"), Color("f3d27a"))
		"Corde":
			for i in 3:
				for k in 10:
					var a := TAU * k / 10.0
					var b := TAU * (k + 1) / 10.0
					lp.rod(Vector3(cos(a) * 0.19, i * 0.05, sin(a) * 0.19), Vector3(cos(b) * 0.19, i * 0.05, sin(b) * 0.19), 0.05, Color("d8c59a") if i % 2 == 0 else Color("c4ae80"))


## Dessinée une fois en plat, puis reposée telle quelle dans chaque case.
static func icon(on: Control, item: String, c: Vector2) -> void:
	if not _icons.has(item):
		var lp := LowPoly.new()
		build(item, lp)
		var turn := Basis.from_euler(Vector3(0.75, 0.0, 0.0)) * Basis(Vector3.UP, 0.7)
		var faces: Array = []
		var low := Vector2.INF
		var high := -Vector2.INF
		for i in range(0, lp.verts.size(), 3):
			var a := turn * lp.verts[i]
			var b := turn * lp.verts[i + 1]
			var d := turn * lp.verts[i + 2]
			var n := (turn * lp.norms[i]).normalized()
			if n.z <= 0.0:
				continue
			var spots := PackedVector2Array([Vector2(a.x, -a.y), Vector2(b.x, -b.y), Vector2(d.x, -d.y)])
			for spot in spots:
				low = low.min(spot)
				high = high.max(spot)
			faces.append([a.z + b.z + d.z, spots, lp.colors[i].darkened(0.4 * (1.0 - clampf(n.dot(Vector3(-0.35, 0.75, 0.55)), 0.0, 1.0)))])
		faces.sort_custom(func(one: Array, two: Array) -> bool: return one[0] < two[0])
		var size := 40.0 / maxf(high.x - low.x, high.y - low.y)
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for face: Array in faces:
			for spot: Vector2 in face[1]:
				points.append((spot - (low + high) / 2.0) * size)
				colors.append(face[2])
		_icons[item] = [points, colors]
	var one := _icons[item]
	on.draw_set_transform(c - Vector2(0, 3))
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), range(one[0].size()), one[0], one[1])
	on.draw_set_transform(Vector2.ZERO)
