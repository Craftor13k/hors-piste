class_name LowPoly
extends RefCounted
## Assemble des formes en un seul maillage à facettes, coloré par sommet :
## un appel de rendu par objet, sans texture. Chaque facette reçoit une
## légère variation de teinte, ce qui donne le relief "papier plié".

const BAND := 45.0 ## Longueur d'une bande de terrain.

## La matière éclairée de tout le décor, une seule pour ne pas figer les
## navigateurs (voir Daylight). Ses réglages en font aussi celle des plantes qui
## plient au vent.
##
## Le style vient de light() : la lumière tombe par paliers francs, et l'ombre est
## remplie de traits de crayon. Ils suivent l'objet, sans glisser quand on bouge, et
## gardent leur écart à l'écran : en reculant, un trait sur deux s'efface.
const LIT := """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float give = 0.0; // De combien la plante se penche, à cette hauteur (Breeze).
uniform float high = 8.0;
uniform float now = 0.0;
varying vec3 place;
varying vec3 facet;
varying float stroke; // 1 sur un trait de crayon.

const float GAP = 9.0; // Pixels entre deux traits.

void vertex() {
	place = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	facet = NORMAL;
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
	if (give > 0.0) {
		mat3 turn = mat3(MODEL_MATRIX);
		vec3 root = MODEL_MATRIX[3].xyz;
		float size = length(turn[1]);
		// La rafale : la même formule que Breeze.gust_at.
		float gust = smoothstep(-0.2, 1.0, sin(now * 0.55 - root.x * 0.045 + sin(root.z * 0.021 + now * 0.07) * 1.4));
		float quiver = sin(now * 2.1 + root.x * 0.7 + root.z * 0.9);
		float lean = give * pow(max(VERTEX.y, 0.0) * size / high, 1.6) * (0.1 + 0.8 * gust + 0.18 * quiver * (0.4 + gust));
		vec3 push = vec3(lean, 0.0, lean * 0.25 * quiver);
		// Le bout des branches frémit.
		push.y = sin(now * 5.3 + VERTEX.x * 2.7 + VERTEX.z * 3.1 + root.x) * length(VERTEX.xz) * size * 0.03 * (0.25 + gust);
		VERTEX += transpose(turn) * push / (size * size);
	}
}

float pencil(vec2 at, float grain) {
	float across = dot(at, vec2(0.80, 0.60));
	float along = dot(at, vec2(-0.60, 0.80));
	float level = log2(max(grain, 0.00001) * GAP);
	float fine = exp2(-floor(level));
	float shake = along * fine;
	// La main tremble un peu, et appuie plus ou moins.
	float line = across * fine + 0.10 * sin(shake * 0.9 + 1.7 * sin(shake * 0.31));
	float number = floor(line + 0.5);
	float width = 0.19 + 0.08 * sin(shake * 1.3 + number * 2.4);
	width *= mix(1.0, 1.0 - fract(level), mod(number, 2.0));
	float blur = grain * fine * 0.8;
	return (1.0 - smoothstep(width - blur, width + blur, abs(line - number))) * smoothstep(0.0, 0.06, width);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.92;

	vec3 side = abs(facet);
	vec2 at = side.y > max(side.x, side.z) ? place.xz : (side.x > side.z ? place.zy : place.xy);
	stroke = mix(pencil(at, length(fwidth(place)) * 0.7), 0.4, smoothstep(45.0, 120.0, -VERTEX.z));
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	// Du soleil, l'atténuation est une ombre portée ; d'une lampe, c'est la distance.
	float shown = LIGHT_IS_DIRECTIONAL ? ATTENUATION : 1.0;
	float reach = LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION;
	float bright = smoothstep(0.02, 0.07, facing) * smoothstep(0.35, 0.65, shown);
	float tone = 0.6 * facing + 0.4 * mix(0.35, 0.62, smoothstep(0.28, 0.33, facing));
	float shade = (LIGHT_IS_DIRECTIONAL ? 0.34 : 0.14) * (1.0 - stroke);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * reach * mix(shade, tone, bright);
}"""

static var _lit: Shader
static var _materials: Dictionary[String, Material] = {}
static var _unit_faces: Dictionary[String, PackedVector3Array] = {}

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var colors := PackedColorArray()
var xf := Transform3D.IDENTITY ## Repère appliqué aux formes suivantes.
var tone := 0.13 ## Amplitude de la variation de teinte par facette.


## kind : "lit", "glow" (non éclairé) ou "sky" (non éclairé, sans brouillard).
## commit() accepte aussi "leaf" et "grass", que le vent penche (Breeze).
static func material(kind := "lit") -> Material:
	if not _materials.has(kind):
		if kind == "lit":
			_materials[kind] = lit()
		else:
			var m := plain()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.disable_fog = kind == "sky"
			_materials[kind] = m
	return _materials[kind]


## La matière du décor, à régler (LIT).
static func lit() -> ShaderMaterial:
	if _lit == null:
		_lit = Shader.new()
		_lit.code = LIT
	var m := ShaderMaterial.new()
	m.shader = _lit
	return m


## La même faite par le moteur, pour ce qui doit être transparent ou non éclairé.
static func plain() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.92
	return m


## Bruit pseudo-aléatoire stable entre 0 et 1.
static func rand(a: float, b := 0.0, c := 0.0) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453, 1.0)


## Place les formes suivantes à cet endroit.
func at(pos: Vector3, yaw := 0.0, size := 1.0) -> LowPoly:
	xf = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), pos)
	return self


func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	a = xf * a
	b = xf * b
	c = xf * c
	var normal := (c - a).cross(b - a)
	if normal.length_squared() < 1e-10:
		return
	normal = normal.normalized()
	var k := 1.0 + (rand(a.x + c.y, a.y + b.z, b.x + c.z) - 0.5) * tone
	var shade := Color(color.r * k, color.g * k, color.b * k, color.a)
	for v: Vector3 in [a, b, c]:
		verts.append(v)
		norms.append(normal)
		colors.append(shade)


## Triangle orienté vers l'extérieur d'un volume convexe de centre donné.
func facet(a: Vector3, b: Vector3, c: Vector3, center: Vector3, color: Color) -> void:
	if (c - a).cross(b - a).dot((a + b + c) / 3.0 - center) >= 0.0:
		triangle(a, b, c, color)
	else:
		triangle(a, c, b, color)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, center: Vector3, color: Color) -> void:
	facet(a, b, c, center, color)
	facet(a, c, d, center, color)


static func _faces(kind: String) -> PackedVector3Array:
	if not _unit_faces.has(kind):
		var mesh: PrimitiveMesh
		if kind == "box":
			mesh = BoxMesh.new()
		elif kind == "prism":
			mesh = PrismMesh.new()
		else:
			var sphere := SphereMesh.new()
			sphere.radius = 1.0
			sphere.height = 2.0
			sphere.radial_segments = 8
			sphere.rings = 4
			mesh = sphere
		_unit_faces[kind] = mesh.get_faces()
	return _unit_faces[kind]


func _stamp(kind: String, local: Transform3D, color: Color) -> LowPoly:
	var faces := _faces(kind)
	for i in range(0, faces.size(), 3):
		triangle(local * faces[i], local * faces[i + 1], local * faces[i + 2], color)
	return self


func box(size: Vector3, pos: Vector3, color: Color, rot := Vector3.ZERO) -> LowPoly:
	return _stamp("box", Transform3D(Basis.from_euler(rot) * Basis.from_scale(size), pos), color)


func ball(radius: float, pos: Vector3, color: Color, stretch := Vector3.ONE) -> LowPoly:
	return _stamp("ball", Transform3D(Basis.from_scale(stretch * radius), pos), color)


## Toit à deux pentes, faîtage le long de Z.
func roof(width: float, height: float, depth: float, pos: Vector3, color: Color) -> LowPoly:
	return _stamp("prism", Transform3D(Basis.from_scale(Vector3(width, height, depth)), pos), color)


func cyl(top: float, bottom: float, height: float, pos: Vector3, color: Color, sides := 6, rot := Vector3.ZERO) -> LowPoly:
	var basis := Basis.from_euler(rot)
	var up := basis * Vector3(0, height / 2, 0)
	for i in sides:
		var a := basis * Vector3(sin(TAU * i / sides), 0, cos(TAU * i / sides))
		var b := basis * Vector3(sin(TAU * (i + 1) / sides), 0, cos(TAU * (i + 1) / sides))
		quad(pos - up + a * bottom, pos - up + b * bottom, pos + up + b * top, pos + up + a * top, pos, color)
		facet(pos + up, pos + up + a * top, pos + up + b * top, pos, color)
		facet(pos - up, pos - up + a * bottom, pos - up + b * bottom, pos, color)
	return self


## Câble ou barre entre deux points.
func rod(from: Vector3, to: Vector3, thickness: float, color: Color) -> LowPoly:
	var steep := absf((to - from).normalized().y) > 0.99
	var basis := Basis.looking_at(to - from, Vector3.FORWARD if steep else Vector3.UP) * Basis.from_scale(Vector3(thickness, thickness, from.distance_to(to)))
	return _stamp("box", Transform3D(basis, (from + to) / 2.0), color)


## Rocher irrégulier ; les facettes tournées vers le ciel portent de la neige.
func rock(radius: float, pos: Vector3, color: Color, variant := 0.0, stretch := Vector3.ONE, snow := Color("eef5fb"), snow_from := 0.62) -> LowPoly:
	var faces := _faces("ball")
	for i in range(0, faces.size(), 3):
		var p: Array[Vector3] = []
		for k in 3:
			var f := faces[i + k]
			p.append(f * stretch * radius * (0.72 + 0.5 * rand(roundf(f.x * 90), roundf(f.y * 90) + variant, roundf(f.z * 90))))
		var normal := (p[2] - p[0]).cross(p[1] - p[0]).normalized()
		triangle(pos + p[0], pos + p[1], pos + p[2], snow if normal.y > snow_from else color)
	return self


## Sapin à étages de branches tombantes. detail = false : version lointaine.
static func tree(variant := 0, detail := true, snowy := true) -> ArrayMesh:
	var lp := LowPoly.new()
	lp.tone = 0.24
	var s := variant * 7.31 + 1.0
	lp.cyl(0.05, 0.27, 5.4 if detail else 1.6, Vector3(0, 2.4 if detail else 0.5, 0), Color("6b4229"), 6)
	var tiers := 7 if detail else 3
	var points := 7 if detail else 5
	for t in tiers:
		var f := float(t) / (tiers - 1)
		var y := lerpf(1.25, 4.9, f)
		var radius := lerpf(1.95, 0.5, pow(f, 0.85)) * (0.9 + 0.2 * rand(s, t))
		var rise := 1.25 if detail else 2.2
		var peak := Vector3(0, y + rise, 0)
		var green := Color("1f6b45").lerp(Color("4fa35c"), f * 0.7 + 0.3 * rand(t, s))
		var turn := rand(s, t, 3) * TAU
		for i in points:
			var a := turn + TAU * i / points
			var half := PI / points
			var reach := radius * (0.82 + 0.4 * rand(i, t, s))
			var tip := Vector3(sin(a) * reach, y - 0.35 - 0.3 * rand(t, i, s), cos(a) * reach)
			var left := Vector3(sin(a - half) * radius * 0.6, y + 0.12, cos(a - half) * radius * 0.6)
			var right := Vector3(sin(a + half) * radius * 0.6, y + 0.12, cos(a + half) * radius * 0.6)
			var inside := Vector3(0, y - 0.5, 0)
			lp.facet(peak, left, tip, inside, green)
			lp.facet(peak, tip, right, inside, green.darkened(0.12))
			if detail:
				var under := Vector3(0, y + 0.3, 0)
				lp.facet(under, left, tip, peak, green.darkened(0.45))
				lp.facet(under, tip, right, peak, green.darkened(0.5))
			if snowy and (detail or t == tiers - 1):
				var up := Vector3(0, 0.05, 0)
				var white := Color("edf5fb")
				var cover := 0.34 + 0.3 * rand(i, s, t)
				lp.facet(peak + up, peak.lerp(left, cover * 0.8) + up, peak.lerp(tip, cover) + up, inside, white)
				lp.facet(peak + up, peak.lerp(tip, cover) + up, peak.lerp(right, cover * 0.8) + up, inside, white)
	return lp.commit("leaf")


## Montagne à arêtes irrégulières, enneigée au sommet.
func mountain(radius: float, height: float, pos: Vector3, variant: float, stone := Color("5d6a86"), snow := Color("eaf2fa")) -> LowPoly:
	const RINGS := 6
	const SIDES := 11
	var rows: Array[PackedVector3Array] = []
	for r in RINGS + 1:
		var f := float(r) / RINGS
		var row := PackedVector3Array()
		for i in SIDES:
			var a := TAU * i / SIDES + r * 0.23
			var jag := 0.68 + 0.64 * rand(i, r, variant)
			var spread := radius * pow(1.0 - f, 1.25) * jag
			row.append(pos + Vector3(sin(a) * spread, height * f * (0.88 + 0.2 * rand(r, i, variant + 5)) if r < RINGS else height, cos(a) * spread))
		rows.append(row)
	for r in RINGS:
		for i in SIDES:
			var j := (i + 1) % SIDES
			var line := 0.42 + 0.3 * rand(i, variant, r)
			var color := snow if float(r) / RINGS > line else stone.lightened(0.12 * rand(r, i))
			var center := pos + Vector3(0, height * 0.1, 0)
			facet(rows[r][i], rows[r][j], rows[r + 1][j], center, color)
			facet(rows[r][i], rows[r + 1][j], rows[r + 1][i], center, color.darkened(0.06))
	return self


func commit(kind := "lit") -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, Breeze.skin(kind) if Breeze.SOFT.has(kind) else material(kind))
	return mesh


func node(parent: Node, pos := Vector3.ZERO, kind := "lit") -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = commit(kind)
	instance.position = pos
	if kind != "lit":
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


static func solid_box(parent: Node, size: Vector3, pos: Vector3, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	body.position = pos
	body.rotation.y = yaw
	parent.add_child(body)
	return body


static func scatter(parent: Node, mesh: Mesh, spots: Array[Transform3D]) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = spots.size()
	for i in spots.size():
		multi.set_instance_transform(i, spots[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	parent.add_child(instance)
	return instance


## Forêt découpée en secteurs : détaillée de près, simplifiée au loin.
static func forest(parent: Node, spots: Array[Transform3D]) -> void:
	var near := 60.0 if Game.low_quality else 110.0
	var meshes: Array[ArrayMesh] = []
	for i in 4:
		meshes.append(tree(i, true))
	var simple := tree(1, false)
	var sectors: Dictionary[Vector2i, Array] = {}
	for spot in spots:
		var key := Vector2i(floori(spot.origin.x / 45.0), floori(spot.origin.z / 45.0))
		if not sectors.has(key):
			sectors[key] = []
		sectors[key].append(spot)
	for key in sectors:
		var list: Array[Transform3D] = []
		list.assign(sectors[key])
		var detailed := scatter(parent, meshes[posmod(key.x * 3 + key.y, 4)], list)
		detailed.visibility_range_end = near
		var far := scatter(parent, simple, list)
		far.visibility_range_begin = near
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Terrain à facettes depuis une fonction de hauteur height.call(x, z). Il est fait
## de bandes : au plus huit lampes éclairent un même maillage.
static func terrain(parent: Node, height: Callable, from: Vector2, to: Vector2, step: float, tint: Callable, solid := true) -> Array[MeshInstance3D]:
	var bands: Array[MeshInstance3D] = []
	var faces := PackedVector3Array()
	var rows := maxi(1, int(BAND / step))
	var z := from.y
	while z < to.y:
		var lp := LowPoly.new()
		lp.tone = 0.05
		for row in rows:
			var x := from.x
			while x < to.x and z < to.y:
				var a := Vector3(x, height.call(x, z), z)
				var b := Vector3(x + step, height.call(x + step, z), z)
				var c := Vector3(x + step, height.call(x + step, z + step), z + step)
				var d := Vector3(x, height.call(x, z + step), z + step)
				var color: Color = tint.call(x, z)
				lp.triangle(a, b, c, color)
				lp.triangle(a, c, d, color.darkened(0.03))
				x += step
			z += step
		bands.append(lp.node(parent))
		if solid:
			faces.append_array(lp.verts)
	if solid:
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		var body := StaticBody3D.new()
		body.add_child(collider)
		parent.add_child(body)
	return bands


## Hauteur exacte du terrain affiché (sur la facette, pas sur la courbe).
static func surface(height: Callable, from: Vector2, step: float, x: float, z: float) -> float:
	var cx := floorf((x - from.x) / step) * step + from.x
	var cz := floorf((z - from.y) / step) * step + from.y
	var u := (x - cx) / step
	var v := (z - cz) / step
	var a: float = height.call(cx, cz)
	var c: float = height.call(cx + step, cz + step)
	if u >= v:
		var b: float = height.call(cx + step, cz)
		return a + u * (b - a) + v * (c - b)
	var d: float = height.call(cx, cz + step)
	return a + v * (d - a) + u * (c - d)
