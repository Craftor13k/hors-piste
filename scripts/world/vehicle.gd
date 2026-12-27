class_name Vehicle
extends CharacterBody3D
## Un véhicule du mode créatif. Celui qui est à la première place conduit et
## calcule le mouvement ; les autres joueurs suivent les positions reçues.
## Comme il n'y a pas d'eau, le bateau glisse sur la neige ; le dauphin et le
## sous-marin nagent dans l'air.

enum Move { ROAD, HORSE, PLANE, FLOAT, WING }

const GRAVITY := 18.0
const WING := "Aile" ## Un deltaplane ouvert : il n'existe que sous quelqu'un.
const STALL := 0.4 ## Part de la vitesse maximale sous laquelle l'avion tombe.
## top : m/s. seats : assise de chacun, le conducteur d'abord. size : largeur,
## hauteur, longueur. wheels : [position, rayon, largeur].
const KINDS := {
	"Moto": {"move": Move.ROAD, "top": 24.0, "pull": 11.0, "turn": 2.0, "size": Vector3(0.7, 1.1, 2.1), "seats": [Vector3(0, 0.86, 0.2), Vector3(0, 0.94, 0.68)],
		"wheels": [[Vector3(0, 0.34, -0.8), 0.34, 0.13], [Vector3(0, 0.34, 0.78), 0.34, 0.17]], "loud": true},
	"Vélo": {"move": Move.ROAD, "top": 9.0, "pull": 5.0, "turn": 2.3, "size": Vector3(0.6, 1.1, 1.8), "seats": [Vector3(0, 0.98, 0.3)],
		"wheels": [[Vector3(0, 0.36, -0.62), 0.36, 0.05], [Vector3(0, 0.36, 0.58), 0.36, 0.05]]},
	"Avion": {"move": Move.PLANE, "top": 34.0, "pull": 10.0, "turn": 1.1, "size": Vector3(1.4, 1.7, 6.2), "seats": [Vector3(0, 1.25, -0.2), Vector3(0, 1.25, 1.0)],
		"wheels": [[Vector3(-0.7, 0.28, -1.3), 0.28, 0.14], [Vector3(0.7, 0.28, -1.3), 0.28, 0.14]], "loud": true},
	"Car": {"move": Move.ROAD, "top": 16.0, "pull": 5.0, "turn": 1.0, "size": Vector3(2.4, 3.1, 8.4),
		"seats": [Vector3(-0.6, 1.3, -3.0), Vector3(0.6, 1.3, -1.6), Vector3(-0.6, 1.3, -1.6), Vector3(0.6, 1.3, 0.0)],
		"wheels": [[Vector3(-1.1, 0.5, -2.6), 0.5, 0.3], [Vector3(1.1, 0.5, -2.6), 0.5, 0.3], [Vector3(-1.1, 0.5, 2.4), 0.5, 0.3], [Vector3(1.1, 0.5, 2.4), 0.5, 0.3]], "loud": true},
	"Bateau": {"move": Move.ROAD, "top": 18.0, "pull": 7.0, "turn": 1.3, "size": Vector3(1.9, 1.3, 4.8), "seats": [Vector3(0, 0.85, 0.3), Vector3(-0.45, 0.8, 1.3), Vector3(0.45, 0.8, 1.3)], "wheels": [], "loud": true},
	"Hélicoptère": {"move": Move.FLOAT, "top": 22.0, "pull": 9.0, "turn": 1.4, "size": Vector3(1.9, 2.4, 5.4), "seats": [Vector3(-0.42, 1.0, -0.7), Vector3(0.42, 1.0, -0.7), Vector3(-0.42, 1.0, 0.4), Vector3(0.42, 1.0, 0.4)], "wheels": [], "loud": true},
	"Cheval": {"move": Move.HORSE, "top": 11.0, "pull": 9.0, "turn": 2.2, "size": Vector3(0.8, 1.7, 2.3), "seats": [Vector3(0, 1.5, 0.0), Vector3(0, 1.5, 0.52)], "wheels": []},
	"Dauphin": {"move": Move.FLOAT, "top": 15.0, "pull": 10.0, "turn": 1.9, "size": Vector3(0.9, 1.1, 2.8), "seats": [Vector3(0, 1.0, 0.05)], "wheels": []},
	"Sous-marin": {"move": Move.FLOAT, "top": 10.0, "pull": 5.0, "turn": 1.0, "size": Vector3(2.0, 2.2, 4.6), "seats": [Vector3(0, 1.75, -0.3), Vector3(0, 1.75, 0.6)], "wheels": [], "loud": true},
	"Ancienne Porsche": {"move": Move.ROAD, "car": true, "top": 25.0, "pull": 10.0, "turn": 1.7, "size": Vector3(2.0, 1.6, 5.2), "seats": [Vector3(-0.39, 0.74, -0.02), Vector3(0.39, 0.74, -0.02)], "wheels": [], "loud": true},
	"Ferrari 458 Italia": {"move": Move.ROAD, "car": true, "top": 29.0, "pull": 10.0, "turn": 1.65, "size": Vector3(2.4, 1.5, 5.7), "seats": [Vector3(-0.435, 0.6, -0.03), Vector3(0.435, 0.6, -0.03)], "wheels": [], "loud": true},
	"Ferrari F40": {"move": Move.ROAD, "car": true, "top": 30.0, "pull": 10.0, "turn": 1.6, "size": Vector3(2.4, 1.4, 5.5), "seats": [Vector3(-0.415, 0.57, 0.33), Vector3(0.415, 0.57, 0.33)], "wheels": [], "loud": true},
	"Lamborghini Huracan": {"move": Move.ROAD, "car": true, "top": 30.0, "pull": 10.0, "turn": 1.6, "size": Vector3(2.5, 1.45, 5.6), "seats": [Vector3(-0.442, 0.6, -0.35), Vector3(0.442, 0.6, -0.35)], "wheels": [], "loud": true},
	"Porsche 911": {"move": Move.ROAD, "car": true, "top": 28.0, "pull": 10.0, "turn": 1.7, "size": Vector3(2.4, 1.6, 5.7), "seats": [Vector3(-0.445, 0.73, -0.04), Vector3(0.445, 0.73, -0.04)], "wheels": [], "loud": true},
	"Vieille Porsche": {"move": Move.ROAD, "car": true, "top": 20.0, "pull": 7.0, "turn": 1.7, "size": Vector3(2.2, 1.6, 5.2), "seats": [Vector3(-0.39, 0.74, -0.02), Vector3(0.39, 0.74, -0.02)], "wheels": [], "loud": true},
	"Voiture de police": {"move": Move.ROAD, "car": true, "top": 28.0, "pull": 10.0, "turn": 1.6, "size": Vector3(2.4, 1.8, 5.6), "seats": [Vector3(-0.45, 0.74, -0.1), Vector3(0.45, 0.74, -0.1)], "wheels": [], "loud": true},
	"Renne": {"move": Move.HORSE, "top": 13.0, "pull": 10.0, "turn": 2.3, "size": Vector3(0.8, 1.7, 2.3), "seats": [Vector3(0, 1.36, 0.1)], "wheels": []},
	"Traîneau": {"move": Move.FLOAT, "top": 26.0, "pull": 10.0, "turn": 1.2, "size": Vector3(2.9, 3.2, 9.4), "seats": [Vector3(0, 1.96, -2.32), Vector3(-0.44, 2.12, -0.87), Vector3(0.44, 2.12, -0.87), Vector3(-0.44, 2.30, 0.54), Vector3(0.44, 2.30, 0.54), Vector3(-0.44, 2.48, 1.92), Vector3(0.44, 2.48, 1.92)], "wheels": []},
	WING: {"move": Move.WING, "top": 27.0, "pull": 7.0, "turn": 1.25, "size": Vector3(1.0, 1.9, 1.0), "seats": [Vector3(0, 0.84, 0)], "wheels": []},
	"Tank": {"move": Move.ROAD, "tracks": true, "top": 12.0, "pull": 7.0, "turn": 1.2, "size": Vector3(2.5, 2.1, 4.6), "seats": [Vector3(0, 1.75, 0.5), Vector3(0, 1.4, 1.95)],
		"wheels": [[Vector3(-1.0, 0.36, -1.5), 0.3, 0.46], [Vector3(-1.0, 0.36, -0.5), 0.3, 0.46], [Vector3(-1.0, 0.36, 0.5), 0.3, 0.46], [Vector3(-1.0, 0.36, 1.5), 0.3, 0.46],
			[Vector3(1.0, 0.36, -1.5), 0.3, 0.46], [Vector3(1.0, 0.36, -0.5), 0.3, 0.46], [Vector3(1.0, 0.36, 0.5), 0.3, 0.46], [Vector3(1.0, 0.36, 1.5), 0.3, 0.46]], "loud": true},
	"Jetski": {"move": Move.ROAD, "car": "jet", "top": 11.0, "pull": 5.0, "turn": 1.5, "size": Vector3(1.2, 1.3, 3.0), "seats": [Vector3(0, 0.91, 0.3), Vector3(0, 0.95, 0.92)], "wheels": [], "loud": true},
	"Motoneige": {"move": Move.ROAD, "car": "jet", "top": 27.0, "pull": 11.0, "turn": 1.8, "size": Vector3(1.7, 2.0, 3.2), "seats": [Vector3(0, 1.57, 0.3), Vector3(0, 1.61, 0.92)], "wheels": [], "loud": true},
}
## Où sont les phares, et les feux arrière : à droite, puis en miroir si le premier nombre
## n'est pas nul. Un cheval et un dauphin n'en ont pas.
const LAMPS := {
	"Moto": [Vector3(0, 0.88, -0.76), Vector3(0, 0.84, 1.05)], "Vélo": [Vector3(0, 1.0, -0.76), Vector3(0, 0.62, 0.9)],
	"Car": [Vector3(0.85, 0.85, -4.2), Vector3(0.9, 0.9, 4.2)], "Bateau": [Vector3(0.3, 0.95, -2.3), Vector3(0.6, 0.8, 2.4)],
	"Avion": [Vector3(0, 0.95, -2.8), Vector3(0, 1.1, 3.1)], "Hélicoptère": [Vector3(0, 0.6, -1.9), Vector3(0, 1.5, 3.4)],
	"Sous-marin": [Vector3(0.35, 0.8, -2.3), Vector3(0, 1.0, 2.4)], "Tank": [Vector3(0.95, 0.95, -2.3), Vector3(0.95, 0.95, 2.3)],
	"Ancienne Porsche": [Vector3(0.68, 0.86, -2.45), Vector3(0.7, 0.75, 2.6)], "Ferrari 458 Italia": [Vector3(0.82, 0.76, -2.35), Vector3(0.75, 0.92, 2.75)],
	"Ferrari F40": [Vector3(0.72, 0.62, -2.5), Vector3(0.7, 0.8, 2.7)], "Lamborghini Huracan": [Vector3(0.86, 0.66, -2.45), Vector3(0.75, 0.82, 2.7)],
	"Porsche 911": [Vector3(0.78, 0.8, -2.4), Vector3(0.75, 0.82, 2.65)], "Vieille Porsche": [Vector3(0.68, 0.86, -2.45), Vector3(0.7, 0.75, 2.6)], "Voiture de police": [Vector3(0.78, 0.8, -2.5), Vector3(0.75, 0.9, 2.65)],
	"Jetski": [Vector3(0, 0.71, -1.36), Vector3(0.3, 0.75, 1.42)], "Motoneige": [Vector3(0, 1.37, -1.36), Vector3(0.3, 1.41, 1.42)],
}
const CABIN := 0.66 ## Taille d'un joueur assis dans une voiture : deux grosses têtes côte à côte.
const ENTERING := 1.35 ## On monte en voiture un peu plus vite que dans l'animation.
## Une portière au fil de cette animation, relevée toutes les 0,4 s : de 0 à 1.
const SWINGS: Array[float] = [0.0, 0.0, 0.0, 0.03, 0.26, 0.64, 0.95, 1.0]
const SLAM := 0.35 ## Secondes pour la refermer, une fois assis.
const TURRET := Vector3(0, 1.2, 0.3) ## Axe de la tourelle du tank.
const BARREL := Vector3(0, 0.32, -0.75) ## Départ du canon, dans la tourelle.
const MUZZLE := Vector3(0, 0, -2.35)

var id := 0
var kind := ""
var spec: Dictionary
var riders: Array[int] = [] ## Un numéro de joueur par place, 0 si elle est libre.
var speed := 0.0
var health := 100.0:
	set(value):
		health = value
		_show_health()
var aim := Vector2.ZERO ## Tourelle : rotation et hauteur du canon.
var _car: CarBody ## Pour les voitures, dont le modèle est un fichier.
var beams: Beams ## Ses phares, null s'il n'en a pas.
var _beasts: Array[Reindeer] = [] ## Ceux qui tirent le traîneau, ou celui que l'on monte.
var _turret: Node3D
var _barrel: Node3D
var _bar: Sprite3D
var handle: Interactable
var _model := Node3D.new()
var _turning: Array[Array] = [] ## [nœud, rayon] des roues ; rayon 0 pour une hélice.
var _legs: Array[Node3D] = []
var _tail: Node3D
var _goal := Vector3.ZERO
var _goal_turn := Vector3.ZERO
var _goal_speed := 0.0
var _gait := 0.0
var _settled := false
var _boarded: Array[float] = [] ## Depuis quand chacun monte à bord ; INF, il est assis.
var _noise := 0.0
var _ajar := 0.0 ## Sa portière, de 0 à 1.
var _shutting := 0.0
var _beside := 0.0 ## Secondes pendant lesquelles bouge encore celle du passager.
var _towed := 0.0 ## Secondes pendant lesquelles un gravity gun le tient encore.
var _aloft := 0.0 ## Depuis quand l'aile est ouverte.
var _drift := Vector3.ZERO ## Élan reçu en étant lâché.


static func create(number: int, what: String, at: Vector3, turn: Vector3) -> Vehicle:
	var v := Vehicle.new()
	v.id = number
	v.kind = what
	v.spec = KINDS[what]
	v.riders.resize((v.spec.seats as Array).size())
	v._boarded.resize(v.riders.size())
	v._boarded.fill(INF)
	v.position = at
	v.rotation = turn
	v._goal = at
	v._goal_turn = turn
	return v


## Corps couché, un peu au-dessus du sol pour passer les bosses.
static func hull(what: String) -> CapsuleShape3D:
	var size: Vector3 = KINDS[what].size
	var shape := CapsuleShape3D.new()
	shape.radius = clampf(size.x / 2.0, 0.3, 1.0)
	shape.height = maxf(size.z, shape.radius * 2.0 + 0.1)
	return shape


static func hull_at(what: String, extra := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, hull(what).radius + 0.06 + extra, 0))


## Inclinaison du sol sous un véhicule, du nez à l'arrière.
static func slope(space: PhysicsDirectSpaceState3D, what: String, at: Vector3, yaw: float, skip: Array[RID] = []) -> float:
	var ahead := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var reach: float = KINDS[what].size.z * 0.36
	var heights: Array[float] = []
	for side: float in [1.0, -1.0]:
		var spot := at + ahead * reach * side
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.6, spot + Vector3.DOWN * 2.5, 1, skip))
		if hit.is_empty():
			return 0.0
		heights.append(hit.position.y)
	return clampf(atan2(heights[0] - heights[1], reach * 2.0), -0.7, 0.7)


func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(55)
	var shape := CollisionShape3D.new()
	shape.shape = hull(kind)
	shape.transform = hull_at(kind)
	add_child(shape)
	add_child(_model)
	var lit := LowPoly.new()
	var glow := LowPoly.new()
	if spec.has("car"):
		_car = JetBody.make(kind == JetBody.SLED) if spec.car is String else CarBody.create(kind)
		_model.add_child(_car)
	elif kind == "Renne":
		_beasts = [Reindeer.create()]
		_model.add_child(_beasts[0])
	elif kind == "Traîneau":
		var sleigh := Sleigh.create()
		_beasts = sleigh.herd
		_model.add_child(sleigh)
	elif kind != WING: # Celle-là fait partie du modèle de qui la porte.
		build(kind, lit, glow)
		lit.node(_model)
	if not glow.verts.is_empty():
		glow.node(_model, Vector3.ZERO, "glow")
	for wheel: Array in spec.wheels:
		var lp := LowPoly.new()
		_wheel(lp, Vector3.ZERO, wheel[1], wheel[2])
		_turning.append([lp.node(_model, wheel[0]), wheel[1]])
	_moving_parts()
	if LAMPS.has(kind):
		var both := [[], []].map(func(_i: Array) -> Array[Vector3]: return [] as Array[Vector3])
		for i in 2:
			var at: Vector3 = LAMPS[kind][i]
			both[i].append(at)
			if at.x > 0.0:
				both[i].append(at * Vector3(-1, 1, 1))
		if _car and not _car.headlights().is_empty():
			both[0] = _car.headlights()
		beams = Beams.create(both[0], both[1])
		_model.add_child(beams)
		if _car:
			beams.flicked.connect(_car.shine)
	var size: Vector3 = spec.size
	handle = Interactable.create(self, Vector3(0, size.y / 2 + 0.1, 0), "", func() -> void: Net.request("fit" if takes_kit() else "ride", [id]), 5.0, size + Vector3.ONE * 0.3)
	handle.enabled = kind != WING
	_label_handle()
	if health < 100.0:
		_show_health()


func driver() -> int:
	return riders[0]


func armed() -> bool:
	return _barrel != null


## Tourne la tourelle vers ce point.
func aim_at(point: Vector3) -> void:
	var to := _model.global_transform.affine_inverse() * point - TURRET - Vector3.UP * BARREL.y
	aim = Vector2(atan2(-to.x, -to.z), clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.18, 0.6))


func muzzle() -> Vector3:
	return _barrel.global_transform * MUZZLE


## Barre de vie au-dessus du véhicule, seulement s'il est abîmé.
func _show_health() -> void:
	if not is_inside_tree():
		return
	if _bar == null:
		_bar = Sprite3D.new()
		_bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_bar.shaded = false
		_bar.pixel_size = 0.02
		_bar.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_bar.position.y = spec.size.y + (1.3 if (spec.seats[0] as Vector3).y > 1.0 else 0.9)
		add_child(_bar)
	_bar.visible = health < 100.0
	var picture := Image.create(84, 12, false, Image.FORMAT_RGBA8)
	picture.fill(Color(0.03, 0.05, 0.1, 0.85))
	picture.fill_rect(Rect2i(2, 2, ceili(80.0 * health / 100.0), 8), HealthBar.color_at(health / 100.0))
	_bar.texture = ImageTexture.create_from_image(picture)


func flies() -> bool:
	return spec.move in [Move.PLANE, Move.FLOAT, Move.WING]


func bounds() -> AABB:
	var size: Vector3 = spec.size
	return AABB(Vector3(-size.x / 2.0, 0.0, -size.z / 2.0), size)


## De combien écarter quelqu'un debout là pour qu'il ne soit plus dans la carrosserie.
func push_out(at: Vector3, room := 0.35) -> Vector3:
	var here := global_transform.affine_inverse() * at
	var size: Vector3 = spec.size
	var aside := size.x / 2.0 + room - absf(here.x)
	var along := size.z / 2.0 + room - absf(here.z)
	if aside <= 0.0 or along <= 0.0 or here.y < -1.7 or here.y > size.y:
		return Vector3.ZERO
	var out := global_basis * (Vector3(aside * (1.0 if here.x >= 0.0 else -1.0), 0, 0) if aside < along else Vector3(0, 0, along * (1.0 if here.z >= 0.0 else -1.0)))
	return Vector3(out.x, 0, out.z)


## Tenu par un gravity gun : il suit le rayon et n'obéit plus à son conducteur.
## goal est son centre, comme la valeur renvoyée.
func tow(goal: Vector3, dt: float) -> Vector3:
	var middle: Vector3 = Vector3.UP * spec.size.y / 2.0
	if driver() in [0, Net.me()]: # Un autre conducteur le déplace chez lui.
		_towed = 0.25
		_settled = false
		speed = move_toward(speed, 0.0, 20.0 * dt)
		velocity = ((goal - middle - global_position) * 6.0).limit_length(32.0)
		floor_snap_length = 0.0
		move_and_slide()
		rotation.x = lerpf(rotation.x, 0.0, minf(1.0, 4.0 * dt))
		rotation.z = lerpf(rotation.z, 0.0, minf(1.0, 4.0 * dt))
		_animate(dt)
	return global_position + middle


## Lâché avec cet élan : il retombe et glisse encore un peu.
func toss(at: Vector3, push: Vector3) -> void:
	_towed = 0.0
	if driver() == 0:
		global_position = at - Vector3.UP * spec.size.y / 2.0
	if driver() in [0, Net.me()]:
		velocity = push
		_drift = Vector3(push.x, 0, push.z)
		_settled = false


func empty() -> bool:
	return riders.all(func(peer: int) -> bool: return peer == 0)


func set_rider(seat: int, peer: int) -> void:
	riders[seat] = peer
	if spec.get("car") is bool:
		_boarded[seat] = 0.0 if seat == 0 and peer != 0 and absf(speed) < 1.0 and not Game.fast else INF
		if seat == 0 and peer == 0 and not Game.fast: # Il redescend : elle s'ouvre et se referme.
			_ajar = 1.0
			_shutting = SLAM * 2.0
		elif seat == 1 and not Game.fast:
			_beside = 1.0
	if seat == 0 and _car:
		aim = Vector2.ZERO
	_settled = false
	if seat == 0:
		_goal = global_position
		_goal_turn = rotation
		_goal_speed = 0.0
	_label_handle()


## J'ai le kit neige en main, devant un jetski que personne ne monte.
func takes_kit() -> bool:
	return kind == JetBody.JET and empty() and JetBody.KIT in [Game.slots[Game.selected], Game.slots[Game.OFFHAND]]


func _label_handle() -> void:
	handle.prompt = ("Monter : %s" if riders.has(0) else "Complet : %s") % kind


## Pieds de celui qui est assis là : la figure est posée debout, puis pliée.
func seat_at(seat: int) -> Transform3D:
	return _model.global_transform * Transform3D(Basis.IDENTITY, spec.seats[seat] + Vector3.DOWN * 0.84 * fit())


## La pose de qui est à bord.
func hold(who: Figure, dt: float) -> void:
	if kind == WING:
		if driver() != Net.me():
			_aloft += dt
		(who as Hero).fly(dt, _aloft)
	else:
		who.pose(1.2, 1.1)


## Je regarde depuis mon siège.
func from_inside(on: bool) -> void:
	if _car:
		_car.from_inside(on)


## La taille de ceux qui sont à bord : tête et bonnet tiennent sous le toit.
func fit() -> float:
	return CABIN if spec.get("car") is bool else (0.9 if spec.has("car") else 1.0)


## Assoit ce personnage à cette place : à sa taille, et les mains sur le volant.
func welcome(who: Figure, seat: int) -> void:
	if kind == WING:
		(who as Hero).show_wing(true)
		return
	if boarding(seat):
		var hero := who as Hero
		hero.enter(CarBody.FILES[kind], _boarded[seat], Transform3D(Basis.from_scale(Vector3.ONE * fit()), spec.seats[seat] + Vector3.DOWN * 0.84 * fit()))
		who.global_transform = _model.global_transform * hero.footing
		return
	who.scale = Vector3.ONE * fit()
	who.board(_car, Transform3D(Basis.from_scale(who.scale), spec.seats[seat] + Vector3.DOWN * 0.84 * fit()), seat == 0)


## Il est encore en train de monter : il ouvre la portière et s'assoit.
func boarding(seat: int) -> bool:
	return _boarded[seat] < INF


## Il est pressé : le voilà assis.
func hurry() -> void:
	for seat in riders.size():
		if boarding(seat):
			_boarded[seat] = INF
			_shutting = SLAM


## La portière du conducteur suit son geste, puis claque ; celle du passager s'ouvre et
## se referme.
func _doors(dt: float) -> void:
	if boarding(0):
		_boarded[0] += dt * ENTERING
		if _boarded[0] >= Hero.ENTRY:
			_boarded[0] = INF
			_shutting = SLAM
		var step := minf(_boarded[0] / 0.4, SWINGS.size() - 1.001)
		_ajar = lerpf(SWINGS[int(step)], SWINGS[int(step) + 1], step - int(step))
		_car.swing("Porte_AV_G", _ajar * CarBody.DOORS[kind])
	elif _shutting > 0.0:
		_shutting = maxf(0.0, _shutting - dt)
		_car.swing("Porte_AV_G", _ajar * _shutting / SLAM * CarBody.DOORS[kind])
	if _beside > 0.0:
		_beside = maxf(0.0, _beside - dt)
		_car.swing("Porte_AV_D", sin(PI * _beside) * CarBody.DOORS[kind])


## Position reçue du conducteur.
func follow(where: Vector3, turn: Vector3, pace: float) -> void:
	_goal = where
	_goal_turn = turn
	_goal_speed = pace
	if global_position.distance_to(where) > 12.0:
		global_position = where


## Conduite. steer et throttle vont de -1 à 1, lift de même pour la hauteur.
func drive(dt: float, steer: float, throttle: float, lift: float) -> void:
	if _towed > 0.0:
		_towed -= dt
		return
	if boarding(0):
		if absf(throttle) < 0.5 or _boarded[0] < 0.6:
			steer = 0.0
			throttle = 0.0
		else:
			hurry()
	if _car:
		aim = Vector2(steer, 0.0) # Le volant, que les autres joueurs voient tourner.
	var top: float = spec.top
	var pull: float = spec.pull
	var floored := is_on_floor()
	var turn: float = -steer * spec.turn
	var fall := velocity.y - GRAVITY * dt
	match spec.move:
		Move.FLOAT:
			speed = move_toward(speed, throttle * top * (1.0 if throttle > 0.0 else 0.4), pull * dt)
			fall = lerpf(velocity.y, lift * top * 0.45, minf(1.0, 4.0 * dt))
		Move.WING: # Piquer donne de la vitesse, cabrer la rend en hauteur.
			var dive := clampf(throttle, -1.0, 1.0)
			speed = move_toward(speed, 15.0 + (12.0 if dive > 0.0 else 7.0) * dive, pull * dt)
			var sink := -1.7 - 8.0 * maxf(0.0, dive) + (5.5 * minf(1.0, (speed - 8.0) / 5.0) if dive < 0.0 else 0.0) * -dive
			fall = lerpf(velocity.y, sink, minf(1.0, 2.5 * dt))
			_aloft += dt
		Move.PLANE:
			var wanted := top * (0.7 if throttle == 0.0 else (1.0 if throttle > 0.0 else STALL + 0.05))
			if floored:
				wanted = top * throttle * (1.0 if throttle > 0.0 else 0.15)
				turn *= clampf(absf(speed) / 5.0, 0.0, 1.0) * signf(speed)
			speed = move_toward(speed, wanted, pull * dt)
			if speed > top * STALL:
				fall = lerpf(velocity.y, maxf(lift, 0.0 if not floored else -0.1) * speed * 0.4 if lift >= 0.0 else lift * speed * 0.4, minf(1.0, 3.0 * dt))
		_:
			if throttle * speed < 0.0:
				speed = move_toward(speed, 0.0, pull * 2.5 * dt)
			else:
				speed = move_toward(speed, throttle * top * (1.0 if throttle > 0.0 else 0.3), pull * (1.0 if throttle != 0.0 else 0.5) * dt)
			# On ne tourne pas sur place, sauf à cheval.
			var grip := clampf(speed / 4.0, -1.0, 1.0)
			var spins: bool = spec.move == Move.HORSE or spec.has("tracks")
			turn *= maxf(0.45, grip) if spins and grip >= 0.0 else grip
			if floored:
				fall = 7.0 if spec.move == Move.HORSE and lift > 0.0 else -1.0
	rotation.y += turn * dt
	var flat := Basis(Vector3.UP, rotation.y) * Vector3.FORWARD * speed
	_drift = _drift.move_toward(Vector3.ZERO, (16.0 if floored else 2.0) * dt)
	velocity = Vector3(flat.x, fall, flat.z) + _drift
	floor_snap_length = 0.0 if fall > 0.0 or flies() else 0.5
	var before := global_position
	move_and_slide()
	# Bloqué par un mur : la vitesse retombe.
	var gone := Vector2(global_position.x - before.x, global_position.z - before.z).length() / dt
	if is_on_wall() and gone < absf(speed) * 0.6:
		speed = signf(speed) * gone
	_lean(dt, steer, floored)
	_animate(dt)
	_noise -= dt
	if spec.has("loud") and _noise <= 0.0 and absf(speed) > 1.0:
		_noise = 0.8
		Game.noise(global_position, 16.0)


func _lean(dt: float, steer: float, floored: bool) -> void:
	var nose := 0.0
	if floored:
		nose = slope(get_world_3d().direct_space_state, kind, global_position, rotation.y, [get_rid()])
	elif flies():
		nose = clampf(velocity.y / maxf(8.0, absf(speed)), -0.6, 0.6) - (speed * 0.012 if kind == "Hélicoptère" else 0.0)
	rotation.x = lerpf(rotation.x, nose, minf(1.0, 8.0 * dt))
	var bank := 0.55 if spec.move in [Move.PLANE, Move.WING] else (0.4 if kind in ["Moto", "Vélo", "Dauphin"] else (0.16 if _car is JetBody else (0.05 if _car else 0.12)))
	if spec.move == Move.PLANE and floored:
		bank = 0.0
	rotation.z = lerpf(rotation.z, -steer * bank * clampf(absf(speed) / 6.0, 0.0, 1.0), minf(1.0, 5.0 * dt))


func _physics_process(dt: float) -> void:
	if _car is CarBody and spec.get("car") is bool:
		_doors(dt)
	if driver() == Net.me() and Net.me() != 0:
		return # Le joueur appelle drive().
	if driver() != 0:
		speed = _goal_speed
		global_position = global_position.lerp(_goal, minf(1.0, 12.0 * dt))
		for axis in 3:
			rotation[axis] = lerp_angle(rotation[axis], _goal_turn[axis], minf(1.0, 12.0 * dt))
		_animate(dt)
		return
	if _settled:
		return
	if _towed > 0.0:
		_towed -= dt
		return
	# Personne aux commandes : il ralentit et retombe.
	speed = move_toward(speed, 0.0, 9.0 * dt)
	_drift = _drift.move_toward(Vector3.ZERO, (16.0 if is_on_floor() else 1.0) * dt)
	var flat := Basis(Vector3.UP, rotation.y) * Vector3.FORWARD * speed + _drift
	velocity = Vector3(flat.x, velocity.y - GRAVITY * dt if not is_on_floor() else -1.0, flat.z)
	move_and_slide()
	_lean(dt, 0.0, is_on_floor())
	_animate(dt)
	if is_on_floor() and speed == 0.0 and _drift == Vector3.ZERO and absf(rotation.z) < 0.01:
		_settled = true


func _animate(dt: float) -> void:
	if _car:
		_car.roll(speed * dt, aim.x, dt)
		for i in _car.sirens.size(): # Bleu, rouge, tant que quelqu'un conduit.
			_car.sirens[i].visible = driver() != 0 and (i % 2 == 0) == (Time.get_ticks_msec() % 700 < 350)
	for beast in _beasts:
		beast.gait = Reindeer.Gait.STAND if absf(speed) < 0.4 else (Reindeer.Gait.TROT if absf(speed) < 6.0 else Reindeer.Gait.GALLOP)
		beast.pace = signf(speed) * clampf(absf(speed) / 9.0, 0.7, 1.5)
	if _barrel:
		_turret.rotation.y = lerp_angle(_turret.rotation.y, aim.x, minf(1.0, 9.0 * dt))
		_barrel.rotation.x = lerpf(_barrel.rotation.x, aim.y, minf(1.0, 9.0 * dt))
	for part in _turning:
		if part[1] > 0.0:
			part[0].rotate_object_local(Vector3.RIGHT, -speed / part[1] * dt)
		elif driver() != 0 or not _settled:
			part[0].rotate_object_local(part[2], (26.0 if driver() != 0 else 4.0) * dt)
	_gait += speed * dt
	for i in _legs.size():
		_legs[i].rotation.x = sin(_gait * 1.7 + (0.0 if i in [0, 3] else PI)) * clampf(absf(speed) / 6.0, 0.0, 0.7)
	if _tail:
		_tail.rotation.x = sin(Time.get_ticks_msec() * 0.004 + _gait * 0.9) * (0.12 + clampf(absf(speed) * 0.03, 0.0, 0.35))


# --- Modèles --------------------------------------------------------------------

## Tout le véhicule dans une seule forme, pour l'objet tenu ou posé par terre.
static func toy(what: String) -> LowPoly:
	var lp := LowPoly.new()
	var length: float = KINDS[what].size.z
	lp.at(Vector3.DOWN * 0.05, 0.0, 0.62 / length)
	build(what, lp, lp)
	for wheel: Array in KINDS[what].wheels:
		_wheel(lp, wheel[0], wheel[1], wheel[2])
	if what == "Tank":
		_build_turret(lp, TURRET)
		_build_barrel(lp, TURRET + BARREL)
	return lp


static func _build_turret(lp: LowPoly, at: Vector3) -> void:
	var paint := Color("6f7f4a")
	lp.cyl(0.78, 0.95, 0.62, at + Vector3(0, 0.3, 0), paint, 8)
	lp.box(Vector3(0.9, 0.4, 0.5), at + Vector3(0, 0.3, -0.7), paint.darkened(0.1))
	lp.box(Vector3(1.0, 0.34, 0.5), at + Vector3(0, 0.3, 0.95), paint.darkened(0.12))
	lp.cyl(0.42, 0.42, 0.07, at + Vector3(0, 0.63, 0.2), Color("22262f"), 9)
	lp.box(Vector3(0.05, 0.36, 0.6), at + Vector3(-0.8, 0.32, 0.1), Color("d8342c"))
	lp.rod(at + Vector3(0.5, 0.55, 0.75), at + Vector3(0.5, 1.7, 0.85), 0.03, Color("22262f"))


static func _build_barrel(lp: LowPoly, at: Vector3) -> void:
	lp.cyl(0.11, 0.14, 2.1, at + Vector3(0, 0, -1.05), Color("5d6b3e"), 8, Vector3(-PI / 2, 0, 0))
	lp.cyl(0.17, 0.17, 0.34, at + Vector3(0, 0, -2.15), Color("39424e"), 8, Vector3(PI / 2, 0, 0))


static func _wheel(lp: LowPoly, at: Vector3, radius: float, width: float) -> void:
	lp.cyl(radius, radius, width, at, Color("1a1d24"), 12, Vector3(0, 0, PI / 2))
	lp.cyl(radius * 0.55, radius * 0.55, width + 0.02, at, Color("b8c0ca"), 6, Vector3(0, 0, PI / 2))


static func build(what: String, lp: LowPoly, glow: LowPoly) -> void:
	var dark := Color("22262f")
	var steel := Color("9aa2ad")
	var glass := Color("a9d9e8")
	match what:
		"Moto":
			var red := Color("d8342c")
			lp.box(Vector3(0.24, 0.3, 0.6), Vector3(0, 0.42, 0.02), steel.darkened(0.3))
			lp.box(Vector3(0.3, 0.24, 0.55), Vector3(0, 0.76, -0.24), red, Vector3(0.18, 0, 0))
			lp.box(Vector3(0.26, 0.1, 0.8), Vector3(0, 0.79, 0.42), dark, Vector3(0.08, 0, 0))
			lp.box(Vector3(0.22, 0.12, 0.3), Vector3(0, 0.84, 0.88), red, Vector3(0.35, 0, 0))
			lp.box(Vector3(0.3, 0.34, 0.12), Vector3(0, 0.9, -0.62), red, Vector3(0.45, 0, 0))
			lp.box(Vector3(0.26, 0.2, 0.03), Vector3(0, 1.12, -0.58), glass, Vector3(0.6, 0, 0))
			for side: float in [-0.11, 0.11]:
				lp.rod(Vector3(side, 0.34, -0.8), Vector3(side, 0.98, -0.52), 0.05, steel)
				lp.rod(Vector3(side, 0.34, 0.78), Vector3(side, 0.45, 0.1), 0.06, dark)
			lp.box(Vector3(0.72, 0.04, 0.05), Vector3(0, 1.02, -0.46), dark)
			lp.cyl(0.05, 0.07, 0.7, Vector3(0.2, 0.36, 0.55), steel, 7, Vector3(PI / 2 - 0.12, 0, 0))
			glow.ball(0.09, Vector3(0, 0.88, -0.72), Color("fff3c4"))
			glow.box(Vector3(0.14, 0.05, 0.03), Vector3(0, 0.84, 1.03), Color("ff4a3a"))
		"Vélo":
			var frame := Color("2f9e8f")
			for pair: Array in [[Vector3(0, 0.36, 0.58), Vector3(0, 0.42, 0.05)], [Vector3(0, 0.42, 0.05), Vector3(0, 0.92, 0.28)], [Vector3(0, 0.42, 0.05), Vector3(0, 0.86, -0.42)], [Vector3(0, 0.84, 0.24), Vector3(0, 0.9, -0.42)], [Vector3(0, 0.36, 0.58), Vector3(0, 0.84, 0.24)], [Vector3(0, 0.36, -0.62), Vector3(0, 1.02, -0.4)]]:
				lp.rod(pair[0], pair[1], 0.05, frame)
			lp.box(Vector3(0.16, 0.06, 0.28), Vector3(0, 0.95, 0.3), dark)
			lp.box(Vector3(0.56, 0.035, 0.04), Vector3(0, 1.06, -0.42), dark)
			for side: float in [-1.0, 1.0]:
				lp.box(Vector3(0.05, 0.04, 0.14), Vector3(side * 0.26, 1.06, -0.36), Color("a5593a"))
				lp.box(Vector3(0.1, 0.03, 0.1), Vector3(side * 0.13, 0.42 - side * 0.14, 0.05), dark)
			lp.cyl(0.1, 0.1, 0.02, Vector3(0.05, 0.42, 0.05), steel, 10, Vector3(0, 0, PI / 2))
			lp.box(Vector3(0.26, 0.2, 0.2), Vector3(0, 0.98, -0.62), Color("b98a56"))
		"Avion":
			var blue := Color("2f6fd0")
			var cream := Color("f2ead6")
			lp.cyl(0.52, 0.6, 2.6, Vector3(0, 0.95, -1.1), blue, 9, Vector3(PI / 2, 0, 0))
			lp.cyl(0.6, 0.16, 3.0, Vector3(0, 0.95, 1.6), blue, 9, Vector3(-PI / 2, 0, 0))
			lp.cyl(0.4, 0.55, 0.3, Vector3(0, 0.95, -2.5), cream, 9, Vector3(-PI / 2, 0, 0))
			for y: float in [0.72, 2.15]:
				lp.box(Vector3(8.0, 0.1, 1.2), Vector3(0, y, -0.95), cream)
				lp.box(Vector3(8.0, 0.11, 0.2), Vector3(0, y, -1.5), blue)
			for x: float in [-2.9, -0.65, 0.65, 2.9]:
				for z: float in [-1.35, -0.55]:
					lp.rod(Vector3(x, 0.75, z), Vector3(x, 2.13, z), 0.06, dark)
			for z: float in [-0.2, 1.0]:
				lp.box(Vector3(0.62, 0.06, 0.62), Vector3(0, 1.45, z), dark)
				lp.box(Vector3(0.56, 0.26, 0.03), Vector3(0, 1.6, z - 0.4), glass, Vector3(0.4, 0, 0))
			lp.box(Vector3(2.6, 0.07, 0.7), Vector3(0, 1.05, 2.8), cream)
			lp.box(Vector3(0.07, 1.0, 0.7), Vector3(0, 1.5, 2.85), Color("d8342c"))
			for side: float in [-0.7, 0.7]:
				lp.rod(Vector3(side, 0.28, -1.3), Vector3(side * 0.4, 0.7, -1.1), 0.07, dark)
			lp.rod(Vector3(-0.7, 0.28, -1.3), Vector3(0.7, 0.28, -1.3), 0.05, dark)
			lp.box(Vector3(0.06, 0.4, 0.1), Vector3(0, 0.6, 2.8), dark)
		"Car":
			var body := Color("e8b52e")
			lp.box(Vector3(2.4, 0.75, 8.4), Vector3(0, 0.88, 0), body)
			lp.box(Vector3(2.44, 0.12, 8.44), Vector3(0, 0.95, 0), Color("d2452f"))
			lp.box(Vector3(2.4, 0.16, 8.4), Vector3(0, 3.02, 0), body.lightened(0.25))
			lp.box(Vector3(2.2, 0.05, 8.2), Vector3(0, 1.0, 0), dark)
			for side: float in [-1.0, 1.0]:
				for i in 7:
					lp.box(Vector3(0.08, 1.75, 0.16), Vector3(side * 1.16, 2.1, -4.1 + i * 1.367), body.darkened(0.08))
			for z: float in [-4.14, 4.14]:
				lp.box(Vector3(2.4, 0.2, 0.1), Vector3(0, 2.85, z), body)
			for i in 4:
				for side: float in [-0.6, 0.6]:
					if i == 0 and side > 0.0:
						continue
					var z: float = [-3.0, -1.6, 0.0, 1.6][i]
					lp.box(Vector3(0.8, 0.12, 0.55), Vector3(side, 1.24, z), Color("3f5f9c"))
					lp.box(Vector3(0.8, 0.7, 0.12), Vector3(side, 1.6, z + 0.3), Color("4a6cae"))
			lp.cyl(0.24, 0.24, 0.04, Vector3(-0.6, 1.75, -3.6), dark, 10, Vector3(0.9, 0, 0))
			for side: float in [-0.85, 0.85]:
				glow.box(Vector3(0.4, 0.22, 0.06), Vector3(side, 0.85, -4.22), Color("fff3c4"))
				glow.box(Vector3(0.3, 0.2, 0.06), Vector3(side, 0.9, 4.22), Color("ff4a3a"))
		"Bateau":
			var wood := Color("9a5f38")
			lp.box(Vector3(1.6, 0.14, 3.6), Vector3(0, 0.34, 0.5), wood.darkened(0.25))
			for side: float in [-1.0, 1.0]:
				lp.box(Vector3(0.12, 0.62, 3.5), Vector3(side * 0.86, 0.64, 0.6), Color("f4f7fb"), Vector3(0, 0, -side * 0.12))
				lp.box(Vector3(0.18, 0.08, 3.5), Vector3(side * 0.9, 0.97, 0.6), wood)
				lp.box(Vector3(0.12, 0.62, 1.65), Vector3(side * 0.46, 0.66, -1.72), Color("f4f7fb"), Vector3(0, -side * 0.55, 0))
				lp.box(Vector3(0.18, 0.08, 1.65), Vector3(side * 0.47, 1.0, -1.72), wood, Vector3(0, -side * 0.55, 0))
			lp.box(Vector3(1.7, 0.62, 0.12), Vector3(0, 0.64, 2.32), Color("f4f7fb"))
			lp.box(Vector3(1.2, 0.1, 1.2), Vector3(0, 0.62, -1.5), wood)
			lp.cyl(0.2, 0.75, 4.4, Vector3(0, 0.2, 0.1), Color("d2452f"), 6, Vector3(-PI / 2, 0, 0))
			lp.box(Vector3(0.5, 0.36, 0.42), Vector3(0, 0.6, 0.35), Color("3f5f9c"))
			lp.box(Vector3(1.5, 0.12, 0.4), Vector3(0, 0.72, 1.35), wood)
			lp.box(Vector3(0.7, 0.55, 0.3), Vector3(0, 0.85, -0.55), Color("f4f7fb"))
			lp.box(Vector3(0.9, 0.36, 0.04), Vector3(0, 1.28, -0.72), glass, Vector3(0.4, 0, 0))
			lp.cyl(0.18, 0.18, 0.04, Vector3(0, 1.12, -0.36), dark, 9, Vector3(1.1, 0, 0))
			lp.box(Vector3(0.4, 0.5, 0.4), Vector3(0, 0.95, 2.55), dark)
		"Hélicoptère":
			var green := Color("3d8f5a")
			lp.box(Vector3(1.8, 0.4, 2.7), Vector3(0, 0.62, -0.2), green)
			lp.box(Vector3(1.7, 0.45, 0.5), Vector3(0, 0.85, -1.6), green, Vector3(0.5, 0, 0))
			lp.box(Vector3(1.6, 0.9, 0.04), Vector3(0, 1.55, -1.45), glass, Vector3(0.42, 0, 0))
			lp.box(Vector3(1.8, 0.2, 2.4), Vector3(0, 2.15, 0.0), green.lightened(0.1))
			lp.box(Vector3(1.7, 1.4, 0.2), Vector3(0, 1.45, 1.1), green)
			for x: float in [-0.82, 0.82]:
				lp.rod(Vector3(x, 0.8, 0.1), Vector3(x, 2.1, 0.1), 0.09, dark)
				lp.rod(Vector3(x, 1.0, -1.55), Vector3(x, 2.1, -1.1), 0.07, dark)
				lp.rod(Vector3(x * 1.1, 0.08, -1.5), Vector3(x * 1.1, 0.08, 1.3), 0.1, steel)
				for z: float in [-0.9, 0.7]:
					lp.rod(Vector3(x * 1.1, 0.1, z), Vector3(x * 0.7, 0.5, z), 0.07, steel)
			for x: float in [-0.42, 0.42]:
				for z: float in [-0.7, 0.4]:
					lp.box(Vector3(0.6, 0.12, 0.5), Vector3(x, 0.92, z), dark)
					lp.box(Vector3(0.6, 0.55, 0.1), Vector3(x, 1.2, z + 0.28), dark)
			lp.cyl(0.34, 0.12, 2.6, Vector3(0, 1.6, 2.4), green, 7, Vector3(-PI / 2, 0, 0))
			lp.box(Vector3(0.08, 0.9, 0.5), Vector3(0, 2.0, 3.6), Color("f0b62e"))
			lp.box(Vector3(1.1, 0.06, 0.35), Vector3(0, 1.65, 3.4), green)
			lp.cyl(0.08, 0.1, 0.4, Vector3(0, 2.4, 0), dark, 7)
			glow.ball(0.1, Vector3(0, 0.7, -1.75), Color("fff3c4"))
		"Cheval":
			var coat := Color("8a5532")
			var mane := Color("3a2418")
			lp.ball(0.42, Vector3(0, 1.15, 0.1), coat, Vector3(0.8, 0.85, 1.75))
			lp.cyl(0.17, 0.3, 0.85, Vector3(0, 1.6, -0.72), coat, 7, Vector3(-0.6, 0, 0))
			lp.box(Vector3(0.26, 0.3, 0.4), Vector3(0, 1.98, -0.98), coat, Vector3(-0.25, 0, 0))
			lp.box(Vector3(0.2, 0.22, 0.34), Vector3(0, 1.88, -1.24), coat.darkened(0.12), Vector3(-0.35, 0, 0))
			lp.box(Vector3(0.08, 0.02, 0.4), Vector3(0, 2.06, -1.16), Color("f1e8dc"), Vector3(-0.3, 0, 0))
			for side: float in [-0.09, 0.09]:
				lp.box(Vector3(0.06, 0.16, 0.05), Vector3(side, 2.2, -0.86), coat)
				lp.ball(0.03, Vector3(side * 1.5, 2.02, -1.06), Color("14100c"))
			for i in 5:
				lp.box(Vector3(0.09, 0.26, 0.2), Vector3(0, 2.12 - i * 0.16, -0.78 + i * 0.1), mane, Vector3(-0.6, 0, 0))
			lp.box(Vector3(0.12, 0.75, 0.14), Vector3(0, 0.98, 0.94), mane, Vector3(-0.3, 0, 0))
			lp.box(Vector3(0.72, 0.05, 0.62), Vector3(0, 1.49, 0.1), Color("b3262e"))
			lp.box(Vector3(0.44, 0.1, 0.5), Vector3(0, 1.53, 0.06), Color("4a2c1c"))
			lp.box(Vector3(0.36, 0.12, 0.08), Vector3(0, 1.62, 0.34), Color("4a2c1c"))
		"Dauphin":
			var skin := Color("5d88ad")
			lp.ball(0.46, Vector3(0, 0.6, -0.1), skin, Vector3(0.9, 0.85, 1.9))
			lp.ball(0.4, Vector3(0, 0.48, -0.2), Color("dfe9f1"), Vector3(0.82, 0.72, 1.8))
			lp.ball(0.31, Vector3(0, 0.66, -0.98), skin, Vector3(0.95, 0.95, 1.1))
			lp.box(Vector3(0.18, 0.11, 0.4), Vector3(0, 0.55, -1.38), skin.darkened(0.08), Vector3(-0.06, 0, 0))
			lp.box(Vector3(0.06, 0.34, 0.3), Vector3(0, 1.08, 0.5), skin.darkened(0.1), Vector3(-0.5, 0, 0))
			for side: float in [-1.0, 1.0]:
				lp.box(Vector3(0.5, 0.05, 0.24), Vector3(side * 0.52, 0.42, -0.42), skin.darkened(0.1), Vector3(0, side * 0.5, -side * 0.4))
				lp.ball(0.035, Vector3(side * 0.26, 0.74, -1.12), Color("10141a"))
		"Sous-marin":
			var yellow := Color("f2c230")
			lp.cyl(0.95, 0.95, 2.6, Vector3(0, 1.05, 0), yellow, 10, Vector3(PI / 2, 0, 0))
			lp.ball(0.95, Vector3(0, 1.05, -1.3), yellow, Vector3(1, 1, 0.85))
			lp.cyl(0.95, 0.3, 1.0, Vector3(0, 1.05, 1.8), yellow.darkened(0.06), 10, Vector3(-PI / 2, 0, 0))
			lp.box(Vector3(1.98, 0.12, 2.6), Vector3(0, 1.05, 0), Color("d2452f"))
			for i in 8:
				var a := TAU * i / 8.0
				lp.box(Vector3(0.62, 0.36, 0.08), Vector3(sin(a) * 0.75, 2.05, 0.15 + cos(a) * 0.95), yellow.darkened(0.1), Vector3(0, a, 0))
			lp.box(Vector3(1.2, 0.05, 1.6), Vector3(0, 1.94, 0.15), dark)
			lp.rod(Vector3(0.45, 2.0, 1.0), Vector3(0.45, 2.9, 1.0), 0.09, steel)
			lp.box(Vector3(0.14, 0.14, 0.3), Vector3(0.45, 2.95, 0.92), steel)
			for side: float in [-1.0, 1.0]:
				lp.box(Vector3(0.9, 0.08, 0.5), Vector3(side * 0.7, 1.05, 1.85), Color("d2452f"))
				lp.box(Vector3(0.16, 0.16, 3.0), Vector3(side * 0.55, 0.08, 0), dark)
				for z: float in [-0.8, 0.0, 0.8]:
					lp.cyl(0.24, 0.24, 0.08, Vector3(side * 0.94, 1.32, z), steel, 9, Vector3(0, 0, PI / 2))
					glow.cyl(0.17, 0.17, 0.1, Vector3(side * 0.95, 1.32, z), Color("bfeaf5"), 9, Vector3(0, 0, PI / 2))
			lp.box(Vector3(0.08, 0.9, 0.5), Vector3(0, 1.4, 1.95), Color("d2452f"))
			glow.ball(0.14, Vector3(0, 0.85, -2.05), Color("fff3c4"))
		"Tank":
			var paint := Color("6f7f4a")
			lp.box(Vector3(1.7, 0.55, 4.1), Vector3(0, 0.78, 0), paint)
			lp.box(Vector3(2.5, 0.12, 4.5), Vector3(0, 1.0, 0), paint.darkened(0.12))
			lp.box(Vector3(1.7, 0.7, 0.14), Vector3(0, 0.78, -2.12), paint.lightened(0.08), Vector3(0.55, 0, 0))
			lp.cyl(0.98, 1.02, 0.16, Vector3(0, 1.12, 0.3), Color("39424e"), 10)
			for side: float in [-1.0, 1.0]:
				# Chenilles : dessus, dessous et arrondis, autour des roues.
				lp.box(Vector3(0.5, 0.1, 3.7), Vector3(side, 0.72, 0), dark)
				lp.box(Vector3(0.5, 0.1, 3.4), Vector3(side, 0.05, 0), dark)
				for z: float in [-1.0, 1.0]:
					lp.cyl(0.385, 0.385, 0.5, Vector3(side, 0.385, z * 1.75), dark, 10, Vector3(0, 0, PI / 2))
				for i in 9:
					lp.box(Vector3(0.54, 0.05, 0.12), Vector3(side, 0.79, -1.7 + i * 0.425), Color("39424e"))
				glow.box(Vector3(0.26, 0.16, 0.06), Vector3(side * 0.66, 0.92, -2.24), Color("fff3c4"))
			lp.box(Vector3(1.2, 0.3, 0.4), Vector3(0, 1.18, 2.0), Color("5a4630"))


func _moving_parts() -> void:
	var dark := Color("22262f")
	match kind:
		"Tank":
			var top := LowPoly.new()
			_build_turret(top, Vector3.ZERO)
			_turret = top.node(_model, TURRET)
			var gun := LowPoly.new()
			_build_barrel(gun, Vector3.ZERO)
			_barrel = gun.node(_turret, BARREL)
		"Avion":
			var blade := LowPoly.new()
			blade.box(Vector3(0.16, 2.0, 0.05), Vector3.ZERO, Color("6b4a2e"))
			blade.ball(0.16, Vector3(0, 0, -0.05), Color("d8342c"))
			_turning.append([blade.node(_model, Vector3(0, 0.95, -2.72)), 0.0, Vector3.BACK])
		"Hélicoptère":
			var rotor := LowPoly.new()
			rotor.box(Vector3(6.4, 0.05, 0.26), Vector3.ZERO, dark)
			rotor.box(Vector3(0.26, 0.05, 6.4), Vector3.ZERO, dark)
			_turning.append([rotor.node(_model, Vector3(0, 2.62, 0)), 0.0, Vector3.UP])
			var tail := LowPoly.new()
			tail.box(Vector3(0.04, 1.2, 0.12), Vector3.ZERO, dark)
			_turning.append([tail.node(_model, Vector3(0.14, 1.7, 3.6)), 0.0, Vector3.RIGHT])
		"Sous-marin", "Bateau":
			var screw := LowPoly.new()
			for a: float in [0.0, PI / 3, -PI / 3]:
				screw.box(Vector3(0.12, 0.8 if kind == "Sous-marin" else 0.4, 0.05), Vector3.ZERO, Color("c98a2e"), Vector3(0, 0, a))
			_turning.append([screw.node(_model, Vector3(0, 1.05, 2.38) if kind == "Sous-marin" else Vector3(0, 0.3, 2.62)), 0.0, Vector3.BACK])
		"Cheval":
			for i in 4:
				var leg := LowPoly.new()
				leg.cyl(0.11, 0.07, 0.8, Vector3(0, -0.4, 0), Color("7a4a2c"), 6)
				leg.cyl(0.08, 0.09, 0.13, Vector3(0, -0.84, 0), Color("2a1b12"), 6)
				_legs.append(leg.node(_model, Vector3(-0.2 if i % 2 == 0 else 0.2, 0.92, -0.45 if i < 2 else 0.62)))
		"Dauphin":
			var fin := LowPoly.new()
			fin.cyl(0.24, 0.1, 0.7, Vector3(0, 0, 0.3), Color("5d88ad"), 7, Vector3(-PI / 2, 0, 0))
			for side: float in [-1.0, 1.0]:
				fin.box(Vector3(0.5, 0.05, 0.24), Vector3(side * 0.24, 0, 0.7), Color("4f769a"), Vector3(0, -side * 0.45, 0))
			_tail = fin.node(_model, Vector3(0, 0.6, 0.62))
