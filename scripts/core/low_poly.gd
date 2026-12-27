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
uniform float snow = 0.0; // 1 : le manteau neigeux, avec son relief, ses paillettes et ses ombres bleues.
uniform float dressed = 0.0; // 1 : la couleur vient de cette image (Noel).
uniform sampler2D cloth : source_color, filter_linear_mipmap;
uniform sampler2D relief : filter_linear_mipmap, repeat_enable, hint_normal;
varying float spark;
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
	ALBEDO = dressed > 0.5 ? texture(cloth, UV).rgb : COLOR.rgb;
	ROUGHNESS = 0.92;
	spark = 0.0;
	if (snow > 0.5) {
		float far = length(VERTEX);
		vec2 at = place.xz;
		// Des congères, puis les rides que le vent creuse, puis le grain de la neige.
		vec2 drift = texture(relief, at * 0.021).rg - 0.5;
		vec2 ripple = texture(relief, vec2(at.x * 0.27 + at.y * 0.07, at.y * 0.17 - at.x * 0.04) + drift * 0.12).rg - 0.5;
		vec2 crumb = texture(relief, at * 0.83).rg - 0.5;
		vec2 grit = texture(relief, at * 4.7).rg - 0.5;
		vec2 lean = drift * 0.75 + ripple * 0.42 * (1.0 - smoothstep(25.0, 110.0, far)) + crumb * 0.5 * (1.0 - smoothstep(10.0, 45.0, far)) + grit * 0.5 * (1.0 - smoothstep(2.0, 11.0, far));
		vec3 n = normalize(facet + vec3(lean.x, 0.0, lean.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		// Le creux d'une ride est plus bleu que sa crête.
		ALBEDO *= mix(vec3(0.90, 0.95, 1.0), vec3(1.0), smoothstep(-0.22, 0.12, ripple.x + crumb.y * 0.6));
		// Chaque cristal est un petit miroir : il ne brille que sous un certain angle.
		float level = exp2(floor(log2(max(far, 1.5) * 1.3)));
		vec2 cell = floor(at * 110.0 / level);
		vec3 q = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
		q += dot(q, q.yzx + 33.33);
		vec3 mirror = fract((q.xxy + q.yzz) * q.zyx);
		vec3 eye = (INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).xyz;
		float turn = fract(mirror.x + dot(eye, vec3(7.0, 5.0, 9.0) * (0.6 + mirror.y)));
		spark = step(0.965, mirror.z) * smoothstep(0.80, 0.97, turn) * (1.0 - smoothstep(18.0, 60.0, far));
	}

	vec3 side = abs(facet);
	vec2 at = side.y > max(side.x, side.z) ? place.xz : (side.x > side.z ? place.zy : place.xy);
	stroke = mix(pencil(at, length(fwidth(place)) * 0.7), 0.4, smoothstep(45.0, 120.0, -VERTEX.z));
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	// Du soleil, l'atténuation est une ombre portée ; d'une lampe, c'est la distance.
	float shown = LIGHT_IS_DIRECTIONAL ? ATTENUATION : 1.0;
	float reach = LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION;
	if (snow > 0.5) {
		// La lumière entre dans la neige et ressort un peu plus loin : pas de palier,
		// une ombre douce et bleue, et un éclat rasant face au soleil.
		float wrap = clamp((facing + 0.22) / 1.22, 0.0, 1.0);
		float open = smoothstep(0.12, 0.88, shown);
		float glance = pow(max(dot(-VIEW, LIGHT), 0.0), 5.0) * smoothstep(0.0, 0.25, facing) * (1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		vec3 lit = vec3(1.02) * pow(wrap, 1.25) + vec3(0.55 * glance + 3.2 * spark * wrap);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		lit *= 0.74; // Les navigateurs additionnent les lumières plus fort.
#endif
		vec3 dim = vec3(0.13, 0.20, 0.34) * (0.4 + 0.6 * wrap);
		// Même sous un soleil doré, la neige reste blanche : elle n'en prend qu'une teinte.
		vec3 tinted = LIGHT_IS_DIRECTIONAL ? mix(LIGHT_COLOR, vec3(dot(LIGHT_COLOR, vec3(0.45, 0.4, 0.15))), 0.62) : LIGHT_COLOR;
		DIFFUSE_LIGHT += tinted / PI * reach * mix(dim, lit, open);
	} else {
		float bright = smoothstep(0.02, 0.07, facing) * smoothstep(0.35, 0.65, shown);
		float tone = 0.6 * facing + 0.4 * mix(0.35, 0.62, smoothstep(0.28, 0.33, facing));
		float shade = (LIGHT_IS_DIRECTIONAL ? 0.34 : 0.14) * (1.0 - stroke);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * reach * mix(shade, tone, bright);
	}
}"""

## Mode Minimum : la même matière, sans les traits de crayon.
const PENCIL := "mix(pencil(at, length(fwidth(place)) * 0.7), 0.4, smoothstep(45.0, 120.0, -VERTEX.z))"

## Le personnage : la même matière, avec sa teinture, ses fleurs et sa peinture. Seul le
## joueur la porte, pour ne pas la faire payer à tout le décor.
const DYE_WORDS := """
uniform float dye = 0.0; // De combien la teinture recouvre l'image.
uniform float boost = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float marked = 0.0; // 1 : le bleu de marks dit ce qui se teint et se peint : tout, sauf les yeux.
uniform sampler2D marks : filter_linear_mipmap;
uniform float painted = 0.0;
uniform sampler2D paint : source_color, filter_linear;
"""
const DYE_WORK := """
	vec4 mark = marked > 0.5 ? texture(marks, UV) : vec4(0.0, 0.0, 1.0, 1.0);
	float gray = max(ALBEDO.r, max(ALBEDO.g, ALBEDO.b)) * boost;
	ALBEDO = mix(ALBEDO, min(vec3(gray), vec3(1.0)) * tint, dye * mark.b);
	if (painted > 0.5) {
		// Les mailles et les plis restent visibles : la peinture est plus sombre dans leurs creux.
		vec4 coat = texture(paint, UV);
		float thread = dot(texture(cloth, UV).rgb, vec3(0.3, 0.6, 0.1));
		float around = dot(textureLod(cloth, UV, 5.0).rgb, vec3(0.3, 0.6, 0.1));
		vec3 worn = coat.rgb / max(coat.a, 0.01) * clamp(pow(thread / max(around, 0.02), 1.25), 0.3, 1.35);
		ALBEDO = mix(ALBEDO, min(worn, vec3(1.0)), smoothstep(0.35, 0.65, coat.a) * step(0.5, mark.b));
	}
"""
const DRESSED := "	ALBEDO = dressed > 0.5 ? texture(cloth, UV).rgb : COLOR.rgb;\n"

## Sans le style cartoon : la lumière baisse en douceur, sans palier ni trait.
const STEPS := "		DIFFUSE_LIGHT += LIGHT_COLOR / PI * reach * mix(shade, tone, bright);\n"
const SMOOTH := "		DIFFUSE_LIGHT += LIGHT_COLOR / PI * reach * clamp(facing, 0.0, 1.0) * mix(0.08, 1.0, smoothstep(0.0, 1.0, shown)) * 0.95;\n"

## Des verres miroir : un ciel de montagne inventé s'y reflète, avec un éclat qui passe.
const MIRROR := """shader_type spatial;
render_mode unshaded;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 way = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
	float up = way.y;
	vec3 sky = mix(vec3(0.62, 0.80, 0.98), vec3(0.05, 0.16, 0.42), smoothstep(0.0, 0.75, up));
	float ridge = 0.05 * sin(atan(way.x, way.z) * 9.0) + 0.035 * sin(atan(way.x, way.z) * 23.0 + 1.0);
	vec3 low = mix(vec3(0.10, 0.12, 0.18), vec3(0.55, 0.60, 0.70), smoothstep(-0.1, -0.7, up));
	vec3 seen = mix(low, sky, smoothstep(ridge - 0.02, ridge + 0.02, up));
	seen += vec3(1.0, 0.72, 0.36) * exp(-abs(up - ridge) * 9.0) * 0.45; // L'horizon, au soleil couchant.
	// Le soleil, et un reflet qui balaie les verres de temps en temps.
	seen += vec3(1.0, 0.96, 0.86) * pow(max(dot(way, normalize(vec3(0.45, 0.62, 0.55))), 0.0), 60.0) * 2.2;
	float sweep = fract(TIME * 0.6) * 6.0 - 1.5;
	float across = VERTEX.x * 0.9 + VERTEX.y * 0.5 - (NODE_POSITION_VIEW.x * 0.9 + NODE_POSITION_VIEW.y * 0.5);
	seen += vec3(0.9, 0.95, 1.0) * (1.0 - smoothstep(0.05, 0.13, abs(across * 2.2 - sweep * 0.35))) * 0.85;
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(seen, vec3(0.85, 0.93, 1.0), edge * 0.6);
	if (!OUTPUT_IS_SRGB) {
		ALBEDO = pow(ALBEDO, vec3(1.7));
	}
}"""

static var _assets: Dictionary[String, ArrayMesh] = {}
static var _snow_relief: ImageTexture
static var _lit: Shader
static var _suit: Shader
static var _suits: Dictionary[String, ShaderMaterial] = {}
static var _mirror: ShaderMaterial
static var _materials: Dictionary[String, Material] = {}
static var _unit_faces: Dictionary[String, PackedVector3Array] = {}

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var colors := PackedColorArray()
var xf := Transform3D.IDENTITY ## Repère appliqué aux formes suivantes.
var tone := 0.13 ## Amplitude de la variation de teinte par facette.


## Le relief de la neige : une texture calculée au premier usage, qui se répète.
static func _relief() -> ImageTexture:
	if _snow_relief == null:
		var noise := FastNoiseLite.new()
		noise.seed = 7
		noise.frequency = 0.022
		noise.fractal_octaves = 4
		var picture := noise.get_seamless_image(256, 256)
		picture.bump_map_to_normal_map(9.0)
		picture.generate_mipmaps()
		_snow_relief = ImageTexture.create_from_image(picture)
	return _snow_relief


## kind : "lit", "snow" (le sol enneigé), "glow" (non éclairé) ou "sky" (non
## éclairé, sans brouillard).
## commit() accepte aussi "leaf" et "grass", que le vent penche (Breeze).
static func material(kind := "lit") -> Material:
	if not _materials.has(kind):
		if kind == "lit":
			_materials[kind] = lit()
		elif kind == "snow":
			var ground := lit()
			ground.set_shader_parameter("snow", 1.0)
			ground.set_shader_parameter("relief", _relief())
			_materials[kind] = ground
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
		refresh()
	var m := ShaderMaterial.new()
	m.shader = _lit
	return m


## La même matière, avec les couleurs d'une image. Une par image.
static func cloth(path: String) -> ShaderMaterial:
	if not _materials.has(path):
		var m := lit()
		m.set_shader_parameter("cloth", load(path))
		m.set_shader_parameter("dressed", 1.0)
		_materials[path] = m
	return _materials[path]


## Un modèle aux matières unies devient une seule surface, colorée par sommet.
## skip : le début du nom des matières à laisser de côté.
static func repaint(from: Mesh, skip := "-") -> ArrayMesh:
	var all := SurfaceTool.new()
	all.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in from.get_surface_count():
		var paint := from.surface_get_material(i) as BaseMaterial3D
		if paint.resource_name.begins_with(skip):
			continue
		var arrays := from.surface_get_arrays(i)
		var tints := PackedColorArray()
		tints.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		tints.fill(Color(paint.albedo_color, 1.0))
		arrays[Mesh.ARRAY_COLOR] = tints
		arrays[Mesh.ARRAY_TANGENT] = null
		arrays[Mesh.ARRAY_TEX_UV] = null
		var one := ArrayMesh.new()
		one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		all.append_from(one, 0, Transform3D.IDENTITY)
	return all.commit()


## Un petit modèle aux couleurs unies, prêt à poser. Un par fichier.
static func asset(file: String) -> Mesh:
	if not _assets.has(file):
		var whole := SurfaceTool.new()
		whole.begin(Mesh.PRIMITIVE_TRIANGLES)
		var model := (load("res://assets/%s.glb" % file) as PackedScene).instantiate()
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			whole.append_from(repaint(part.mesh), 0, part.transform)
		model.free()
		_assets[file] = whole.commit()
		_assets[file].surface_set_material(0, material())
	return _assets[file]


## Le mode de détails ou le style a changé.
static func refresh() -> void:
	var code := LIT.replace(PENCIL, "0.4") if Game.quality == Quality.Mode.LOW else LIT
	if not Game.cartoon:
		code = code.replace(PENCIL, "0.4").replace(STEPS, SMOOTH)
	if _lit and _lit.code != code:
		_lit.code = code
	if _suit:
		code = code.replace("varying float spark;", DYE_WORDS + "varying float spark;").replace(DRESSED, DRESSED + DYE_WORK)
		if _suit.code != code:
			_suit.code = code


## La matière du joueur. wanted : ses réglages (voir DYE_WORDS), cloth et marks en chemins.
static func suit(wanted: Dictionary) -> ShaderMaterial:
	if _suit == null:
		_suit = Shader.new()
		refresh()
	var key := str(wanted)
	if _suits.has(key):
		return _suits[key]
	if _suits.size() > 80: # Une roue des couleurs en demande une à chaque geste.
		_suits.clear()
	var m := ShaderMaterial.new()
	m.shader = _suit
	for name: String in wanted:
		var value: Variant = wanted[name]
		m.set_shader_parameter(name, load(value) if value is String else value)
	m.set_shader_parameter("dressed", 1.0 if wanted.has("cloth") else 0.0)
	m.set_shader_parameter("marked", 1.0 if wanted.has("marks") else 0.0)
	m.set_shader_parameter("painted", 1.0 if wanted.has("paint") else 0.0)
	_suits[key] = m
	return m


static func mirror() -> ShaderMaterial:
	if _mirror == null:
		_mirror = ShaderMaterial.new()
		_mirror.shader = Shader.new()
		_mirror.shader.code = MIRROR
	return _mirror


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


## Ajoute un petit modèle (voir asset). inward : rapproche ses deux côtés d'autant,
## comme deux skis que l'on porte ensemble.
func graft(file: String, where := Transform3D.IDENTITY, inward := 0.0) -> LowPoly:
	var all := asset(file).surface_get_arrays(0)
	var points: PackedVector3Array = all[Mesh.ARRAY_VERTEX]
	var tints: PackedColorArray = all[Mesh.ARRAY_COLOR]
	var order := PackedInt32Array()
	if all[Mesh.ARRAY_INDEX] == null:
		order = PackedInt32Array(range(points.size()))
	else:
		order = all[Mesh.ARRAY_INDEX]
	for i in range(0, order.size(), 3):
		var by := Vector3(-inward * signf(points[order[i]].x), 0, 0)
		triangle(where * (points[order[i]] + by), where * (points[order[i + 1]] + by), where * (points[order[i + 2]] + by), tints[order[i]])
	return self


func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	a = xf * a
	b = xf * b
	c = xf * c
	var normal := (c - a).cross(b - a)
	if normal.length_squared() < 1e-16:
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


## Terrain enneigé, aux pentes lissées, depuis une fonction de hauteur height.call(x, z). Il est fait
## de bandes : au plus huit lampes éclairent un même maillage.
static func terrain(parent: Node, height: Callable, from: Vector2, to: Vector2, step: float, tint: Callable, solid := true) -> Array[MeshInstance3D]:
	var bands: Array[MeshInstance3D] = []
	var faces := PackedVector3Array()
	var rows := maxi(1, int(BAND / step))
	var wide := ceili((to.x - from.x) / step)
	var long := ceili((to.y - from.y) / step)
	# Une rangée de plus de chaque côté, pour connaître la pente au bord.
	var row_size := wide + 3
	var tall := PackedFloat32Array()
	tall.resize(row_size * (long + 3))
	for j in long + 3:
		for i in row_size:
			tall[j * row_size + i] = height.call(from.x + (i - 1) * step, from.y + (j - 1) * step)
	for first in range(0, long, rows):
		var lp := LowPoly.new()
		for j in range(first, mini(first + rows, long)):
			for i in wide:
				for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var x := from.x + (i + corner.x) * step
					var z := from.y + (j + corner.y) * step
					var here := (j + corner.y + 1) * row_size + i + corner.x + 1
					lp.verts.append(Vector3(x, tall[here], z))
					lp.norms.append(Vector3(tall[here - 1] - tall[here + 1], 2.0 * step, tall[here - row_size] - tall[here + row_size]).normalized())
					lp.colors.append(tint.call(x, z))
		var band := lp.node(parent, Vector3.ZERO, "snow")
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		bands.append(band)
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
