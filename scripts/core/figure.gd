class_name Figure
extends Node3D
## Personnages articulés (visage vers -Z), aux formes lisses (Sculpt). Un personnage
## bousculé devient un ragdoll physique, puis se relève tout seul. Un mort peut être
## coupé en deux : le haut et le bas du corps tombent alors chacun de leur côté.

signal recovered
signal crashed(speed: float) ## Renversé, il vient de heurter le sol, en m/s.

const HAIR := Color("4a2f1f")
const JAR_ARM := 1.15 ## Angle du bras qui tient un bocal.

enum { TORSO, HEAD, LEG_L, LEG_R, ARM_L, ARM_R }
const PELVIS := 6 ## Le bas d'un corps coupé en deux, en plus des six autres.
const LOW := 6 ## Dans _build : les deux tibias, puis les deux avant-bras…
const HIPS := 10 ## … et le bassin.
const SHIN := 0.42 ## De la hanche au genou.
const ELBOW := 0.29 ## De l'épaule au coude.
const BARE := -1 ## Tête nue : ni bonnet ni cheveux.
const GOGGLES := -2 ## Casque et masque de ski.

var down := false
var dead := false ## Un cadavre ne se relève pas.
## Pour un joueur : anchor.call(position) le déplace, et la figure se relève sur lui.
var anchor: Callable
var _loose: Array[MeshInstance3D] = []
var skin := Color("e3b08c")
var headwear := 0 ## Voir Look.HEADS.
var _shell: Array[MeshInstance3D] = []
var _swing_at := -9999
static var _red: StandardMaterial3D
var _reds := 0 ## Coups dont la teinte n'est pas finie.
var _worn := 0
var _armor: Array[MeshInstance3D] = []
var _misty := false
static var _mist: StandardMaterial3D
var aim := 0.0 ## Hauteur du regard, que suit une arme tenue.
var _carried: Array[String] = ["", ""]
var _props: Array[Node3D] = [null, null]
var _kicked := -9999 ## Dernier coup de sniper tiré.
## ground.call(position) -> position posée au sol, pour se relever.
var ground: Callable
var _shins: Array[Node3D] = [] ## Tibias et avant-bras, accrochés aux cuisses et aux bras.
var _hips: MeshInstance3D
var _far := false
var _turn := randi() % 15
var _build: Array[Sculpt] = []
var _parts: Array[Node3D] = []
var _rest: Array[Transform3D] = []
var _boxes: Array[Vector3] = []
var _bodies: Array[RigidBody3D] = []
var _joints: Array[Joint3D] = []
var _from: Array[Transform3D] = []
var _time := 0.0
var _rising := false
var _held := 0.0 ## Secondes pendant lesquelles un gravity gun l'emmène encore.
var _held_at := Vector3.ZERO
var _held_fast := 0.0
var _plunge := 0.0 ## La plus forte vitesse de sa chute.
var _lie := 2.5
var _scale := 1.0
var _phase := randf() * TAU
var _flat := 0.0 ## 1 : allongé.
var _low := 1.0 ## Hauteur, réduite quand on s'accroupit.


static func skier(coat: Color, pants: Color, hat: Color, with_skis := true) -> Figure:
	var f := Figure.new()
	f.headwear = GOGGLES if with_skis else 0
	f._body(coat, pants, hat, 1.0)
	if with_skis:
		f._add_skis(hat)
		f._add_poles()
	f._finish()
	return f


## Alpiniste original : sac à dos et corde.
static func dressed(look: Array[int], skis := false) -> Figure:
	var f := Figure.new()
	f.skin = Look.SKINS[look[Look.SKIN]]
	f.headwear = look[Look.HEAD]
	return f._climber(Look.coat(look), Look.CLOTH[look[Look.PANTS]], Look.CLOTH[look[Look.HAT]], Look.CLOTH[look[Look.BAG]], skis)


static func climber(coat: Color) -> Figure:
	return Figure.new()._climber(coat, Color("26344d"), Color("1fc7b6"), Color("d8f04a"), false)


func _climber(coat: Color, pants: Color, hat: Color, bag: Color, skis: bool) -> Figure:
	var f := self
	f._body(coat, pants, hat, 1.0)
	var gear := f._build[TORSO]
	gear.slab(Vector3(0.36, 0.48, 0.2), 0.075, Vector3(0, 0.36, 0.28), bag)
	gear.slab(Vector3(0.34, 0.13, 0.22), 0.055, Vector3(0, 0.6, 0.28), bag.darkened(0.12))
	gear.slab(Vector3(0.25, 0.2, 0.09), 0.04, Vector3(0, 0.27, 0.39), bag.darkened(0.2))
	for side: float in [-1.0, 1.0]:
		gear.slab(Vector3(0.08, 0.2, 0.13), 0.035, Vector3(side * 0.2, 0.25, 0.28), bag.darkened(0.2))
		gear.ring(0.076, 0.012, Vector3(side * 0.13, 0.71, 0.28), Color("2f2a3c"), 1.0, Vector3(0, 0, PI / 2))
		var strap := side * 0.12
		gear.tube([[Vector3(strap, 0.56, 0.17), 0.02], [Vector3(strap, 0.635, 0.05), 0.02], [Vector3(strap, 0.6, -0.1), 0.02], [Vector3(strap * 1.15, 0.46, -0.185), 0.02], [Vector3(strap * 1.35, 0.28, -0.165), 0.018], [Vector3(strap * 1.75, 0.16, -0.05), 0.016]], Color("2f3b18"))
	gear.turned([[-0.23, 0.05], [-0.215, 0.073], [0.215, 0.073], [0.23, 0.05]], Vector3(0, 0.71, 0.28), Color("5b3fa8"), 1.0, Vector3(0, 0, PI / 2))
	f._finish()
	if skis:
		for i in 2:
			var lp := Sculpt.new()
			f._add_skis(hat, lp)
			f._loose.append(f._piece(lp, f._shins[i]))
	return f


## Le Père Noël du jeu : voûté, houppelande bordeaux rapiécée, yeux luisants.
static func santa() -> Figure:
	var f := Figure.new()
	var red := Color("7d1420")
	var fur := Color("c9c6bd")
	f.headwear = BARE
	f._body(red, Color("3a1016"), red, 1.18)
	var lp := f._build[TORSO]
	lp.egg(Vector3(0.43, 0.42, 0.42), Vector3(0, 0.24, -0.07), red)
	lp.egg(Vector3(0.36, 0.26, 0.3), Vector3(0, 0.56, 0.04), red.darkened(0.06))
	lp.turned([[-0.075, 0.42], [-0.06, 0.45], [0.06, 0.45], [0.075, 0.42]], Vector3(0, 0.03, -0.05), Color("1b1512"))
	lp.slab(Vector3(0.19, 0.17, 0.06), 0.03, Vector3(0, 0.03, -0.5), Color("b8892f"))
	lp.slab(Vector3(0.11, 0.09, 0.07), 0.02, Vector3(0, 0.03, -0.505), Color("1b1512"))
	lp.turned([[-0.46, 0.55], [-0.44, 0.565], [-0.3, 0.5], [-0.1, 0.42], [0.0, 0.38]], Vector3.ZERO, red.darkened(0.2))
	for i in 16:
		var a := TAU * i / 16.0
		lp.rock(0.105, Vector3(sin(a) * 0.54, -0.44, cos(a) * 0.54), fur, i, Vector3(1.15, 0.9, 1.15))
	for i in 5:
		lp.rock(0.075, Vector3(0.0, 0.62 - i * 0.1, [-0.29, -0.4, -0.46, -0.49, -0.5][i]), fur, i + 3)
	# Rapiécée, avec les gros points de la couture.
	for patch: Array in [[Vector3(0.24, 0.38, -0.38), Vector3(0.2, 0.18, 0.05), Color("4b5a3c"), Vector3(-0.25, -0.5, 0.2)], [Vector3(-0.27, -0.22, -0.4), Vector3(0.17, 0.2, 0.05), Color("5a4630"), Vector3(0.35, 0.6, -0.15)]]:
		lp.slab(patch[1], 0.02, patch[0], patch[2], patch[3])
	lp.egg(Vector3(0.36, 0.44, 0.31), Vector3(0.12, 0.55, 0.42), Color("5a4630"))
	lp.rock(0.16, Vector3(0.13, 0.99, 0.4), Color("6b553b"), 2.0, Vector3(1.0, 0.8, 1.0))
	lp.ring(0.12, 0.022, Vector3(0.13, 0.9, 0.41), Color("b8892f"))
	for i in 4:
		lp.ball(0.05, Vector3(-0.36 + i * 0.24, 0.04, [-0.38, -0.48, -0.48, -0.38][i]), Color("d8a93a"))
	var head := f._build[HEAD]
	head.turned([[-0.62, 0.0], [-0.56, 0.05], [-0.42, 0.12], [-0.24, 0.19], [-0.08, 0.225], [0.03, 0.2]], Vector3(0, 0.0, -0.11), fur, 0.72)
	for i in 7:
		var side := (i - 3) / 3.0
		head.tube([[Vector3(side * 0.17, -0.06, -0.2 + 0.05 * absf(side)), 0.05], [Vector3(side * 0.18, -0.26, -0.26 + 0.09 * absf(side)), 0.045], [Vector3(side * 0.12 + 0.03 * sin(i * 2.0), -0.46 - 0.05 * (i % 2), -0.21), 0.008]], fur.darkened(0.05 + 0.07 * (i % 2)))
	for side: float in [-1.0, 1.0]:
		head.tube([[Vector3(side * 0.02, -0.035, -0.26), 0.035], [Vector3(side * 0.1, -0.06, -0.27), 0.04], [Vector3(side * 0.19, -0.13, -0.21), 0.01]], fur.lightened(0.15))
		head.slab(Vector3(0.12, 0.045, 0.06), 0.02, Vector3(side * 0.09, 0.145, -0.215), fur, Vector3(0, 0, side * 0.35))
	head.egg(Vector3(0.042, 0.045, 0.05), Vector3(0, 0.02, -0.25), Color("b5564a"))
	head.tube([[Vector3(0, 0.235, 0), 0.2], [Vector3(0, 0.3, 0.01), 0.18], [Vector3(0.03, 0.4, 0.04), 0.14], [Vector3(0.12, 0.54, 0.1), 0.09], [Vector3(0.25, 0.58, 0.16), 0.05], [Vector3(0.33, 0.5, 0.2), 0.03]], red)
	head.rock(0.085, Vector3(0.35, 0.44, 0.21), fur, 1.0)
	for i in 11:
		var a := TAU * i / 11.0
		head.rock(0.07, Vector3(sin(a) * 0.2, 0.17, cos(a) * 0.205), fur, i, Vector3(1.1, 0.85, 1.1))
	f._finish()
	var eyes := Sculpt.new()
	for side: float in [-0.085, 0.085]:
		eyes.egg(Vector3(0.036, 0.024, 0.02), Vector3(side, 0.09, -0.205), Color("ffd23c"), Vector3(0, 0, signf(side) * 0.3))
	eyes.node(f._parts[HEAD], Vector3.ZERO, "glow")
	return f


## Un policier : uniforme bleu nuit, casquette, gilet et ceinturon. Le chef a des galons.
static func police(chief := false) -> Figure:
	var f := Figure.new()
	var navy := Color("22335c")
	f.headwear = 2
	f._body(navy, Color("171d2e"), Color("18233f"), 1.06 if chief else 1.03)
	var lp := f._build[TORSO]
	var black := Color("14171f")
	lp.turned([[0.04, 0.236], [0.06, 0.262], [0.3, 0.268], [0.46, 0.268], [0.5, 0.24]], Vector3.ZERO, black, 0.8)
	for side: float in [-1.0, 1.0]:
		lp.slab(Vector3(0.11, 0.05, 0.3), 0.02, Vector3(side * 0.13, 0.55, 0), black)
		lp.slab(Vector3(0.1, 0.11, 0.05), 0.02, Vector3(side * 0.11, 0.18, -0.215), Color("23283a"))
	lp.turned([[-0.05, 0.215], [-0.04, 0.24], [0.02, 0.24], [0.03, 0.215]], Vector3.ZERO, Color("0d0f14"), 0.8)
	lp.slab(Vector3(0.08, 0.06, 0.03), 0.01, Vector3(0, -0.01, -0.2), Color("c9ced6"))
	lp.slab(Vector3(0.2, 0.06, 0.02), 0.008, Vector3(0, 0.4, 0.222), Color("eef2f8"))
	lp.egg(Vector3(0.035, 0.045, 0.014), Vector3(0.1, 0.4, -0.215), Color("e8b93c"))
	var head := f._build[HEAD]
	head.egg(Vector3(0.026, 0.032, 0.012), Vector3(0, 0.2, -0.185), Color("e8b93c"))
	if chief:
		for side: float in [-1.0, 1.0]:
			lp.slab(Vector3(0.1, 0.03, 0.12), 0.01, Vector3(side * 0.2, 0.6, 0), Color("e8b93c"))
			head.tube([[Vector3(0, -0.05, -0.18), 0.022], [Vector3(side * 0.05, -0.055, -0.175), 0.02], [Vector3(side * 0.1, -0.085, -0.15), 0.006]], Color("6b5a4a"))
	f._finish()
	return f


## Un objet serré dans la main droite, le canon dans l'axe du bras.
func grip(prop: Node3D) -> void:
	prop.position.y = ELBOW - 0.62
	_shins[3].add_child(prop)


## Les poignets joints, menottés devant soi.
func cuff() -> void:
	for i in 2:
		_parts[ARM_L + i].rotation.x = 0.75
		_parts[ARM_L + i].rotation.z = 0.42 if i == 0 else -0.42
		_shins[2 + i].rotation.x = 0.5
	if not has_node("Cuffs"):
		var lp := Sculpt.new()
		for side: float in [-1.0, 1.0]:
			lp.ring(0.055, 0.016, Vector3(side * 0.06, 0, 0), Color("c9ced6"), 1.0, Vector3(0.9, 0, 0))
		var ring := lp.node(self, Vector3(0, 0.98, -0.42) * _scale, "lit")
		ring.name = "Cuffs"


func uncuff() -> void:
	for i in 2:
		_parts[ARM_L + i].rotation.z = 0.0
	if has_node("Cuffs"):
		get_node("Cuffs").free()


func _body(coat: Color, pants: Color, hat: Color, s: float) -> void:
	_scale = s
	for i in 11:
		_build.append(Sculpt.new())
		_build[i].xf = Transform3D(Basis.from_scale(Vector3.ONE * s))
	_rest = [
		Transform3D(Basis.IDENTITY, Vector3(0, 0.9, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(0, 1.66, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(-0.115, 0.88, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(0.115, 0.88, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(-0.285, 1.45, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(0.285, 1.45, 0) * s),
	]
	_boxes = [Vector3(0.5, 0.62, 0.34) * s, Vector3(0.34, 0.36, 0.34) * s,
		Vector3(0.2, 0.82, 0.22) * s, Vector3(0.2, 0.82, 0.22) * s,
		Vector3(0.15, 0.62, 0.17) * s, Vector3(0.15, 0.62, 0.17) * s]
	_sew_coat(_build[TORSO], coat, hat)
	_build[HIPS].turned([[-0.13, 0.1], [-0.09, 0.18], [0.0, 0.205], [0.07, 0.2]], Vector3.ZERO, pants, 0.74)
	_carve_head(_build[HEAD], hat)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_build[LEG_L + i].turned([[-0.45, 0.076], [-0.42, 0.083], [-0.28, 0.093], [-0.12, 0.108], [0.0, 0.11], [0.06, 0.08], [0.08, 0.02]], Vector3.ZERO, pants)
		var shin := _build[LOW + i]
		shin.turned([[-0.3, 0.07], [-0.26, 0.078], [-0.12, 0.085], [0.0, 0.083], [0.04, 0.06], [0.06, 0.01]], Vector3.ZERO, pants)
		shin.slab(Vector3(0.11, 0.13, 0.05), 0.022, Vector3(0, 0.0, -0.068), pants.darkened(0.22))
		shin.turned([[-0.42, 0.075], [-0.4, 0.09], [-0.24, 0.096], [-0.21, 0.092], [-0.2, 0.08]], Vector3.ZERO, pants.darkened(0.5))
		shin.ring(0.086, 0.016, Vector3(0, -0.2, 0), pants.darkened(0.3))
		shin.slab(Vector3(0.15, 0.11, 0.29), 0.05, Vector3(0, -0.4, -0.055), Color("23262e"))
		shin.slab(Vector3(0.165, 0.035, 0.31), 0.015, Vector3(0, -0.444, -0.055), Color("0f1116"))
		for k in 3:
			shin.tube([[Vector3(-0.04, -0.33 - k * 0.02, -0.09 - k * 0.035), 0.007], [Vector3(0.04, -0.33 - k * 0.02, -0.09 - k * 0.035), 0.007]], Color("c9ced6"))
		_build[ARM_L + i].turned([[-0.31, 0.06], [-0.28, 0.068], [-0.21, 0.077], [-0.2, 0.068], [-0.19, 0.078], [-0.1, 0.082], [-0.09, 0.074], [-0.08, 0.083], [-0.01, 0.079], [0.03, 0.062], [0.055, 0.035], [0.065, 0.0]], Vector3.ZERO, coat)
		var fore := _build[LOW + 2 + i]
		fore.turned([[-0.25, 0.05], [-0.23, 0.058], [-0.12, 0.068], [-0.11, 0.06], [-0.1, 0.069], [0.0, 0.068], [0.04, 0.045], [0.055, 0.01]], Vector3.ZERO, coat)
		fore.ring(0.05, 0.017, Vector3(0, -0.24, 0), coat.darkened(0.4), 1.0, Vector3.ZERO, 1.5)
		var glove := hat.darkened(0.35)
		fore.egg(Vector3(0.047, 0.062, 0.04), Vector3(0, -0.3, 0), glove)
		fore.egg(Vector3(0.042, 0.05, 0.043), Vector3(0, -0.345, -0.014), glove)
		fore.egg(Vector3(0.016, 0.037, 0.018), Vector3(-side * 0.045, -0.3, -0.022), glove, Vector3(0.3, 0, -side * 0.4))


## La doudoune : des boudins, une fermeture, deux poches et une écharpe.
func _sew_coat(torso: Sculpt, coat: Color, hat: Color) -> void:
	const DEEP := 0.74
	var outline := [[-0.03, 0.2], [-0.01, 0.222], [0.05, 0.234]]
	for groove: Array in [[0.12, 0.232], [0.24, 0.235], [0.36, 0.245], [0.48, 0.25]]:
		outline.append_array([[groove[0] - 0.016, groove[1]], [groove[0], groove[1] - 0.014], [groove[0] + 0.016, groove[1]]])
	outline.append_array([[0.55, 0.238], [0.6, 0.19], [0.635, 0.12], [0.66, 0.08]])
	torso.turned(outline, Vector3.ZERO, coat, DEEP)
	for side: float in [-1.0, 1.0]: # Les épaules tombent en douceur sur les bras.
		torso.egg(Vector3(0.13, 0.075, 0.105), Vector3(side * 0.185, 0.535, 0), coat, Vector3(0, 0, side * -0.38))
	torso.ring(0.214, 0.02, Vector3(0, 0.0, 0), coat.darkened(0.35), DEEP, Vector3.ZERO, 1.4)
	var zip := []
	for y: float in [0.02, 0.12, 0.24, 0.36, 0.48, 0.56, 0.6]:
		var wide := 0.0
		for k in outline.size() - 1:
			if y >= outline[k][0] and y <= outline[k + 1][0]:
				wide = lerpf(outline[k][1], outline[k + 1][1], inverse_lerp(outline[k][0], outline[k + 1][0], y))
		zip.append([Vector3(0, y, -wide * DEEP - 0.002), 0.011])
	torso.tube(zip, coat.darkened(0.55))
	for side: float in [-1.0, 1.0]:
		torso.slab(Vector3(0.1, 0.022, 0.03), 0.01, Vector3(side * 0.115, 0.18, -0.15), coat.darkened(0.45), Vector3(0, side * 0.45, side * 0.35))
	torso.turned([[0.6, 0.06], [0.72, 0.062]], Vector3.ZERO, skin)
	torso.ring(0.092, 0.042, Vector3(0, 0.655, -0.005), hat.lightened(0.25), 1.0, Vector3(0.12, 0, 0), 1.2)
	torso.slab(Vector3(0.075, 0.2, 0.035), 0.016, Vector3(0.07, 0.54, -0.16), hat.lightened(0.18), Vector3(-0.2, 0.2, 0.12))


func _carve_head(head: Sculpt, hat: Color) -> void:
	head.egg(Vector3(0.155, 0.185, 0.168), Vector3(0, 0.045, 0), skin)
	head.egg(Vector3(0.115, 0.1, 0.12), Vector3(0, -0.075, -0.03), skin)
	head.egg(Vector3(0.024, 0.034, 0.034), Vector3(0, 0.005, -0.168), skin.darkened(0.06))
	head.egg(Vector3(0.03, 0.02, 0.022), Vector3(0, -0.012, -0.17), skin.darkened(0.06))
	for side: float in [-1.0, 1.0]:
		head.egg(Vector3(0.02, 0.04, 0.03), Vector3(side * 0.155, 0.02, 0.01), skin.darkened(0.08))
		head.egg(Vector3(0.034, 0.026, 0.012), Vector3(side * 0.086, -0.028, -0.128), skin.lerp(Color("e0705a"), 0.2), Vector3(0, side * 0.5, 0))
		head.egg(Vector3(0.033, 0.036, 0.018), Vector3(side * 0.06, 0.05, -0.146), Color("f4f5f7"))
		head.egg(Vector3(0.022, 0.028, 0.012), Vector3(side * 0.057, 0.048, -0.157), Color("3a2a22"))
		head.egg(Vector3(0.012, 0.016, 0.008), Vector3(side * 0.056, 0.048, -0.164), Color("120d0c"))
		head.egg(Vector3(0.006, 0.007, 0.005), Vector3(side * 0.05, 0.058, -0.169), Color.WHITE)
		head.slab(Vector3(0.068, 0.016, 0.02), 0.008, Vector3(side * 0.062, 0.1, -0.15), HAIR, Vector3(0, side * 0.25, -side * 0.12))
	head.tube([[Vector3(-0.04, -0.082, -0.138), 0.007], [Vector3(0, -0.09, -0.148), 0.009], [Vector3(0.04, -0.082, -0.138), 0.007]], Color("8a4a3c"))
	if headwear != BARE:
		head.egg(Vector3(0.166, 0.17, 0.155), Vector3(0, 0.06, 0.035), HAIR)
	match headwear:
		1, GOGGLES:
			head.turned([[0.05, 0.19], [0.07, 0.207], [0.15, 0.212], [0.23, 0.18], [0.29, 0.11], [0.315, 0.04], [0.32, 0.0]], Vector3(0, 0, 0.012), hat, 1.08)
			for side: float in [-1.0, 1.0]:
				head.egg(Vector3(0.05, 0.085, 0.075), Vector3(side * 0.16, 0.02, 0.03), hat.darkened(0.25))
				head.slab(Vector3(0.03, 0.02, 0.17), 0.009, Vector3(side * 0.07, 0.285, 0.0), hat.darkened(0.45))
			head.slab(Vector3(0.31, 0.115, 0.08), 0.038, Vector3(0, 0.055, -0.15), Color("18202e"))
			head.slab(Vector3(0.265, 0.082, 0.05), 0.024, Vector3(0, 0.055, -0.178), Color("f2a53a"))
			head.slab(Vector3(0.09, 0.02, 0.052), 0.008, Vector3(-0.06, 0.075, -0.179), Color("ffe0a0"), Vector3(0, 0, 0.3))
			head.ring(0.205, 0.012, Vector3(0, 0.06, 0.012), Color("18202e"), 1.06, Vector3.ZERO, 2.2)
		2:
			head.turned([[0.1, 0.178], [0.11, 0.186], [0.18, 0.182], [0.25, 0.14], [0.285, 0.07], [0.295, 0.0]], Vector3(0, 0, 0.005), hat)
			head.egg(Vector3(0.125, 0.014, 0.13), Vector3(0, 0.112, -0.22), hat.darkened(0.25), Vector3(0.1, 0, 0))
			head.ball(0.018, Vector3(0, 0.297, 0.005), hat.darkened(0.25))
		3:
			head.egg(Vector3(0.178, 0.16, 0.168), Vector3(0, 0.105, 0.03), HAIR)
			for i in 7:
				var side := (i - 3) / 3.0
				head.tube([[Vector3(side * 0.09, 0.25, 0.02), 0.05], [Vector3(side * 0.13 + 0.02, 0.225, -0.11), 0.042], [Vector3(side * 0.15 + 0.035, 0.145 + 0.02 * (i % 2), -0.165), 0.008]], HAIR.lightened(0.05 * (i % 2)))
		BARE:
			pass
		_:
			head.turned([[0.09, 0.17], [0.12, 0.186], [0.2, 0.182], [0.27, 0.14], [0.32, 0.075], [0.34, 0.0]], Vector3(0, 0, 0.005), hat)
			head.ring(0.168, 0.026, Vector3(0, 0.125, 0.005), hat.lightened(0.3), 1.0, Vector3.ZERO, 1.7)
			for i in 14: # Les côtes de la maille.
				var a := TAU * i / 14.0
				head.tube([[Vector3(sin(a) * 0.182, 0.17, cos(a) * 0.182 + 0.005), 0.011], [Vector3(sin(a) * 0.15, 0.255, cos(a) * 0.15 + 0.005), 0.009], [Vector3(sin(a) * 0.07, 0.322, cos(a) * 0.07 + 0.005), 0.005]], hat.darkened(0.1))
			head.rock(0.062, Vector3(0, 0.37, 0.005), hat.lightened(0.45), 1.0)


func _add_skis(color: Color, lp: Sculpt = null) -> void:
	for i in 2:
		var leg := lp if lp else _build[LOW + i]
		var under := SHIN * Vector3.UP
		leg.slab(Vector3(0.11, 0.03, 1.55), 0.013, under + Vector3(0, -0.875, -0.1), color)
		leg.tube([[under + Vector3(0, -0.873, -0.86), 0.018], [under + Vector3(0, -0.85, -0.98), 0.018], [under + Vector3(0, -0.79, -1.07), 0.014]], color.lightened(0.2))
		leg.egg(Vector3(0.055, 0.012, 0.13), under + Vector3(0, -0.842, -0.96), color.lightened(0.2), Vector3(0.35, 0, 0))
		leg.slab(Vector3(0.1, 0.05, 0.1), 0.018, under + Vector3(0, -0.85, 0.1), Color("30363c"))
		if lp:
			return


## Skis d'un joueur, qu'il chausse et quitte à volonté.
func show_skis(on: bool) -> void:
	for ski in _loose:
		ski.visible = on


func _add_poles() -> void:
	for i in 2:
		var from := Vector3(0, ELBOW - 0.6, 0)
		var way := Vector3(0, -0.54, 0.84)
		var fore := _build[LOW + 2 + i]
		fore.tube([[from - way * 0.12, 0.016], [from + way * 0.06, 0.016]], Color("18202e"))
		fore.tube([[from, 0.009], [from + way * 0.95, 0.007]], Color("3a4150"))
		fore.ring(0.04, 0.007, from + way * 0.86, Color("18202e"), 1.0, Vector3(-1.0, 0, 0))


## Un morceau du corps : précis de près, léger de loin (_process).
func _piece(shape: Sculpt, parent: Node3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var meshes := shape.pair()
	part.mesh = meshes[0]
	part.set_meta("pair", meshes)
	part.visibility_range_end = 75.0 if Game.low_quality else 160.0
	parent.add_child(part)
	return part


func _finish() -> void:
	for i in 6:
		var part := _piece(_build[i], self)
		part.transform = _rest[i]
		_parts.append(part)
	for i in 4:
		var low := _piece(_build[LOW + i], _parts[LEG_L + i])
		low.position.y = -(SHIN if i < 2 else ELBOW) * _scale
		_shins.append(low)
	_hips = _piece(_build[HIPS], _parts[TORSO])
	_build.clear()


## Tous les morceaux du corps, sans l'armure ni les skis.
func pieces() -> Array[MeshInstance3D]:
	var all: Array[MeshInstance3D] = []
	all.assign(_parts + _shins + ([_hips] if _parts.size() <= PELVIS else []))
	return all


## De loin, un personnage n'a pas besoin de toutes ses rondeurs.
func _process(_dt: float) -> void:
	if (Engine.get_process_frames() + _turn) % 15 != 0:
		return
	var eyes := get_viewport().get_camera_3d()
	if eyes == null or not is_visible_in_tree():
		return
	var far := eyes.global_position.distance_to(global_position) > Sculpt.FAR * (0.6 if Game.low_quality else 1.0) * clampf(70.0 / eyes.fov, 1.0, 8.0)
	if far == _far:
		return
	_far = far
	for part: MeshInstance3D in pieces() + _loose + _armor:
		part.mesh = part.get_meta("pair")[int(far)]


func head() -> Node3D:
	return _parts[HEAD]


func body() -> RigidBody3D:
	return null if _bodies.is_empty() else _bodies[TORSO]


func bodies() -> Array[RigidBody3D]:
	return _bodies


## Coup de poing : le bras part vers l'avant pendant un tiers de seconde.
func punch() -> void:
	_swing_at = Time.get_ticks_msec()


func _punching() -> void:
	var f := (Time.get_ticks_msec() - _swing_at) / 330.0
	if f < 1.0:
		_parts[ARM_R].rotation.x = 1.7 * sin(PI * f)
		_shins[3].rotation.x = 1.3 * (1.0 - sin(PI * f))


## Teinte rouge à moitié transparente pendant une demi-seconde, après un coup.
func redden() -> void:
	if not is_inside_tree():
		return
	if _red == null:
		_red = StandardMaterial3D.new()
		_red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_red.albedo_color = Color(0.95, 0.04, 0.03, 0.5)
	_reds += 1
	_tint(_red)
	get_tree().create_timer(0.5).timeout.connect(_calm)


func _calm() -> void:
	_reds -= 1
	if _reds == 0: # Sinon, un autre coup est arrivé entre-temps.
		_tint(null)


func _tint(material: Material) -> void:
	for part in pieces():
		part.material_overlay = material
	for piece in _armor:
		piece.material_overlay = material


## À moitié transparent : comment se voit un joueur que les autres ne voient pas.
static func mist() -> StandardMaterial3D:
	if _mist == null:
		# Un premier passage, sans couleur, marque la distance : on ne voit pas les
		# bras à travers le dos.
		var depth := StandardMaterial3D.new()
		depth.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		depth.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		depth.albedo_color = Color(1, 1, 1, 0)
		depth.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		depth.render_priority = -1
		_mist = LowPoly.plain()
		_mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mist.albedo_color = Color(1, 1, 1, 0.5)
		_mist.next_pass = depth
	if Daylight.frugal:
		var bright := minf(1.0, 0.2 + 1.7 * Daylight.shade())
		_mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mist.albedo_color = Color(bright, bright, bright, 0.5)
	return _mist


func fade(on: bool) -> void:
	if on == _misty:
		return
	_misty = on
	for piece: MeshInstance3D in pieces() + _armor + _loose:
		piece.material_override = mist() if on else null
	for prop in _props:
		if prop:
			veil(prop, on)


## La même chose pour un objet fait de plusieurs morceaux, qui retrouve ensuite
## ses propres matières.
static func veil(node: Node, on: bool) -> void:
	for piece: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false) + ([node] if node is MeshInstance3D else []):
		if on and not piece.has_meta("bare"):
			piece.set_meta("bare", [piece.material_override])
			piece.material_override = mist()
		elif not on and piece.has_meta("bare"):
			piece.material_override = piece.get_meta("bare")[0]
			piece.remove_meta("bare")


# --- Objets tenus -----------------------------------------------------------------

## Dans la main droite, puis dans la gauche ; "" pour rien.
func carry(main: String, off: String) -> void:
	for i in 2:
		var item := main if i == 0 else off
		if item == _carried[i]:
			continue
		_carried[i] = item
		if _props[i]:
			_props[i].queue_free()
			_props[i] = null
		if item.is_empty():
			continue
		var prop := Loot.prop(item)
		var turn := Basis(Vector3.UP, PI / 2)
		var size := 0.6
		if item in Loot.GUNS: # Le canon prolonge le bras, le dessus vers le ciel.
			turn = Basis(Vector3.UP, Vector3.FORWARD, Vector3.LEFT)
			size = 1.12 if item == Game.SNIPER else 1.0
		elif item in [Game.JAR, Game.LIT_JAR]:
			turn = Basis(Vector3.RIGHT, -JAR_ARM) # Droit, quel que soit le bras.
			size = 1.0
		elif item in [Game.ORB, Game.EMPTY_ORB]:
			size = 1.0
		# La crosse du sniper vient contre l'épaule.
		prop.transform = Transform3D(turn.scaled_local(Vector3.ONE * size), Vector3(0, -0.5 if item == Game.SNIPER else -0.62, 0))
		prop.position.y += ELBOW
		_shins[3 - i].add_child(prop)
		_props[i] = prop
		veil(prop, _misty)


## Une arme se tient pointée, un bocal devant soi.
func _present() -> void:
	for i in 2:
		_parts[ARM_R - i].rotation.y = 0.0
		if _carried[i] in Loot.GUNS:
			_parts[ARM_R - i].rotation.x = PI / 2 + aim
			_shins[3 - i].rotation.x = 0.0
		elif _carried[i] in [Game.JAR, Game.LIT_JAR]:
			_parts[ARM_R - i].rotation.x = JAR_ARM
			_shins[3 - i].rotation.x = 0.0
	if _carried[0] == Game.SNIPER: # Trop long pour une seule main.
		var kick := 0.2 * maxf(0.0, 1.0 - (Time.get_ticks_msec() - _kicked) / 280.0)
		_parts[ARM_R].rotation.x += kick
		_parts[ARM_L].rotation.x = PI / 2 + aim - 0.1 + kick
		_parts[ARM_L].rotation.y = -0.8
		_shins[2].rotation.x = 0.0


func holds(item: String) -> bool:
	return item in _carried


## Un coup part : l'arme se cabre, puis la culasse recharge.
func recoil() -> void:
	_kicked = Time.get_ticks_msec()
	for prop in _props:
		if prop is Rifle:
			(prop as Rifle).cycle()


## Le bout de l'objet tenu, d'où part un rayon ; à défaut, la main.
func tip() -> Vector3:
	for i in 2:
		if _props[i] and Loot.TIPS.has(_carried[i]):
			return _props[i].global_transform * (Loot.TIPS[_carried[i]] as Vector3)
	return _shins[3].global_transform * Vector3(0, ELBOW - 0.6, 0)


## Pris par un gravity gun : les jambes pédalent dans le vide.
func dangle() -> void:
	var beat := sin(Time.get_ticks_msec() * 0.011)
	pose(0.45 * beat, 2.3 + 0.25 * beat)
	_parts[LEG_R].rotation.x = -0.45 * beat


## Pièces d'armure portées, un bit chacune (Game.worn).
func wear(mask: int) -> void:
	if mask == _worn:
		return
	_worn = mask
	for piece in _armor:
		piece.queue_free()
	_armor.clear()
	_forge(mask)
	for piece in _armor:
		piece.material_override = mist() if _misty else null


func _forge(mask: int) -> void:
	var steel := Color("8fa3bd")
	var dark := steel.darkened(0.3)
	var trim := Color("e0ad45")
	if mask & 1:
		var lp := Sculpt.new()
		lp.turned([[-0.02, 0.19], [0.0, 0.212], [0.12, 0.222], [0.22, 0.195], [0.3, 0.12], [0.33, 0.05], [0.34, 0.0]], Vector3(0, 0.1, 0.03), steel, 1.06)
		lp.tube([[Vector3(0, 0.17, -0.21), 0.02], [Vector3(0, 0.38, -0.12), 0.026], [Vector3(0, 0.45, 0.03), 0.03], [Vector3(0, 0.38, 0.18), 0.026], [Vector3(0, 0.17, 0.25), 0.018]], trim)
		lp.ring(0.214, 0.018, Vector3(0, 0.115, 0.03), trim, 1.06, Vector3.ZERO, 1.3)
		for side: float in [-1.0, 1.0]:
			lp.slab(Vector3(0.045, 0.2, 0.13), 0.02, Vector3(side * 0.185, -0.03, -0.06), steel.darkened(0.1), Vector3(0, side * -0.2, 0))
			lp.egg(Vector3(0.022, 0.03, 0.03), Vector3(side * 0.225, 0.13, 0.03), trim)
		_armor.append(_piece(lp, _parts[HEAD]))
	if mask & 2:
		var lp := Sculpt.new()
		lp.turned([[0.05, 0.225], [0.07, 0.246], [0.2, 0.25], [0.21, 0.262], [0.34, 0.275], [0.48, 0.282], [0.56, 0.262], [0.61, 0.2], [0.63, 0.15]], Vector3.ZERO, steel, 0.92)
		lp.ring(0.238, 0.02, Vector3(0, 0.07, 0), trim, 0.92, Vector3.ZERO, 1.3)
		lp.ring(0.15, 0.02, Vector3(0, 0.625, 0), trim, 0.86)
		# Une arête au milieu, des lames sur le ventre, et la pierre bleue.
		lp.tube([[Vector3(0, 0.56, -0.235), 0.012], [Vector3(0, 0.42, -0.262), 0.02], [Vector3(0, 0.24, -0.245), 0.014]], steel.lightened(0.2))
		for y: float in [0.13, 0.2]:
			lp.ring(0.247, 0.009, Vector3(0, y, 0), dark, 0.92)
		lp.egg(Vector3(0.05, 0.065, 0.025), Vector3(0, 0.44, -0.262), trim)
		lp.egg(Vector3(0.028, 0.038, 0.022), Vector3(0, 0.44, -0.276), Color("5fd4ff"))
		for side: float in [-1.0, 1.0]:
			lp.tube([[Vector3(side * 0.03, 0.33, -0.257), 0.009], [Vector3(side * 0.13, 0.36, -0.232), 0.012], [Vector3(side * 0.22, 0.44, -0.165), 0.008]], trim)
			for k in 3:
				lp.egg(Vector3(0.125 - k * 0.012, 0.075, 0.125), Vector3(side * (0.27 + k * 0.022), 0.59 - k * 0.055, 0), [steel.lightened(0.15), steel, dark][k])
			lp.ring(0.1, 0.012, Vector3(side * 0.33, 0.47, 0), trim, 1.05, Vector3(0, 0, side * 0.5))
		_armor.append(_piece(lp, _parts[TORSO]))
	for i in 2:
		if mask & 4:
			var lp := Sculpt.new()
			lp.turned([[-0.36, 0.1], [-0.34, 0.112], [-0.2, 0.12], [-0.19, 0.132], [-0.05, 0.138], [0.0, 0.128]], Vector3.ZERO, steel)
			lp.ring(0.128, 0.012, Vector3(0, -0.19, 0), trim)
			lp.egg(Vector3(0.085, 0.085, 0.06), Vector3(0, -0.42, -0.075), steel.lightened(0.12))
			lp.egg(Vector3(0.03, 0.045, 0.02), Vector3(0, -0.42, -0.13), trim)
			_armor.append(_piece(lp, _parts[LEG_L + i]))
		if mask & 8:
			var lp := Sculpt.new()
			lp.turned([[-0.4, 0.105], [-0.38, 0.115], [-0.22, 0.112], [-0.1, 0.112], [-0.08, 0.1]], Vector3.ZERO, steel)
			lp.ring(0.108, 0.015, Vector3(0, -0.09, 0), trim)
			lp.slab(Vector3(0.05, 0.22, 0.04), 0.018, Vector3(0, -0.22, -0.11), steel.lightened(0.15))
			lp.slab(Vector3(0.185, 0.13, 0.32), 0.055, Vector3(0, -0.395, -0.06), steel.darkened(0.12))
			lp.slab(Vector3(0.19, 0.05, 0.12), 0.022, Vector3(0, -0.375, -0.17), trim)
			_armor.append(_piece(lp, _shins[i]))


## Salut de la main, dans le menu.
func greet(on: bool, dt: float) -> void:
	var goal := 2.55 + 0.4 * sin(Time.get_ticks_msec() * 0.011) if on else 0.0
	_parts[ARM_R].rotation.z = lerpf(_parts[ARM_R].rotation.z, goal, minf(1.0, 10.0 * dt))
	if on:
		_shins[3].rotation.x = 0.0


## Contour blanc et brillant : une coque un peu plus grande, vue de l'intérieur.
## through : visible même derrière un mur, pour retrouver un joueur à terre.
func outline(on: bool, through := false) -> void:
	if on and _shell.is_empty():
		var glow := StandardMaterial3D.new()
		var mask: StandardMaterial3D
		if through:
			# Le corps marque ses pixels sans rien peindre ; la coque ne se dessine
			# qu'autour. Il reste donc un vrai contour, même derrière un mur.
			mask = StandardMaterial3D.new()
			mask.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mask.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mask.albedo_color = Color(1, 1, 1, 0)
			mask.no_depth_test = true
			mask.render_priority = 1
			mask.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
			mask.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
			mask.stencil_reference = 7
			glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glow.no_depth_test = true
			glow.render_priority = 2
			glow.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
			glow.stencil_flags = BaseMaterial3D.STENCIL_FLAG_READ
			glow.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_NOT_EQUAL
			glow.stencil_reference = 7
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.cull_mode = BaseMaterial3D.CULL_FRONT
		glow.disable_fog = true
		for part in pieces():
			var mesh: Mesh = part.get_meta("pair")[0]
			var box := mesh.get_aabb()
			var shell := MeshInstance3D.new()
			shell.mesh = mesh
			shell.material_override = glow
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shell.scale = (box.size + Vector3.ONE * 0.09) / box.size
			shell.position = box.get_center() * (Vector3.ONE - shell.scale)
			part.add_child(shell)
			_shell.append(shell)
			if mask:
				var hidden := MeshInstance3D.new()
				hidden.mesh = mesh
				hidden.material_override = mask
				hidden.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				part.add_child(hidden)
	for shell in _shell:
		shell.visible = on
	if on:
		var shine := 1.5 + 0.7 * sin(Time.get_ticks_msec() * 0.006)
		(_shell[0].material_override as StandardMaterial3D).albedo_color = Color(shine, shine * 0.4, shine * 0.3) if through else Color(shine, shine, shine)


func walk(dt: float, speed: float) -> void:
	if down:
		return
	_phase += dt * speed * 3.2
	var swing := sin(_phase) * clampf(speed * 0.3, 0.0, 0.8)
	_parts[LEG_L].rotation.x = swing
	_parts[LEG_R].rotation.x = -swing
	_parts[ARM_L].rotation.x = -swing
	_parts[ARM_R].rotation.x = swing
	_parts[TORSO].rotation.z = sin(_phase) * minf(speed, 3.0) * 0.012
	var lift := clampf(speed * 0.35, 0.0, 1.1)
	_shins[0].rotation.x = -0.06 - lift * maxf(0.0, cos(_phase))
	_shins[1].rotation.x = -0.06 - lift * maxf(0.0, -cos(_phase))
	_shins[2].rotation.x = 0.16 + lift * 0.55
	_shins[3].rotation.x = 0.16 + lift * 0.55
	_present()
	_punching()


## L'orientation d'un corps qui glisse : ses pieds vont où il va, pente comprise.
static func along(motion: Vector3, yaw: float) -> Basis:
	if Vector2(motion.x, motion.z).length() < 0.5:
		return Basis.IDENTITY
	return Basis(Vector3.UP, -yaw) * Basis.looking_at(motion)


## Debout, accroupi, ou allongé sur le dos les pieds devant : on passe de l'un à
## l'autre en douceur. slope incline le corps comme le sol.
func lie(dt: float, flat: bool, low: bool, slope := Basis.IDENTITY) -> void:
	var fast := minf(1.0, 10.0 * dt)
	_flat = lerpf(_flat, 1.0 if flat else 0.0, fast)
	_low = lerpf(_low, 0.72 if low else 1.0, fast)
	if flat:
		_parts[LEG_L].rotation.x = lerpf(_parts[LEG_L].rotation.x, 0.12, fast)
		_parts[LEG_R].rotation.x = lerpf(_parts[LEG_R].rotation.x, 0.5, fast)
		_parts[ARM_L].rotation.x = lerpf(_parts[ARM_L].rotation.x, -0.7, fast)
		_parts[ARM_R].rotation.x = lerpf(_parts[ARM_R].rotation.x, 2.2, fast)
		for i in 4:
			_shins[i].rotation.x = lerpf(_shins[i].rotation.x, [-0.1, -0.75, 0.3, 0.5][i], fast)
	var under := Basis.IDENTITY.slerp(slope.orthonormalized(), _flat)
	var turned := under * Basis(Vector3.RIGHT, 1.32 * _flat)
	# On bascule autour des hanches : les pieds avancent, la tête recule.
	transform = Transform3D(turned * Basis.from_scale(Vector3(1.0, _low, 1.0)), under * Vector3(0, 0.2, -0.85) * _flat)


## Roulade (Dash.ROLL) : en boule, un tour complet vers l'avant. Dash (Dash.DASH) :
## penché, bras en arrière. part va de 0 à 1.
func tumble(kind: int, part: float) -> void:
	if down:
		return
	var much := sin(PI * clampf(part, 0.0, 1.0))
	_flat = 0.0
	_low_pose(kind, much)
	if kind == Dash.ROLL:
		var tuck := minf(1.0, much * 1.6)
		var turned := Basis(Vector3.RIGHT, -TAU * smoothstep(0.0, 1.0, part))
		transform = Transform3D(turned, Vector3(0, lerpf(0.95, 0.44, tuck), 0) - turned * Vector3(0, 0.95, 0))
	else:
		transform = Transform3D(Basis(Vector3.RIGHT, -0.6 * much), Vector3(0, 0, 0.25 * much))


func _low_pose(kind: int, much: float) -> void:
	var rolled := kind == Dash.ROLL
	var tuck := minf(1.0, much * 1.6)
	for i in 2:
		_parts[LEG_L + i].rotation.x = 2.0 * tuck if rolled else (-0.7 if i == 0 else 0.35) * much
		_shins[i].rotation.x = -2.2 * tuck if rolled else -0.6 * much
		_parts[ARM_L + i].rotation.x = 1.5 * tuck if rolled else -1.1 * much
		_shins[2 + i].rotation.x = 1.5 * tuck if rolled else 0.35


## Assis : les cuisses à plat, les mains sur les genoux.
func sit() -> void:
	if down:
		return
	pose(1.42, 0.55)
	for i in 2:
		if _carried[1 - i].is_empty():
			_shins[2 + i].rotation.x = 0.5
	_flat = 0.0
	transform = Transform3D.IDENTITY


## Position fixe : angles (jambes, bras) en radians.
func pose(legs: float, arms: float) -> void:
	if down:
		return
	for i in range(LEG_L, ARM_R + 1):
		_parts[i].rotation.x = legs if i <= LEG_R else arms
		# Assis, les pieds descendent vers le sol.
		_shins[i - LEG_L].rotation.x = (-legs * 0.95 if legs > 0.6 else 0.0) if i <= LEG_R else 0.25
	_present()
	_punching()


# --- Ragdoll --------------------------------------------------------------

## Projette le personnage. Sans effet s'il est déjà au sol. cut : coupé en deux, le
## bas du corps part de son côté.
func knock(impulse: Vector3, cut := false) -> void:
	if down or not is_inside_tree():
		return
	down = true
	_rising = false
	_time = 0.0
	_held = 0.0
	_plunge = 0.0
	_lie = randf_range(2.0, 3.4)
	for i in 4:
		_shins[i].rotation.x = -0.25 if i < 2 else 0.35
	if cut:
		_halve()
	for i in _parts.size():
		var body := _solid(i)
		body.linear_velocity = impulse * randf_range(0.85, 1.15) * (1.25 if i <= HEAD else 0.8)
		if cut and i in [LEG_L, LEG_R, PELVIS]: # Les deux moitiés s'écartent.
			body.linear_velocity = Vector3(-impulse.x * 0.5, impulse.y * 0.6 + 1.0, -impulse.z * 0.5) + global_basis.z * 1.2
		body.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-2, 2), randf_range(-3, 3))
	for i in range(HEAD, ARM_R + 1):
		_joints.append(_tie(i, PELVIS if cut and i in [LEG_L, LEG_R] else TORSO))


const MASSES: Array[float] = [30.0, 5.0, 9.0, 9.0, 4.0, 4.0, 12.0]


## Le corps physique de ce membre, là où il se trouve.
func _solid(i: int) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.top_level = true
	body.collision_layer = 4
	body.collision_mask = 1
	body.mass = MASSES[i]
	body.angular_damp = 1.6
	body.linear_damp = 0.15
	body.continuous_cd = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = _boxes[i]
	shape.shape = box
	shape.position.y = _boxes[i].y * (0.5 if i == TORSO else (0.0 if i in [HEAD, PELVIS] else -0.5))
	body.add_child(shape)
	add_child(body)
	body.global_transform = _parts[i].global_transform.orthonormalized()
	_bodies.append(body)
	return body


func _tie(i: int, to: int) -> ConeTwistJoint3D:
	var joint := ConeTwistJoint3D.new()
	add_child(joint)
	var anchor := _parts[i].global_position
	if i == HEAD:
		anchor -= _parts[HEAD].global_basis.y.normalized() * 0.18 * _scale
	joint.global_position = anchor
	joint.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, 0.45 if i == HEAD else 1.15)
	joint.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, 0.4)
	joint.node_a = joint.get_path_to(_bodies[to])
	joint.node_b = joint.get_path_to(_bodies[i])
	return joint


## Un corps déjà au sol se sépare en deux.
func split() -> void:
	if not limp() or _bodies.size() > PELVIS:
		return
	_halve()
	_solid(PELVIS)
	for i in [LEG_L, LEG_R]:
		_joints[i - HEAD].queue_free()
		_joints[i - HEAD] = _tie(i, PELVIS)
	# Les deux moitiés s'écartent d'un bond.
	var way := _parts[LEG_L].global_position - _parts[HEAD].global_position
	way = Vector3(way.x, 0, way.z).normalized() if Vector2(way.x, way.z).length() > 0.05 else Vector3.BACK
	for i in _bodies.size():
		_bodies[i].sleeping = false
		_bodies[i].linear_velocity = (way if i in [LEG_L, LEG_R, PELVIS] else -way) * 1.5 + Vector3.UP * 1.7


## Sépare le bassin du torse. Sur les jambes, on voit dépasser un os de dessin animé.
func _halve() -> void:
	var red := Color("a3101c")
	var s := _scale
	var top := Sculpt.new()
	top.xf = Transform3D(Basis.from_scale(Vector3.ONE * s))
	top.egg(Vector3(0.205, 0.05, 0.15), Vector3(0, -0.015, 0), red)
	top.egg(Vector3(0.1, 0.045, 0.075), Vector3(0.02, -0.045, 0), red.darkened(0.3))
	var low := Sculpt.new()
	low.xf = top.xf
	low.egg(Vector3(0.198, 0.045, 0.146), Vector3(0, 0.07, 0), red)
	low.egg(Vector3(0.12, 0.03, 0.09), Vector3(0, 0.1, 0), red.darkened(0.25))
	for i in 5: # Des gouttes qui débordent.
		var a := TAU * i / 5.0 + 0.4
		low.egg(Vector3(0.028, 0.05 + 0.02 * (i % 2), 0.02), Vector3(sin(a) * 0.195, 0.03, cos(a) * 0.145), red)
	var bone := Color("f7f2e6")
	low.tube([[Vector3(0, 0.05, 0), 0.036], [Vector3(0.005, 0.2, 0), 0.03], [Vector3(0.012, 0.3, 0), 0.034]], bone)
	for side: float in [-1.0, 1.0]:
		low.ball(0.047, Vector3(0.013 + side * 0.036, 0.33, 0), bone)
	_piece(top, _parts[TORSO])
	_parts.append(_hips)
	_hips.reparent(self)
	_rest.append(_rest[TORSO])
	_boxes.append(Vector3(0.36, 0.2, 0.26) * s)
	_piece(low, _hips)


## Le bas du corps, s'il est séparé du haut.
func lower() -> RigidBody3D:
	return _bodies[PELVIS] if _bodies.size() > PELVIS else null


func _physics_process(dt: float) -> void:
	if not down:
		return
	_time += dt
	if _rising:
		var f := smoothstep(0.0, 1.0, _time / 1.1)
		for i in _parts.size():
			_parts[i].transform = _from[i].interpolate_with(_rest[i], f)
		if _time >= 1.1:
			down = false
			recovered.emit()
		return
	for i in _parts.size():
		_parts[i].global_transform = _bodies[i].global_transform
	if dead:
		return
	if _held > 0.0: # Tenu, il ne se relève pas.
		_held -= dt
		_time = 0.0
		_plunge = 0.0
		for body in _bodies:
			body.sleeping = false
		_bodies[TORSO].linear_velocity = ((_held_at - _bodies[TORSO].global_position) * 7.0).limit_length(_held_fast)
		return
	var falling := -_bodies[TORSO].linear_velocity.y
	if falling < _plunge * 0.5:
		var speed := _plunge
		_plunge = 0.0
		crashed.emit(speed)
		if _bodies.is_empty(): # Mort de sa chute.
			return
	_plunge = maxf(_plunge, falling)
	var calm := _bodies[TORSO].linear_velocity.length() < 1.2
	if (_time > _lie and calm) or _time > 6.0:
		_stand_up()


## Renversé, et pas encore en train de se relever.
func limp() -> bool:
	return down and not _bodies.is_empty()


## Emmené par un gravity gun, à rappeler sans cesse.
func haul(to: Vector3, fast: float) -> void:
	_held = 0.3
	_held_at = to
	_held_fast = fast


## Lâché avec cet élan.
func fling(push: Vector3) -> void:
	_held = 0.0
	for body in _bodies:
		body.sleeping = false
		body.linear_velocity = push


## Se relève tout de suite (l'autre joueur est déjà debout chez lui).
func get_up() -> void:
	if down and not _rising and not dead:
		_stand_up()


## Annule la chute sans transition.
func reset() -> void:
	_free_bodies()
	for i in _parts.size():
		_parts[i].transform = _rest[i]
	down = false
	_rising = false


func _free_bodies() -> void:
	for joint in _joints:
		joint.queue_free()
	for body in _bodies:
		body.queue_free()
	_joints.clear()
	_bodies.clear()


func _stand_up() -> void:
	var poses: Array[Transform3D] = []
	for body in _bodies:
		poses.append(body.global_transform)
	var where := poses[TORSO].origin
	if ground.is_valid():
		where = ground.call(where)
	_flat = 0.0
	_low = 1.0
	if anchor.is_valid():
		anchor.call(where)
	else:
		var forward := -poses[TORSO].basis.z
		global_position = where
		rotation = Vector3(0, atan2(-forward.x, -forward.z), 0)
	_from.clear()
	for i in poses.size():
		_from.append(global_transform.affine_inverse() * poses[i])
	_free_bodies()
	_rising = true
	_time = 0.0
