class_name Noel
extends Figure
## Le méchant Père Noël, en réalité le père Fouettard : un modèle à squelette du propriétaire du projet, préparé par
## tools/modeles.py. Ses animations sont la marche, la course, la conduite du traîneau,
## et celle où il engloutit un joueur. Il répond aux mêmes ordres que les autres silhouettes.

const MODEL := "res://assets/noel.glb"
const SIZE := 2.63 ## Le modèle fait 0,84 m : le voilà à 2,20 m.
const SOLE := 0.429 ## Des semelles à l'origine du modèle.
const RUN := 2.7 ## Au-delà, en m/s, il court.
const PACE := {"marche": 0.71, "course": 3.5} ## Vitesse où ses pieds ne glissent pas.
const PERCH := Vector3(0, -0.62, 0.0) ## De l'assise d'un siège à lui, quand il conduit.
const BLEND := 0.25
const TEMPO := 1.25 ## Il a été animé à 30 images par seconde, dans un fichier qui en compte 24.
const MEAL := 3.43 ## Durée de l'animation où il engloutit.
const GULP := 1.75 ## Ce qu'il tient a disparu dans sa bouche.
const PREY := 0.36 ## Taille de sa proie entre ses mains.

static var _cloth := {} ## Sa matière, dans un navigateur ou non.

var eating := 0.0 ## Secondes de repas qui restent.
var _player: AnimationPlayer
var _bones: Skeleton3D
var _frame: Node3D
var _face := Node3D.new() ## Devant sa tête, vers -Z, à la bonne échelle.
var _hands: BoneAttachment3D ## Là où il porte sa proie.
var _posed := Vector3.INF
var _meal: Node3D


func _init() -> void:
	_frame = (load(MODEL) as PackedScene).instantiate()
	_frame.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * SIZE), Vector3.UP * SOLE * SIZE)
	add_child(_frame)
	_player = _frame.find_children("*", "AnimationPlayer", true, false)[0]
	_bones = _frame.find_children("*", "Skeleton3D", true, false)[0]
	for clip: String in PACE.keys() + ["conduite"]:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if not _player.has_animation("debout"):
		_player.get_animation_library("").add_animation("debout", _still(_player.get_animation("engloutir")))
	for part: MeshInstance3D in _frame.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _dress()
		# Sa tête grossit bien au-delà de la boîte du modèle.
		part.extra_cull_margin = 3.0
		_parts.append(part)
	var up := _seat("head")
	up.add_child(_face)
	var skull := _in_me() * _bones.get_bone_global_rest(_bones.find_bone("head"))
	_face.transform = skull.affine_inverse() * Transform3D(Basis.IDENTITY, skull.origin + Vector3.UP * 0.22)
	_hands = _seat("objet_temoin")


func _ready() -> void:
	_stand()


## Rien à alléger de loin : le modèle est déjà simple.
func _process(dt: float) -> void:
	if eating > 0.0:
		eating -= dt


func _seat(bone: String) -> BoneAttachment3D:
	var seat := BoneAttachment3D.new()
	seat.bone_name = bone
	_bones.add_child(seat)
	return seat


## Du squelette à ma propre place.
func _in_me() -> Transform3D:
	var way := Transform3D.IDENTITY
	var node: Node = _bones
	while node != self:
		way = (node as Node3D).transform * way
		node = node.get_parent()
	return way


## Dans un navigateur, la matière du décor suffit : une de plus le figerait.
static func _dress() -> Material:
	if _cloth.has(Daylight.frugal):
		return _cloth[Daylight.frugal]
	var skin: Texture2D = load("res://assets/noel_peau.jpg")
	if Daylight.frugal:
		var made := LowPoly.lit()
		made.set_shader_parameter("cloth", skin)
		made.set_shader_parameter("dressed", 1.0)
		_cloth[Daylight.frugal] = made
	else:
		var made := StandardMaterial3D.new()
		made.albedo_texture = skin
		made.normal_enabled = true
		made.normal_texture = load("res://assets/noel_relief.jpg")
		made.roughness_texture = load("res://assets/noel_matiere.jpg")
		made.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		_cloth[Daylight.frugal] = made
	return _cloth[Daylight.frugal]


func head() -> Node3D:
	return _face


func pieces() -> Array[MeshInstance3D]:
	var all: Array[MeshInstance3D] = []
	all.assign(_parts)
	return all


## Au repos : le premier instant de sa troisième animation, les bras ballants.
static func _still(from: Animation) -> Animation:
	var still: Animation = from.duplicate(true)
	for track in still.get_track_count():
		for key in range(still.track_get_key_count(track) - 1, 0, -1):
			still.track_remove_key(track, key)
	still.length = 1.0
	still.loop_mode = Animation.LOOP_LINEAR
	return still


func _stand() -> void:
	_play("debout", 1.0)


func _play(clip: String, fast: float) -> void:
	_posed = Vector3.INF
	if _player.assigned_animation != clip or not _player.is_playing():
		_player.play(clip, BLEND)
	_player.speed_scale = fast * TEMPO


## Les mains sur les rênes de son traîneau.
func drive() -> void:
	_play("conduite", 1.0 / TEMPO)


func walk(_dt: float, speed: float) -> void:
	if eating > 0.0:
		return
	if speed < 0.15:
		_stand()
		return
	var clip := "course" if speed > RUN else "marche"
	_play(clip, clampf(speed / PACE[clip], 0.4, 2.6))


## Position fixe, comme les autres silhouettes : angles des jambes et des bras.
func pose(legs: float, arms: float) -> void:
	_hold(legs, arms, 0.0)


func _hold(legs: float, arms: float, inward: float) -> void:
	if eating > 0.0:
		return
	if legs == 0.0 and absf(arms) < 0.2 and inward == 0.0:
		_stand()
		return
	var asked := Vector3(legs, arms, inward)
	if asked.is_equal_approx(_posed):
		return
	_posed = asked
	_player.stop(true)
	_bones.reset_bone_poses()
	for side: float in [1.0, -1.0]:
		var end := ".L" if side > 0.0 else ".R"
		var thigh := Basis(Vector3.RIGHT, -legs)
		_bend("thigh" + end, "pelvis", thigh, Basis.IDENTITY)
		_bend("shin" + end, "thigh" + end, Basis(Vector3.RIGHT, -legs * 0.05), thigh)
		# Ses bras sont en croix au repos : ils descendent, puis se lèvent devant.
		var arm := Basis(Vector3.UP, -inward * side) * Basis(Vector3.RIGHT, -arms) * Basis(Vector3.BACK, -1.25 * side)
		_bend("upper_arm" + end, "clavicle" + end, arm, Basis.IDENTITY)


## Tourne un os, dans le repère du modèle, sachant de combien l'os d'avant a tourné.
func _bend(bone: String, before: String, by: Basis, carried: Basis) -> void:
	var it := _bones.find_bone(bone)
	var up := carried * _bones.get_bone_global_rest(_bones.find_bone(before)).basis.orthonormalized()
	_bones.set_bone_pose_rotation(it, (up.inverse() * by * _bones.get_bone_global_rest(it).basis.orthonormalized()).get_rotation_quaternion())


## Les poignets joints ; en marchant, il garde sa démarche.
func cuff() -> void:
	if _player.is_playing() and _player.current_animation in PACE:
		return
	_hold(0.0, 0.8, 0.95)
	if not has_node("Cuffs"):
		var way := _in_me()
		var wrists: Array[Vector3] = []
		for bone: String in ["hand.L", "hand.R"]:
			wrists.append(way * _bones.get_bone_global_pose(_bones.find_bone(bone)).origin)
		var rings := Sculpt.new()
		for wrist in wrists:
			rings.ring(0.095, 0.02, wrist, Color("c9ced6"), 1.0, Vector3(0.9, 0, 0))
		rings.tube([[wrists[0], 0.014], [wrists[1], 0.014]], Color("c9ced6"))
		rings.node(self, Vector3.ZERO, "lit").name = "Cuffs"


func uncuff() -> void:
	if has_node("Cuffs"):
		get_node("Cuffs").free()
	_stand()


## Attrape cette silhouette, la porte à sa bouche et l'engloutit, la tête énorme.
func devour(prey: Node3D, from: Transform3D) -> void:
	eating = MEAL
	_posed = Vector3.INF
	_player.speed_scale = TEMPO
	_player.play("engloutir", BLEND)
	_player.seek(0.0)
	_meal = prey
	_hands.add_child(prey)
	prey.global_transform = from
	# Couchée en travers de ses mains, à l'échelle du modèle.
	var lying := Transform3D(Basis(Vector3.BACK, PI / 2).scaled(Vector3.ONE * PREY / SIZE), Vector3(0.9 * PREY / SIZE, 0, 0))
	var tween := create_tween()
	tween.tween_property(prey, "transform", lying, 0.75).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_interval(GULP - 0.75)
	tween.tween_callback(prey.queue_free)


func hide_meal() -> void:
	if is_instance_valid(_meal):
		_meal.visible = false


## Où se trouve sa proie : là regarde celui qui est mangé.
func hands() -> Vector3:
	return _hands.global_position


func knock(_impulse: Vector3, _cut := false) -> void:
	pass
