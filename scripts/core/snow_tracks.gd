class_name SnowTracks
extends MultiMeshInstance3D
## Traces dans la neige : un tampon circulaire, un seul appel de rendu.
## Les plus anciennes traces sont recyclées.

const COLOR := Color("a9bfd8")

var spacing := 0.6
var _next := 0
var _last: Dictionary[Variant, Vector3] = {}
var _left := false
var _feet := false


static func create(parent: Node, kind: String, capacity: int) -> SnowTracks:
	var tracks := SnowTracks.new()
	var lp := LowPoly.new()
	lp.tone = 0.06
	if kind == "feet":
		tracks._feet = true
		tracks.spacing = 0.7
		lp.box(Vector3(0.15, 0.012, 0.34), Vector3.ZERO, COLOR.darkened(0.08))
	else:
		var width := 0.13 if kind == "skis" else 0.3
		var offset := 0.17 if kind == "skis" else 0.5
		tracks.spacing = 0.6 if kind == "skis" else 1.0
		for side: float in [-offset, offset]:
			lp.box(Vector3(width, 0.012, tracks.spacing * 1.15), Vector3(side, 0, 0), COLOR)
			lp.box(Vector3(0.03, 0.05, tracks.spacing * 1.15), Vector3(side + width * 0.65, 0.01, 0), Color("f7fbff"))
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = lp.commit()
	multi.instance_count = capacity / 2 if Game.low_quality else capacity
	for i in multi.instance_count:
		multi.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.DOWN * 900))
	tracks.multimesh = multi
	tracks.custom_aabb = AABB(Vector3(-400, -900, -2000), Vector3(800, 1800, 2400))
	tracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(tracks)
	return tracks


## key identifie celui qui marche ou skie ; pos doit être posé au sol.
func follow(key: Variant, pos: Vector3) -> void:
	if not _last.has(key):
		_last[key] = pos
		return
	var move := pos - _last[key]
	if move.length() < spacing:
		return
	var from := _last[key]
	_last[key] = pos
	if move.length() > spacing * 6.0:
		return # Téléportation : pas de trait continu.
	var steps := 1 if _feet else maxi(1, int(move.length() / spacing))
	for i in steps:
		var where := from + move * ((i + 0.5) / steps)
		var xf := Transform3D(Basis.looking_at(move.normalized()), where + Vector3.UP * 0.025)
		if _feet:
			_left = not _left
			xf.origin += xf.basis.x * (0.13 if _left else -0.13)
		multimesh.set_instance_transform(_next, xf)
		_next = (_next + 1) % multimesh.instance_count


func forget(key: Variant) -> void:
	_last.erase(key)
