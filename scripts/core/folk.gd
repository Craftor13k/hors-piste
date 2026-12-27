class_name Folk
extends Rigged
## Les habitants de la station, la police et le vrai Père Noël : des modèles du propriétaire du projet,
## chacun avec ses propres animations. Ils marchent, courent s'ils savent le faire, et se
## relèvent à leur façon ; arrêtés, ils tiennent le dernier instant de cette animation.

const WALKERS: Array[String] = ["femme", "homme", "papi", "fille", "garcon"]
const SKIERS: Array[String] = ["homme", "femme", "garcon", "fille"]
const COPS: Array[String] = ["policier", "policiere"]
const LIMBS: Array[String] = ["pelvis", "head", "thigh.L", "thigh.R", "upper_arm.L", "upper_arm.R", "shin.L", "shin.R", "forearm.L", "forearm.R"]
const KIND := "pere_noel" ## Le vrai, le gentil.
const SAINT := [2.45, 0.399] ## Sa taille, et de ses semelles à l'origine de son modèle.
const RUN := 2.6 ## Au-delà, en m/s, ceux qui savent courir courent.
const BLEND := 0.22
const GROWN := 1.22 ## Plus grands que dans leurs fichiers : un adulte dépasse le joueur.

static var _scenes: Dictionary[String, PackedScene] = {}
static var _strides: Dictionary[String, float] = {} ## Mètres parcourus en un cycle.

var kind := ""
var _moves: AnimationPlayer
var _skins: Array[MeshInstance3D] = []
var _face := Node3D.new()
var _clip := "relever"
var _at := 99.0
var _step := randf()
var _puppet := false ## Vrai : c'est le jeu qui le pose, membre par membre.
var _was: Array[Transform3D] = []
var _fade := 0.0
var _doing := ""
var _driven := -10
var _planks: MeshInstance3D ## Ses skis et ses bâtons, dans le modèle.
var _skiing := false


static func create(who: String, skis := false) -> Folk:
	var folk := Folk.new()
	folk.kind = who
	folk._assemble()
	if skis:
		folk._strap()
	return folk


func _assemble() -> void:
	_bones = _bring()
	_moves = _bones.owner.find_child("AnimationPlayer", true, false)
	_moves.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if not _moves.has_animation("relever"): # Il se redresse comme il s'accroupit.
		_moves.get_animation_library("").add_animation("relever", _moves.get_animation("accroupi"))
	var up := _bones.get_parent()
	var from := _bones.transform
	while up != self:
		from = (up as Node3D).transform * from
		up = up.get_parent()
	_way = from
	var at := func(name: String) -> Vector3: return _way * _bones.get_bone_global_rest(_bones.find_bone(name)).origin
	var tall: float = at.call("head").y / 1.28
	_knee = at.call("thigh.L").distance_to(at.call("shin.L"))
	_elbow = at.call("upper_arm.L").distance_to(at.call("forearm.L"))
	var arm: Vector3 = at.call("hand.L") - at.call("upper_arm.L")
	_join(LIMBS, 0.16 * tall, atan2(-arm.x, -arm.y))
	_boxes = [Vector3(0.36, 0.62, 0.26) * tall, Vector3(0.3, 0.34, 0.3) * tall, Vector3(0.17, 0.74, 0.18) * tall, Vector3(0.17, 0.74, 0.18) * tall, Vector3(0.13, 0.6, 0.13) * tall, Vector3(0.13, 0.6, 0.13) * tall]
	_parts[HEAD].add_child(_face)
	_face.position = Vector3(0, 0, -0.1 * tall)


func _bring() -> Skeleton3D:
	if not _scenes.has(kind):
		_scenes[kind] = load("res://assets/%s.glb" % kind)
	var model := _scenes[kind].instantiate() as Node3D
	var size: float = SAINT[0] if kind == KIND else GROWN
	model.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * size), Vector3.UP * (size * SAINT[1] if kind == KIND else 0.0)) # Les modèles regardent vers +Z.
	add_child(model)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.extra_cull_margin = 0.5
		if part.name == &"Skis":
			part.mesh = LowPoly.repaint(part.mesh)
			part.set_surface_override_material(0, LowPoly.material())
			part.visible = false
			part.visibility_range_end = 70.0 if Game.low_quality else 170.0
			_planks = part
			continue
		part.material_override = LowPoly.cloth("res://assets/%s.jpg" % kind)
		part.extra_cull_margin = 0.5
		part.visibility_range_end = 70.0 if Game.low_quality else 170.0
		_skins.append(part)
	return model.find_child("Skeleton3D", true, false)


## Ce que ses pieds parcourent en un cycle : ainsi ils ne glissent pas.
func _measure(clip: String) -> float:
	var foot := _bones.find_bone("foot.L")
	var long := _moves.get_animation(clip).length
	var least := INF
	var most := -INF
	for i in 24:
		_seek(clip, long * i / 24.0)
		var z := (_way * _bones.get_bone_global_pose(foot)).origin.z
		least = minf(least, z)
		most = maxf(most, z)
	return maxf(0.3, (most - least) * 2.0)


func _strap() -> void:
	_planks.visible = true
	_loose.append(_planks)
	glide(0.0)


## Une de ses animations, en boucle : « conduite », « accroupi »…
func act(clip: String, dt: float) -> void:
	if down:
		return
	_driven = Engine.get_process_frames()
	_puppet = false
	if _clip != clip:
		_clip = clip
		_at = 0.0
	_at += dt


## Il descend la piste, avec sa propre animation.
func glide(dt: float) -> void:
	if down:
		return
	_driven = Engine.get_process_frames()
	_puppet = false
	_skiing = true
	_clip = "ski"
	_at += dt


func head() -> Node3D:
	return _face


func pieces() -> Array[MeshInstance3D]:
	return _skins


func walk(dt: float, speed: float) -> void:
	if down:
		return
	_driven = Engine.get_process_frames()
	_puppet = false
	if speed < 0.15:
		_clip = "relever"
		_at = 99.0
	else:
		_clip = "course" if speed > RUN and _moves.has_animation("course") else "marche"
		if not _strides.has(kind + _clip):
			_strides[kind + _clip] = _measure(_clip)
		_step = fposmod(_step + dt * minf(2.4, speed / _strides[kind + _clip]), 1.0)
	if not _punching_now():
		return
	_punching()


func _punching_now() -> bool:
	return Time.get_ticks_msec() - _swing_at < 330


## Le jeu le pose lui-même : sur des skis, l'arme pointée, les mains en l'air…
func pose(legs: float, arms: float) -> void:
	if down:
		return
	if legs == 0.0 and arms == 0.0:
		walk(0.0, 0.0)
		return
	if not _puppet:
		_puppet = true
		for i in LOW:
			_parts[i].transform = _rest[i]
		for i in 4:
			_shins[i].transform = Transform3D(Basis.IDENTITY, Vector3.DOWN * (_knee if i < 2 else _elbow))
	super(legs, arms)


## De ses semelles à ses hanches.
func seat_height() -> float:
	return _rest[LEG_L].origin.y


func grip(prop: Node3D) -> void:
	prop.position.y = -_elbow * 0.95
	_shins[3].add_child(prop)


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	var eyes := get_viewport().get_camera_3d()
	var far := eyes != null and not down and eyes.global_position.distance_squared_to(global_position) > 900.0
	if far and (Engine.get_process_frames() + _turn) % 3 != 0:
		return
	_settle(dt * (3.0 if far else 1.0))


func _settle(dt: float) -> void:
	var limping := (down and not _rising) or _puppet
	var doing := "jeu" if limping else _clip
	if doing != _doing:
		_was.clear()
		if not _doing.is_empty() and not limp():
			_was = _pose()
		_fade = 1.0
		_doing = doing
	if limping:
		_from_limbs(_bones, TORSO, range(1, LIMBS.size()))
		if _low_bones:
			_from_limbs(_low_bones, PELVIS, [LEG_L, LEG_R, LOW, LOW + 1])
	else:
		var long := _moves.get_animation(_clip).length
		if kind == KIND and _clip == "relever": # À l'envers : son animation va de debout à accroupi.
			_seek("accroupi", maxf(0.0, long - _at))
		else:
			_seek(_clip, fposmod(_at, long) if _clip not in ["marche", "course", "relever"] else (_step * long if _clip != "relever" else minf(_at, long - 0.01)))
	if _fade > 0.0 and not _was.is_empty():
		_fade -= dt / BLEND
		var much := smoothstep(0.0, 1.0, _fade)
		for bone in _was.size():
			var now := _bones.get_bone_pose(bone)
			_bones.set_bone_pose_position(bone, now.origin.lerp(_was[bone].origin, much))
			_bones.set_bone_pose_rotation(bone, now.basis.get_rotation_quaternion().slerp(_was[bone].basis.get_rotation_quaternion(), much))
	if not limping:
		_follow()


func _seek(clip: String, at: float) -> void:
	if _moves.current_animation != clip:
		_moves.play(clip)
	_moves.seek(at, true)


func knock(impulse: Vector3, cut := false) -> void:
	if not down and is_inside_tree() and not _puppet:
		_settle(0.0)
	_puppet = false
	super(impulse, cut)


## Il se relève avec sa propre animation.
func _physics_process(dt: float) -> void:
	if not (down and _rising):
		super(dt)
		return
	_time += dt
	_at = _time
	_clip = "relever"
	if _time >= _moves.get_animation("relever").length:
		down = false
		_rising = false
		recovered.emit()


func _stand_up() -> void:
	super()
	_clip = "relever"
	_at = 0.0


func reset() -> void:
	super()
	_doing = ""


## Coupé en deux : le même corps deux fois, l'un sans jambes, l'autre sans buste.
func _halve() -> void:
	super()
	_low_bones = _bring()
	(_low_bones.owner.find_child("AnimationPlayer", true, false) as Node).queue_free()
	_low_bones.set_bone_pose_scale(_low_bones.find_bone("spine"), Vector3.ONE * 0.001)
	for name: String in ["thigh.L", "thigh.R"]:
		_bones.set_bone_pose_scale(_bones.find_bone(name), Vector3.ONE * 0.001)
