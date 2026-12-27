class_name Rigged
extends Figure
## Une silhouette à squelette. Elle se range par-dessus Figure, dont elle garde les
## membres simples, devenus invisibles : ils suivent les os quand une animation joue, et
## les os les suivent quand c'est le jeu qui la pose ou qu'elle tombe. Le joueur (Hero) et
## les passants (Folk) en sont.

var _bones: Skeleton3D
var _low_bones: Skeleton3D ## Les jambes, si le corps est coupé en deux.
var _ids: Array[int] = [] ## L'os de chaque membre.
var _grip: Array[Transform3D] = [] ## De chaque membre à son os.
var _way: Transform3D ## Du squelette à moi.
var _knee := 0.42 ## De la hanche au genou…
var _elbow := 0.29 ## … et de l'épaule au coude.


## names : les os du bassin, de la tête, des cuisses, des bras, des tibias et des
## avant-bras. neck : du cou au milieu de la tête. hang : des bras du modèle, au repos,
## aux bras le long du corps.
func _join(names: Array[String], neck: float, hang: float) -> void:
	var spots: Array[Vector3] = []
	for name in names:
		_ids.append(_bones.find_bone(name))
		spots.append(_way * _bones.get_bone_global_rest(_ids[-1]).origin)
	spots[HEAD].y += neck
	for i in LOW:
		_rest.append(Transform3D(Basis.IDENTITY, spots[i]))
		var part := _proxy(self)
		part.transform = _rest[i]
		_parts.append(part)
	for i in 4:
		var low := _proxy(_parts[LEG_L + i])
		low.position.y = -_knee if i < 2 else -_elbow
		_shins.append(low)
	_hips = _proxy(_parts[TORSO])
	for i in names.size():
		var from := _way * _bones.get_bone_global_rest(_ids[i])
		var shoulder := ARM_L + (i - LOW - 2) if i >= LOW + 2 else i
		if shoulder in [ARM_L, ARM_R]:
			var turn := Basis(Vector3.BACK, hang if shoulder == ARM_L else -hang)
			var pivot := _rest[shoulder].origin
			from = Transform3D(turn, pivot - turn * pivot) * from
		_grip.append(_home(i).affine_inverse() * from)


func _proxy(parent: Node3D) -> MeshInstance3D:
	var limb := MeshInstance3D.new()
	parent.add_child(limb)
	return limb


## La place d'un membre au repos, dans mon repère.
func _home(i: int) -> Transform3D:
	if i < LOW:
		return _rest[i]
	return _rest[LEG_L + i - LOW] * Transform3D(Basis.IDENTITY, Vector3.DOWN * (_knee if i < LOW + 2 else _elbow))


func _pose() -> Array[Transform3D]:
	var all: Array[Transform3D] = []
	for bone in _bones.get_bone_count():
		all.append(_bones.get_bone_pose(bone))
	return all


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
	_place(bones, _ids[TORSO], _parts[trunk].transform * _grip[TORSO], bones.get_bone_global_pose(bones.get_bone_parent(_ids[TORSO])))
	for i: int in limbs:
		var at := _parts[i].transform if i < LOW else _parts[LEG_L + i - LOW].transform * _shins[i - LOW].transform
		_place(bones, _ids[i], at * _grip[i], bones.get_bone_global_pose(bones.get_bone_parent(_ids[i])))


## Les membres suivent les os.
func _follow() -> void:
	for i in _ids.size():
		var at := (_way * _bones.get_bone_global_pose(_ids[i])) * _grip[i].affine_inverse()
		at.basis = at.basis.orthonormalized()
		if i < LOW:
			_parts[i].transform = at
		else:
			_shins[i - LOW].transform = _parts[LEG_L + i - LOW].transform.affine_inverse() * at


func _wrap(part: MeshInstance3D, material: Material, wide: bool) -> MeshInstance3D:
	var shell := MeshInstance3D.new()
	shell.mesh = part.mesh
	shell.skin = part.skin
	for i in part.get_blend_shape_count():
		shell.set_blend_shape_value(i, part.get_blend_shape_value(i))
	if wide and material is StandardMaterial3D and not material.grow:
		material.grow = true
		material.grow_amount = 0.04 / _way.basis.get_scale().x
	shell.material_override = material
	part.get_parent().add_child(shell)
	shell.skeleton = shell.get_path_to(part.get_node(part.skeleton))
	return shell
