class_name Icons
extends RefCounted
## Le dessin de chaque objet dans une case d'inventaire.


static func paint(on: Control, item: String, box: Rect2) -> void:
	var c := box.get_center() + Vector2(0, 3)
	match item:
		"":
			return
		"Pied-de-biche":
			on.draw_polyline([c + Vector2(-16, 14), c + Vector2(10, -12), c + Vector2(17, -10), c + Vector2(17, -3)], Color("e0533c"), 5.0, true)
		"Fusible":
			on.draw_rect(Rect2(c + Vector2(-13, -6), Vector2(26, 12)), Color("dfe8ea"))
			on.draw_rect(Rect2(c + Vector2(-19, -8), Vector2(8, 16)), Color("e0ad45"))
			on.draw_rect(Rect2(c + Vector2(11, -8), Vector2(8, 16)), Color("e0ad45"))
		"Clé du garage", "Clé du grenier", "Clé du coffre", "Clé principale", "Clé de voiture", "Clé de la grille", "Clé du toit", "Clé des cellules", "Clé du directeur":
			var metal := Loot.key_color(item)
			on.draw_arc(c + Vector2(-10, 0), 7, 0, TAU, 20, metal, 4.0, true)
			on.draw_line(c + Vector2(-3, 0), c + Vector2(18, 0), metal, 4.0)
			on.draw_line(c + Vector2(13, 0), c + Vector2(13, 8), metal, 4.0)
		Game.CAPE:
			on.draw_colored_polygon([c + Vector2(-6, -17), c + Vector2(6, -17), c + Vector2(17, 15), c + Vector2(6, 11), c + Vector2(0, 16), c + Vector2(-6, 11), c + Vector2(-17, 15)], Color("7f6fe0"))
			on.draw_colored_polygon([c + Vector2(-3, -12), c + Vector2(3, -12), c + Vector2(6, 9), c + Vector2(-6, 9)], Color("b9aeff"))
			on.draw_circle(c + Vector2(0, -15), 3.5, Color("e3e0ff"))
		Game.PORTALS:
			on.draw_arc(c + Vector2(-9, -5), 8, 0, TAU, 20, Portals.COLORS[0], 3.0, true)
			on.draw_arc(c + Vector2(10, -5), 8, 0, TAU, 20, Portals.COLORS[1], 3.0, true)
			on.draw_line(c + Vector2(-12, 13), c + Vector2(12, 9), Color("eef2f6"), 7.0, true)
			on.draw_line(c + Vector2(6, 11), c + Vector2(9, 18), Color("9aa6b5"), 4.0, true)
		"Casque":
			var steel := Color("8fa3bd")
			on.draw_circle(c + Vector2(0, -2), 15, steel)
			on.draw_rect(Rect2(c + Vector2(-15, -2), Vector2(30, 13)), steel)
			on.draw_rect(Rect2(c + Vector2(-9, 1), Vector2(18, 10)), Color("22304f"))
			on.draw_line(c + Vector2(0, -18), c + Vector2(0, 0), Color("e0ad45"), 4.0)
		"Plastron":
			on.draw_colored_polygon([c + Vector2(-18, -13), c + Vector2(-7, -15), c + Vector2(0, -9), c + Vector2(7, -15), c + Vector2(18, -13), c + Vector2(17, -2), c + Vector2(12, -2), c + Vector2(11, 14), c + Vector2(-11, 14), c + Vector2(-12, -2), c + Vector2(-17, -2)], Color("8fa3bd"))
			on.draw_line(c + Vector2(0, -8), c + Vector2(0, 13), Color("e0ad45"), 3.0)
		"Pantalon":
			on.draw_colored_polygon([c + Vector2(-12, -15), c + Vector2(12, -15), c + Vector2(14, 14), c + Vector2(4, 14), c + Vector2(0, -3), c + Vector2(-4, 14), c + Vector2(-14, 14)], Color("8fa3bd"))
			on.draw_line(c + Vector2(-12, -14), c + Vector2(12, -14), Color("e0ad45"), 4.0)
		"Bottes":
			for x: float in [-10.0, 10.0]:
				on.draw_rect(Rect2(c + Vector2(x - 5, -11), Vector2(10, 18)), Color("8fa3bd"))
				on.draw_rect(Rect2(c + Vector2(x - 8, 5), Vector2(14, 8)), Color("76899f"))
				on.draw_line(c + Vector2(x - 5, -11), c + Vector2(x + 5, -11), Color("e0ad45"), 3.0)
		Game.SKIS:
			for x: float in [-1.0, 1.0]:
				on.draw_line(c + Vector2(-14 * x, 16), c + Vector2(9 * x, -12), Color("1fc7b6"), 5.0, true)
				on.draw_line(c + Vector2(9 * x, -12), c + Vector2(15 * x, -17), Color("ff7a1a"), 5.0, true)
				on.draw_line(c + Vector2(-7 * x, 7), c + Vector2(-1 * x, 0), Color("20242c"), 7.0, true)
		Game.GRAVITY:
			on.draw_line(c + Vector2(-17, 12), c + Vector2(5, 1), Color("39424e"), 9.0, true)
			on.draw_line(c + Vector2(-9, 9), c + Vector2(-6, 18), Color("20242c"), 5.0, true)
			for y: float in [-1.0, 1.0]:
				on.draw_line(c + Vector2(4, 1), c + Vector2(10 + 3 * y, -4 + 7 * y), Color("cfd8e4"), 3.0, true)
			on.draw_circle(c + Vector2(11, -3), 9.0, Color(GravityGun.COLORS[0], 0.35))
			on.draw_circle(c + Vector2(11, -3), 5.0, GravityGun.COLORS[0])
			on.draw_circle(c + Vector2(11, -3), 2.4, GravityGun.PALE[0])
		Game.SNIPER:
			on.draw_line(c + Vector2(-22, 7), c + Vector2(22, -9), Color("c3ccd8"), 3.0, true)
			on.draw_line(c + Vector2(-22, 9), c + Vector2(-2, 2), Color("56606e"), 8.0, true)
			on.draw_line(c + Vector2(-6, 6), c + Vector2(-3, 14), Color("39424e"), 4.0, true)
			on.draw_line(c + Vector2(-8, -5), c + Vector2(6, -10), Color("20242c"), 6.0, true)
			on.draw_line(c + Vector2(-20, 5), c + Vector2(4, -4), Color("ffb02e"), 1.5, true)
		Game.LOTUS:
			on.draw_line(c + Vector2(-22, 7), c + Vector2(20, -9), Color("ffab1f"), 5.0, true)
			on.draw_line(c + Vector2(12, -6), c + Vector2(22, -10), Color("c3182a"), 6.0, true)
			on.draw_line(c + Vector2(-22, 11), c + Vector2(-9, 5), Color("d6bd86"), 6.0, true)
			on.draw_polyline([c + Vector2(-21, 12), c + Vector2(-16, 19), c + Vector2(-9, 15), c + Vector2(-8, 6)], Color("d6bd86"), 2.5, true)
			on.draw_line(c + Vector2(-3, 4), c + Vector2(-1, 13), Color("8e1420"), 4.0, true)
			on.draw_polyline([c + Vector2(-17, -2), c + Vector2(-8, -9), c + Vector2(4, -10), c + Vector2(0, -4)], Color("c3182a"), 5.0, true)
			on.draw_line(c + Vector2(9, -3), c + Vector2(14, 9), Color("d6bd86"), 2.5, true)
		Game.BALL:
			on.draw_circle(c, 16.0, Color("131c3c"))
			var dome := PackedVector2Array()
			for k in 17:
				dome.append(c + Vector2(-cos(PI * k / 16.0), -sin(PI * k / 16.0)) * 16.0)
			on.draw_colored_polygon(dome, Color("16b3ab"))
			on.draw_circle(c + Vector2(-6, -8), 3.4, Color("b9fff6"))
			on.draw_line(c + Vector2(-16, 0), c + Vector2(16, 0), Color("0b0e18"), 3.0, true)
			for k in 3: # Le flocon d'or.
				var ray := Vector2.from_angle(PI * k / 3.0) * 4.5
				on.draw_line(c + Vector2(3, -9) - ray, c + Vector2(3, -9) + ray, Color("f2b13c"), 1.4, true)
			on.draw_circle(c, 5.6, Color("f2b13c"))
			on.draw_circle(c, 3.6, Color("5fe0ff"))
		Game.JAR, Game.LIT_JAR:
			on.draw_rect(Rect2(c + Vector2(-11, -9), Vector2(22, 24)), Color("a9d6e8", 0.42))
			on.draw_rect(Rect2(c + Vector2(-11, -9), Vector2(22, 24)), Color("e4f5fc"), false, 1.6)
			on.draw_rect(Rect2(c + Vector2(-9, -16), Vector2(18, 7)), Color("c98d4a"))
			if item == Game.LIT_JAR:
				on.draw_circle(c + Vector2(0, 3), 11.0, Color(Fireflies.GLOW, 0.3))
				for spot: Vector2 in [Vector2(-5, 7), Vector2(4, 1), Vector2(-2, -3), Vector2(6, 10)]:
					on.draw_circle(c + spot, 2.4, Fireflies.GLOW)
		_ when Things.has(item):
			Things.icon(on, item, c)
		JetBody.KIT:
			on.draw_line(c + Vector2(-9, 2), c + Vector2(12, 2), Color("14171d"), 15.0, true)
			for x: float in [-9.0, -2.0, 5.0, 12.0]:
				on.draw_circle(c + Vector2(x, 2), 3.6, Color("2f7df0"))
			on.draw_polyline([c + Vector2(-22, 9), c + Vector2(-18, 14), c + Vector2(2, 14)], Color("2f7df0"), 4.0, true)
			on.draw_line(c + Vector2(-10, 13), c + Vector2(-3, -10), Color("9aa2ad"), 3.0, true)
		_ when Game.VEHICLES.has(item):
			_vehicle(on, item, c)
		_:
			Fonts.write(on, on.get_theme_default_font(), box.position + Vector2(0, 38), item.left(3), HORIZONTAL_ALIGNMENT_CENTER, Hotbar.CELL, 18)


static func _vehicle(on: Control, item: String, c: Vector2) -> void:
	var rims := func(spots: Array, radius: float) -> void:
		for x: float in spots:
			on.draw_circle(c + Vector2(x, 10), radius, Color("1a1d24"))
			on.draw_arc(c + Vector2(x, 10), radius, 0, TAU, 18, Color("b8c0ca"), 2.0, true)
	match item:
		"Moto", "Vélo":
			var tint := Color("d8342c") if item == "Moto" else Color("2f9e8f")
			var thick := 6.0 if item == "Moto" else 3.0
			on.draw_polyline([c + Vector2(-14, 10), c + Vector2(-8, -3), c + Vector2(8, -3), c + Vector2(1, 9), c + Vector2(-8, -3)], tint, thick, true)
			on.draw_polyline([c + Vector2(14, 10), c + Vector2(8, -8), c + Vector2(13, -12)], Color("9aa2ad"), 3.0, true)
			on.draw_line(c + Vector2(-13, -6), c + Vector2(-3, -6), Color("e7d8bd"), 4.0, true)
			rims.call([-14.0, 14.0], 7.5)
		"Jetski", "Motoneige":
			var up := 0.0 if item == "Jetski" else -5.0
			on.draw_colored_polygon([c + Vector2(-23, 3 + up), c + Vector2(-10, -4 + up), c + Vector2(20, -2 + up), c + Vector2(20, 5 + up), c + Vector2(14, 10 + up), c + Vector2(-12, 10 + up)], Color("2f7df0"))
			on.draw_line(c + Vector2(-20, 6 + up), c + Vector2(19, 6 + up), Color("20242c"), 4.0, true)
			on.draw_line(c + Vector2(0, -6 + up), c + Vector2(17, -7 + up), Color("20242c"), 5.0, true)
			on.draw_polyline([c + Vector2(-7, -4 + up), c + Vector2(-4, -12 + up), c + Vector2(1, -12 + up)], Color("9aa2ad"), 3.0, true)
			if item == "Motoneige":
				on.draw_line(c + Vector2(2, 11), c + Vector2(17, 11), Color("14171d"), 9.0, true)
				on.draw_line(c + Vector2(-22, 14), c + Vector2(-5, 14), Color("2f7df0"), 3.5, true)
				on.draw_line(c + Vector2(-13, 13), c + Vector2(-9, 5), Color("9aa2ad"), 2.5, true)
		"Tank":
			on.draw_line(c + Vector2(-2, -8), c + Vector2(22, -10), Color("39424e"), 4.0, true)
			on.draw_rect(Rect2(c + Vector2(-10, -13), Vector2(17, 10)), Color("6f7f4a"))
			on.draw_rect(Rect2(c + Vector2(-19, -4), Vector2(37, 8)), Color("7d8f55"))
			on.draw_line(c + Vector2(-14, 9), c + Vector2(14, 9), Color("1a1d24"), 14.0)
			for x: float in [-14.0, 14.0]:
				on.draw_circle(c + Vector2(x, 9), 7, Color("1a1d24"))
			for x: float in [-13.0, -4.5, 4.5, 13.0]:
				on.draw_circle(c + Vector2(x, 9), 3, Color("b8c0ca"))
		"Renne":
			var coat := Color("b5703a")
			on.draw_polyline([c + Vector2(14, -2), c + Vector2(-5, -2), c + Vector2(-11, -9)], coat, 11.0, true)
			on.draw_line(c + Vector2(-11, -9), c + Vector2(-18, -6), coat, 7.0, true)
			for x: float in [-6.0, -2.0, 9.0, 13.0]:
				on.draw_line(c + Vector2(x, 2), c + Vector2(x + 1, 16), coat.darkened(0.25), 3.0, true)
			for side: float in [0.0, 6.0]:
				on.draw_polyline([c + Vector2(-10 + side, -12), c + Vector2(-6 + side, -18), c + Vector2(-10 + side, -22)], Color("5a3216"), 2.5, true)
			on.draw_line(c + Vector2(0, -8), c + Vector2(2, 4), Color("c3182a"), 3.0, true)
		"Traîneau":
			on.draw_colored_polygon([c + Vector2(-20, 5), c + Vector2(-22, -5), c + Vector2(-14, -2), c + Vector2(6, -3), c + Vector2(20, -10), c + Vector2(20, 5)], Color("a81f2c"))
			on.draw_circle(c + Vector2(13, -10), 7.0, Color("d8342c"))
			on.draw_line(c + Vector2(-20, 4), c + Vector2(20, 4), Color("e0ad45"), 2.5, true)
			on.draw_polyline([c + Vector2(-24, 7), c + Vector2(-20, 14), c + Vector2(21, 14)], Color("e0ad45"), 3.0, true)
			for x: float in [-10.0, 10.0]:
				on.draw_line(c + Vector2(x, 5), c + Vector2(x, 14), Color("e0ad45"), 2.5, true)
		"Ancienne Porsche", "Vieille Porsche", "Voiture de police", "Ferrari 458 Italia", "Ferrari F40", "Lamborghini Huracan", "Porsche 911":
			var paint: Color = CarBody.PAINTS[item]
			var low := 0.0 if item in ["Ancienne Porsche", "Vieille Porsche", "Voiture de police", "Porsche 911"] else 3.0
			# Le nez à gauche ; les Porsche ont le toit rond, les autres sont plates.
			on.draw_colored_polygon([c + Vector2(-21, 9), c + Vector2(-21, 3), c + Vector2(-17, -1), c + Vector2(-8, -3 + low * 0.3), c + Vector2(-1, -11 + low), c + Vector2(7, -11 + low), c + Vector2(15, -5 + low * 0.7), c + Vector2(20, -2), c + Vector2(21, 9)], paint)
			on.draw_colored_polygon([c + Vector2(-5, -3 + low * 0.3), c + Vector2(0, -9 + low), c + Vector2(6, -9 + low), c + Vector2(11, -4 + low * 0.5)], Color("a9d9e8"))
			on.draw_line(c + Vector2(-20, 4), c + Vector2(20, 4), paint.lightened(0.25), 1.5)
			if item == "Voiture de police": # Son gyrophare.
				on.draw_line(c + Vector2(-1, -13), c + Vector2(3, -13), Color("3f7dff"), 4.0)
				on.draw_line(c + Vector2(3, -13), c + Vector2(7, -13), Color("ff4538"), 4.0)
				on.draw_line(c + Vector2(-8, 6), c + Vector2(10, 6), Color("f4f7fb"), 6.0)
			if item == "Ferrari F40": # Son aileron.
				on.draw_line(c + Vector2(13, -9), c + Vector2(21, -9), paint, 3.0)
				on.draw_line(c + Vector2(19, -9), c + Vector2(19, -1), paint, 2.5)
			rims.call([-12.0, 12.0], 5.5)
		"Car":
			on.draw_rect(Rect2(c + Vector2(-21, -13), Vector2(42, 22)), Color("e8b52e"))
			for i in 4:
				on.draw_rect(Rect2(c + Vector2(-18 + i * 9.5, -9), Vector2(7, 8)), Color("a9d9e8"))
			rims.call([-12.0, 12.0], 5.0)
		"Cheval":
			var coat := Color("a5683e")
			on.draw_colored_polygon([c + Vector2(-14, -4), c + Vector2(6, -4), c + Vector2(11, -17), c + Vector2(20, -10), c + Vector2(18, -6), c + Vector2(13, -8), c + Vector2(10, 5), c + Vector2(-13, 5)], coat)
			for x: float in [-12.0, -7.0, 4.0, 9.0]:
				on.draw_line(c + Vector2(x, 4), c + Vector2(x, 17), coat.darkened(0.2), 3.0)
			on.draw_line(c + Vector2(-14, -3), c + Vector2(-19, 8), Color("3a2418"), 3.0, true)
		"Bateau":
			on.draw_colored_polygon([c + Vector2(-20, 2), c + Vector2(21, 2), c + Vector2(13, 14), c + Vector2(-15, 14)], Color("f4f7fb"))
			on.draw_line(c + Vector2(-20, 2), c + Vector2(21, 2), Color("9a5f38"), 3.0)
			on.draw_rect(Rect2(c + Vector2(-8, -9), Vector2(14, 10)), Color("a9d9e8"))
		"Dauphin":
			var skin := Color("6d9ac0")
			on.draw_colored_polygon([c + Vector2(-19, 10), c + Vector2(-9, -5), c + Vector2(5, -11), c + Vector2(15, -5), c + Vector2(22, 1), c + Vector2(12, 3), c + Vector2(0, 2), c + Vector2(-10, 9)], skin)
			on.draw_colored_polygon([c + Vector2(-4, -8), c + Vector2(-9, -17), c + Vector2(3, -10)], skin.darkened(0.15))
			on.draw_colored_polygon([c + Vector2(-19, 10), c + Vector2(-22, 3), c + Vector2(-12, 8), c + Vector2(-13, 17)], skin.darkened(0.15))
			on.draw_circle(c + Vector2(13, -3), 1.6, Color("10141a"))
		"Sous-marin":
			on.draw_circle(c + Vector2(-11, 3), 9, Color("f2c230"))
			on.draw_circle(c + Vector2(11, 3), 9, Color("f2c230"))
			on.draw_rect(Rect2(c + Vector2(-11, -6), Vector2(22, 18)), Color("f2c230"))
			on.draw_rect(Rect2(c + Vector2(-5, -13), Vector2(11, 8)), Color("d9a51f"))
			for x: float in [-9.0, 0.0, 9.0]:
				on.draw_circle(c + Vector2(x, 3), 3, Color("bfeaf5"))
		"Avion":
			on.draw_line(c + Vector2(-19, 0), c + Vector2(17, 0), Color("2f6fd0"), 8.0, true)
			on.draw_colored_polygon([c + Vector2(6, 0), c + Vector2(-3, 18), c + Vector2(-9, 18), c + Vector2(-5, 0), c + Vector2(-9, -18), c + Vector2(-3, -18)], Color("f2ead6"))
			on.draw_line(c + Vector2(-17, -8), c + Vector2(-17, 8), Color("d8342c"), 4.0)
			on.draw_line(c + Vector2(20, -7), c + Vector2(20, 7), Color("6b4a2e"), 2.5)
		"Hélicoptère":
			on.draw_circle(c + Vector2(6, 3), 10, Color("3d8f5a"))
			on.draw_line(c + Vector2(0, 0), c + Vector2(-20, -3), Color("3d8f5a"), 4.0, true)
			on.draw_circle(c + Vector2(10, 1), 5, Color("a9d9e8"))
			on.draw_line(c + Vector2(-14, -13), c + Vector2(22, -13), Color("dfe5ea"), 3.0)
			on.draw_line(c + Vector2(6, -13), c + Vector2(6, -6), Color("9aa2ad"), 3.0)
			on.draw_line(c + Vector2(-5, 17), c + Vector2(17, 17), Color("9aa2ad"), 2.5)
