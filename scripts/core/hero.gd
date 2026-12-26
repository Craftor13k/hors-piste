class_name Hero
extends Figure
## Le joueur : le modèle du propriétaire du projet (assets/joueur.glb), avec ses propres
## animations. Il se range par-dessus Figure, dont il garde les membres simples, devenus
## invisibles : ils suivent les os quand une animation joue, et les os les suivent quand
## c'est le jeu qui le pose (assis, menotté, en ragdoll) ou qui lève un bras armé.

const MODEL := "res://assets/joueur.glb"
const TALL := 1.8 ## Un peu moins d'un mètre dans Blender.
const FEET := 0.5 ## Du sol à l'origine du modèle.
const KNEE := 0.21 ## De la hanche au genou…
const FOREARM := 0.21 ## … et de l'épaule au coude, une fois à l'échelle.
const SEAT := 0.28 ## Ses jambes sont courtes : assis, on le remonte d'autant.
const PALM := 0.34 ## Du coude au creux de la main.
const HANG := 1.36 ## Des bras en croix du modèle aux bras le long du corps.
const BLEND := 0.16 ## Secondes pour passer d'un mouvement à l'autre.
const SKINS := ["res://assets/joueur_laine.jpg", "res://assets/joueur_jean.jpg"]
const CLOTHES := "res://assets/joueur_habits.jpg"
const WEAR := {"Bonnet": Look.BONNET, "Moufles": Look.MOUFLES, "Doudoune": Look.DOUDOUNE, "Lunettes": Look.LUNETTES, "Brindille": Look.BRINDILLE, "Bottes": Look.BOTTES}
## Ce que l'armure remplace : casque, plastron, bottes.
const UNDER := {"Bonnet": 1, "Lunettes": 1, "Doudoune": 2, "Bottes": 8}
const LIMBS: Array[String] = ["Bassin", "Tête", "Cuisse.L", "Cuisse.R", "Bras.L", "Bras.R", "Tibia.L", "Tibia.R", "Avant-bras.L", "Avant-bras.R"]
## Mètres parcourus en un cycle, et cycles par seconde au plus.
const STEP := {"marche": 1.35, "course": 2.35}
const QUICK := 2.6
const TAKEOFF := 0.42 ## Le moment, dans les sauts, où les pieds quittent le sol.
const LANDED := 1.12
const CROUCHED := 1.05 ## Le milieu de l'animation : au plus bas.

static var _scene: PackedScene
static var _plain: Dictionary[String, Mesh] = {} ## Lunettes et brindille, en couleurs simples.

var look: Array[int] = Look.DEFAULT.duplicate()
var _model: Node3D
var _bones: Skeleton3D
var _moves: AnimationPlayer
var _low_model: Node3D ## Les jambes, si le corps est coupé en deux.
var _low_bones: Skeleton3D
var _skins: Array[MeshInstance3D] = []
var _face := Node3D.new()
var _ids: Array[int] = [] ## L'os de chaque membre.
var _grip: Array[Transform3D] = [] ## De chaque membre à son os.
var _way: Transform3D ## Du squelette à moi.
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
	if skis:
		for i in 2:
			var lp := Sculpt.new()
			hero._add_skis(Color("1fc7b6"), lp)
			var ski := hero._piece(lp, hero._shins[i])
			ski.position.y = 0.885 - SHIN - 0.355
			hero._loose.append(ski)
	return hero


func _assemble() -> void:
	_way = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * TALL), Vector3(0, FEET * TALL, 0))
	_model = _bring()
	_bones = _model.find_child("Skeleton3D", true, false)
	_moves = _model.find_child("AnimationPlayer", true, false)
	_moves.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for part: MeshInstance3D in _bones.find_children("*", "MeshInstance3D", true, false):
		_skins.append(part)
	var spots: Array[Vector3] = []
	for name in LIMBS:
		_ids.append(_bones.find_bone(name))
		spots.append(_way * _bones.get_bone_global_rest(_ids[-1]).origin)
	spots[HEAD].y += 0.23 # Le milieu de sa tête plutôt que son cou.
	for i in LOW:
		_rest.append(Transform3D(Basis.IDENTITY, spots[i]))
		var part := _proxy(self)
		part.transform = _rest[i]
		_parts.append(part)
	_boxes = [Vector3(0.6, 0.44, 0.42), Vector3(0.84, 0.56, 0.7), Vector3(0.26, 0.56, 0.3), Vector3(0.26, 0.56, 0.3), Vector3(0.2, 0.62, 0.2), Vector3(0.2, 0.62, 0.2)]
	for i in 4:
		var low := _proxy(_parts[LEG_L + i])
		low.position.y = -KNEE if i < 2 else -FOREARM
		_shins.append(low)
	_hips = _proxy(_parts[TORSO])
	_parts[HEAD].add_child(_face)
	_face.position = Vector3(0, 0, -0.2)
	for i in LIMBS.size():
		var from := _way * _bones.get_bone_global_rest(_ids[i])
		var shoulder := ARM_L + (i - LOW - 2) if i >= LOW + 2 else i
		if shoulder in [ARM_L, ARM_R]:
			var turn := Basis(Vector3.BACK, HANG if shoulder == ARM_L else -HANG)
			var pivot := _rest[shoulder].origin
			from = Transform3D(turn, pivot - turn * pivot) * from
		_grip.append(_home(i).affine_inverse() * from)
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
		if name in ["Lunettes", "Brindille"]:
			part.mesh = _colored(name, part.mesh)
		part.set_surface_override_material(0, LowPoly.material() if name in ["Lunettes", "Brindille"] else LowPoly.cloth(SKINS[look[Look.SKIN]] if name == "Corps" else CLOTHES))
		part.extra_cull_margin = 0.6
		part.visibility_range_end = (75.0 if Game.low_quality else 160.0) / TALL
	return model


## Une seule surface, avec ses couleurs dans ses sommets, comme le reste du décor.
static func _colored(name: String, from: Mesh) -> Mesh:
	if not _plain.has(name):
		_plain[name] = LowPoly.repaint(from)
	return _plain[name]


func _proxy(parent: Node3D) -> MeshInstance3D:
	var limb := MeshInstance3D.new()
	parent.add_child(limb)
	return limb


## La place d'un membre au repos, dans mon repère.
func _home(i: int) -> Transform3D:
	if i < LOW:
		return _rest[i]
	return _rest[LEG_L + i - LOW] * Transform3D(Basis.IDENTITY, Vector3.DOWN * (KNEE if i < LOW + 2 else FOREARM))


## Montre ses accessoires, sauf ceux que l'armure cache.
func _put_on() -> void:
	for part in _skins:
		var name := str(part.name)
		if WEAR.has(name):
			part.visible = _wearing(name)
	for body in _skins:
		if body.name == &"Corps":
			for name: String in ["Bonnet", "Moufles", "Doudoune", "Bottes"]:
				# Le corps rentre sous les habits, et les pieds dans les bottes.
				body.set_blend_shape_value(body.find_blend_shape_by_name(name), 1.0 if _wearing(name) else 0.0)


func _wearing(name: String) -> bool:
	return look[WEAR[name]] == 1 and _worn & UNDER.get(name, 0) == 0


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
		if part.name in [&"Bonnet", &"Lunettes", &"Brindille"]:
			part.visible = _wearing(part.name) and not on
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
		_follow()


func _pose() -> Array[Transform3D]:
	var all: Array[Transform3D] = []
	for bone in _bones.get_bone_count():
		all.append(_bones.get_bone_pose(bone))
	return all


func _seek(clip: String, at: float) -> void:
	if _moves.current_animation != clip:
		_moves.play(clip)
	_moves.seek(at, true)


func _animate() -> void:
	var long := _moves.get_animation(_clip).length
	match _clip:
		"marche", "course":
			_seek(_clip, _step * long)
		"attente", "coucou":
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


## Pose un os là, dans mon repère ; parent : où est le sien, dans celui du squelette.
func _place(bones: Skeleton3D, bone: int, where: Transform3D, parent: Transform3D) -> void:
	var local := parent.affine_inverse() * _way.affine_inverse() * where
	bones.set_bone_pose_position(bone, local.origin)
	bones.set_bone_pose_rotation(bone, local.basis.orthonormalized().get_rotation_quaternion())


## Les os suivent les membres. trunk : celui qui porte le bassin.
func _from_limbs(bones: Skeleton3D, trunk: int, limbs: Array) -> void:
	for bone in bones.get_bone_count():
		if bone not in _ids:
			bones.set_bone_pose_position(bone, bones.get_bone_rest(bone).origin)
			bones.set_bone_pose_rotation(bone, bones.get_bone_rest(bone).basis.get_rotation_quaternion())
	_place(bones, _ids[TORSO], _parts[trunk].transform * _grip[TORSO], bones.get_bone_global_pose(0))
	for i: int in limbs:
		var at := _parts[i].transform if i < LOW else _parts[LEG_L + i - LOW].transform * _shins[i - LOW].transform
		_place(bones, _ids[i], at * _grip[i], bones.get_bone_global_pose(bones.get_bone_parent(_ids[i])))


## Les membres suivent les os.
func _follow() -> void:
	for i in LIMBS.size():
		var at := (_way * _bones.get_bone_global_pose(_ids[i])) * _grip[i].affine_inverse()
		at.basis = at.basis.orthonormalized()
		if i < LOW:
			_parts[i].transform = at
		else:
			_shins[i - LOW].transform = _parts[LEG_L + i - LOW].transform.affine_inverse() * at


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
		if part.name in [&"Corps", &"Bottes"]:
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


func _wrap(part: MeshInstance3D, material: Material, wide: bool) -> MeshInstance3D:
	var shell := MeshInstance3D.new()
	shell.mesh = part.mesh
	shell.skin = part.skin
	for i in part.get_blend_shape_count():
		shell.set_blend_shape_value(i, part.get_blend_shape_value(i))
	if wide:
		if material is StandardMaterial3D and not material.grow:
			material.grow = true
			material.grow_amount = 0.04 / TALL
	shell.material_override = material
	part.get_parent().add_child(shell)
	shell.skeleton = shell.get_path_to(part.get_node(part.skeleton))
	return shell
