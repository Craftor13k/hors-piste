class_name Hero
extends Rigged
## Le joueur : le modèle du propriétaire du projet (assets/joueur.glb), avec ses propres
## animations (voir Rigged).

const MODEL := "res://assets/joueur.glb"
const TALL := 1.8 ## Un peu moins d'un mètre dans Blender.
const FEET := 0.5 ## Du sol à l'origine du modèle.
const KNEE := 0.21 ## De la hanche au genou…
const FOREARM := 0.21 ## … et de l'épaule au coude, une fois à l'échelle.
const SEAT := 0.28 ## Ses jambes sont courtes : assis, on le remonte d'autant.
const PALM := 0.34 ## Du coude au creux de la main.
const HANG := 1.36 ## Des bras en croix du modèle aux bras le long du corps.
const BLEND := 0.16 ## Secondes pour passer d'un mouvement à l'autre.
const SKINS := ["res://assets/joueur_laine.jpg", "res://assets/joueur_jean.jpg", "res://assets/joueur_cuir.jpg"]
const CLOTHES := "res://assets/joueur_habits.jpg"
const SHOES := "res://assets/joueur_bottes.jpg"
const MARKS := "res://assets/joueur_motif.png" ## Les fleurs de la peau, et ce que le cuir teint…
const CLOTHES_MARKS := "res://assets/joueur_motif_habits.png" ## … des habits…
const SWEAT_MARKS := "res://assets/joueur_motif_sweat.png" ## … et du sweat.
const FLESH: Array[String] = ["Corps", "Buste", "Mains", "Pieds", "Machoire"]
## Chaque morceau : la partie du corps où il se met, et le choix qui le montre.
const WEAR := {"Bonnet": [Look.BONNET, 1], "Moufles": [Look.MOUFLES, Look.MITTS], "Gants": [Look.MOUFLES, Look.LEATHERS], "Doudoune": [Look.DOUDOUNE, Look.COAT], "Sweat": [Look.DOUDOUNE, Look.SWEAT],
	"Capuche": [Look.DOUDOUNE, Look.SWEAT], "Lunettes": [Look.LUNETTES, 1], "Verres": [Look.LUNETTES, 1], "Brindille": [Look.BRINDILLE, 1], "Bottes": [Look.BOTTES, 1]}
## La peau que ces habits cachent entièrement : elle les traverserait.
const HIDES := {"Buste": "Sweat", "Mains": "Gants", "Pieds": "Bottes"}
const SIMPLE: Array[String] = ["Lunettes", "Brindille", "Skis", "Aile"] ## En couleurs unies.
## Ce que l'armure remplace : casque, plastron, bottes.
const UNDER := {"Bonnet": 1, "Lunettes": 1, "Verres": 1, "Capuche": 3, "Doudoune": 2, "Sweat": 2, "Bottes": 8}
const LIMBS: Array[String] = ["Bassin", "Tête", "Cuisse.L", "Cuisse.R", "Bras.L", "Bras.R", "Tibia.L", "Tibia.R", "Avant-bras.L", "Avant-bras.R"]
## Mètres parcourus en un cycle, et cycles par seconde au plus.
const STEP := {"marche": 1.35, "course": 2.35}
const QUICK := 2.6
const TAKEOFF := 0.42 ## Le moment, dans les sauts, où les pieds quittent le sol.
const LANDED := 1.12
const CROUCHED := 1.05 ## Le milieu de l'animation : au plus bas.
const GAPE := 0.1745 ## Radians dont la mâchoire s'ouvre au plus, comme dans le modèle.
const DONNING := Vector2(0.27, 0.68) ## La capuche monte ou descend entre ces deux moments de son animation.
const SHROUDED := 0.47 ## La capuche assez haute pour remplacer le bonnet.
## Ce que bougent les animations de la capuche, par-dessus celle des jambes.
const UPPER: Array[String] = ["Clavicule.L", "Bras.L", "Avant-bras.L", "Main.L", "Clavicule.R", "Bras.R", "Avant-bras.R", "Main.R"]

static var _scene: PackedScene
static var _plain: Dictionary[String, Mesh] = {} ## Lunettes et brindille, en couleurs simples.

var look: Array[int] = Look.DEFAULT.duplicate()
var mouth := 0.0 ## De 0, fermée, à 1, grande ouverte : le volume de sa voix.
var hooded := false ## Capuche relevée.
var _hood := 0.0 ## Où elle en est, de 0 à 1.
var _hooding := 9.0 ## Secondes depuis qu'il a commencé à la bouger.
var _gape := 0.0
var _jaw := -1
var _cowl := -1
var _gliding := false ## Sous son deltaplane.
var _slope := 0.0 ## Secondes passées à skis.
var _model: Node3D
var _moves: AnimationPlayer
var _low_model: Node3D ## Les jambes, si le corps est coupé en deux.
var _skins: Array[MeshInstance3D] = []
var _face := Node3D.new()
var _lift := 0.0
var _puppet := false ## Vrai : c'est le jeu qui le pose, membre par membre.
var _clip := "attente"
var _at := 0.0
var _speed := 0.0
var _step := randf()
var _jumping := false
var _cuffed := false
var _driven := -10 ## Dernière image où l'on m'a fait bouger.
var _arms: Array[Array] = [[], []] ## [bras, avant-bras] imposés par le jeu, sinon [].
var _car: CarBody ## La voiture dont il tient le volant.
var _seat: Transform3D ## Sa place, dans le repère de la voiture.
var _driving := false
var _stretch: Array[float] = [1.0, 1.0] ## Ses bras courts s'allongent jusqu'au volant.
var _was: Array[Transform3D] = []
var _fade := 0.0
var _doing := ""


static func create(wanted: Array[int], skis := false) -> Hero:
	var hero := Hero.new()
	hero.look = wanted.duplicate()
	hero._assemble()
	for part in hero._skins.duplicate():
		if part.name in [&"Skis", &"Aile"]: # Ni un habit ni son corps.
			hero._skins.erase(part)
			part.visible = skis and part.name == &"Skis"
			if part.visible:
				hero._loose.append(part)
	return hero


func _assemble() -> void:
	_way = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * TALL), Vector3(0, FEET * TALL, 0))
	_model = _bring()
	_bones = _model.find_child("Skeleton3D", true, false)
	_moves = _model.find_child("AnimationPlayer", true, false)
	_moves.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for part: MeshInstance3D in _bones.find_children("*", "MeshInstance3D", true, false):
		_skins.append(part)
	_knee = KNEE
	_elbow = FOREARM
	_join(LIMBS, 0.23, HANG)
	_boxes = [Vector3(0.6, 0.44, 0.42), Vector3(0.84, 0.56, 0.7), Vector3(0.26, 0.56, 0.3), Vector3(0.26, 0.56, 0.3), Vector3(0.2, 0.62, 0.2), Vector3(0.2, 0.62, 0.2)]
	_parts[HEAD].add_child(_face)
	_face.position = Vector3(0, 0, -0.2)
	_jaw = _bones.find_bone("Mâchoire")
	_cowl = _bones.find_bone("Cagoule")
	_put_on()


## Le modèle, habillé des matières du jeu.
func _bring() -> Node3D:
	if _scene == null:
		_scene = load(MODEL)
	var model := _scene.instantiate() as Node3D
	model.transform = _way
	add_child(model)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var name := str(part.name)
		if name in SIMPLE:
			part.mesh = _colored(name, part.mesh)
		part.set_surface_override_material(0, _fabric(name))
		part.extra_cull_margin = 0.6
		part.visibility_range_end = (75.0 if Game.low_quality else 160.0) / TALL
	return model


## La matière d'un morceau, selon sa tenue.
func _fabric(name: String) -> Material:
	if name in SIMPLE:
		return LowPoly.material()
	if name == "Verres":
		return LowPoly.mirror()
	var wanted := {}
	var flowers := look[Look.FLOWERS] == 1
	if flowers:
		wanted = {"flowers": 1.0, "petal": Look.color(look, Look.PETALS)}
	if name in FLESH:
		wanted.cloth = SKINS[look[Look.SKIN]]
		if look[Look.SKIN] == Look.HIDE:
			wanted.merge({"dye": 1.0, "boost": 1.5, "tint": Look.color(look, Look.LEATHER)})
		if not wanted.is_empty():
			wanted.marks = MARKS
		var paint := Paints.texture(look[Look.PAINT])
		if paint:
			wanted.paint = paint
	elif name == "Bottes":
		wanted = {"cloth": SHOES, "dye": 0.76, "boost": 1.45, "tint": Look.color(look, Look.BOOTS)}
	elif name == "Gants":
		wanted = {"dye": 1.0, "tint": Look.color(look, Look.GLOVES)}
	elif name in ["Sweat", "Capuche"]:
		wanted.merge({"dye": 1.0, "tint": Look.color(look, Look.HOODIE)})
		if name == "Capuche":
			wanted.erase("flowers")
		elif flowers:
			wanted.marks = SWEAT_MARKS
	else:
		wanted.cloth = CLOTHES
		if flowers:
			wanted.marks = CLOTHES_MARKS
	return LowPoly.suit(wanted)


## Une autre tenue, sans refaire le personnage : une couleur qui change, une peinture
## qui arrive.
func dye(wanted: Array[int]) -> void:
	look = wanted.duplicate()
	for part in _skins:
		part.set_surface_override_material(0, _fabric(str(part.name)))
	_put_on()


## Une seule surface, avec ses couleurs dans ses sommets, comme le reste du décor.
static func _colored(name: String, from: Mesh) -> Mesh:
	if not _plain.has(name):
		_plain[name] = LowPoly.repaint(from)
	return _plain[name]


## Montre ses accessoires, sauf ceux que l'armure cache.
func _put_on() -> void:
	for part in _skins:
		var name := str(part.name)
		if WEAR.has(name):
			part.visible = _wearing(name)
		elif HIDES.has(name):
			part.visible = not _wearing(HIDES[name])
		if name in FLESH and part.get_blend_shape_count() > 0:
			for key: String in ["Bonnet", "Moufles", "Doudoune", "Bottes"]:
				# Le corps rentre sous les habits, et les pieds dans les bottes.
				part.set_blend_shape_value(part.find_blend_shape_by_name(key), 1.0 if _wearing(key) else 0.0)


func _wearing(name: String) -> bool:
	if name == "Bonnet" and _hood > SHROUDED and _wearing("Capuche"):
		return false
	return look[WEAR[name][0]] == WEAR[name][1] and _worn & UNDER.get(name, 0) == 0


func pieces() -> Array[MeshInstance3D]:
	return _skins.filter(func(part: MeshInstance3D) -> bool: return part.visible)


func head() -> Node3D:
	return _face


# --- Mouvements ---------------------------------------------------------------------

func walk(dt: float, speed: float) -> void:
	if down:
		return
	_drive()
	_speed = speed
	var low := _low < 0.9
	if _jumping:
		_at += dt
		_jumping = _at < LANDED
	if not _jumping:
		var next := "accroupi" if low else ("attente" if speed < 0.3 else ("marche" if speed < Stride.WALK_SPEED * 1.12 else "course"))
		_play(next)
		_at = CROUCHED if low else _at + dt
	_step = fposmod(_step + dt * minf(QUICK, speed / STEP["course" if _clip == "course" else "marche"]), 1.0)
	# Les bras que le jeu impose : une arme pointée, un bocal, un coup de poing.
	for i in 2:
		_parts[ARM_L + i].basis = Basis.IDENTITY
		_shins[2 + i].basis = Basis.IDENTITY
	_present()
	_punching()
	var swinging := Time.get_ticks_msec() - _swing_at < 330
	for i in 2: # 0 : le gauche, 1 : le droit. _carried commence par la main droite.
		var item := _carried[1 - i]
		var busy: bool = item in Loot.GUNS or item in [Game.JAR, Game.LIT_JAR] or (i == 1 and swinging) or (i == 0 and _carried[0] in Game.SNIPERS)
		_arms[i] = [_parts[ARM_L + i].basis, _shins[2 + i].basis] if busy else []


## Les pieds viennent de quitter le sol.
func hop() -> void:
	if down or _puppet:
		return
	_play("saut" if _speed < 0.5 else ("saut_marche" if _speed < Stride.WALK_SPEED * 1.12 else "saut_course"))
	_at = TAKEOFF - 0.06
	_jumping = true


## Glisser : l'animation l'allonge déjà, on ne fait que suivre la pente.
func lie(dt: float, flat: bool, low: bool, slope := Basis.IDENTITY) -> void:
	var fast := minf(1.0, 10.0 * dt)
	_flat = lerpf(_flat, 1.0 if flat else 0.0, fast)
	_low = lerpf(_low, 0.72 if low else 1.0, fast)
	if flat and not down:
		_drive()
		_jumping = false
		_arms = [[], []]
		if _play("glissade"):
			_at = 0.62
		_at = minf(_at + dt, 1.25)
	transform = Transform3D(Basis.IDENTITY.slerp(slope.orthonormalized(), _flat), Vector3.ZERO)


func tumble(kind: int, part: float) -> void:
	if down:
		return
	_drive()
	_jumping = false
	_arms = [[], []]
	_flat = 0.0
	if kind == Dash.ROLL:
		_play("roulade")
		_at = lerpf(0.12, 1.8, clampf(part, 0.0, 1.0))
		transform = Transform3D.IDENTITY
	else: # Un dash : le bond de sa course, penché en avant.
		_play("saut_course")
		_at = lerpf(0.5, 0.95, part)
		var much := sin(PI * clampf(part, 0.0, 1.0))
		transform = Transform3D(Basis(Vector3.RIGHT, -0.45 * much), Vector3(0, 0, 0.2 * much))


## Le jeu le pose lui-même : assis, à skis, les mains en l'air…
func pose(legs: float, arms: float) -> void:
	if down:
		return
	_lift = SEAT * clampf(legs / 0.6, 0.0, 1.0)
	_loosen()
	super(legs, arms)
	for i in 2: # Ses pieds sont gros : assis, il écarte un peu les genoux.
		_parts[LEG_L + i].rotation.y = (0.16 if i == 0 else -0.16) * clampf(legs, 0.0, 1.0)
	if is_instance_valid(_car) and _driving:
		for i in 2:
			_grab(i, _seat.affine_inverse() * _car.rim(-1.0 if i == 0 else 1.0))


func board(car: CarBody, at: Transform3D, driving: bool) -> void:
	_car = car
	_seat = at
	_driving = driving


func leave() -> void:
	super()
	_car = null


## Le bras se plie, coude vers le bas, pour que la main soit là (dans mon repère).
func _grab(i: int, goal: Vector3) -> void:
	var from := _parts[ARM_L + i].position
	var way := goal - from
	_stretch[i] = clampf(way.length() / (0.97 * (FOREARM + PALM)), 1.0, 1.7)
	var upper := FOREARM * _stretch[i]
	var lower := PALM * _stretch[i]
	var far := clampf(way.length(), 0.08, upper + lower - 0.001)
	var bend := acos(clampf((upper * upper + far * far - lower * lower) / (2.0 * upper * far), -1.0, 1.0))
	var pole := Vector3(-0.6 if i == 0 else 0.6, -1.0, 0.2)
	var out := way.normalized().rotated(way.cross(pole).normalized(), bend)
	var top := Basis(Quaternion(Vector3.DOWN, out))
	_parts[ARM_L + i].basis = top
	_shins[2 + i].position = Vector3.DOWN * upper
	_shins[2 + i].basis = top.inverse() * Basis(Quaternion(Vector3.DOWN, (goal - from - out * upper).normalized()))


func headless(on: bool) -> void:
	_bones.set_bone_pose_scale(_ids[HEAD], Vector3.ONE * (0.001 if on else 1.0))
	for part in _skins:
		if part.name in [&"Bonnet", &"Lunettes", &"Verres", &"Brindille", &"Capuche"]:
			part.visible = _wearing(part.name) and not on
		elif part.name == &"Machoire":
			part.visible = not on
	for piece in _armor:
		if piece.get_parent() == _parts[HEAD]:
			piece.visible = not on


func dangle() -> void:
	super()
	_lift = 0.0


func cuff() -> void:
	_cuffed = true
	if not _puppet:
		_loosen()
	super()
	for i in 2:
		_parts[ARM_L + i].rotation = Vector3(0.95, 0, 0.62 if i == 0 else -0.62)
		_shins[2 + i].rotation.x = 0.35
	(get_node("Cuffs") as Node3D).position = _parts[TORSO].position + Vector3(0, 0.12, -0.52)


func uncuff() -> void:
	_cuffed = false
	super()


## Salut de la main, dans le menu.
func greet(on: bool, dt: float) -> void:
	if down:
		return
	_drive()
	_play("coucou" if on else "attente")
	_at += dt


## Sur les skis : il s'élance, descend, et chasse la neige quand il freine.
func ski(dt: float, braking: bool) -> void:
	if down:
		return
	_drive()
	_jumping = false
	_arms = [[], []]
	if _clip not in ["ski_depart", "ski", "ski_frein"]:
		_play("ski_depart")
	elif braking:
		if _play("ski_frein"):
			_at = 0.25
		_at = minf(_at, 0.7) # Il reste en chasse-neige tant qu'il freine.
	elif _clip == "ski_frein" or _at > 1.05:
		_play("ski")
	_at += dt


## Suspendu à son deltaplane, que montre show_wing. since : secondes depuis l'envol.
func fly(dt: float, since: float, landing := false) -> void:
	if down:
		return
	_drive()
	_jumping = false
	_arms = [[], []]
	_play("atterrissage" if landing else ("envol" if since < 1.4 else "vol"))
	_at += dt


## Le deltaplane de son modèle, tenu à deux mains.
func show_wing(on: bool) -> void:
	_gliding = on
	wing().visible = on


func wing() -> MeshInstance3D:
	return _bones.find_child("Aile", true, false)


## Met ou enlève sa capuche ; at_once : sans le geste.
func hood(on: bool, at_once := false) -> void:
	if on == hooded:
		return
	hooded = on
	_hooding = 9.0 if at_once else 0.0


func can_hood() -> bool:
	return _wearing("Capuche")


func _drive() -> void:
	_driven = Engine.get_process_frames()
	_puppet = false
	_lift = 0.0


## Les membres reviennent au repos, prêts à être posés.
func _loosen() -> void:
	_puppet = true
	_jumping = false
	_driven = Engine.get_process_frames()
	for i in LOW:
		_parts[i].transform = _rest[i].translated(Vector3.UP * _lift)
	_stretch = [1.0, 1.0]
	for i in 4:
		_shins[i].transform = Transform3D(Basis.IDENTITY, Vector3.DOWN * (KNEE if i < 2 else FOREARM))


## Vrai si l'animation vient de changer.
func _play(clip: String) -> bool:
	if _clip == clip:
		return false
	_clip = clip
	_at = 0.0
	return true


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	var far := false
	var eyes := get_viewport().get_camera_3d()
	if eyes and not down:
		far = eyes.global_position.distance_squared_to(global_position) > 1600.0
	if far and (Engine.get_process_frames() + _turn) % 3 != 0:
		return
	if Engine.get_process_frames() - _driven > 1 and not down and not _puppet:
		_at += dt # Personne ne le fait bouger : il respire.
	_settle(dt * (3.0 if far else 1.0))


## Pose les os, puis range les membres dessus.
func _settle(dt: float) -> void:
	var doing := "jeu" if down or _puppet else _clip
	if doing != _doing:
		# D'un mouvement à l'autre en douceur, sauf en tombant.
		_was.clear()
		if not _doing.is_empty() and not down:
			_was = _pose()
		_fade = 1.0
		_doing = doing
	if down or _puppet:
		_from_limbs(_bones, TORSO, range(1, LIMBS.size()))
		for i in 2:
			var hand := _bones.find_bone("Main.L" if i == 0 else "Main.R")
			_bones.set_bone_pose_position(hand, _bones.get_bone_rest(hand).origin * _stretch[i])
		if _low_bones:
			_from_limbs(_low_bones, PELVIS, [LEG_L, LEG_R, LOW, LOW + 1])
	else:
		_animate()
	if _fade > 0.0 and not _was.is_empty():
		_fade -= dt / (0.09 if _jumping else BLEND)
		var much := smoothstep(0.0, 1.0, _fade)
		for bone in _was.size():
			var now := _bones.get_bone_pose(bone)
			_bones.set_bone_pose_position(bone, now.origin.lerp(_was[bone].origin, much))
			_bones.set_bone_pose_rotation(bone, now.basis.get_rotation_quaternion().slerp(_was[bone].basis.get_rotation_quaternion(), much))
	if not down and not _puppet:
		_don(dt)
		_follow()
	else:
		_hooding += dt
	_dress_head(dt)


## Ses mains prennent la capuche, quoi que fassent ses jambes.
func _don(dt: float) -> void:
	_hooding += dt
	var clip := "capuche_plus" if hooded else "capuche_moins"
	var long := _moves.get_animation(clip).length
	if _hooding >= long or not can_hood():
		return
	var before := _pose()
	_seek(clip, _hooding)
	var much := smoothstep(0.0, 0.15, _hooding) * smoothstep(0.0, 0.2, long - _hooding)
	for bone in before.size():
		var part := much if _bones.get_bone_name(bone) in UPPER else 0.0
		_bones.set_bone_pose_position(bone, before[bone].origin.lerp(_bones.get_bone_pose_position(bone), part))
		_bones.set_bone_pose_rotation(bone, before[bone].basis.get_rotation_quaternion().slerp(_bones.get_bone_pose_rotation(bone), part))


## La capuche et la mâchoire, que n'anime aucun mouvement.
func _dress_head(dt: float) -> void:
	var goal := 1.0 if hooded else 0.0
	var much := smoothstep(DONNING.x, DONNING.y, _hooding)
	var was := _hood
	_hood = much if hooded else 1.0 - much
	if _hooding > 2.0:
		_hood = goal
	if was != _hood or _hooding < 2.0:
		for part in _skins:
			if part.name == &"Capuche":
				part.set_blend_shape_value(part.find_blend_shape_by_name("Relevee"), _hood)
				part.set_blend_shape_value(part.find_blend_shape_by_name("Soulevee"), 4.0 * _hood * (1.0 - _hood))
		if (was > SHROUDED) != (_hood > SHROUDED):
			_put_on()
			if _bones.get_bone_pose_scale(_ids[HEAD]).x < 0.5:
				headless(true)
	if _hood > 0.0 and can_hood():
		var chest := _bones.get_bone_parent(_cowl)
		var stay := _bones.get_bone_global_pose(chest) * _bones.get_bone_global_rest(chest).affine_inverse()
		var skull := _bones.get_bone_global_pose(_ids[HEAD])
		var turn := Transform3D(skull.basis.orthonormalized(), skull.origin) * _bones.get_bone_global_rest(_ids[HEAD]).affine_inverse()
		var local := _bones.get_bone_global_pose(chest).affine_inverse() * stay.interpolate_with(turn, 0.67 * _hood) * _bones.get_bone_global_rest(_cowl)
		_bones.set_bone_pose_position(_cowl, local.origin)
		_bones.set_bone_pose_rotation(_cowl, local.basis.get_rotation_quaternion())
	# La bouche s'ouvre vite et se referme un peu moins vite.
	var open := clampf(mouth, 0.0, 1.0)
	_gape = lerpf(_gape, open, minf(1.0, dt * (28.0 if open > _gape else 14.0)))
	var hinge := _bones.get_bone_global_rest(_ids[HEAD]).basis.inverse() * Vector3.RIGHT
	_bones.set_bone_pose_rotation(_jaw, Quaternion(hinge.normalized(), GAPE * _gape) * _bones.get_bone_rest(_jaw).basis.get_rotation_quaternion())


func _seek(clip: String, at: float) -> void:
	if _moves.current_animation != clip:
		_moves.play(clip)
	_moves.seek(at, true)


func _animate() -> void:
	var long := _moves.get_animation(_clip).length
	match _clip:
		"marche", "course":
			_seek(_clip, _step * long)
		"attente", "coucou", "ski", "vol":
			_seek(_clip, fposmod(_at, long))
		_:
			_seek(_clip, clampf(_at, 0.0, long))
	if _clip.begins_with("saut"): # C'est le jeu qui le fait monter.
		_bones.set_bone_pose_position(0, _bones.get_bone_rest(0).origin)
	elif _clip == "accroupi" and _speed > 0.2:
		_creep()
	for i in 2:
		if not _arms[i].is_empty():
			_aim_arm(i)


## Marcher accroupi : les jambes de sa marche, repliées, et les pieds au sol.
func _creep() -> void:
	var legs: Array[int] = []
	for name: String in ["Cuisse.L", "Tibia.L", "Pied.L", "Cuisse.R", "Tibia.R", "Pied.R"]:
		legs.append(_bones.find_bone(name))
	var bent := legs.map(func(bone: int) -> Quaternion: return _bones.get_bone_pose_rotation(bone))
	var hips := _bones.get_bone_pose_position(_ids[TORSO])
	var chest := _pose()
	_seek("marche", _step * _moves.get_animation("marche").length)
	var strode := legs.map(func(bone: int) -> Quaternion: return _bones.get_bone_pose_rotation(bone))
	for bone in chest.size():
		if bone not in legs:
			_bones.set_bone_pose_position(bone, chest[bone].origin)
			_bones.set_bone_pose_rotation(bone, chest[bone].basis.get_rotation_quaternion())
	for i in legs.size():
		_bones.set_bone_pose_rotation(legs[i], (bent[i] as Quaternion).slerp(strode[i], 0.6))
	var lowest := INF
	for name: String in ["Orteils.L", "Orteils.R"]:
		lowest = minf(lowest, _bones.get_bone_global_pose(_bones.find_bone(name)).origin.y)
	var ground := _bones.get_bone_global_rest(_bones.find_bone("Orteils.L")).origin.y
	_bones.set_bone_pose_position(_ids[TORSO], hips)
	_bones.set_bone_pose_position(0, _bones.get_bone_rest(0).origin + Vector3.UP * (ground - lowest))


## Un bras levé par le jeu, à partir de l'épaule où l'animation l'a mise.
func _aim_arm(i: int) -> void:
	var limb := ARM_L + i
	var up: Transform3D = Transform3D(_arms[i][0], (_way * _bones.get_bone_global_pose(_ids[limb])).origin)
	var low := up * Transform3D(_arms[i][1], Vector3.DOWN * FOREARM)
	_place(_bones, _ids[limb], up * _grip[limb], _bones.get_bone_global_pose(_bones.get_bone_parent(_ids[limb])))
	_place(_bones, _ids[limb + 4], low * _grip[limb + 4], _bones.get_bone_global_pose(_ids[limb]))


# --- Ragdoll, armure, contour ---------------------------------------------------------

func knock(impulse: Vector3, cut := false) -> void:
	if not down and is_inside_tree():
		_lift = 0.0
		if not _puppet:
			_settle(0.0)
		_puppet = false
		_jumping = false
	super(impulse, cut)


func reset() -> void:
	super()
	_doing = ""


## Coupé en deux : le même corps deux fois, l'un sans jambes, l'autre sans buste.
func _halve() -> void:
	_scale = 1.4
	super()
	_scale = 1.0
	_low_model = _bring()
	_low_bones = _low_model.find_child("Skeleton3D", true, false)
	_low_model.find_child("AnimationPlayer", true, false).queue_free()
	for part: MeshInstance3D in _low_bones.find_children("*", "MeshInstance3D", true, false):
		if part.name in [&"Corps", &"Bottes", &"Pieds"]:
			_skins.append(part)
		else:
			part.visible = false
	_put_on()
	_low_bones.set_bone_pose_scale(_low_bones.find_bone("Colonne"), Vector3.ONE * 0.001)
	for name: String in ["Cuisse.L", "Cuisse.R"]:
		_bones.set_bone_pose_scale(_bones.find_bone(name), Vector3.ONE * 0.001)


## L'armure de Figure, agrandie à ses proportions.
func _forge(mask: int) -> void:
	super(mask)
	for piece in _armor:
		var on := piece.get_parent()
		if on == _parts[HEAD]:
			piece.transform = Transform3D(Basis.from_scale(Vector3(2.32, 1.62, 2.1)), Vector3(0, -0.16, 0.0))
		elif on == _parts[TORSO]:
			piece.transform = Transform3D(Basis.from_scale(Vector3(1.28, 0.72, 1.3)), Vector3(0, -0.03, 0))
		elif on in [_parts[LEG_L], _parts[LEG_R]]:
			piece.scale = Vector3(1.05, 0.5, 1.1)
		else:
			piece.transform = Transform3D(Basis.from_scale(Vector3(1.45, 0.72, 1.3)), Vector3(0, 0.0, -0.02))
	_put_on()
