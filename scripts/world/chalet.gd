extends House
## Le chalet du Père Noël, sur trois niveaux. Deux sorties, au choix : la porte
## d'entrée et ses cinq verrous, ou le garage et la voiture à réparer. L'hôte décide
## des ramassages, des serrures et des captures.
##
## Vingt objets changent de place à chaque partie (_deal) : neuf sont posés sur des
## tables, onze enfermés dans des cachettes, chacune avec son énigme. Un tirage n'est
## gardé que si tout peut s'obtenir ; les tests le vérifient en jouant.

## Objet requis -> [verrou, texte une fois retiré, sortie]
const LOCKS := {
	"Marteau": ["les planches", "Les clous sautent, les planches tombent.", "front"],
	"Pince coupante": ["le fil de l'alarme", "Clic. L'alarme ne sonnera plus.", "front"],
	"Tournevis": ["la plaque vissée", "La plaque de fer se décroche.", "front"],
	"Pile": ["le verrou électrique", "Le verrou s'allume en vert et se retire.", "front"],
	"Clé principale": ["la serrure", "La serrure tourne.", "front"],
	"Pied-de-biche": ["la barre du garage", "La barre cède dans un craquement !", "garage"],
	"Fusible": ["le boîtier électrique", "Le moteur de la porte ronronne.", "garage"],
	"Clé du garage": ["le cadenas", "Le cadenas tombe.", "garage"],
	"Clé à molette": ["la roue desserrée", "La roue est bien serrée.", "garage"],
	"Batterie": ["la batterie manquante", "La batterie est branchée.", "garage"],
	"Bougie": ["la bougie du moteur", "La bougie est en place.", "garage"],
	"Bidon d'essence": ["le réservoir vide", "Le plein est fait.", "garage"],
	"Clé de voiture": ["le contact", "Le moteur tousse… et démarre !", "garage"],
}
## Ce qui s'ouvre avec un objet, et combien il en faut.
const NEEDS := {"attic": "Clé du grenier", "chest": "Clé du coffre", "vent": "Tournevis", "crate": "Pied-de-biche", "well": "Manivelle", "machine": "Engrenage", "deer": "Carotte", "cupboard": "Pince coupante", "tree": "Boule de Noël"}
const AMOUNT := {"machine": 2}
## Un outil resservira : il ne se perd pas. Le reste part avec ce qu'il ouvre.
const TOOLS: Array[String] = ["Marteau", "Pince coupante", "Tournevis", "Pied-de-biche", "Clé à molette", "Manivelle"]
## Chaque cachette, sa case dans le plan, et ce qu'on lit une fois ouverte.
const HIDEAWAYS := {
	"chest": ["c", "Le coffre s'ouvre."],
	"safe": ["k", "Clac ! Le coffre-fort s'ouvre."],
	"levers": ["l", "Un placard s'ouvre sous les leviers."],
	"vent": ["V", "La grille d'aération tombe."],
	"crate": ["n", "La caisse est ouverte."],
	"well": ["w", "Le seau remonte : il y a quelque chose dedans."],
	"machine": ["m", "La machine à jouets se remet en marche !"],
	"deer": ["r", "Le renne croque la carotte et s'écarte."],
	"cupboard": ["u", "Le fil est coupé, l'armoire s'ouvre."],
	"tree": ["a", "Le sapin s'illumine ! Quelque chose tombe des branches."],
	"clock": ["q", "L'horloge sonne, et son ventre s'ouvre."],
}
const PROMPTS := {"attic": "Ouvrir la porte du grenier", "chest": "Ouvrir le coffre", "vent": "Dévisser la grille", "crate": "Forcer la caisse", "well": "Remonter le seau", "machine": "Réparer la machine à jouets", "deer": "Nourrir le renne", "cupboard": "Couper le fil de l'armoire", "tree": "Décorer le sapin"}
## Les objets du chalet. L'ordre compte : c'est leur numéro dans Loot.
const ITEMS: Array[String] = ["Pied-de-biche", "Fusible", "Clé du garage", "Clé du grenier", "Clé du coffre", "Marteau", "Pince coupante", "Tournevis", "Clé principale", "Pile", "Bidon d'essence", "Bougie", "Batterie", "Clé à molette", "Clé de voiture", "Manivelle", "Engrenage", "Engrenage", "Carotte", "Boule de Noël"]
const ATTIC_KEY := 3 ## Toujours posée au rez-de-chaussée.
const LEVER_COLORS: Array[Color] = [Color("d8453a"), Color("3f8fd2"), Color("f0b62e"), Color("58a65c")]
const SPECIAL := "/_gcklo123vtVnwmruaqLCz"

var remaining: Array[String] = [] ## Ce qui bloque encore le garage et la voiture…
var barred: Array[String] = [] ## … et la porte d'entrée.
var exit_door: Interactable
var front_door: Interactable
var inside: Dictionary[String, int] = {} ## Cachette -> numéro de l'objet.
var code: Array[int] = [] ## Les trois chiffres du coffre-fort.
var order: Array[int] = [] ## Les leviers, dans l'ordre où les baisser.
var dials: Array[int] = [0, 0, 0]
var pulled: Array[int] = []
var hour := 12 ## Ce que montre l'horloge…
var supper := 0 ## … et l'heure qu'il faut lui donner, écrite dans la lettre.
var _attic_wall: StaticBody3D
var _digits: Array[Label3D] = []
var _handles: Array[Node3D] = []
var _hand: Node3D ## L'aiguille de l'horloge.
var _lock_nodes: Dictionary[String, Node3D] = {}
var _shutter: Node3D
var _car: Node3D
var _leaving := false


func _init() -> void:
	super()
	maze = Maze.of(Maze.CHALET, Maze.CHALET_STAIRS)


func tune() -> String:
	return "chasse" if santa.state == Santa.State.CHASE else "horreur"


func spawn() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Maze.world(Maze.find("P")[0]) + Vector3.UP * 0.05)


## Le couloir de l'entrée est étroit : on s'aligne dans sa longueur.
func spawn_offset(slot: int) -> Vector3:
	return Vector3([0.0, 0.8, -0.8, 1.6][slot % 4], 0, 0)


func _ready() -> void:
	for item: String in LOCKS:
		(barred if LOCKS[item][2] == "front" else remaining).append(item)
	_air = sky(Color("05060a"), Color("1c2236"), 1.05, Color("0c0e17"), 0.02)
	_raise()
	for f in Maze.plans.size():
		_decorate(f)
	_front_door()
	_dining_table()
	# Même tirage chez tous les joueurs grâce à la graine de l'hôte.
	var rng := RandomNumberGenerator.new()
	rng.seed = Net.level_seed
	code = [rng.randi_range(1, 9), rng.randi_range(0, 9), rng.randi_range(0, 9)]
	supper = rng.randi_range(2, 11)
	order.assign(_shuffled([0, 1, 2, 3], rng))
	_attic_door(Maze.find("g")[0])
	var homes := {
		"levers": _lever_wall(Maze.find("l")[0]), "chest": _chest(Maze.find("c")[0]), "safe": _safe(Maze.find("k")[0]),
		"vent": _vent(Maze.find("V")[0]), "crate": _crate(Maze.find("n")[0]), "well": _well(Maze.find("w")[0]),
		"machine": _machine(Maze.find("m")[0]), "deer": _deer(Maze.find("r")[0]), "cupboard": _cupboard(Maze.find("u")[0]),
		"tree": _tree(Maze.find("a")[0]), "clock": _clock(Maze.find("q")[0])}
	_order_painting(Maze.find("o")[0])
	_letter(Maze.find("L")[0])
	for i in 3:
		_clue(Maze.find(str(i + 1))[0], i)
	var spots := _deal(rng)
	for cell in Maze.find("i"):
		_table(Maze.world(cell))
	for i in ITEMS.size():
		var home: Variant = inside.find_key(i)
		loot.add(ITEMS[i], homes[home] if home else Maze.world(spots[i]) + Vector3.UP * 0.78, Loot.HIDDEN if home else Loot.LYING)
	loot.taken.connect(func(_index: int, peer: int) -> void:
		if peer == Net.me() and Game.items.size() == 1:
			Game.say("Chaque objet porté fait du bruit quand tu marches…"))
	_exit()
	_let_in(Maze.world(Maze.find("S")[0]))


static func _shuffled(list: Array, rng: RandomNumberGenerator) -> Array:
	var out := list.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = out[i]
		out[i] = out[j]
		out[j] = swap
	return out


## Répartit les objets entre les tables et les cachettes. Renvoie la case de ceux
## qui sont posés. On recommence tant que le tirage est impossible ou trop simple.
func _deal(rng: RandomNumberGenerator) -> Dictionary:
	var tables := Maze.find("i")
	for attempt in 400:
		var pool := _shuffled(range(ITEMS.size()).filter(func(i: int) -> bool: return i != ATTIC_KEY), rng)
		inside.clear()
		for name: String in HIDEAWAYS:
			inside[name] = pool.pop_back()
		var spots := {}
		var free := _shuffled(tables, rng)
		for cell: Vector2i in free:
			if Maze.storey(cell) == 0:
				spots[ATTIC_KEY] = cell
				free.erase(cell)
				break
		for i: int in pool:
			spots[i] = free.pop_back()
		if _rounds(spots) >= 4:
			return spots
	push_error("aucun tirage possible")
	return {}


## Combien d'allers et retours il faut pour tout trouver ; 0 si c'est impossible.
func _rounds(spots: Dictionary) -> int:
	var mine: Array[String] = []
	var got := {}
	var attic := false
	for turn in 20:
		var before := got.size()
		for i: int in spots:
			if not got.has(i) and (attic or Maze.storey(spots[i]) < 2):
				got[i] = true
				mine.append(ITEMS[i])
		var ready: Array[String] = []
		for name: String in HIDEAWAYS:
			var needs: String = NEEDS.get(name, "")
			var up := Maze.storey(Maze.find(HIDEAWAYS[name][0])[0]) == 2 or name == "safe" # Un chiffre est au grenier.
			if not got.has(inside[name]) and (attic or not up) and (needs.is_empty() or mine.count(needs) >= AMOUNT.get(name, 1)):
				ready.append(name)
		for name in ready:
			got[inside[name]] = true
			mine.append(ITEMS[inside[name]])
		attic = mine.has("Clé du grenier")
		if got.size() == ITEMS.size():
			return turn + 1
		if got.size() == before and turn > 1:
			return 0
	return 0


func begin() -> void:
	Fx.drift(player, Color("cdbda6"), 2.3, 130, 0.6).position.y = 0.24 # La poussière du plancher.
	player.set_mode(Player.Mode.WALK)
	player.cold = true
	Game.chances = Game.MAX_CHANCES + Net.crew().size() - 1
	Game.objective("S'échapper : par la porte d'entrée ou en voiture")
	Game.say("La porte s'est verrouillée ! Cinq verrous… ou la voiture du garage.  Accroupi : silencieux.")


# --- Construction -----------------------------------------------------------------

## La porte par où l'on est entré, et ses cinq verrous.
func _front_door() -> void:
	var at := Transform3D(Basis(Vector3.UP, PI), spawn().origin + Vector3(0, 0, Maze.CELL / 2))
	var door := LowPoly.new()
	door.box(Vector3(1.7, 2.5, 0.08), Vector3(0, 1.25, 0.02), Color("23150e"))
	for i in 4:
		door.box(Vector3(0.33, 2.3, 0.08), Vector3(-0.52 + i * 0.35, 1.15, 0.07), Color("4a2f20") if i % 2 == 0 else Color("543625"))
	for y: float in [0.5, 1.8]:
		door.box(Vector3(1.4, 0.12, 0.04), Vector3(0, y, 0.13), Color("3b4048"))
	door.node(self).transform = at
	for item in barred:
		var lp := LowPoly.new()
		match item:
			"Marteau":
				for spec: Array in [[2.05, 0.12], [1.55, -0.16]]:
					lp.box(Vector3(1.9, 0.2, 0.06), Vector3(0, spec[0], 0.19), Color("a5794a"), Vector3(0, 0, spec[1]))
					for x: float in [-0.85, 0.85]:
						lp.box(Vector3(0.06, 0.06, 0.05), Vector3(x, spec[0] + x * tan(spec[1]), 0.23), Color("c9ced6"))
			"Pince coupante":
				lp.rod(Vector3(-0.95, 2.45, 0.2), Vector3(0.5, 2.3, 0.2), 0.03, Color("d8453a"))
				lp.rod(Vector3(0.5, 2.3, 0.2), Vector3(0.95, 1.2, 0.2), 0.03, Color("d8453a"))
				lp.box(Vector3(0.28, 0.2, 0.14), Vector3(-1.0, 2.45, 0.12), Color("e8edf0"))
			"Tournevis":
				lp.box(Vector3(0.7, 0.42, 0.05), Vector3(-0.3, 0.62, 0.17), Color("8d949e"))
				for x: float in [-0.58, -0.02]:
					for y: float in [0.48, 0.76]:
						lp.cyl(0.035, 0.035, 0.03, Vector3(x, y, 0.21), Color("4d555e"), 6, Vector3(PI / 2, 0, 0))
			"Pile":
				lp.box(Vector3(0.34, 0.5, 0.12), Vector3(0.95, 0.95, 0.12), Color("2c333d"))
				lp.box(Vector3(0.12, 0.06, 0.03), Vector3(0.95, 1.1, 0.19), Color("e05a48"))
				lp.box(Vector3(0.4, 0.09, 0.07), Vector3(0.7, 0.95, 0.19), Color("c9ced6"))
			_:
				lp.box(Vector3(0.22, 0.32, 0.08), Vector3(0.5, 1.15, 0.16), Loot.key_color(item))
				lp.box(Vector3(0.05, 0.12, 0.02), Vector3(0.5, 1.13, 0.21), Color("20140c"))
		_lock_nodes[item] = lp.node(self)
		_lock_nodes[item].transform = at
	front_door = Interactable.create(self, at * Vector3(0, 1.25, 0.2), "Ouvrir la porte d'entrée", _try_front, 2.6, Vector3(2.1, 2.5, 0.3))


## Longue table de la grande salle : on tourne autour, on voit par-dessus.
func _dining_table() -> void:
	var cells := Maze.find("t")
	var at := (Maze.world(cells[0]) + Maze.world(cells[-1])) / 2.0
	var long := cells.size() * Maze.CELL - 0.7
	var lp := LowPoly.new()
	lp.box(Vector3(long, 0.09, 1.3), Vector3(0, 0.78, 0), Color("7a5236"))
	lp.box(Vector3(long - 0.3, 0.012, 0.6), Vector3(0, 0.83, 0), Color("8f2a34"))
	for x: float in [-1.0, 1.0]:
		lp.box(Vector3(0.16, 0.76, 1.0), Vector3(x * (long / 2 - 0.4), 0.38, 0), Color("4a3022"))
	for i in 5:
		var x := (i - 2) * long / 5.5
		for side: float in [-1.0, 1.0]:
			lp.cyl(0.14, 0.14, 0.02, Vector3(x, 0.84, side * 0.42), Color("dfe5ea"), 9)
		lp.cyl(0.03, 0.04, 0.16, Vector3(x, 0.91, 0.05 * (i % 2)), Color("e9dfc6"), 6)
	for side: float in [-1.0, 1.0]:
		lp.box(Vector3(long - 0.5, 0.08, 0.34), Vector3(0, 0.45, side * 0.95), Color("6b4730"))
		Seat.add(self, at + Vector3(0, 0.49, side * 0.95), long - 0.5, PI if side < 0.0 else 0.0)
		for x: float in [-1.0, 1.0]:
			lp.box(Vector3(0.1, 0.42, 0.3), Vector3(x * (long / 2 - 0.6), 0.21, side * 0.95), Color("4a3022"))
	lp.node(self, at)
	# Un peu plus haut que le plateau : monter dessus mettrait hors d'atteinte.
	LowPoly.solid_box(self, Vector3(long, 1.2, 1.3), at + Vector3.UP * 0.6)


func _decorate(f: int) -> void:
	for z in Maze.plans[f].size():
		var lp := LowPoly.new()
		var glow := LowPoly.new()
		for column in Maze.plans[f][z].length():
			if column == Maze.plans[f][z].length() / 2:
				lp.at(Vector3.ZERO).node(_storeys[f])
				lp = LowPoly.new()
			var x: int = f * Maze.SHIFT + column
			var cell := Vector2i(x, z)
			var symbol := Maze.symbol(cell)
			if symbol in "#hPX" or symbol in SPECIAL:
				continue
			var at := Maze.world(cell)
			if LowPoly.rand(x, z, 4) < 0.24 and symbol != "b":
				var tint := [Color("7d2430"), Color("2f4a63"), Color("5a5230")][int(LowPoly.rand(z, x) * 3)] as Color
				lp.at(at, 0.0 if _is_wall(cell + Vector2i.UP) else PI / 2)
				lp.box(Vector3(2.1, 0.015, 1.2), Vector3(0, 0.008, 0), tint)
				lp.box(Vector3(1.8, 0.018, 0.9), Vector3(0, 0.01, 0), tint.lightened(0.18))
			for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if not _is_wall(cell + dir) or LowPoly.rand(x + dir.x * 0.37, z + dir.y * 0.61, 9) > 0.62:
					continue
				var kind := int(LowPoly.rand(z + dir.x * 0.7, x + dir.y * 0.3, 5) * 12.0)
				var outer: bool = column + dir.x in [0, Maze.plans[0][0].length() - 1] or cell.y + dir.y in [0, Maze.plans[0].size() - 1]
				if kind == 11 and not outer:
					kind = 0
				# Près d'un objet à ramasser, uniquement du décor accroché en hauteur.
				if symbol == "i" and kind in [3, 6, 7, 8, 10]:
					kind = 4
				var face := at + Vector3(dir.x, 0, dir.y) * (Maze.CELL / 2 - 0.02)
				var yaw := atan2(-dir.x, -dir.y)
				Scenery.wall_decor(lp.at(face, yaw), glow.at(face, yaw), kind, LowPoly.rand(x, z) * 10.0)
			# Toiles d'araignée dans les angles.
			if _is_wall(cell + Vector2i.LEFT) and _is_wall(cell + Vector2i.UP):
				lp.at(at + Vector3(-Maze.CELL / 2, HEIGHT - 0.22, -Maze.CELL / 2))
				for k in 3:
					var r := 0.25 + k * 0.2
					lp.box(Vector3(r * 1.5, 0.012, 0.012), Vector3(r * 0.5, -k * 0.05, r * 0.5), Color("b9bec8"), Vector3(0, PI / 4, 0))
		lp.node(_storeys[f])
		_glows.append(glow.node(_storeys[f], Vector3.ZERO, "glow"))


# --- Énigmes ----------------------------------------------------------------------

func _attic_door(cell: Vector2i) -> void:
	var at := Maze.world(cell)
	maze.block(cell, true)
	_attic_wall = LowPoly.solid_box(self, Vector3(0.2, HEIGHT, Maze.CELL), at + Vector3.UP * HEIGHT / 2)
	var frame := LowPoly.new()
	for side: float in [-1.0, 1.0]:
		frame.box(Vector3(0.26, HEIGHT, 0.4), Vector3(0, HEIGHT / 2, side * 1.1), Color("3f2a1e"))
	frame.box(Vector3(0.26, 0.6, Maze.CELL), Vector3(0, HEIGHT - 0.3, 0), Color("3f2a1e"))
	frame.node(self, at)
	var hinge := Node3D.new()
	hinge.position = at + Vector3(0, 0, -0.9)
	add_child(hinge)
	var door := LowPoly.new()
	for i in 5:
		door.box(Vector3(0.1, 2.4, 0.34), Vector3(0, 1.2, 0.18 + i * 0.36), Color("5b4a63") if i % 2 == 0 else Color("66546f"))
	for y: float in [0.5, 1.9]:
		door.box(Vector3(0.16, 0.14, 1.7), Vector3(0, y, 0.9), Color("3b4048"))
	for x: float in [-0.1, 0.1]:
		door.box(Vector3(0.08, 0.3, 0.22), Vector3(x, 1.15, 1.6), Loot.key_color("Clé du grenier"))
	door.node(hinge)
	_leaves["attic"] = hinge
	gates["attic"] = Interactable.create(self, at + Vector3.UP * 1.25, "Ouvrir la porte du grenier", _try_open.bind("attic"), 2.8, Vector3(0.4, 2.5, 2.0))
	gates["attic"].auto = true


func _chest(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var body := LowPoly.new()
	body.box(Vector3(1.3, 0.55, 0.8), Vector3(0, 0.3, 0.5), Color("7a4a2a"))
	for x: float in [-0.5, 0.0, 0.5]:
		body.box(Vector3(0.1, 0.58, 0.84), Vector3(x, 0.3, 0.5), Color("8d949e"))
	body.node(self).transform = xf
	var hinge := Node3D.new()
	add_child(hinge)
	hinge.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.58, 0.1))
	var lid := LowPoly.new()
	lid.box(Vector3(1.32, 0.22, 0.82), Vector3(0, 0.1, 0.4), Color("8d5832"))
	lid.box(Vector3(0.24, 0.26, 0.08), Vector3(0, 0.0, 0.84), Loot.key_color("Clé du coffre"))
	lid.node(hinge)
	_leaves["chest"] = hinge
	gates["chest"] = Interactable.create(self, xf * Vector3(0, 0.45, 0.55), "Ouvrir le coffre", _try_open.bind("chest"), 2.8, Vector3(1.4, 0.95, 1.0), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.85, 0.7)


func _safe(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var yaw := xf.basis.get_euler().y
	var body := LowPoly.new()
	body.box(Vector3(1.7, 1.7, 0.5), Vector3(0, 0.95, 0.2), Color("3b444f"))
	body.box(Vector3(1.4, 1.4, 0.06), Vector3(0, 0.95, 0.45), Color("14171d"))
	body.node(self).transform = xf
	var hinge := Node3D.new()
	add_child(hinge)
	hinge.transform = xf * Transform3D(Basis.IDENTITY, Vector3(-0.78, 0.95, 0.5))
	var door := LowPoly.new()
	door.box(Vector3(1.5, 1.5, 0.08), Vector3(0.78, 0, 0), Color("5a6673"))
	door.box(Vector3(1.3, 0.5, 0.04), Vector3(0.78, 0.2, 0.05), Color("20262e"))
	door.cyl(0.16, 0.16, 0.08, Vector3(0.78, -0.35, 0.08), Color("c9ced6"), 9, Vector3(PI / 2, 0, 0))
	door.node(hinge)
	_leaves["safe"] = hinge
	for i in 3:
		var at := Vector3((i - 1) * 0.42, 1.15, 0.6)
		var digit := _text("0", Transform3D.IDENTITY, 96, Color("ffe9a0"))
		digit.reparent(hinge)
		digit.position = Vector3(0.78 + (i - 1) * 0.42, 0.2, 0.09)
		digit.rotation = Vector3.ZERO
		_digits.append(digit)
		_text(["I", "II", "III"][i], xf * Transform3D(Basis.IDENTITY, Vector3(at.x, 1.98, 0.3)), 48, Color("c9ced6"))
		gates["dial_%d" % i] = Interactable.create(self, xf * at, "Tourner la molette %s" % ["I", "II", "III"][i], func() -> void: Net.request("dial", [i]), 2.6, Vector3(0.4, 0.55, 0.2), yaw)
	return xf * Vector3(0, 0.8, 0.85)


func _lever_wall(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var board := LowPoly.new()
	board.box(Vector3(2.2, 0.75, 0.1), Vector3(0, 1.45, 0.05), Color("39424e"))
	board.box(Vector3(1.0, 0.8, 0.5), Vector3(0, 0.42, 0.15), Color("4a3022"))
	board.box(Vector3(0.86, 0.66, 0.06), Vector3(0, 0.42, 0.4), Color("14100c"))
	board.node(self).transform = xf
	var hinge := Node3D.new()
	add_child(hinge)
	hinge.transform = xf * Transform3D(Basis.IDENTITY, Vector3(-0.45, 0.42, 0.45))
	var door := LowPoly.new()
	door.box(Vector3(0.9, 0.7, 0.05), Vector3(0.45, 0, 0), Color("6b4730"))
	door.node(hinge)
	_leaves["levers"] = hinge
	for i in 4:
		var x := (i - 1.5) * 0.52
		var pivot := Node3D.new()
		add_child(pivot)
		pivot.transform = xf * Transform3D(Basis.IDENTITY, Vector3(x, 1.42, 0.12))
		var lp := LowPoly.new()
		lp.rod(Vector3.ZERO, Vector3(0, 0.26, 0.12), 0.05, Color("c9ced6"))
		lp.ball(0.085, Vector3(0, 0.28, 0.13), LEVER_COLORS[i])
		lp.node(pivot)
		_handles.append(pivot)
		gates["lever_%d" % i] = Interactable.create(self, xf * Vector3(x, 1.45, 0.2), "Baisser le levier %s" % ["rouge", "bleu", "jaune", "vert"][i], func() -> void: Net.request("lever", [i]), 2.6, Vector3(0.44, 0.7, 0.3), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.7, 0.85)


## Le tableau qui donne l'ordre des leviers, de gauche à droite.
func _order_painting(cell: Vector2i) -> void:
	var xf := _against(cell)
	_frame(xf, Vector2(1.7, 0.9), 1.6)
	var lp := LowPoly.new()
	for i in 4:
		lp.box(Vector3(0.3, 0.42, 0.04), Vector3((i - 1.5) * 0.4, 1.68, 0.12), LEVER_COLORS[order[i]])
		_text(str(i + 1), xf * Transform3D(Basis.IDENTITY, Vector3((i - 1.5) * 0.4, 1.33, 0.13)), 42, Color("4a3022"))
	var picture := lp.node(self, Vector3.ZERO, "glow")
	picture.transform = xf
	_glows.append(picture)


func _clue(cell: Vector2i, i: int) -> void:
	var xf := _against(cell)
	_frame(xf, Vector2(0.8, 0.95), 1.6)
	_text(["I", "II", "III"][i], xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.9, 0.13)), 48, Color("8f2a34"))
	_text(str(code[i]), xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.52, 0.13)), 130, Color("4a3022"))


func _try_open(what: String) -> void:
	var many: int = AMOUNT.get(what, 1)
	if Game.items.count(NEEDS[what]) >= many or Net.is_creative(Net.me()):
		Net.request("open", [what])
		return
	Game.say("Il faut : %s%s." % [NEEDS[what], " ×%d" % many if many > 1 else ""])


## Ouvre une porte ou une cachette, chez tous les joueurs.
func _open(what: String) -> void:
	super(what)
	if not _quiet:
		Game.say("La porte du grenier est ouverte." if what == "attic" else HIDEAWAYS[what][1])
	var leaf := _leaves[what]
	match what:
		"vent":
			leaf.transform = leaf.transform * Transform3D(Basis(Vector3.RIGHT, 1.45), Vector3(0, -0.35, 0.3))
		"crate":
			leaf.transform = leaf.transform * Transform3D(Basis(Vector3.BACK, 0.5), Vector3(0.75, -0.55, 0))
		"well":
			leaf.position.y += 1.15
		"machine", "tree":
			leaf.visible = true
		"deer":
			leaf.position += leaf.basis.x * 0.95
			leaf.rotate_y(0.9)
		_:
			leaf.basis = leaf.basis * Basis.from_euler({"attic": Vector3(0, 1.5, 0), "chest": Vector3(-1.9, 0, 0)}.get(what, Vector3(0, -1.9, 0)))
	for name in gates:
		if name == what or (what == "safe" and name.begins_with("dial")) or (what == "levers" and name.begins_with("lever")):
			gates[name].enabled = false
	if what == "attic":
		_attic_wall.queue_free()
		maze.block(Maze.find("g")[0], false)
	elif Net.is_host() and not _quiet:
		loot.reveal(inside[what])


# --- Les nouvelles cachettes -----------------------------------------------------

func _gate(what: String, at: Vector3, size: Vector3, yaw: float) -> void:
	gates[what] = Interactable.create(self, at, PROMPTS[what], _try_open.bind(what), 2.8, size, yaw)


func _leaf(what: String, at: Transform3D, lp: LowPoly, kind := "lit") -> Node3D:
	var leaf := lp.node(self, Vector3.ZERO, kind)
	leaf.transform = at
	_leaves[what] = leaf
	return leaf


## Une grille d'aération vissée au ras du sol.
func _vent(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var hole := LowPoly.new()
	hole.box(Vector3(1.1, 0.9, 0.1), Vector3(0, 0.6, 0.02), Color("6c7680"))
	hole.box(Vector3(0.9, 0.7, 0.06), Vector3(0, 0.6, 0.06), Color("0c0e12"))
	hole.node(self).transform = xf
	var grate := LowPoly.new()
	for i in 6:
		grate.box(Vector3(0.96, 0.06, 0.04), Vector3(0, -0.32 + i * 0.13, 0), Color("a9b2bc"), Vector3(0.4, 0, 0))
	for x: float in [-0.5, 0.5]:
		grate.box(Vector3(0.06, 0.8, 0.05), Vector3(x, 0, 0), Color("8b949e"))
		for y: float in [-0.36, 0.36]:
			grate.cyl(0.03, 0.03, 0.03, Vector3(x, y, 0.04), Color("4d555e"), 6, Vector3(PI / 2, 0, 0))
	_leaf("vent", xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0.13)), grate)
	_gate("vent", xf * Vector3(0, 0.65, 0.2), Vector3(1.2, 1.1, 0.35), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.45, 0.45)


func _crate(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	for side: float in [-1.0, 1.0]:
		lp.box(Vector3(0.08, 0.8, 0.9), Vector3(side * 0.6, 0.4, 0.55), Color("a5794a"))
		lp.box(Vector3(1.2, 0.8, 0.08), Vector3(0, 0.4, 0.55 + side * 0.45), Color("b58856"))
	lp.box(Vector3(1.2, 0.08, 0.9), Vector3(0, 0.04, 0.55), Color("7a553a"))
	lp.box(Vector3(1.36, 0.1, 0.06), Vector3(0, 0.42, 1.03), Color("7a553a"), Vector3(0, 0, 0.5))
	lp.node(self).transform = xf
	var lid := LowPoly.new()
	for i in 4:
		lid.box(Vector3(1.34, 0.06, 0.22), Vector3(0, 0, (i - 1.5) * 0.25), Color("b58856") if i % 2 == 0 else Color("a5794a"))
	for x: float in [-0.55, 0.55]:
		lid.box(Vector3(0.1, 0.05, 0.96), Vector3(x, 0.05, 0), Color("8a6244"))
	_leaf("crate", xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.83, 0.55)), lid)
	_gate("crate", xf * Vector3(0, 0.5, 0.55), Vector3(1.4, 1.0, 1.1), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.98, 0.7)


## Un puits couvert, sous le chalet : la manivelle a disparu.
func _well(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	for i in 10:
		var a := TAU * i / 10.0
		lp.box(Vector3(0.42, 0.75, 0.24), Vector3(cos(a) * 0.6, 0.38, 0.85 + sin(a) * 0.6), Color("8b8f98").darkened(0.12 * (i % 3)), Vector3(0, -a + PI / 2, 0))
	lp.cyl(0.5, 0.5, 0.04, Vector3(0, 0.12, 0.85), Color("0c0e12"), 12)
	for x: float in [-0.72, 0.72]:
		lp.box(Vector3(0.12, 1.9, 0.12), Vector3(x, 0.95, 0.85), Color("5e402c"))
	lp.cyl(0.1, 0.1, 1.5, Vector3(0, 1.75, 0.85), Color("7a553a"), 8, Vector3(0, 0, PI / 2))
	lp.cyl(0.05, 0.05, 0.12, Vector3(0.85, 1.75, 0.85), Color("c9ced6"), 6, Vector3(0, 0, PI / 2))
	lp.node(self).transform = xf
	var bucket := LowPoly.new()
	bucket.cyl(0.24, 0.18, 0.34, Vector3.ZERO, Color("7a553a"), 9)
	bucket.cyl(0.26, 0.26, 0.05, Vector3(0, 0.12, 0), Color("8d949e"), 9)
	bucket.rod(Vector3(0, 0.15, 0), Vector3(0, 0.75, 0), 0.03, Color("d8c59a"))
	_leaf("well", xf * Transform3D(Basis.IDENTITY, Vector3(0, -0.05, 0.85)), bucket)
	LowPoly.solid_box(self, Vector3(1.3, 0.8, 1.3), xf * Vector3(0, 0.4, 0.85))
	_gate("well", xf * Vector3(0, 1.0, 0.85), Vector3(1.6, 2.0, 1.5), xf.basis.get_euler().y)
	return xf * Vector3(0, 1.4, 1.25)


## La machine à jouets, à laquelle il manque deux engrenages.
func _machine(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	lp.box(Vector3(1.9, 1.5, 0.8), Vector3(0, 0.75, 0.4), Color("7d2430"))
	lp.box(Vector3(2.0, 0.12, 0.9), Vector3(0, 1.52, 0.4), Color("d8a93a"))
	lp.box(Vector3(1.2, 0.7, 0.05), Vector3(-0.2, 0.95, 0.81), Color("20140c"))
	lp.box(Vector3(0.5, 0.4, 0.3), Vector3(0.65, 0.3, 0.9), Color("39424e"))
	lp.cyl(0.16, 0.2, 0.5, Vector3(0.6, 1.8, 0.4), Color("8d949e"), 8)
	for x: float in [-0.55, 0.15]:
		lp.cyl(0.05, 0.05, 0.1, Vector3(x, 0.95, 0.86), Color("c9ced6"), 6, Vector3(PI / 2, 0, 0))
	lp.node(self).transform = xf
	var gears := LowPoly.new()
	for x: float in [-0.55, 0.15]:
		gear(gears.at(Vector3(x, 0.95, 0.9), 0.0), 0.32)
	_leaf("machine", xf, gears).visible = false
	LowPoly.solid_box(self, Vector3(1.9, 1.6, 0.9), xf * Vector3(0, 0.8, 0.45), xf.basis.get_euler().y)
	_gate("machine", xf * Vector3(0, 0.9, 0.7), Vector3(2.0, 1.7, 0.7), xf.basis.get_euler().y)
	return xf * Vector3(0.65, 0.65, 1.15)


## Un engrenage, face à +Z. Aussi l'objet qu'on ramasse.
static func gear(lp: LowPoly, radius: float) -> void:
	lp.cyl(radius * 0.8, radius * 0.8, 0.06, Vector3.ZERO, Color("c98d4a"), 12, Vector3(PI / 2, 0, 0))
	for i in 8:
		var a := TAU * i / 8.0
		lp.box(Vector3(radius * 0.34, radius * 0.3, 0.06), Vector3(cos(a), sin(a), 0) * radius * 0.88, Color("b87a3a"), Vector3(0, 0, a))
	lp.cyl(radius * 0.22, radius * 0.22, 0.08, Vector3.ZERO, Color("5e402c"), 8, Vector3(PI / 2, 0, 0))


## Un renne qui boude devant sa mangeoire.
func _deer(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var straw := LowPoly.new()
	straw.box(Vector3(1.6, 0.08, 1.4), Vector3(0, 0.04, 0.7), Color("d8b45a"))
	straw.box(Vector3(1.3, 0.35, 0.4), Vector3(0, 0.3, 0.2), Color("7a553a"))
	straw.node(self).transform = xf
	var lp := LowPoly.new()
	var glow := LowPoly.new()
	Scenery.reindeer(lp, glow)
	var deer := _leaf("deer", xf * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, 0, 0.95)), lp)
	glow.node(deer, Vector3.ZERO, "glow")
	_gate("deer", xf * Vector3(0, 0.9, 0.9), Vector3(1.9, 1.8, 1.1), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.62, 0.45)


## Une armoire électrique : un fil la tient fermée.
func _cupboard(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	lp.box(Vector3(1.1, 1.3, 0.35), Vector3(0, 1.25, 0.12), Color("56606e"))
	lp.box(Vector3(0.95, 1.15, 0.05), Vector3(0, 1.25, 0.29), Color("14171d"))
	lp.rod(Vector3(0.3, 1.9, 0.1), Vector3(0.3, 2.9, 0.05), 0.05, Color("20242c"))
	lp.node(self).transform = xf
	var door := LowPoly.new()
	door.box(Vector3(1.05, 1.25, 0.05), Vector3(0.52, 0, 0), Color("7a868f"))
	door.box(Vector3(0.3, 0.3, 0.02), Vector3(0.52, 0.25, 0.04), Color("f0b62e"), Vector3(0, 0, PI / 4))
	door.rod(Vector3(0.05, -0.35, 0.06), Vector3(1.0, -0.2, 0.06), 0.035, Color("d8453a"))
	_leaf("cupboard", xf * Transform3D(Basis.IDENTITY, Vector3(-0.52, 1.25, 0.34)), door)
	_gate("cupboard", xf * Vector3(0, 1.25, 0.35), Vector3(1.2, 1.4, 0.4), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.95, 0.65)


## Le sapin de Noël du salon : il lui manque une boule.
func _tree(cell: Vector2i) -> Vector3:
	var at := Maze.world(cell)
	var lp := LowPoly.new()
	lp.cyl(0.32, 0.26, 0.35, Vector3(0, 0.18, 0), Color("8f2a34"), 8)
	lp.cyl(0.09, 0.11, 0.5, Vector3(0, 0.5, 0), Color("5e402c"), 6)
	for i in 4:
		lp.cyl(0.05 + 0.1 * (3 - i), 0.95 - i * 0.2, 0.75, Vector3(0, 0.95 + i * 0.48, 0), Color("2f6b45").lightened(0.05 * i), 9, Vector3(0, i * 0.4, 0))
	for i in 9:
		var a := i * 2.4
		var up := 0.8 + 0.19 * i
		var wide := 0.92 - (up - 0.8) * 0.42
		lp.ball(0.07, Vector3(cos(a) * wide, up, sin(a) * wide), [Color("d8453a"), Color("e3bf4d"), Color("6fb7d8")][i % 3])
	for i in 3:
		Scenery.gift(lp.at(at * 0.0 + Vector3(-0.75 + i * 0.35, 0, 0.75 - 0.1 * i), i), 0.32, [Color("35507a"), Color("7d1420"), Color("8a6a2a")][i], Color("d8c078"))
	lp.node(self, at)
	var lights := LowPoly.new()
	for i in 22:
		var a := i * 1.9
		var up := 0.75 + 0.085 * i
		var wide := 0.99 - (up - 0.75) * 0.44
		lights.ball(0.035, Vector3(cos(a) * wide, up, sin(a) * wide), [Color("ffd08a"), Color("ff8a6a"), Color("9ad8ff")][i % 3])
	lights.ball(0.14, Vector3(0, 2.85, 0), Color("ffe58a"))
	_leaf("tree", Transform3D(Basis.IDENTITY, at), lights, "glow").visible = false
	LowPoly.solid_box(self, Vector3(1.3, 2.4, 1.3), at + Vector3.UP * 1.2)
	_gate("tree", at + Vector3.UP * 1.2, Vector3(1.9, 2.4, 1.9), 0.0)
	return at + Vector3(-1.35, 0.3, 0.9)


## La grande horloge : une lettre dit à quelle heure la mettre.
func _clock(cell: Vector2i) -> Vector3:
	var xf := _against(cell)
	var lp := LowPoly.new()
	lp.box(Vector3(0.95, 2.5, 0.5), Vector3(0, 1.25, 0.2), Color("4a2f20"))
	lp.box(Vector3(1.1, 0.16, 0.6), Vector3(0, 2.55, 0.2), Color("5e402c"))
	lp.box(Vector3(1.1, 0.2, 0.6), Vector3(0, 0.1, 0.2), Color("5e402c"))
	lp.cyl(0.38, 0.38, 0.05, Vector3(0, 2.0, 0.46), Color("e9dfc6"), 16, Vector3(PI / 2, 0, 0))
	for i in 12:
		var a := TAU * i / 12.0
		lp.box(Vector3(0.03, 0.08 if i % 3 else 0.13, 0.02), Vector3(sin(a) * 0.31, 2.0 + cos(a) * 0.31, 0.49), Color("20140c"), Vector3(0, 0, -a))
	lp.box(Vector3(0.6, 1.2, 0.04), Vector3(0, 0.95, 0.45), Color("14100c"))
	lp.node(self).transform = xf
	_text("XII", xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.44, 0.47)), 26, Color("e9dfc6"))
	var hand := LowPoly.new()
	hand.box(Vector3(0.045, 0.26, 0.02), Vector3(0, 0.12, 0), Color("8f2a34"))
	hand.ball(0.04, Vector3.ZERO, Color("20140c"))
	var axle := Node3D.new()
	add_child(axle)
	axle.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.0, 0.5))
	_hand = hand.node(axle)
	var door := LowPoly.new()
	door.box(Vector3(0.62, 1.22, 0.04), Vector3(0.31, 0, 0), Color("6b4730"))
	door.box(Vector3(0.4, 0.9, 0.02), Vector3(0.31, 0, 0.03), Color("a9d9e8"))
	_leaf("clock", xf * Transform3D(Basis.IDENTITY, Vector3(-0.31, 0.95, 0.49)), door)
	gates["clock"] = Interactable.create(self, xf * Vector3(0, 1.5, 0.45), "Avancer l'aiguille d'une heure", func() -> void: Net.request("wind", []), 2.7, Vector3(1.0, 2.2, 0.35), xf.basis.get_euler().y)
	return xf * Vector3(0, 0.6, 0.75)


## Une lettre punaisée au mur.
func _letter(cell: Vector2i) -> void:
	var xf := _against(cell)
	_frame(xf, Vector2(1.5, 0.95), 1.6)
	var lines := ["Cher Père Noël,", "le souper est servi", "à %d heures précises." % supper, "Mets l'horloge à l'heure !"]
	for i in lines.size():
		_text(lines[i], xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.93 - i * 0.22, 0.13)), 30, Color("8f2a34") if i == 2 else Color("4a3022"))


## La porte du garage, et la voiture qui attend derrière.
func _exit() -> void:
	var at := Maze.world(Maze.find("X")[0]) + Vector3(Maze.CELL / 2, 0, 0)
	var outside := LowPoly.new()
	outside.box(Vector3(0.04, 2.6, 2.3), Vector3(-0.03, 1.3, 0), Color("10182c"))
	outside.box(Vector3(0.05, 0.5, 2.3), Vector3(-0.04, 0.25, 0), Color("9fb4d8"))
	for side: float in [-1.2, 1.2]:
		outside.box(Vector3(0.2, 2.8, 0.14), Vector3(-0.12, 1.4, side), Color("e8b52e") if side > 0 else Color("d9a51f"))
	outside.node(self, at)
	var door := LowPoly.new()
	for i in 6:
		door.box(Vector3(0.1, 0.42, 2.3), Vector3(-0.1, 0.22 + i * 0.44, 0), Color("7a868f") if i % 2 == 0 else Color("66717a"))
		door.box(Vector3(0.04, 0.04, 2.3), Vector3(-0.17, 0.42 + i * 0.44, 0), Color("454d55"))
	_shutter = door.node(self, at)
	var bench := LowPoly.new()
	var wall := Maze.world(Vector2i(17, 5)) + Vector3(0, 0, -Maze.CELL / 2 + 0.4)
	bench.box(Vector3(2.2, 0.1, 0.7), wall + Vector3(0, 0.85, 0), Color("6b4730"))
	for x: float in [-1.0, 1.0]:
		bench.box(Vector3(0.12, 0.82, 0.6), wall + Vector3(x, 0.41, 0), Color("4a3022"))
	for i in 5:
		bench.box(Vector3(0.05, 0.3 + 0.05 * (i % 3), 0.04), wall + Vector3((i - 2) * 0.34, 1.65, -0.24), Color("8d949e"))
	bench.box(Vector3(2.0, 0.7, 0.04), wall + Vector3(0, 1.7, -0.29), Color("3f2a1e"))
	Scenery.barrel(bench.at(Maze.world(Vector2i(22, 9 - 4)) + Vector3(0.6, 0, -0.6)))
	bench.node(_storeys[0])
	# La voiture, le nez vers la porte.
	var cells := Maze.find("C")
	var middle := (Maze.world(cells[0]) + Maze.world(cells[-1])) / 2.0
	_car = Node3D.new()
	_car.position = middle
	_car.rotation.y = -PI / 2
	add_child(_car)
	var body := LowPoly.new()
	var lamps := LowPoly.new()
	Vehicle.build("Voiture", body, lamps)
	body.node(_car)
	_glows.append(lamps.node(_car, Vector3.ZERO, "glow"))
	LowPoly.solid_box(self, Vector3(4.0, 1.5, 1.9), middle + Vector3.UP * 0.75)
	var specs := {"Pied-de-biche": Vector3.ZERO, "Fusible": Vector3(-0.24, 1.5, -0.95), "Clé du garage": Vector3(-0.26, 0.5, 0)}
	for item in remaining:
		var lp := LowPoly.new()
		match item:
			"Pied-de-biche":
				lp.box(Vector3(0.08, 0.2, 2.3), Vector3(-0.22, 1.0, 0), Color("a5794a"), Vector3(0.25, 0, 0))
				lp.box(Vector3(0.08, 0.2, 2.3), Vector3(-0.25, 1.6, 0), Color("b58856"), Vector3(-0.2, 0, 0))
			"Fusible":
				lp.box(Vector3(0.12, 0.44, 0.34), Vector3.ZERO, Color("c9c23c"))
				lp.box(Vector3(0.04, 0.2, 0.06), Vector3(-0.07, 0, 0), Color("20242c"))
			"Clé du garage":
				lp.box(Vector3(0.12, 0.22, 0.2), Vector3.ZERO, Color("d8a93a"))
				lp.cyl(0.08, 0.08, 0.04, Vector3(0, 0.15, 0), Color("9aa2ad"), 7, Vector3(0, 0, PI / 2))
			"Clé à molette": # Une roue de travers.
				lp.cyl(0.33, 0.33, 0.16, Vector3(-1.02, 0.34, 1.75), Color("22262f"), 10, Vector3(0, 0, PI / 2 + 0.4))
			"Bidon d'essence":
				lp.cyl(0.1, 0.1, 0.06, Vector3(1.0, 0.95, 1.2), Color("20242c"), 8, Vector3(0, 0, PI / 2))
			"Batterie", "Bougie": # Des fils débranchés sortent du capot.
				var x := 0.3 if item == "Batterie" else -0.3
				lp.rod(Vector3(x, 0.9, -1.4), Vector3(x + 0.1, 1.15, -1.55), 0.03, Color("d8453a") if item == "Batterie" else Color("e0ad45"))
				lp.rod(Vector3(x + 0.1, 1.15, -1.55), Vector3(x + 0.05, 0.95, -1.8), 0.03, Color("20242c"))
			_:
				lp.box(Vector3(0.12, 0.12, 0.02), Vector3(0.9, 0.85, -0.3), Color("e3bf4d"))
		_lock_nodes[item] = lp.node(self, at + specs[item]) if specs.has(item) else lp.node(_car)
	exit_door = Interactable.create(self, at + Vector3(-0.25, 1.3, 0), "Ouvrir la porte du garage", _try_exit, 3.0, Vector3(0.4, 2.6, 2.4))
	exit_door.auto = true
	gates["car"] = Interactable.create(self, middle + Vector3.UP * 0.8, "Réparer la voiture", _try_exit, 3.0, Vector3(4.2, 1.6, 2.2))


func snapshot() -> Dictionary:
	return super().merged({"dials": dials, "pulled": pulled, "remaining": remaining + barred, "hour": hour})


func restore(sender: int, what: String, args: Array) -> void:
	var now: Dictionary = args[0]
	if not now.is_empty():
		_show_dials(now.dials)
		_show_levers(now.pulled)
		_show_hour(now.hour)
		for item: String in LOCKS:
			if item not in now.remaining:
				_unlock(item)
	super(sender, what, args)


# --- Règles -------------------------------------------------------------------------

func _try_exit() -> void:
	_try_out("garage", remaining)


func _try_front() -> void:
	_try_out("front", barred)


func _try_out(way: String, left: Array[String]) -> void:
	if left.is_empty() or left.any(func(item: String) -> bool: return Game.items.has(item)) or Net.is_creative(Net.me()):
		Net.request("unlock", [way])
		return
	Game.noise(player.global_position, 6.0)
	Game.say("Il manque : " + ", ".join(left.map(func(item: String) -> String: return "%s (%s)" % [item, LOCKS[item][0]])))


## Hôte : valide les demandes des joueurs.
func ask(sender: int, what: String, args: Array) -> void:
	var free := Net.is_creative(sender) # En créatif, tout s'ouvre sans rien.
	match what:
		"open":
			if args.size() != 1 or not NEEDS.has(args[0]) or opened.has(args[0]):
				return
			var keys := loot.carried(sender).filter(func(index: int) -> bool: return loot.things[index].item == NEEDS[args[0]])
			if keys.size() >= AMOUNT.get(args[0], 1) or free:
				if NEEDS[args[0]] not in TOOLS:
					for index: int in keys.slice(0, AMOUNT.get(args[0], 1)):
						loot.spend(index)
				Net.event("opened", [args[0]])
		"dial":
			if args[0] is int and args[0] in [0, 1, 2] and not opened.has("safe"):
				var turned := dials.duplicate()
				turned[args[0]] = (turned[args[0]] + 1) % 10
				if free:
					turned = code # En créatif, un seul geste suffit, ici comme aux leviers.
				Net.event("dials", [turned])
				if turned == code:
					Net.event("opened", ["safe"])
		"wind":
			if opened.has("clock"):
				return
			Net.event("hour", [supper if free else hour % 12 + 1])
			if hour == supper:
				Net.event("opened", ["clock"])
				santa.hear(Maze.world(Maze.find("q")[0]), 14.0)
			else:
				santa.hear(Maze.world(Maze.find("q")[0]), 6.0)
		"lever":
			if args[0] is int and args[0] in order and not opened.has("levers") and free:
				Net.event("levers", [order, args[0]])
				Net.event("opened", ["levers"])
			elif args[0] is int and args[0] in order and not opened.has("levers") and not pulled.has(args[0]):
				var down := pulled.duplicate()
				down.append(args[0])
				var right: bool = order[pulled.size()] == args[0]
				Net.event("levers", [down if right else [], args[0]])
				if right and down.size() == 4:
					Net.event("opened", ["levers"])
				elif not right:
					santa.hear(Maze.world(Maze.find("l")[0]), 25.0)
		"unlock":
			if args.size() != 1 or args[0] not in ["front", "garage"] or _leaving:
				return
			var left := barred if args[0] == "front" else remaining
			# En créatif, la porte s'ouvre même avec ses planches et son cadenas.
			if left.is_empty() or free:
				santa.active = false
				_leaving = true
				Net.event("away", [args[0]])
				if args[0] == "garage" and not Game.fast:
					await get_tree().create_timer(1.6, false).timeout
				if is_inside_tree():
					Net.travel("descent")
				return
			for index in loot.carried(sender):
				var item: String = loot.things[index].item
				if left.has(item):
					if item not in TOOLS:
						loot.spend(index)
					Net.event("unlocked", [item, sender])
					return


func on_event(sender: int, what: String, args: Array) -> void:
	super(sender, what, args)
	match what:
		"wipe":
			Game.say("Tu te réveilles dans l'entrée. Tes objets sont restés là où tu es tombé.")
		"spotted":
			Game.say("Il t'a vu. COURS !" if args[0] == Net.me() else "Il poursuit %s !" % Net.title(args[0]))
		"power":
			_switch(not args[0])
			Game.say("Le courant est revenu." if args[0] else "Le Père Noël a coupé la lumière ! Il te faut un bocal de lucioles.")
		"dials":
			_show_dials(args[0])
		"hour":
			_show_hour(args[0])
		"levers":
			var wrong: bool = args[0].is_empty()
			_show_levers(args[0])
			if wrong:
				Game.say("Mauvais ordre ! Les leviers remontent… et ça fait du bruit.")
		"unlocked":
			_unlock(args[0])
			if args[1] == Net.me():
				Game.noise(player.global_position, 10.0)
			Game.say(LOCKS[args[0]][1])
		"away":
			if args[0] == "garage":
				_drive_off()


## La porte se lève, et la voiture file dans la neige.
func _drive_off() -> void:
	Game.say("Le garage est ouvert : ACCROCHE-TOI !")
	var tween := create_tween().set_parallel()
	tween.tween_property(_shutter, "position:y", 2.7, 0.5)
	tween.tween_property(_car, "position:x", _car.position.x + 11.0, 1.1).set_delay(0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _show_hour(now: int) -> void:
	hour = now
	_hand.rotation.z = -TAU * now / 12.0


func _unlock(item: String) -> void:
	remaining.erase(item)
	barred.erase(item)
	_lock_nodes[item].visible = item == "Clé à molette"
	if item == "Clé à molette": # La roue se redresse.
		_lock_nodes[item].transform = Transform3D(Basis(Vector3.BACK, -0.4), Vector3(-0.12, -0.37, 0))


func _show_dials(values: Array) -> void:
	dials.assign(values)
	for i in 3:
		Fonts.rewrite(_digits[i], str(dials[i]))


func _show_levers(down: Array) -> void:
	pulled.assign(down)
	for i in 4:
		_handles[i].rotation.x = 0.0
		if pulled.has(i):
			_handles[i].rotate_object_local(Vector3.RIGHT, 1.7)


