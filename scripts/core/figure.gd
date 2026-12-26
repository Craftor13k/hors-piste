class_name Figure
extends Node3D
## Personnages low-poly articulés (visage vers -Z). Un personnage bousculé
## devient un ragdoll physique, puis se relève tout seul.

signal recovered
signal crashed(speed: float) ## Renversé, il vient de heurter le sol, en m/s.

const HAIR := Color("4a2f1f")
const JAR_ARM := 1.15 ## Angle du bras qui tient un bocal.

enum { TORSO, HEAD, LEG_L, LEG_R, ARM_L, ARM_R }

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
var _build: Array[LowPoly] = []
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
	f._body(coat, pants, hat, 1.0)
	if with_skis:
		f._build[HEAD].box(Vector3(0.34, 0.1, 0.08), Vector3(0, 0.06, -0.17), Color("18202e"))
		f._build[HEAD].box(Vector3(0.28, 0.07, 0.04), Vector3(0, 0.06, -0.21), Color("f2a53a"))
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
	gear.box(Vector3(0.42, 0.55, 0.22), Vector3(0, 0.36, 0.33), bag)
	gear.box(Vector3(0.34, 0.2, 0.08), Vector3(0, 0.26, 0.47), bag.darkened(0.2))
	gear.cyl(0.09, 0.09, 0.5, Vector3(0, 0.7, 0.33), Color("5b3fa8"), 6, Vector3(0, 0, PI / 2))
	for side: float in [-0.15, 0.15]:
		gear.box(Vector3(0.06, 0.5, 0.03), Vector3(side, 0.36, -0.27), Color("2f3b18"))
	f._finish()
	if skis:
		for i in [LEG_L, LEG_R]:
			var lp := LowPoly.new()
			f._add_skis(hat, lp)
			f._loose.append(lp.node(f._parts[i]))
	return f


## Le Père Noël du jeu : voûté, houppelande bordeaux rapiécée, yeux luisants.
static func santa() -> Figure:
	var f := Figure.new()
	var red := Color("7d1420")
	var fur := Color("c9c6bd")
	f._body(red, Color("3a1016"), red, 1.18)
	var lp := f._build[TORSO]
	lp.ball(0.44, Vector3(0, 0.22, -0.08), red, Vector3(1.0, 0.95, 0.95))
	lp.cyl(0.42, 0.48, 0.13, Vector3(0, 0.02, -0.06), Color("1b1512"), 9)
	lp.box(Vector3(0.17, 0.15, 0.05), Vector3(0, 0.03, -0.53), Color("b8892f"))
	lp.cyl(0.36, 0.56, 0.42, Vector3(0, -0.25, 0), red.darkened(0.2), 9)
	for i in 9:
		var a := TAU * i / 9.0
		lp.rock(0.11, Vector3(sin(a) * 0.54, -0.46, cos(a) * 0.54), fur, i, Vector3.ONE, fur)
	lp.box(Vector3(0.2, 0.18, 0.04), Vector3(0.18, 0.32, -0.48), Color("4b5a3c"), Vector3(0, -0.3, 0.2))
	lp.box(Vector3(0.16, 0.2, 0.04), Vector3(-0.22, -0.2, -0.5), Color("5a4630"), Vector3(0.2, 0.3, -0.15))
	lp.rock(0.4, Vector3(0.12, 0.55, 0.42), Color("5a4630"), 3.0, Vector3(1, 1.2, 0.8), Color("6b553b"))
	for i in 3:
		lp.ball(0.05, Vector3(-0.3 + i * 0.3, 0.02, -0.5), Color("d8a93a"))
	var head := f._build[HEAD]
	head.cyl(0.25, 0.03, 0.62, Vector3(0, -0.22, -0.13), fur, 7)
	head.cyl(0.13, 0.02, 0.5, Vector3(0.12, -0.24, -0.2), fur.darkened(0.1), 5, Vector3(0, 0, 0.25))
	head.box(Vector3(0.3, 0.06, 0.08), Vector3(0, 0.02, -0.24), fur, Vector3(0, 0, 0.05))
	head.cyl(0.0, 0.2, 0.5, Vector3(0.12, 0.46, 0.08), red, 7, Vector3(0.3, 0, -0.5))
	head.ball(0.09, Vector3(0.27, 0.64, 0.15), fur)
	f._finish()
	var eyes := LowPoly.new()
	for side: float in [-0.09, 0.09]:
		eyes.box(Vector3(0.065, 0.04, 0.03), Vector3(side, 0.1, -0.25), Color("ffd23c"))
	eyes.node(f._parts[HEAD], Vector3.ZERO, "glow")
	return f


func _body(coat: Color, pants: Color, hat: Color, s: float) -> void:
	_scale = s
	for i in 6:
		_build.append(LowPoly.new())
	var hips := Vector3(0, 0.9, 0) * s
	_rest = [
		Transform3D(Basis.IDENTITY, hips),
		Transform3D(Basis.IDENTITY, Vector3(0, 1.66, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(-0.13, 0.88, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(0.13, 0.88, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(-0.33, 1.46, 0) * s),
		Transform3D(Basis.IDENTITY, Vector3(0.33, 1.46, 0) * s),
	]
	_boxes = [Vector3(0.5, 0.62, 0.34) * s, Vector3(0.34, 0.36, 0.34) * s,
		Vector3(0.2, 0.82, 0.22) * s, Vector3(0.2, 0.82, 0.22) * s,
		Vector3(0.15, 0.62, 0.17) * s, Vector3(0.15, 0.62, 0.17) * s]
	var torso := _build[TORSO]
	torso.cyl(0.25 * s, 0.3 * s, 0.56 * s, Vector3(0, 0.31, 0) * s, coat, 8)
	torso.cyl(0.31 * s, 0.32 * s, 0.09 * s, Vector3(0, 0.03, 0) * s, coat.darkened(0.35), 8)
	torso.cyl(0.14 * s, 0.25 * s, 0.1 * s, Vector3(0, 0.63, 0) * s, coat.lightened(0.12), 8)
	torso.box(Vector3(0.035, 0.52, 0.03) * s, Vector3(0, 0.32, -0.265) * s, coat.darkened(0.5))
	for side: float in [-0.14, 0.14]:
		torso.box(Vector3(0.12, 0.03, 0.03) * s, Vector3(side, 0.16, -0.27) * s, coat.darkened(0.45))
	torso.cyl(0.15 * s, 0.17 * s, 0.1 * s, Vector3(0, 0.68, 0) * s, hat.lightened(0.25), 7)
	var head := _build[HEAD]
	head.ball(0.19 * s, Vector3(0, 0.02, 0) * s, skin, Vector3(0.95, 1.1, 1.0))
	head.box(Vector3(0.05, 0.06, 0.07) * s, Vector3(0, 0, -0.19) * s, skin.darkened(0.1))
	for side: float in [-0.07, 0.07]:
		head.box(Vector3(0.035, 0.04, 0.02) * s, Vector3(side, 0.05, -0.18) * s, Color("1d1a1a"))
	head.box(Vector3(0.1, 0.018, 0.02) * s, Vector3(0, -0.08, -0.175) * s, Color("8a4a3c"))
	match headwear:
		1:
			head.ball(0.235, Vector3(0, 0.1, 0.03), hat, Vector3(1.0, 0.92, 1.08))
			head.box(Vector3(0.36, 0.1, 0.08), Vector3(0, 0.09, -0.19), Color("18202e"))
			head.box(Vector3(0.3, 0.07, 0.04), Vector3(0, 0.09, -0.23), Color("f2a53a"))
		2:
			head.cyl(0.13, 0.205, 0.17, Vector3(0, 0.18, 0), hat, 9)
			head.box(Vector3(0.28, 0.03, 0.2), Vector3(0, 0.11, -0.25), hat.darkened(0.25))
		3:
			head.ball(0.205, Vector3(0, 0.1, 0.04), HAIR, Vector3(1.0, 0.85, 1.0))
			for i in 5:
				head.rock(0.09, Vector3(-0.14 + i * 0.07, 0.21, -0.08 + 0.03 * (i % 2)), HAIR, i, Vector3.ONE, HAIR)
		_:
			head.cyl(0.21 * s, 0.215 * s, 0.09 * s, Vector3(0, 0.13, 0) * s, hat.lightened(0.3), 9)
			head.cyl(0.07 * s, 0.2 * s, 0.16 * s, Vector3(0, 0.24, 0) * s, hat, 9)
			head.ball(0.06 * s, Vector3(0, 0.35, 0) * s, hat.lightened(0.45))
	for i in [LEG_L, LEG_R]:
		_build[i].cyl(0.115 * s, 0.09 * s, 0.68 * s, Vector3(0, -0.34, 0) * s, pants, 7)
		_build[i].box(Vector3(0.19, 0.24, 0.2) * s, Vector3(0, -0.7, 0) * s, pants.darkened(0.45))
		_build[i].box(Vector3(0.18, 0.1, 0.32) * s, Vector3(0, -0.82, -0.05) * s, Color("23262e"))
	for i in [ARM_L, ARM_R]:
		_build[i].cyl(0.095 * s, 0.075 * s, 0.54 * s, Vector3(0, -0.26, 0) * s, coat, 7)
		_build[i].cyl(0.09 * s, 0.09 * s, 0.05 * s, Vector3(0, -0.5, 0) * s, coat.darkened(0.4), 7)
		_build[i].ball(0.085 * s, Vector3(0, -0.59, 0) * s, hat.darkened(0.35))


func _add_skis(color: Color, lp: LowPoly = null) -> void:
	for i in [LEG_L, LEG_R]:
		var leg := lp if lp else _build[i]
		leg.box(Vector3(0.11, 0.035, 1.6), Vector3(0, -0.87, -0.1), color)
		leg.box(Vector3(0.11, 0.035, 0.26), Vector3(0, -0.81, -1.0), color.lightened(0.2), Vector3(0.5, 0, 0))
		if lp:
			return


## Skis d'un joueur, qu'il chausse et quitte à volonté.
func show_skis(on: bool) -> void:
	for ski in _loose:
		ski.visible = on


func _add_poles() -> void:
	for i in [ARM_L, ARM_R]:
		_build[i].cyl(0.014, 0.014, 1.05, Vector3(0, -0.7, 0.42), Color("3a4150"), 4, Vector3(-1.0, 0, 0))


func _finish() -> void:
	for i in _build.size():
		var part := _build[i].node(self)
		part.transform = _rest[i]
		part.visibility_range_end = 75.0 if Game.low_quality else 160.0
		_parts.append(part)
	_build.clear()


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
	for part in _parts:
		(part as MeshInstance3D).material_overlay = material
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
	for piece: MeshInstance3D in _parts + _armor + _loose:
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
		# La crosse du sniper vient contre l'épaule.
		prop.transform = Transform3D(turn.scaled_local(Vector3.ONE * size), Vector3(0, -0.5 if item == Game.SNIPER else -0.62, 0))
		_parts[ARM_R - i].add_child(prop)
		_props[i] = prop
		veil(prop, _misty)


## Une arme se tient pointée, un bocal devant soi.
func _present() -> void:
	for i in 2:
		_parts[ARM_R - i].rotation.y = 0.0
		if _carried[i] in Loot.GUNS:
			_parts[ARM_R - i].rotation.x = PI / 2 + aim
		elif _carried[i] in [Game.JAR, Game.LIT_JAR]:
			_parts[ARM_R - i].rotation.x = JAR_ARM
	if _carried[0] == Game.SNIPER: # Trop long pour une seule main.
		var kick := 0.2 * maxf(0.0, 1.0 - (Time.get_ticks_msec() - _kicked) / 280.0)
		_parts[ARM_R].rotation.x += kick
		_parts[ARM_L].rotation.x = PI / 2 + aim - 0.1 + kick
		_parts[ARM_L].rotation.y = -0.8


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
	return _parts[ARM_R].global_transform * Vector3(0, -0.6, 0)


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
	var trim := Color("e0ad45")
	if mask & 1:
		var lp := LowPoly.new()
		lp.ball(0.26, Vector3(0, 0.12, 0.02), steel, Vector3(1.0, 0.9, 1.05))
		lp.box(Vector3(0.05, 0.1, 0.5), Vector3(0, 0.34, 0.02), trim)
		lp.box(Vector3(0.38, 0.05, 0.1), Vector3(0, 0.14, -0.23), trim)
		_armor.append(lp.node(_parts[HEAD]))
	if mask & 2:
		var lp := LowPoly.new()
		lp.cyl(0.31, 0.34, 0.5, Vector3(0, 0.34, 0), steel, 8)
		lp.box(Vector3(0.08, 0.44, 0.04), Vector3(0, 0.36, -0.32), trim)
		for side: float in [-0.33, 0.33]:
			lp.ball(0.13, Vector3(side, 0.58, 0), steel.lightened(0.15), Vector3(1.0, 0.8, 1.1))
		_armor.append(lp.node(_parts[TORSO]))
	for leg in [LEG_L, LEG_R]:
		if mask & 4:
			var lp := LowPoly.new()
			lp.cyl(0.14, 0.115, 0.52, Vector3(0, -0.28, 0), steel, 7)
			lp.box(Vector3(0.12, 0.11, 0.05), Vector3(0, -0.42, -0.12), trim)
			_armor.append(lp.node(_parts[leg]))
		if mask & 8:
			var lp := LowPoly.new()
			lp.box(Vector3(0.23, 0.26, 0.24), Vector3(0, -0.69, 0), steel)
			lp.box(Vector3(0.22, 0.13, 0.36), Vector3(0, -0.81, -0.05), steel.darkened(0.15))
			lp.box(Vector3(0.24, 0.04, 0.25), Vector3(0, -0.57, 0), trim)
			_armor.append(lp.node(_parts[leg]))


## Salut de la main, dans le menu.
func greet(on: bool, dt: float) -> void:
	var goal := 2.55 + 0.4 * sin(Time.get_ticks_msec() * 0.011) if on else 0.0
	_parts[ARM_R].rotation.z = lerpf(_parts[ARM_R].rotation.z, goal, minf(1.0, 10.0 * dt))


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
		for part in _parts:
			var mesh := (part as MeshInstance3D).mesh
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
	var under := Basis.IDENTITY.slerp(slope.orthonormalized(), _flat)
	var turned := under * Basis(Vector3.RIGHT, 1.32 * _flat)
	# On bascule autour des hanches : les pieds avancent, la tête recule.
	transform = Transform3D(turned * Basis.from_scale(Vector3(1.0, _low, 1.0)), under * Vector3(0, 0.2, -0.85) * _flat)


## Position fixe : angles (jambes, bras) en radians.
func pose(legs: float, arms: float) -> void:
	if down:
		return
	for i in range(LEG_L, ARM_R + 1):
		_parts[i].rotation.x = legs if i <= LEG_R else arms
	_present()
	_punching()


# --- Ragdoll --------------------------------------------------------------

## Projette le personnage. Sans effet s'il est déjà au sol.
func knock(impulse: Vector3) -> void:
	if down or not is_inside_tree():
		return
	down = true
	_rising = false
	_time = 0.0
	_held = 0.0
	_plunge = 0.0
	_lie = randf_range(2.0, 3.4)
	var masses := [30.0, 5.0, 9.0, 9.0, 4.0, 4.0]
	for i in _parts.size():
		var body := RigidBody3D.new()
		body.top_level = true
		body.collision_layer = 4
		body.collision_mask = 1
		body.mass = masses[i]
		body.angular_damp = 1.6
		body.linear_damp = 0.15
		body.continuous_cd = true
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = _boxes[i]
		shape.shape = box
		shape.position.y = _boxes[i].y * (0.5 if i == TORSO else (0.0 if i == HEAD else -0.5))
		body.add_child(shape)
		add_child(body)
		body.global_transform = _parts[i].global_transform.orthonormalized()
		body.linear_velocity = impulse * randf_range(0.85, 1.15) * (1.25 if i <= HEAD else 0.8)
		body.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-2, 2), randf_range(-3, 3))
		_bodies.append(body)
	for i in range(HEAD, _bodies.size()):
		var joint := ConeTwistJoint3D.new()
		add_child(joint)
		var anchor := _parts[i].global_position
		if i == HEAD:
			anchor -= global_basis.y * 0.18 * _scale
		joint.global_position = anchor
		joint.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, 0.45 if i == HEAD else 1.15)
		joint.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, 0.4)
		joint.node_a = joint.get_path_to(_bodies[TORSO])
		joint.node_b = joint.get_path_to(_bodies[i])
		_joints.append(joint)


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
