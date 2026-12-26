"""Prépare pour le jeu les modèles du propriétaire du projet, faits dans Blender : le Père
Noël, la Ball, le joueur, le Sniper Lotus et les cinq voitures. Un fichier à la fois :

    blender -b --disable-autoexec "Joueur.blend" -P tools/modeles.py -- assets

Les fichiers .blend ne sont pas modifiés. La Ball prend les couleurs du jeu (voir
Rifle.LOOKS) et un flocon d'or, et la laine du joueur est blanche : leurs couleurs
d'origine ressemblaient trop à celles d'autres jeux.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

OUT = os.path.abspath(sys.argv[-1])
LOOKS = {"01": "givre", "02": "nuit", "03": "dark", "04": "gold", "05": "metal", "06": "glass", "07": "glace", "08": "dark", "09": "dark", "10": "metal"}
CLIPS = {"01": "marche", "02": "course", "03": "engloutir"}


def save(name, chosen, **more):
    if bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for thing in bpy.context.view_layer.objects:
        thing.select_set(False)
    for thing in chosen:
        thing.hide_set(False)
        thing.select_set(True)
    bpy.context.view_layer.objects.active = chosen[0]
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", use_selection=True, export_yup=True, export_image_format="NONE", **more)


def noel():
    rig = bpy.data.objects["Rig Père Noël"]
    skin = bpy.data.objects["Mesh_0"]
    for image, name, size in (("Image_0", "noel_peau", 1024), ("Image_2", "noel_relief", 1024), ("Image_1", "noel_matiere", 512)):
        picture = bpy.data.images[image].copy()
        picture.scale(size, size)
        picture.filepath_raw = f"{OUT}/{name}.jpg"
        picture.file_format = "JPEG"
        picture.save(quality=88)
    for clip in list(bpy.data.actions):
        if clip.name[:2] in CLIPS:
            clip.name = CLIPS[clip.name[:2]]
        else:
            bpy.data.actions.remove(clip)
    rig.animation_data.action = bpy.data.actions["marche"]
    rig.animation_data.action_slot = bpy.data.actions["marche"].slots[0]
    save("noel", [rig, skin], export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True, export_def_bones=False)


def tube(points, thick):
    curve = bpy.data.curves.new("flocon", "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = thick
    curve.bevel_resolution = 2
    line = curve.splines.new("POLY")
    line.points.add(len(points) - 1)
    for spot, at in zip(line.points, points):
        spot.co = (*at, 1.0)
    curve.use_fill_caps = True
    thing = bpy.data.objects.new("flocon", curve)
    bpy.context.scene.collection.objects.link(thing)
    return thing


def on_ball(turn, lean):
    return Vector((math.cos(turn) * math.sin(lean), math.sin(turn) * math.sin(lean), math.cos(lean))) * 0.1005


def ball():
    scene = bpy.context.scene
    scene.frame_set(1)
    hinge = bpy.data.objects["OUVERTURE | rotation X locale"]
    gold = next(m for m in bpy.data.materials if m.name.startswith("04"))
    halves = {"Couvercle": [], "Fond": []}
    for thing in list(bpy.data.objects):
        if thing.type == "MESH" and thing.name != "Plane":
            halves["Couvercle" if thing.parent == hinge else "Fond"].append(thing)
    for k in range(6):
        turn = math.tau * k / 6 + math.pi / 6
        lines = [[on_ball(turn, 0.62 * i / 8) for i in range(9)]]
        for side in (-1, 1):
            lines.append([on_ball(turn, 0.34).lerp(on_ball(turn + side * 0.42, 0.52), i / 3).normalized() * 0.1005 for i in range(4)])
        for line in lines:
            thing = tube(line, 0.0017)
            thing.data.materials.append(gold)
            halves["Couvercle"].append(thing)
    ready = []
    view = bpy.context.evaluated_depsgraph_get()
    view.update()
    for name, things in halves.items():
        pieces = []
        for thing in things:
            mesh = bpy.data.meshes.new_from_object(thing.evaluated_get(view), depsgraph=view)
            mesh.transform(thing.matrix_world)
            if thing.matrix_world.determinant() < 0:
                mesh.flip_normals()
            piece = bpy.data.objects.new(name, mesh)
            bpy.context.scene.collection.objects.link(piece)
            if sum(len(p.vertices) - 2 for p in mesh.polygons) > 900:
                lighter = piece.modifiers.new("allege", "DECIMATE")
                lighter.ratio = 0.45
            pieces.append(piece)
        bpy.context.view_layer.update()
        bpy.ops.object.select_all(action="DESELECT")
        for piece in pieces:
            piece.select_set(True)
        bpy.context.view_layer.objects.active = pieces[0]
        bpy.ops.object.convert(target="MESH")
        bpy.ops.object.join()
        whole = bpy.context.view_layer.objects.active
        whole.name = whole.data.name = name
        whole.data.shade_smooth()
        if name == "Couvercle":
            pivot = hinge.matrix_world.translation.copy()
            whole.data.transform(Matrix.Translation(-pivot))
            whole.location = pivot
            # L'ouverture d'origine, image par image.
            for frame in range(1, 109):
                scene.frame_set(frame)
                whole.rotation_euler = hinge.rotation_euler
                whole.keyframe_insert("rotation_euler", frame=frame)
            whole.animation_data.action.name = "ouverture"
        ready.append(whole)
        print("TRIANGLES", name, sum(len(p.vertices) - 2 for p in whole.data.polygons), "charnière", list(whole.location))
    for material in bpy.data.materials:
        if material.name[:2] in LOOKS:
            material.name = LOOKS[material.name[:2]] + ("" if LOOKS[material.name[:2]] not in bpy.data.materials else "_bis")
    for clip in list(bpy.data.actions):
        if clip.name != "ouverture":
            bpy.data.actions.remove(clip)
    save("ball", ready, export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True)


def picture(image, name, size, quality=88):
    small = image.copy()
    small.scale(size, size)
    small.filepath_raw = f"{OUT}/{name}.jpg"
    small.file_format = "JPEG"
    small.save(quality=quality)


def plain(thing, view, turn=Matrix.Identity(4)):
    """Une copie du maillage tel qu'on le voit, dans le repère du monde."""
    mesh = bpy.data.meshes.new_from_object(thing.evaluated_get(view), depsgraph=view)
    way = turn @ thing.matrix_world
    mesh.transform(way)
    if way.determinant() < 0:
        mesh.flip_normals()
    piece = bpy.data.objects.new(thing.name, mesh)
    bpy.context.scene.collection.objects.link(piece)
    return piece


def triangles(thing):
    return sum(len(p.vertices) - 2 for p in thing.data.polygons)


def lighten(thing, most):
    if triangles(thing) > most:
        less = thing.modifiers.new("allege", "DECIMATE")
        less.ratio = most / triangles(thing)
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = thing
        thing.select_set(True)
        bpy.ops.object.convert(target="MESH")


def join(pieces, name):
    bpy.ops.object.select_all(action="DESELECT")
    for piece in pieces:
        piece.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    if len(pieces) > 1:
        bpy.ops.object.join()
    whole = bpy.context.view_layer.objects.active
    whole.name = whole.data.name = name
    print("TRIANGLES", name, triangles(whole))
    return whole


# --- Sniper Lotus -------------------------------------------------------------------

LOTUS = 0.72 # Deux mètres dans Blender : trop long pour le jeu.


def glow(image, name):
    """Ce qui luit : seulement l'ambre du canon, le reste en noir."""
    import numpy
    small = image.copy()
    small.scale(512, 512)
    dots = numpy.array(small.pixels[:]).reshape(-1, 4)
    red, green, blue = dots[:, 0], dots[:, 1], dots[:, 2]
    dots[:, :3] *= ((red > 0.72) & (green > 0.3) & (red - blue > 0.5))[:, None]
    made = bpy.data.images.new(name, 512, 512)
    made.pixels = dots.ravel().tolist()
    made.filepath_raw = f"{OUT}/{name}.jpg"
    made.file_format = "JPEG"
    made.save(quality=85)


def lotus():
    gun = bpy.data.objects["Lotus"]
    picture(bpy.data.images["Image_0"], "lotus", 1024)
    picture(bpy.data.images["Image_2"], "lotus_relief", 1024)
    glow(bpy.data.images["Image_0"], "lotus_lueur")
    turn = Matrix.Translation((-0.14, 0, -0.02)) @ Matrix.Scale(LOTUS, 4)
    ready = []
    # Souder d'abord : sinon chaque morceau rétrécit de son côté et laisse des trous.
    weld = gun.modifiers.new("soude", "WELD")
    weld.merge_threshold = 0.0004
    for name, most in (("Corps", 26000), ("Coque", 2600)):
        less = gun.modifiers.new("allege", "DECIMATE")
        less.ratio = most / 2030282
        view = bpy.context.evaluated_depsgraph_get()
        view.update()
        part = plain(gun, view, turn)
        gun.modifiers.remove(less)
        part.data.shade_smooth()
        ready.append(join([part], name))
    # La culasse : l'anneau d'os derrière le canon, qui recule seul.
    body = ready[0]
    ring = body.copy()
    ring.data = body.data.copy()
    bpy.context.scene.collection.objects.link(ring)
    import bmesh
    inside = bmesh.new()
    inside.from_mesh(ring.data)
    a, b = [turn @ Vector(v) for v in ((0.17, 0, 0.015), (0.325, 0, 0.125))]
    away = [f for f in inside.faces if not all(a.x < v.co.x < b.x and a.z < v.co.z < b.z for v in f.verts)]
    bmesh.ops.delete(inside, geom=away, context="FACES")
    middle = (a + b) / 2
    for v in inside.verts: # À peine plus large, pour couvrir celui du dessous.
        v.co.y = v.co.y * 1.04
        v.co.z = middle.z + (v.co.z - middle.z) * 1.04
    inside.to_mesh(ring.data)
    inside.free()
    ring.name = ring.data.name = "Culasse"
    ring.data.transform(Matrix.Translation(-middle))
    ring.location = middle
    print("TRIANGLES Culasse", triangles(ring), "axe", list(middle))
    ready.append(ring)
    save("lotus", ready, export_animations=False)


# --- Voitures -----------------------------------------------------------------------

CARS = {"Ancienne Porsche": "porsche_ancienne", "Ferrari 458 Italia": "ferrari_458", "Ferrari F40": "ferrari_f40", "Lamborghini Huracan": "huracan", "Porsche 911": "porsche_911"}
CAR = 1.3 # Nos joueurs ont une grosse tête : il leur faut de la place.


def car(name):
    bpy.context.scene.frame_set(1)
    view = bpy.context.evaluated_depsgraph_get()
    view.update()
    picture(bpy.data.images["Image_0"], CARS[name], 1024)
    turn = Matrix.Scale(CAR, 4) @ Matrix.Rotation(math.pi, 4, "Z") # Le nez vers l'avant du jeu.
    groups = {"Corps": [], "Vitres": [], "Volant": []}
    centers = {}
    for thing in list(bpy.data.objects):
        if thing.type != "MESH":
            continue
        piece = plain(thing, view, turn)
        if thing.name.startswith("Roue_"):
            key = thing.name
            groups[key] = [piece]
            centers[key] = turn @ thing.parent.matrix_world.translation
        elif thing.parent and thing.parent.name == "VOLANT":
            groups["Volant"].append(piece)
        elif all(s.material.name.startswith("Vitrage") for s in thing.material_slots):
            groups["Vitres"].append(piece)
        else:
            groups["Corps"].append(piece)
    ready = []
    for key, pieces in groups.items():
        whole = join(pieces, key)
        whole.data.shade_flat()
        if key in centers:
            whole.data.transform(Matrix.Translation(-centers[key]))
            whole.location = centers[key]
            print("ROUE", key, "rayon %.3f" % max(v.co.z for v in whole.data.vertices))
        elif key == "Volant": # Son axe devient celui des Z du nœud.
            way = turn @ bpy.data.objects["AXE_Volant"].matrix_world
            at = Matrix.Translation(way.translation) @ way.to_quaternion().to_matrix().to_4x4()
            whole.data.transform(at.inverted())
            whole.matrix_world = at
        ready.append(whole)
    save(CARS[name], ready, export_animations=False)


# --- Joueur -------------------------------------------------------------------------

MOVES = {"01": "coucou", "02": "marche", "03": "course", "04": "saut", "05": "saut_marche", "06": "saut_course", "07": "accroupi", "08": "roulade", "09": "glissade", "10": "attente"}
KEYS = {"moufles": "Moufles", "bottes": "Bottes", "la doudoune": "Doudoune", "le bonnet": "Bonnet"}
TALL = 1.8


def bake(body, name, change):
    """La peau peinte dans une seule image : la laine et le jean, avec les yeux."""
    if bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    image = bpy.data.images.new(name, 1024, 1024)
    for slot in body.material_slots:
        tree = slot.material.node_tree
        paint = tree.nodes.new("ShaderNodeEmission")
        source = change(tree, slot.material.name.startswith("Peau"))
        tree.links.new(source, paint.inputs["Color"])
        out = next(n for n in tree.nodes if n.type == "OUTPUT_MATERIAL")
        tree.links.new(paint.outputs[0], out.inputs["Surface"])
        spot = tree.nodes.new("ShaderNodeTexImage")
        spot.image = image
        tree.nodes.active = spot
    bpy.ops.object.select_all(action="DESELECT")
    body.hide_render = False
    body.hide_set(False)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.bake(type="EMIT", margin=12)
    image.filepath_raw = f"{OUT}/{name}.jpg"
    image.file_format = "JPEG"
    image.save(quality=90)


def around(tree, paint):
    """Les yeux et la fermeture gardent leurs couleurs, mais pas la laine marron autour."""
    color = tree.nodes["Image Texture"].outputs["Color"]
    parts = tree.nodes.new("ShaderNodeSeparateColor")
    parts.mode = "HSV"
    tree.links.new(color, parts.inputs[0])
    brown = None
    for part, least in ((1, 0.3), (2, 0.07)):
        test = tree.nodes.new("ShaderNodeMath")
        test.operation = "GREATER_THAN"
        test.inputs[1].default_value = least
        tree.links.new(parts.outputs[part], test.inputs[0])
        if brown:
            both = tree.nodes.new("ShaderNodeMath")
            both.operation = "MULTIPLY"
            tree.links.new(brown.outputs[0], both.inputs[0])
            tree.links.new(test.outputs[0], both.inputs[1])
            test = both
        brown = test
    mix = tree.nodes.new("ShaderNodeMixRGB")
    tree.links.new(brown.outputs[0], mix.inputs["Fac"])
    tree.links.new(color, mix.inputs["Color1"])
    if hasattr(paint, "links"):
        tree.links.new(paint, mix.inputs["Color2"])
    else:
        mix.inputs["Color2"].default_value = paint
    return mix.outputs["Color"]


def wool(tree, skin):
    color = tree.nodes["Image Texture"].outputs["Color"]
    gray = tree.nodes.new("ShaderNodeRGBToBW")
    tree.links.new(color, gray.inputs[0])
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.01
    ramp.color_ramp.elements[0].color = (0.30, 0.34, 0.42, 1)
    ramp.color_ramp.elements[1].position = 0.30
    ramp.color_ramp.elements[1].color = (0.30, 0.52, 0.72, 1) # Les coutures, bleu glacier.
    for place, tint in ((0.07, (0.66, 0.68, 0.70, 1)), (0.16, (0.93, 0.91, 0.86, 1))):
        ramp.color_ramp.elements.new(place).color = tint
    tree.links.new(gray.outputs[0], ramp.inputs[0])
    return ramp.outputs["Color"] if skin else around(tree, ramp.outputs["Color"])


def jean(tree, skin):
    return tree.nodes["Mix (Legacy)"].outputs["Color"] if skin else around(tree, (0.03, 0.09, 0.22, 1))


def hero():
    scene = bpy.context.scene
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o.name.startswith("RIG") and "Corps" in "".join(c.name for c in o.parent.children))
    root = rig.parent
    family = [o for o in bpy.data.objects if o.parent in (root, rig)]
    for thing in family + [root]:
        if thing.animation_data:
            for one in list(thing.animation_data.drivers):
                thing.animation_data.drivers.remove(one)
    body = next(o for o in family if o.name.startswith("Corps"))
    shapes = body.data.shape_keys
    for one in list(shapes.animation_data.drivers):
        shapes.animation_data.drivers.remove(one)
    rig.data.pose_position = "REST"
    rig.animation_data.action = None
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    scene.cycles.device = "CPU"
    bake(body, "joueur_laine", wool)
    bake(body, "joueur_jean", jean)
    clothes = next(o for o in family if o.name == "Bonnet en maille").material_slots[0].material
    for node in clothes.node_tree.nodes:
        if node.type == "TEX_IMAGE" and any(l.to_socket.name == "Base Color" for l in node.outputs[0].links):
            picture(node.image, "joueur_habits", 1024)
    # Le corps : ses quatre ajustements gardés, et les pieds rentrés sous les bottes.
    for change in list(body.modifiers):
        if change.type == "MASK":
            body.modifiers.remove(change)
    hidden = body.vertex_groups[next(g.name for g in body.vertex_groups if g.name.startswith("VIS"))]
    for key in shapes.key_blocks[1:]:
        key.value = 0
        key.name = next(new for old, new in KEYS.items() if old in key.name)
    boots = shapes.key_blocks["Bottes"]
    for v in body.data.vertices:
        if any(g.group == hidden.index and g.weight > 0 for g in v.groups):
            side = "L" if v.co.x > 0 else "R"
            boots.data[v.index].co = rig.data.bones["Tibia." + side].tail_local + Vector((0, 0, 0.01))
    body.vertex_groups.remove(hidden)
    body.data.materials.clear()
    body.data.materials.append(bpy.data.materials.new("peau"))
    body.name = body.data.name = "Corps"
    body.data.name = "Corps"
    root.name, rig.name = "Joueur", "Os"
    ready = [rig, body]
    view = bpy.context.evaluated_depsgraph_get()
    view.update()

    def worn(name, words, most, paint=None):
        pieces = []
        for thing in family:
            if thing == body or not any(word in thing.name for word in words):
                continue
            for change in thing.modifiers:
                change.show_viewport = False # Ni épaisseur, invisible, ni pose.
            if thing.type == "CURVE":
                thing.data.resolution_u = 3
                thing.data.bevel_resolution = 1
            thing.hide_viewport = False
            thing.hide_set(False)
            view.update()
            piece = plain(thing, view)
            if thing.parent_type == "BONE":
                piece.vertex_groups.new(name=thing.parent_bone).add(range(len(piece.data.vertices)), 1.0, "REPLACE")
            else:
                for group in thing.vertex_groups:
                    piece.vertex_groups.new(name=group.name)
            pieces.append(piece)
        whole = join(pieces, name)
        lighten(whole, most)
        if paint:
            for slot, tint in paint.items():
                for material in whole.data.materials:
                    if slot in material.name:
                        material.name = slot
        whole.data.shade_smooth()
        whole.parent = rig
        whole.modifiers.new("os", "ARMATURE").object = rig
        ready.append(whole)

    worn("Bonnet", ["Bonnet"], 900)
    worn("Moufles", ["Moufle "], 1900)
    worn("Doudoune", ["Doudoune", "Manche"], 3000)
    worn("Bottes", ["Botte "], 2000)
    worn("Lunettes", ["Verre", "Cerclage", "Branche", "monture"], 1500)
    worn("Brindille", ["Brindille"], 300)
    # Les mouvements : le personnage avance dans le jeu, pas dans l'animation.
    for clip in list(bpy.data.actions):
        if clip.name[:2] not in MOVES:
            bpy.data.actions.remove(clip)
            continue
        clip.name = MOVES[clip.name[:2]]
        curves = [c for layer in clip.layers for strip in layer.strips for bag in strip.channelbags for c in bag.fcurves]
        for curve in curves: # La racine a son Z local vers l'arrière, et son Y vers le haut.
            if curve.data_path == 'pose.bones["Racine"].location' and curve.array_index != 1:
                first, last = curve.evaluate(clip.frame_range[0]), curve.evaluate(clip.frame_range[1])
                print("AVANCE", clip.name, curve.array_index, round(last - first, 3), "en", clip.frame_range[1] - clip.frame_range[0])
                for key in curve.keyframe_points:
                    key.co.y = key.handle_left.y = key.handle_right.y = 0
    rig.data.pose_position = "POSE"
    rig.animation_data.action = bpy.data.actions["attente"]
    rig.animation_data.action_slot = bpy.data.actions["attente"].slots[0]
    save("joueur", ready, export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True, export_frame_step=2, export_def_bones=False, export_morph=True, export_morph_normal=False)


for sign, work in (("Rig Père Noël", noel), ("Corps • Sackboy", hero), ("Lotus", lotus), ("AXE_Volant", lambda: car(bpy.path.basename(bpy.data.filepath)[:-6]))):
    if sign in bpy.data.objects:
        work()
        break
else:
    ball()

