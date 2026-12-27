class_name NightLand
extends Level
## Un paysage de neige sous la lune, avec le vrai Père Noël à nos côtés : ce que la villa,
## le repaire et la tournée ont en commun.

const LEAN := 0.62 ## Le Père Noël s'assoit à côté de nous.

var saint := Saint.new()
var _props := LowPoly.new()
var _glow := LowPoly.new()
var _wing: Node3D ## L'aile du Père Noël.


## À surcharger : la hauteur du terrain.
func land(_x: float, _z: float) -> float:
	return 0.0


func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, land(p.x, p.z), p.z)


func _snow(x: float, z: float) -> Color:
	return Color("dfe9f5").darkened(0.06 * LowPoly.rand(x, z))


## Le ciel, la lune et les sommets, autour de ce point.
func _air(middle: Vector3, moon_from := Vector3(-28, 160, 0), fog := 0.0032, small_moon := true) -> void:
	snowy = true
	sky(Color("070d24"), Color("24346a"), 0.5, Color("1b2850"), fog)
	var moon := sun(Color("9cc2ff"), 0.85, moon_from)
	Scenery.night_sky(self, moon.basis.z, Vector3(-0.50, 0.40, -0.77), small_moon)
	Planet.create(self, Vector3(-0.50, 0.40, -0.77), 23.0, moon.basis.z, Color("24346a"), 0.4)
	Scenery.mountains(self, middle, 520.0, 18, Color("3a4870"))
	Scenery.clouds(self, middle, moon.basis.z, 7, false, Color("7f9acf"), Color("24346a"))
	Backdrop.create(self, Cumulus.night(Color("5a72ac"), Color("24346a")), moon.basis.z, 0.55)


## À la fin de _ready : tout ce qui a été posé, et le Père Noël.
func _finish() -> void:
	_props.node(self)
	_glow.node(self, Vector3.ZERO, "glow")
	add_child(saint)
	saint.free = true
	_wing = Loot.prop(Game.GLIDER)
	saint.add_child(_wing)
	_wing.scale *= 4.0
	_wing.position = Vector3(0, 2.7, 0)
	_wing.visible = false
	landings = Landings.create(self)


func _put(x: float, z: float, yaw := 0.0, size := 1.0) -> LowPoly:
	return _props.at(ground(Vector3(x, 0, z)), yaw, size)


func _sign(text: String, at: Vector3, yaw: float, size := 0.008) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = size
	label.position = at
	label.rotation.y = yaw
	add_child(label)
	Fonts.raise(label)


func begin() -> void:
	breeze = Breeze.create(self, land, false)
	breeze.snow = Fx.snowfall(player)
	player.set_mode(player.standing())
	player.cold = true


## Celui que suit le Père Noël : le premier d'entre nous qui soit debout.
func leader() -> int:
	for peer in Net.crew():
		if not downed.has(peer) and body_of(peer):
			return peer
	return Net.me()


## À pied, en voiture, en deltaplane ou sur un siège : il fait comme nous.
func _tag_along(dt: float) -> void:
	var peer := leader()
	var body := body_of(peer)
	if body == null:
		return
	var seat := vehicles.seat_of(peer)
	var aboard: Vehicle = vehicles.all.get(seat[0]) if not seat.is_empty() else null
	_wing.visible = false
	if aboard and aboard.kind == Vehicle.WING:
		_wing.visible = true
		var turn := aboard.global_basis.orthonormalized()
		var goal := aboard.global_position + turn * Vector3(3.6, 0.6, 1.4)
		saint.global_position = saint.global_position.lerp(goal, minf(1.0, 3.5 * dt))
		saint.global_basis = turn
		saint.figure.act("conduite", dt)
	elif aboard:
		var small := aboard.fit()
		var spare := aboard.riders.size() > 1 and aboard.riders[1] == 0
		var at := aboard.global_transform.orthonormalized()
		var place: Vector3 = aboard.spec.seats[1] if spare else Vector3(0, float(aboard.spec.size.y) * 0.72, float(aboard.spec.size.z) * 0.3)
		saint.global_transform = at * Transform3D(Basis.from_scale(Vector3.ONE * small), place + Vector3.DOWN * saint.figure.seat_height() * small)
		saint.figure.act("conduite", dt)
	elif body.mode == Player.Mode.SIT:
		saint.global_transform = Transform3D(Basis(Vector3.UP, body.rotation.y if body is Avatar else player.bench.global_rotation.y), body.global_position) * Transform3D(Basis.IDENTITY, Vector3(-LEAN * 1.2, 0, 0))
		saint.figure.act("conduite", dt)
	else:
		saint.global_basis = Basis(Vector3.UP, saint.rotation.y)
		if saint.global_position.distance_to(body.feet()) > 40.0: # Resté sur le toit, ou ailleurs.
			saint.global_position = body.feet() + Vector3(1.5, 0, 1.5)
		saint.follow(body, dt)
		var under := _floor_below(saint.global_position + Vector3.UP * 0.8).y
		saint.global_position.y = move_toward(saint.global_position.y, under, 14.0 * dt)
