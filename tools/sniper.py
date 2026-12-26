"""Sculpte le sniper du jeu, un dessin original du projet, et l'enregistre en .glb.

    blender --background --factory-startup --python tools/sniper.py -- assets/sniper.glb [apercu.png]

Repère : le canon va vers -X, le haut est Z, la droite du tireur est +Y ; en
mètres, l'origine est au-dessus de la poignée. Chaque matière garde son nom
(metal, dark, gold, rubber, glass, glow) : le jeu y met ses propres effets
(scripts/player/rifle.gd). L'ombre des creux est peinte dans les sommets.

Trois objets : Corps, Culasse (son origine est sur son axe, pour coulisser et
tourner) et Coque, une enveloppe lisse qui sert au contour et à l'ombre.
"""
import math
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
BORE = 0.036  # Hauteur de l'axe du canon.
SIGHT = 0.126  # Hauteur de l'axe de la lunette.
BOLT = (0.0, 0.0030, 0.0440)  # Un point de l'axe de la culasse.

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def material(name, color, metallic, roughness, emission=0.0):
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    look = made.node_tree.nodes["Principled BSDF"]
    look.inputs["Base Color"].default_value = (*color, 1.0)
    look.inputs["Metallic"].default_value = metallic
    look.inputs["Roughness"].default_value = roughness
    if emission:
        look.inputs["Emission Color"].default_value = (*color, 1.0)
        look.inputs["Emission Strength"].default_value = emission
    return made


MATERIALS = {
    "metal": material("metal", (0.60, 0.64, 0.70), 1.0, 0.10),
    "dark": material("dark", (0.030, 0.034, 0.042), 0.35, 0.38),
    "gold": material("gold", (1.0, 0.50, 0.09), 1.0, 0.16),
    "rubber": material("rubber", (0.012, 0.012, 0.014), 0.0, 0.75),
    "glass": material("glass", (0.03, 0.10, 0.28), 0.6, 0.03),
    "glow": material("glow", (1.0, 0.42, 0.05), 0.0, 0.5, 3.0),
}
PARTS = []


# --- Outils ---------------------------------------------------------------------

def add(name, bm, look, bevel=0.0, segments=2, angle=32.0, cuts=()):
    """Un morceau : sa matière, ses découpes, puis ses arêtes adoucies."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(MATERIALS[look])
    part = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(part)
    bpy.context.view_layer.objects.active = part
    part.select_set(True)
    for tool in cuts:
        carve = part.modifiers.new("cut", "BOOLEAN")
        carve.object = tool
        carve.operation = "DIFFERENCE"
        carve.solver = "EXACT"
        bpy.ops.object.modifier_apply(modifier=carve.name)
        bpy.data.objects.remove(tool)
    if bevel:
        soft = part.modifiers.new("bevel", "BEVEL")
        soft.width = bevel
        soft.segments = segments
        soft.limit_method = "ANGLE"
        soft.angle_limit = math.radians(angle)
        soft.miter_outer = "MITER_ARC"
        bpy.ops.object.modifier_apply(modifier=soft.name)
    part.data.polygons.foreach_set("use_smooth", [True] * len(part.data.polygons))
    part.data.set_sharp_from_angle(angle=math.radians(50))
    even = part.modifiers.new("normals", "WEIGHTED_NORMAL")
    even.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=even.name)
    part.select_set(False)
    PARTS.append(part)
    return part


def tool(bm):
    """Une forme à soustraire."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new("tool")
    bm.to_mesh(mesh)
    bm.free()
    made = bpy.data.objects.new("tool", mesh)
    scene.collection.objects.link(made)
    return made


def rounded(points, default=0.004, steps=3):
    """Arrondit les coins d'un contour ; un troisième nombre règle le rayon."""
    out = []
    count = len(points)
    for i, point in enumerate(points):
        radius = point[2] if len(point) > 2 else default
        here = Vector(point[:2])
        before = Vector(points[i - 1][:2]) - here
        after = Vector(points[(i + 1) % count][:2]) - here
        opening = before.angle(after)
        if radius <= 0 or opening > math.radians(174):
            out.append(here)
            continue
        back = min(radius / math.tan(opening / 2), before.length * 0.48, after.length * 0.48)
        radius = back * math.tan(opening / 2)
        middle = here + (before.normalized() + after.normalized()).normalized() * (radius / math.sin(opening / 2))
        first = here + before.normalized() * back - middle
        last = here + after.normalized() * back - middle
        start = math.atan2(first.y, first.x)
        turn = (math.atan2(last.y, last.x) - start + math.pi) % math.tau - math.pi
        for k in range(steps + 1):
            a = start + turn * k / steps
            out.append(middle + Vector((math.cos(a), math.sin(a))) * radius)
    return out


def slab(outline, left, right):
    """Un contour vu de côté (x, z), épaissi de y = left à y = right."""
    bm = bmesh.new()
    sides = [[bm.verts.new((p[0], y, p[1])) for p in outline] for y in (left, right)]
    bm.faces.new(sides[0])
    bm.faces.new(reversed(sides[1]))
    count = len(outline)
    for i in range(count):
        j = (i + 1) % count
        bm.faces.new((sides[0][i], sides[1][i], sides[1][j], sides[0][j]))
    return bm


def box(x, y, z):
    """Une boîte entre deux bornes sur chaque axe."""
    return slab([(x[0], z[0]), (x[1], z[0]), (x[1], z[1]), (x[0], z[1])], y[0], y[1])


def loft(rings):
    """Relie des sections (x, [(y, z), …]) qui ont le même nombre de points."""
    bm = bmesh.new()
    rows = [[bm.verts.new((x, y, z)) for y, z in ring] for x, ring in rings]
    bm.faces.new(rows[0])
    bm.faces.new(reversed(rows[-1]))
    for a, b in zip(rows, rows[1:]):
        for i in range(len(a)):
            j = (i + 1) % len(a)
            bm.faces.new((a[i], b[i], b[j], a[j]))
    return bm


def lathe(profile, center=(0.0, 0.0), sides=36, groove=None):
    """Tourne un profil (x, rayon) autour de X. groove(x, angle) creuse le rayon."""
    rings = []
    for x, radius in profile:
        ring = []
        for i in range(sides):
            a = math.tau * i / sides
            r = max(0.0002, radius - (groove(x, a) if groove else 0.0))
            ring.append((center[0] + math.sin(a) * r, center[1] + math.cos(a) * r))
        rings.append((x, ring))
    return loft(rings)


def rod(start, end, radius, sides=20, tip=None):
    """Une barre ronde entre deux points quelconques."""
    start, end = Vector(start), Vector(end)
    tip = radius if tip is None else tip
    bm = bmesh.new()
    way = end - start
    turn = way.to_track_quat("Z", "Y").to_matrix().to_4x4()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=radius, radius2=tip, depth=way.length,
                          matrix=Matrix.Translation((start + end) / 2) @ turn)
    return bm


def ball(center, radius, squash=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=18, v_segments=10, radius=radius,
                              matrix=Matrix.Translation(center) @ Matrix.Diagonal((*squash, 1)))
    return bm


def eight(half, low, high, corner):
    """Une section à huit pans, en (y, z)."""
    return [(-half, low + corner), (-half + corner, low), (half - corner, low), (half, low + corner),
            (half, high - corner), (half - corner, high), (-half + corner, high), (-half, high - corner)]


def knurl(teeth, depth, start, end):
    """Des cannelures de préhension entre deux abscisses."""
    return lambda x, a: depth * max(0.0, math.sin(a * teeth)) if start < x < end else 0.0


# --- Canon ------------------------------------------------------------------------

def flutes(x, a):
    """Six longues gouttières, qui naissent et meurent en douceur."""
    ease = min(1.0, max(0.0, (x + 0.672) / 0.018)) * min(1.0, max(0.0, (-0.492 - x) / 0.018))
    return 0.0034 * ease * max(0.0, math.cos(a * 6)) ** 0.7


stations = [(-0.13, 0.0150), (-0.30, 0.0148), (-0.485, 0.0142)]
stations += [(x, 0.0141 - 0.009 * (-0.492 - x)) for x in (-0.492, -0.498, -0.504, -0.510, -0.560, -0.610, -0.654, -0.660, -0.666, -0.672)]
stations += [(-0.684, 0.0122), (-0.700, 0.0120), (-0.722, 0.0120)]
add("barrel", lathe(stations, (0, BORE), 60, flutes), "metal")
add("collar", lathe([(-0.697, 0.0125), (-0.697, 0.0168), (-0.699, 0.0176), (-0.709, 0.0176), (-0.711, 0.0168), (-0.711, 0.0125)], (0, BORE)), "gold")
brake = [(-0.712, 0.0135), (-0.716, 0.0172), (-0.720, 0.0180), (-0.788, 0.0180), (-0.796, 0.0166), (-0.800, 0.0140)]
slots = [tool(rod((-0.82, 0, BORE), (-0.72, 0, BORE), 0.0068, 28))]
for i in range(3):
    x = -0.734 - i * 0.0185
    slots.append(tool(slab([(x, BORE - 0.0085), (x - 0.0085, BORE - 0.0085), (x - 0.0125, BORE + 0.0095), (x - 0.0040, BORE + 0.0095)], -0.03, 0.03)))
add("brake", lathe(brake, (0, BORE)), "metal", 0.0008, 1, 40, slots)

# --- Garde-main ajouré : on voit briller le canon à travers ------------------------

rings = []
for x, half, low, high, corner in [(-0.500, 0.0195, -0.001, 0.0585, 0.0095), (-0.482, 0.0235, -0.010, 0.0620, 0.0110),
                                   (-0.330, 0.0245, -0.0145, 0.0630, 0.0115), (-0.152, 0.0250, -0.0165, 0.0640, 0.0115)]:
    rings.append((x, eight(half, low, high, corner)))
hollow = [tool(rod((-0.56, 0, BORE), (-0.17, 0, BORE), 0.0186, 28))]
for i in range(5):
    x = -0.462 + i * 0.0575
    hollow.append(tool(slab(rounded([(x, 0.019), (x + 0.040, 0.019), (x + 0.044, 0.041), (x + 0.004, 0.041)], 0.0052), -0.05, 0.05)))
    slit = slab(rounded([(x + 0.004, -0.0045), (x + 0.036, -0.0045), (x + 0.038, 0.0065), (x + 0.006, 0.0065)], 0.0042), -0.05, 0.05)
    hollow.append(tool(slit))
add("handguard", loft(rings), "dark", 0.0012, 2, 25, hollow)
for side in (-1, 1):
    strip = slab(rounded([(-0.470, 0.0475), (-0.160, 0.0490), (-0.160, 0.0520), (-0.468, 0.0505)], 0.0012), side * 0.0225, side * 0.0252)
    add("inlay", strip, "glow")

# --- Boîtier, culasse et rail ------------------------------------------------------

upper = rounded([(-0.156, 0.002, 0.006), (-0.156, 0.058, 0.008), (-0.140, 0.0665, 0.006), (0.104, 0.0665, 0.012), (0.146, 0.054, 0.010),
                 (0.156, 0.030, 0.012), (0.150, 0.004, 0.006)], 0.004, 5)
port = tool(slab(rounded([(-0.066, 0.028), (0.034, 0.028), (0.044, 0.034), (0.044, 0.0575), (-0.066, 0.0575)], 0.005), 0.0060, 0.05))
panel = [tool(slab(rounded([(-0.142, 0.0215), (-0.082, 0.0215), (-0.074, 0.030), (-0.074, 0.052), (-0.142, 0.052)], 0.005), side * 0.0212, side * 0.05)) for side in (-1, 1)]
rear = [tool(slab(rounded([(0.060, 0.0215), (0.128, 0.0215), (0.134, 0.030), (0.112, 0.050), (0.060, 0.050)], 0.005), side * 0.0212, side * 0.05)) for side in (-1, 1)]
left = tool(slab(rounded([(-0.058, 0.0215), (0.044, 0.0215), (0.044, 0.050), (-0.058, 0.050)], 0.005), -0.05, -0.0212))
add("receiver", slab(upper, -0.0232, 0.0232), "metal", 0.0026, 3, 30, [port, left] + panel + rear)
add("bolt", lathe([(-0.085, 0.0098), (-0.084, 0.0106), (0.150, 0.0106), (0.151, 0.0128), (0.153, 0.0128), (0.180, 0.0128), (0.187, 0.0100), (0.188, 0.0060)], (0.0030, 0.0440), 40,
                  knurl(10, 0.0010, 0.152, 0.181)), "metal")
add("cock", lathe([(0.187, 0.0052), (0.196, 0.0050), (0.198, 0.0036)], (0.0030, 0.0440), 20), "gold")
add("handle", rod((0.112, 0.012, 0.042), (0.128, 0.052, 0.020), 0.0056, 20, 0.0046), "metal", 0.0008, 2)
add("knob", ball((0.1305, 0.0575, 0.0170), 0.0112, (1.0, 1.15, 1.0)), "gold")
for x in (-0.146, 0.052, 0.140):
    for side in (-1, 1):
        add("pin", rod((x, side * 0.0222, 0.0115), (x, side * 0.0240, 0.0115), 0.0036, 6), "gold", 0.0004, 2)
for side in (-1, 1):
    add("line", slab(rounded([(-0.128, 0.0095), (0.040, 0.0095), (0.044, 0.0125), (-0.124, 0.0125)], 0.001), side * 0.0226, side * 0.0238), "glow")

add("rail", loft([(x, [(-0.0075, 0.0600), (0.0075, 0.0600), (0.0075, 0.0690), (0.0105, 0.0710), (-0.0105, 0.0710), (-0.0075, 0.0690)]) for x in (-0.470, 0.100)]), "dark", 0.0004, 1)
for i in range(56):
    x = -0.466 + i * 0.0101
    tooth = [(-0.0105, 0.0708), (0.0105, 0.0708), (0.0105, 0.0732), (0.0080, 0.0752), (-0.0080, 0.0752), (-0.0105, 0.0732)]
    add("tooth", loft([(x, tooth), (x + 0.0052, tooth)]), "dark")

# --- Carcasse, chargeur, détente ----------------------------------------------------

lower = rounded([(-0.156, 0.004, 0.002), (0.150, 0.004, 0.002), (0.146, -0.014, 0.010), (0.112, -0.022, 0.006), (0.046, -0.022, 0.004), (0.036, -0.040, 0.006),
                 (-0.074, -0.040, 0.006), (-0.084, -0.022, 0.008), (-0.156, -0.0165, 0.004)], 0.004)
add("lower", slab(lower, -0.0212, 0.0212), "dark", 0.0022, 3)
clip = rounded([(-0.064, -0.030, 0.001), (0.026, -0.030, 0.001), (0.018, -0.100, 0.005), (-0.076, -0.094, 0.005)], 0.003)
ribs = []
for i in range(3):
    x = -0.0555 + i * 0.024
    for side in (-1, 1):
        ribs.append(tool(slab(rounded([(x, -0.046), (x + 0.013, -0.046), (x + 0.0068, -0.088), (x - 0.0062, -0.088)], 0.003), side * 0.0130, side * 0.05)))
add("magazine", slab(clip, -0.0148, 0.0148), "metal", 0.0018, 3, 30, ribs)
add("plate", slab(rounded([(-0.080, -0.0925), (0.022, -0.0990), (0.022, -0.1085), (-0.078, -0.1025)], 0.003), -0.0172, 0.0172), "gold", 0.0014, 3)
guard = rounded([(0.030, -0.018, 0.001), (0.046, -0.060, 0.012), (0.106, -0.064, 0.014), (0.122, -0.018, 0.001)], 0.004, 6)
hole = tool(slab(rounded([(0.037, -0.010, 0.001), (0.051, -0.0550, 0.009), (0.102, -0.0590, 0.011), (0.116, -0.010, 0.001)], 0.004, 6), -0.05, 0.05))
add("guard", slab(guard, -0.0068, 0.0068), "dark", 0.0012, 2, 30, [hole])
add("trigger", slab(rounded([(0.069, -0.016), (0.080, -0.016), (0.0775, -0.034), (0.0690, -0.0500), (0.0640, -0.0490), (0.0685, -0.034)], 0.0024), -0.0036, 0.0036), "gold", 0.0012, 3)

# --- Poignée et crosse ajourée --------------------------------------------------------

grip = [(0.104, -0.010, 0.004), (0.150, -0.004, 0.004), (0.168, -0.030, 0.014), (0.176, -0.060, 0.020), (0.196, -0.120, 0.009), (0.146, -0.127, 0.009),
        (0.136, -0.094, 0.010), (0.130, -0.076, 0.010), (0.118, -0.050, 0.012)]
marks = []
for i in range(7):
    z = -0.058 - i * 0.0082
    for side in (-1, 1):
        marks.append(tool(slab([(0.128, z), (0.200, z - 0.008), (0.200, z - 0.0108), (0.128, z - 0.0028)], side * 0.0158, side * 0.05)))
add("grip", slab(rounded(grip, 0.006, 4), -0.0172, 0.0172), "rubber", 0.0060, 3, 30, marks)

# La culasse repose dans une gorge, à l'avant de la crosse.
stock = [(0.140, 0.0290, 0.004), (0.196, 0.0290, 0.008), (0.212, 0.0560, 0.010), (0.236, 0.060, 0.012), (0.398, 0.060, 0.004), (0.398, -0.100, 0.006), (0.374, -0.104, 0.010),
         (0.318, -0.052, 0.030), (0.236, -0.032, 0.024), (0.186, -0.046, 0.016), (0.164, -0.040, 0.004), (0.142, 0.002, 0.004)]
window = [(0.214, 0.030, 0.008), (0.360, 0.034, 0.010), (0.366, -0.066, 0.010), (0.320, -0.024, 0.024), (0.238, -0.008, 0.016)]
add("stock", slab(rounded(stock, 0.006, 5), -0.0170, 0.0170), "dark", 0.0040, 3, 30, [tool(slab(rounded(window, 0.008, 5), -0.05, 0.05))])
add("spacer", slab(rounded([(0.3975, 0.0600), (0.4030, 0.0600), (0.4030, -0.1000), (0.3975, -0.1000)], 0.0012), -0.0178, 0.0178), "gold", 0.0008, 2)
pad = rounded([(0.402, 0.064, 0.004), (0.418, 0.066, 0.010), (0.427, 0.030, 0.050), (0.423, -0.040, 0.060), (0.430, -0.102, 0.010), (0.402, -0.106, 0.004)], 0.006, 5)
vents = [tool(slab(rounded([(0.402, 0.046 - i * 0.021), (0.4145, 0.046 - i * 0.021), (0.4145, 0.0405 - i * 0.021), (0.402, 0.0405 - i * 0.021)], 0.0018), -0.05, 0.05)) for i in range(7)]
add("pad", slab(pad, -0.0190, 0.0190), "rubber", 0.0040, 3, 30, vents)
rest = []
for x, half, high in [(0.225, 0.0090, 0.0785), (0.228, 0.0130, 0.0845), (0.236, 0.0160, 0.0885), (0.262, 0.0172, 0.0910), (0.300, 0.0175, 0.0918), (0.338, 0.0172, 0.0906),
                      (0.352, 0.0162, 0.0884), (0.360, 0.0132, 0.0846), (0.363, 0.0092, 0.0785)]:
    arch = [(math.cos(math.pi * k / 10) * half, 0.0720 + math.sin(math.pi * k / 10) ** 0.7 * (high - 0.0720)) for k in range(11)]
    rest.append((x, [(-half, 0.0700), (half, 0.0700)] + arch))
add("cheek", loft(rest), "rubber")
for x in (0.258, 0.334):
    add("post", rod((x, 0, 0.050), (x, 0, 0.074), 0.0048, 20), "metal")
for side in (-1, 1):
    add("wheel", lathe([(-0.0045, 0.0076), (-0.0036, 0.0086), (0.0036, 0.0086), (0.0045, 0.0076)], (0, 0), 48, knurl(12, 0.0009, -0.0040, 0.0040)), "gold")
    PARTS[-1].data.transform(Matrix.Translation((0.296, side * 0.0200, 0.0490)) @ Matrix.Rotation(math.pi / 2, 4, "Z"))
    add("trim", slab(rounded([(0.236, 0.0445), (0.284, 0.0445), (0.281, 0.0475), (0.233, 0.0475)], 0.001), side * 0.0166, side * 0.0176), "glow")

# --- Lunette ------------------------------------------------------------------------------

tube = [(-0.246, 0.0282), (-0.262, 0.0284), (-0.2625, 0.0308), (-0.258, 0.0322), (-0.212, 0.0318), (-0.206, 0.0300), (-0.200, 0.0300), (-0.194, 0.0292),
        (-0.164, 0.0190), (-0.154, 0.0174), (0.118, 0.0174), (0.122, 0.0190), (0.124, 0.0204), (0.142, 0.0204), (0.144, 0.0190), (0.150, 0.0196), (0.162, 0.0232),
        (0.204, 0.0236), (0.209, 0.0226), (0.209, 0.0198), (0.198, 0.0196)]
add("scope", lathe(tube, (0, SIGHT), 48, knurl(12, 0.0011, 0.1235, 0.1425)), "metal")
add("hood", lathe([(-0.2100, 0.0312), (-0.2100, 0.0328), (-0.2040, 0.0328), (-0.2040, 0.0312)], (0, SIGHT), 48), "gold")
add("lens", lathe([(-0.2465, 0.0283), (-0.2495, 0.0215), (-0.2512, 0.0110), (-0.2518, 0.0012)], (0, SIGHT)), "glass")
add("eye", lathe([(0.1985, 0.0197), (0.2010, 0.0140), (0.2024, 0.0070), (0.2028, 0.0012)], (0, SIGHT)), "glass")
add("saddle", ball((0.0, 0.0, SIGHT), 0.0222, (1.25, 0.96, 0.96)), "metal")
turret = [(0.0170, 0.0128), (0.0175, 0.0140), (0.0260, 0.0140), (0.0265, 0.0126), (0.0285, 0.0126), (0.0290, 0.0144), (0.0420, 0.0144), (0.0432, 0.0132), (0.0434, 0.0010)]
for name, turn, size in [("top", Matrix.Rotation(-math.pi / 2, 4, "Y"), 1.0), ("right", Matrix.Rotation(math.pi / 2, 4, "Z"), 0.92), ("left", Matrix.Rotation(-math.pi / 2, 4, "Z"), 0.92)]:
    add(name, lathe(turret, (0, 0), 48, knurl(12, 0.0010, 0.0292, 0.0418)), "metal")
    PARTS[-1].data.transform(Matrix.Translation((0, 0, SIGHT)) @ turn @ Matrix.Diagonal((size, size, size, 1)))
    add(name + "_ring", lathe([(0.0262, 0.0120), (0.0262, 0.0136), (0.0288, 0.0136), (0.0288, 0.0120)], (0, 0), 28), "gold")
    PARTS[-1].data.transform(Matrix.Translation((0, 0, SIGHT)) @ turn @ Matrix.Diagonal((size, size, size, 1)))
for x in (-0.108, 0.076):
    ring = lathe([(x - 0.011, 0.0165), (x - 0.011, 0.0228), (x - 0.010, 0.0236), (x + 0.010, 0.0236), (x + 0.011, 0.0228), (x + 0.011, 0.0165)], (0, SIGHT))
    add("ring", ring, "dark")
    foot = [(-0.0150, 0.0700), (0.0150, 0.0700), (0.0150, 0.0860), (0.0110, 0.1120), (-0.0110, 0.1120), (-0.0150, 0.0860)]
    add("foot", loft([(x - 0.0105, foot), (x + 0.0105, foot)]), "dark", 0.0014, 3)
    for side in (-1, 1):
        for dx in (-0.0062, 0.0062):
            add("screw", rod((x + dx, side * 0.0195, SIGHT), (x + dx, side * 0.0252, SIGHT), 0.0024, 6), "gold")
    add("nut", rod((x, -0.0150, 0.0780), (x, -0.0205, 0.0780), 0.0062, 6), "metal", 0.0007, 2)

# --- Bipied replié -------------------------------------------------------------------------

add("hinge", slab(rounded([(-0.470, -0.006), (-0.420, -0.009), (-0.424, -0.026), (-0.462, -0.026)], 0.005), -0.0130, 0.0130), "metal", 0.0018, 3)
for side in (-1, 1):
    y = side * 0.0170
    add("axle", ball((-0.443, y, -0.0215), 0.0082), "metal")
    add("leg", rod((-0.440, y, -0.0220), (-0.310, y, -0.0275), 0.0058, 18), "dark", 0.0006, 1)
    add("shin", rod((-0.312, y, -0.0274), (-0.236, y, -0.0306), 0.0042, 16), "metal")
    add("lock", rod((-0.322, y, -0.0270), (-0.306, y, -0.0277), 0.0074, 20), "gold", 0.0008, 1)
    add("shoe", rod((-0.240, y, -0.0304), (-0.214, y, -0.0315), 0.0066, 20, 0.0078), "rubber", 0.0020, 2)

# --- Gravure dorée, à gauche du boîtier ------------------------------------------------------------

words = bpy.data.curves.new("words", "FONT")
words.body = "HORS-PISTE"
words.size = 0.0132
words.space_character = 1.18
words.extrude = 0.0005
words.resolution_u = 1
text = bpy.data.objects.new("words", words)
scene.collection.objects.link(text)
bpy.context.view_layer.update()
mesh = bpy.data.meshes.new_from_object(text.evaluated_get(bpy.context.evaluated_depsgraph_get()))
wide = max(v.co.x for v in mesh.vertices)
mesh.transform(Matrix.Translation((-0.007 - wide / 2, -0.0212, 0.0305)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
bpy.data.objects.remove(text)
mesh.materials.clear()
mesh.materials.append(MATERIALS["gold"])
word = bpy.data.objects.new("word", mesh)
scene.collection.objects.link(word)
PARTS.append(word)

# --- Assemblage ----------------------------------------------------------------------------------

def join(parts, name):
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    whole = bpy.context.view_layer.objects.active
    whole.name = name
    whole.data.name = name
    return whole


moving = [part for part in PARTS if part.name.split(".")[0] in ("bolt", "cock", "handle", "knob")]
body = join([part for part in PARTS if part not in moving], "Corps")
bolt = join(moving, "Culasse")

# La coque : tout est fondu en une seule surface lisse, puis allégé.
shell = body.copy()
shell.data = body.data.copy()
scene.collection.objects.link(shell)
arm = bolt.copy()
arm.data = bolt.data.copy()
scene.collection.objects.link(arm)
shell = join([shell, arm], "Coque")
shell.data.materials.clear()
for kind, settings in [("REMESH", {"mode": "VOXEL", "voxel_size": 0.0042, "use_smooth_shade": True}), ("SMOOTH", {"factor": 0.5, "iterations": 4}), ("DECIMATE", {"ratio": 0.16})]:
    step = shell.modifiers.new(kind.lower(), kind)
    for key, value in settings.items():
        setattr(step, key, value)
    bpy.ops.object.modifier_apply(modifier=step.name)
shell.data.polygons.foreach_set("use_smooth", [True] * len(shell.data.polygons))

bolt.data.transform(Matrix.Translation(-Vector(BOLT)))
bolt.location = BOLT
bpy.context.view_layer.update()

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 48
scene.world = bpy.data.worlds.new("sky")
scene.world.light_settings.distance = 0.05
scene.render.bake.target = "VERTEX_COLORS"
shell.hide_render = True
for part in (body, bolt):
    bpy.ops.object.select_all(action="DESELECT")
    part.select_set(True)
    bpy.context.view_layer.objects.active = part
    part.data.color_attributes.active_color = part.data.color_attributes.new("Shade", "BYTE_COLOR", "POINT")
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")

bpy.ops.object.select_all(action="DESELECT")
for part in (body, bolt, shell):
    part.select_set(True)
    print("SNIPER : %s, %d triangles, %d sommets" % (part.name, sum(len(face.vertices) - 2 for face in part.data.polygons), len(part.data.vertices)))
bpy.ops.export_scene.gltf(filepath=ARGS[0], export_format="GLB", use_selection=True, export_yup=True, export_apply=True,
                          export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_texcoords=False, export_animations=False)

# --- Aperçu ------------------------------------------------------------------------------------------

if len(ARGS) > 1:
    scene.world.use_nodes = True
    tree = scene.world.node_tree
    tree.nodes.clear()
    out = tree.nodes.new("ShaderNodeOutputWorld")
    back = tree.nodes.new("ShaderNodeBackground")
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    split = tree.nodes.new("ShaderNodeSeparateXYZ")
    where = tree.nodes.new("ShaderNodeTexCoord")
    scale = tree.nodes.new("ShaderNodeMath")
    scale.operation = "MULTIPLY_ADD"
    scale.inputs[1].default_value = 0.5
    scale.inputs[2].default_value = 0.5
    tree.links.new(where.outputs["Generated"], split.inputs[0])
    tree.links.new(split.outputs["Z"], scale.inputs[0])
    tree.links.new(scale.outputs[0], ramp.inputs[0])
    tree.links.new(ramp.outputs[0], back.inputs[0])
    tree.links.new(back.outputs[0], out.inputs[0])
    ramp.color_ramp.elements[0].color = (0.05, 0.06, 0.08, 1)
    ramp.color_ramp.elements[1].color = (0.55, 0.68, 0.9, 1)
    for spot, power, size in [((-0.6, -1.6, 1.6), 40, 0.7), ((0.9, -1.0, 0.9), 16, 0.35), ((-0.2, 1.6, 1.0), 30, 0.8)]:
        light = bpy.data.lights.new("key", "AREA")
        light.energy = power
        light.size = size
        lamp = bpy.data.objects.new("key", light)
        lamp.location = spot
        lamp.rotation_euler = (Vector((-0.15, 0, 0)) - Vector(spot)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(lamp)
    lens = bpy.data.cameras.new("eye")
    lens.lens = 60
    eye = bpy.data.objects.new("eye", lens)
    scene.collection.objects.link(eye)
    scene.camera = eye
    scene.cycles.samples = 40
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1500
    scene.render.resolution_y = 640
    for i, (spot, aim) in enumerate([((-0.19, -2.15, 0.28), (-0.185, 0, 0.012)), ((0.75, 1.25, 0.55), (-0.10, 0, 0.01)), ((-1.25, -1.0, 0.42), (-0.18, 0, 0.01))]):
        eye.location = spot
        eye.rotation_euler = (Vector(aim) - Vector(spot)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = ARGS[1].replace(".png", "_%d.png" % i)
        bpy.ops.render.render(write_still=True)
