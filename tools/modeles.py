"""Prépare pour le jeu les modèles du propriétaire du projet, faits dans Blender : le Père
Noël, la Ball, le joueur, le Sniper Lotus, les voitures, les PNJ, le jet-ski et son kit
neige, les skis, la fleur, les pièces de la vieille Porsche, le POD et le traîneau, avec
ses rennes et ses deux conducteurs. Un fichier à la fois :

    blender -b --disable-autoexec "Joueur.blend" -P tools/modeles.py -- assets

Les fichiers .blend ne sont pas modifiés. La Ball prend les couleurs du jeu (voir
Rifle.LOOKS) et un flocon d'or, et la laine du joueur est blanche : leurs couleurs
d'origine ressemblaient trop à celles d'autres jeux. La manette du POD perd ses marques :
ni nom de fabricant, ni bouton à son logo, ni ses quatre symboles.

« Fleur » passe avant « Joueur » : son dessin sert au motif du skin.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy
from mathutils import Matrix, Vector

OUT = os.path.abspath(sys.argv[-1])
LOOKS = {"01": "givre", "02": "nuit", "03": "dark", "04": "gold", "05": "metal", "06": "glass", "07": "glace", "08": "dark", "09": "dark", "10": "metal"}
CLIPS = {"01": "marche", "02": "course", "03": "engloutir"}


def save(name, chosen, **more):
    if bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    kept = set(chosen)
    for thing in chosen:
        while thing.parent:
            thing = thing.parent
            kept.add(thing)
    for thing in list(bpy.data.objects): # Même caché, le reste se glisserait dans le fichier.
        if thing not in kept:
            bpy.data.objects.remove(thing)
    for thing in chosen:
        thing.hide_set(False)
        thing.select_set(True)
    bpy.context.view_layer.objects.active = chosen[0]
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", use_selection=True, use_active_scene=True, export_yup=True, export_image_format="NONE", **more)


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
    taken = bpy.data.objects.get(name)
    if taken and taken != whole:
        taken.name = name + " d'origine"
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

CARS = {"Ancienne Porsche": "porsche_ancienne", "Ferrari 458 Italia": "ferrari_458", "Ferrari F40": "ferrari_f40", "Lamborghini Huracan": "huracan", "Porsche 911": "porsche_911", "Vielle Porsche": "porsche_vieille", "Voiture de Police": "voiture_police"}
CAR = 1.3 # Nos joueurs ont une grosse tête : il leur faut de la place.
## Ce qui s'ouvre ou s'enlève garde son nœud, posé sur sa charnière.
DOORS = ["Porte_AV_G", "Porte_AV_D"]
LOOSE = {"Vielle Porsche": ["Capot_avant", "Capot_moteur", "Trappe_essence", "Bouchon_essence", "Cable_batterie_pos", "Cable_batterie_neg", "Contacteur"], "Voiture de Police": ["Porte_AR_G", "Porte_AR_D"]}


def cleave(piece, hinge):
    """Deux bouts d'aile sont restés dans le capot avant : ils flotteraient quand il
    s'ouvre. Rend un second maillage, qui ne garde qu'eux, et les retire du premier."""
    def on_wing(face):
        return all(abs(v.co.x) > 0.565 and 0.29 < v.co.y - hinge.y < 0.77 for v in face.verts)
    other = piece.copy()
    other.data = piece.data.copy()
    bpy.context.scene.collection.objects.link(other)
    for thing, keep in ((piece, False), (other, True)):
        mesh = bmesh.new()
        mesh.from_mesh(thing.data)
        bmesh.ops.delete(mesh, geom=[f for f in mesh.faces if on_wing(f) != keep], context="FACES")
        mesh.to_mesh(thing.data)
        mesh.free()
    return other


def car(name):
    bpy.context.scene.frame_set(1)
    view = bpy.context.evaluated_depsgraph_get()
    view.update()
    picture(next(i for i in bpy.data.images if i.name in ("Image_0", "Oxydation | couleur", "Livrée POLICE")), CARS[name], 1024)
    turn = Matrix.Scale(CAR, 4) @ Matrix.Rotation(math.pi, 4, "Z") # Le nez vers l'avant du jeu.
    groups = {"Corps": [], "Vitres": [], "Volant": [], "Phares": []}
    centers = {}
    for thing in list(bpy.data.objects):
        if thing.type != "MESH":
            continue
        piece = plain(thing, view, turn)
        glass = all(s.material.name.startswith("Vitrage") for s in thing.material_slots)
        door = next((o for o in (thing, thing.parent) if o and o.name in DOORS + LOOSE.get(name, [])), None)
        if thing.name.startswith("Roue_"):
            key = thing.name
            groups[key] = [piece]
            centers[key] = turn @ thing.parent.matrix_world.translation
        elif thing.parent and thing.parent.name == "VOLANT":
            groups["Volant"].append(piece)
        elif door:
            key = door.name + ("_vitre" if glass else "")
            groups.setdefault(key, []).append(piece)
            centers[key] = turn @ door.matrix_world.translation
            if key == "Capot_avant":
                groups["Corps"].append(cleave(piece, centers[key]))
        elif glass:
            groups["Vitres"].append(piece)
        elif thing.name.startswith("Phare_"): # Un verre à part, que le jeu allume.
            groups["Phares"].append(piece)
            print("PHARE", thing.name, [round(v, 2) for v in sum((v.co for v in piece.data.vertices), Vector()) / len(piece.data.vertices)])
        else:
            groups["Corps"].append(piece)
    ready = []
    for key, pieces in groups.items():
        whole = join(pieces, key)
        whole.data.shade_flat()
        if key in centers:
            whole.data.transform(Matrix.Translation(-centers[key]))
            whole.location = centers[key]
            if key.startswith("Roue_"):
                print("ROUE", key, "rayon %.3f" % max(v.co.z for v in whole.data.vertices))
        elif key == "Volant": # Son axe devient celui des Z du nœud.
            way = turn @ bpy.data.objects["AXE_Volant"].matrix_world
            at = Matrix.Translation(way.translation) @ way.to_quaternion().to_matrix().to_4x4()
            whole.data.transform(at.inverted())
            whole.matrix_world = at
        ready.append(whole)
    for thing in list(bpy.data.objects): # Où se posent la batterie, la bougie et la clé.
        if thing.name.startswith("Pose_"):
            way = turn @ thing.matrix_world
            named = thing.name
            thing.name += " d'origine"
            spot = bpy.data.objects.new(named, None)
            bpy.context.scene.collection.objects.link(spot)
            spot.matrix_world = Matrix.Translation(way.translation) @ way.to_quaternion().to_matrix().to_4x4()
            ready.append(spot)
    save(CARS[name], ready, export_animations=False)


# --- Petits modèles aux couleurs unies --------------------------------------------------

SMALL = {"batterie": ("batterie", CAR, 1500), "bidon-essence": ("bidon_essence", CAR, 1500), "bougie": ("bougie", CAR, 900), "cle-a-molette": ("cle_molette", CAR, 1500), "cle-voiture": ("cle_voiture", CAR, 1800), "Skis": ("skis", 1.8, 1600)}


def slim(things):
    """Des arrondis d'un seul pan : de près, on ne voit pas la différence."""
    for thing in things:
        for change in thing.modifiers:
            if change.type == "BEVEL":
                change.segments = 1
            elif change.type == "WEIGHTED_NORMAL":
                change.show_viewport = False


def small(name):
    file, size, most = SMALL[name]
    things = [o for o in bpy.data.objects if o.type == "MESH" and not o.hide_render]
    slim(things)
    view = bpy.context.evaluated_depsgraph_get()
    view.update()
    whole = join([plain(o, view, Matrix.Scale(size, 4)) for o in things], file)
    lighten(whole, most)
    whole.data.shade_flat()
    print("TAILLE", file, [round(d, 3) for d in whole.dimensions])
    save(file, [whole], export_animations=False)


def flower():
    """Son dessin vu de dessus : l'ombre des pétales en rouge, le cœur en vert."""
    scene = bpy.context.scene
    size = max(o.matrix_world.to_scale().x * o.dimensions.x for o in bpy.data.objects if o.type == "MESH")
    lens = bpy.data.cameras.new("dessus")
    lens.type = "ORTHO"
    lens.ortho_scale = size * 1.06
    eye = bpy.data.objects.new("dessus", lens)
    middle = sum((o.matrix_world @ Vector(c) for o in bpy.data.objects if o.type == "MESH" for c in o.bound_box), Vector()) / (8 * sum(o.type == "MESH" for o in bpy.data.objects))
    eye.location = middle + Vector((0, 0, 10))
    scene.collection.objects.link(eye)
    scene.camera = eye
    for light in [o for o in bpy.data.objects if o.type == "LIGHT"]:
        light.hide_render = True
    sun = bpy.data.objects.new("jour", bpy.data.lights.new("jour", "SUN"))
    sun.data.energy = 3
    sun.rotation_euler = (0.6, 0.35, 0)
    scene.collection.objects.link(sun)
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = 256
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = f"{OUT}/fleur.png"
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(f"{OUT}/fleur.png")
    dots = numpy.array(image.pixels[:]).reshape(-1, 4)
    red, green, blue, seen = dots.T
    heart = ((green > blue * 1.6) & (green > red * 0.35)).astype(float) * (seen > 0.3)
    petal = (seen > 0.3) * (1 - heart)
    bright = red / max(numpy.percentile(red[petal > 0], 90), 0.01)
    dots[:, 0] = numpy.clip(bright, 0.35, 1) * petal
    dots[:, 1] = numpy.clip(bright, 0.5, 1) * heart
    dots[:, 2] = 0
    image.pixels = dots.ravel().tolist()
    image.filepath_raw = f"{OUT}/fleur.png"
    image.file_format = "PNG"
    image.save()


# --- Jet-ski et motoneige ----------------------------------------------------------------

SKI_DOO = Matrix.Scale(3.1, 4) @ Matrix.Rotation(-math.pi / 2, 4, "Z")


def jetski():
    """La coque et son guidon, qui tourne autour de l'axe Z de son nœud."""
    view = bpy.context.evaluated_depsgraph_get()
    view.update()
    picture(bpy.data.images["Image_0"], "jetski", 1024)
    pivot = SKI_DOO @ bpy.data.objects["Pivot de direction"].matrix_world
    ready = []
    bar = join([plain(bpy.data.objects["Guidon mobile"], view, SKI_DOO)], "Guidon")
    at = Matrix.Translation(pivot.translation) @ pivot.to_quaternion().to_matrix().to_4x4()
    bar.data.transform(at.inverted())
    bar.matrix_world = at
    ready.append(bar)
    ready.append(join([plain(bpy.data.objects[n], view, SKI_DOO) for n in ("Jet-ski - coque et selle", "Bague de direction")], "Coque"))
    for whole in ready:
        whole.data.shade_flat()
        print("TAILLE", whole.name, [round(d, 3) for d in whole.dimensions], [round(v, 3) for v in whole.location])
    save("jetski", ready, export_animations=False)


def kit():
    """Le train avant et la chenille. Un seul crampon : le jeu en pose toute la bande."""
    view = bpy.context.evaluated_depsgraph_get()
    view.update()
    groups = {"Kit": [], "Crampon": []}
    centers = {}
    for thing in list(bpy.data.objects):
        if thing.type != "MESH" or (thing.name.startswith("Crampon") and thing.name != "Crampon 10"):
            continue
        piece = plain(thing, view, SKI_DOO)
        key = "Kit"
        if thing.name.startswith("Galet"):
            key = "Galet_%s_%s" % (thing.name[6:8], "G" if "gauche" in thing.name else "D")
        elif thing.name.startswith("Ski"):
            key = "Ski_" + ("G" if "gauche" in thing.name else "D")
        elif thing.name.startswith("Crampon"):
            key = "Crampon"
        groups.setdefault(key, []).append(piece)
        if key != "Kit":
            low = [piece.matrix_world @ v.co for v in piece.data.vertices]
            centers[key] = SKI_DOO @ thing.matrix_world.translation if not key.startswith("Ski") else sum(low, Vector()) / len(low)
    ready = []
    for key, pieces in groups.items():
        whole = join(pieces, key)
        if key in centers:
            whole.data.transform(Matrix.Translation(-centers[key]))
            whole.location = centers[key]
        whole.data.shade_flat()
        ready.append(whole)
        print("TAILLE", key, [round(d, 3) for d in whole.dimensions], [round(v, 3) for v in whole.location])
    save("kit_neige", ready, export_animations=False)


# --- PNJ ------------------------------------------------------------------------------------

FOLK = {"PNJ Policière": "policiere", "PNJ Policier": "policier", "PNJ Fille": "fille", "PNJ Garcon": "garcon", "PNJ Papi": "papi", "PNJ Femme": "femme", "PNJ Homme": "homme"}
GAITS = {"Marche": "marche", "Course": "course", "Se relever": "relever", "Ski alpin": "ski"}


def curves_of(clip):
    return [(bag, c) for layer in clip.layers for strip in layer.strips for bag in strip.channelbags for c in bag.fcurves]


def strapped(rig, things, name, most):
    """Ce qu'il porte, attaché à ses os, en un seul morceau."""
    rig.data.pose_position = "REST"
    view = bpy.context.evaluated_depsgraph_get()
    view.update()
    pieces = []
    for thing in things:
        piece = plain(thing, view, rig.matrix_world.inverted())
        if thing.parent_type == "BONE":
            piece.vertex_groups.clear()
            piece.vertex_groups.new(name=thing.parent_bone).add(range(len(piece.data.vertices)), 1.0, "REPLACE")
        elif not piece.vertex_groups:
            for group in thing.vertex_groups:
                piece.vertex_groups.new(name=group.name)
        pieces.append(piece)
    whole = join(pieces, name)
    lighten(whole, most)
    whole.data.shade_flat()
    whole.parent = rig
    whole.matrix_parent_inverse = Matrix.Identity(4)
    whole.matrix_basis = Matrix.Identity(4)
    whole.modifiers.clear()
    whole.modifiers.new("os", "ARMATURE").object = rig
    rig.data.pose_position = "POSE"
    return whole


def folk(name):
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    skin = next(o for o in bpy.data.objects if o.type == "MESH" and "maillage" in o.name)
    chosen = [rig, skin, strapped(rig, [o for o in bpy.data.objects if o.name in ("Ski droit", "Ski gauche")], "Skis", 400)]
    picture(next(i for i in bpy.data.images if i.name.startswith("Image_0")), FOLK[name], 1024, 84)
    for clip in list(bpy.data.actions):
        word = next((w for w in GAITS if clip.name.startswith(w)), None)
        if word is None:
            bpy.data.actions.remove(clip)
            continue
        clip.name = GAITS[word]
        for _, curve in curves_of(clip):
            first, last = curve.evaluate(clip.frame_range[0]), curve.evaluate(clip.frame_range[1])
            if "location" in curve.data_path and clip.name != "relever" and abs(last - first) > 0.03:
                print("AVANCE", clip.name, curve.data_path, curve.array_index, round(last - first, 3), "en", clip.frame_range[1] - clip.frame_range[0])
                for key in curve.keyframe_points: # Le jeu le fait avancer lui-même.
                    much = (last - first) * (key.co.x - clip.frame_range[0]) / (clip.frame_range[1] - clip.frame_range[0])
                    for handle in (key.co, key.handle_left, key.handle_right):
                        handle.y -= much
    walk = bpy.data.actions["marche"]
    cane = bpy.data.objects.get("Canne • accessoire indépendant")
    if cane:
        chosen.append(cane)
    for thing in [rig, cane]:
        if thing:
            thing.animation_data.action = walk
            thing.animation_data.action_slot = next(s for s in walk.slots if s.identifier[2:].startswith("RIG" if thing == rig else "Canne"))
    if cane:
        cane.name = "Canne"
    rig.name, skin.name = "Os", "Corps"
    print("TRIANGLES", FOLK[name], triangles(skin), "haut %.2f" % skin.dimensions.z)
    save(FOLK[name], chosen, export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True, export_def_bones=False, export_optimize_animation_size=True)


# --- Traîneau, rennes et conducteurs ----------------------------------------------------------

SLEIGH = 1.5 # Trois bancs où tiennent deux joueurs.


def parts_of(root):
    found = []
    for thing in root.children:
        found += [thing] if thing.type in ("MESH", "CURVE") else []
        found += parts_of(thing)
    return found


def sleigh():
    """Quatre fichiers à la fois : le traîneau et ses cadeaux, un renne attelé, et les deux
    conducteurs, avec tous leurs mouvements. Chacun rouvre le fichier d'origine."""
    here = bpy.data.filepath
    for work in (hull, deer, kind, wicked):
        work()
        if work != wicked:
            bpy.ops.wm.open_mainfile(filepath=here, use_scripts=False)


def hull():
    scene = bpy.context.scene
    scene.frame_set(160) # Posé à plat.
    root = bpy.data.objects["Sleigh_Root"]
    turn = Matrix.Scale(SLEIGH, 4) @ Matrix.Rotation(math.pi, 4, "Z") @ root.matrix_world.inverted()
    picture(bpy.data.images["Image_0.001"], "hotte", 512)
    things = [o for o in parts_of(root) if not o.name.startswith(("Père Noël", "Bouchée"))]
    slim(things)
    for thing in things:
        if thing.type == "CURVE":
            thing.data.resolution_u = min(thing.data.resolution_u, 3)
            thing.data.bevel_resolution = min(thing.data.bevel_resolution, 1)
        for change in thing.modifiers:
            if change.type == "BEVEL" and max(thing.dimensions) < 0.5:
                change.show_viewport = False
    view = bpy.context.evaluated_depsgraph_get()
    view.update()
    groups = {"Traineau": [], "Lanternes": [], "Hotte": []}
    for thing in things:
        piece = plain(thing, view, turn)
        if triangles(piece) == 0:
            continue
        if thing.name.startswith("Cadeau"):
            key = "Cadeau_" + thing.name[-2:]
        elif thing.name.startswith("HOTTE"):
            key = "Hotte"
        elif all(s.material and s.material.name.startswith("Lantern") for s in thing.material_slots):
            key = "Lanternes"
        else:
            key = "Traineau"
            if triangles(piece) > 90:
                lighten(piece, max(70, triangles(piece) * 0.42))
        groups.setdefault(key, []).append(piece)
    ready = []
    for key, pieces in groups.items():
        whole = join(pieces, key)
        whole.data.shade_flat()
        if key.startswith("Cadeau"): # Chacun sort de la hotte de son côté.
            middle = sum((v.co for v in whole.data.vertices), Vector()) / len(whole.data.vertices)
            whole.data.transform(Matrix.Translation(-middle))
            whole.location = middle
        ready.append(whole)
        print("TAILLE", key, [round(d, 2) for d in whole.dimensions])
    for thing in list(bpy.data.objects):
        if thing.name.startswith("Anchor_") or thing.name.startswith("Rênes au repos"):
            named = thing.name.replace("Rênes au repos • ", "Repos_")
            at = turn @ thing.matrix_world.translation
            thing.name += " d'origine"
            spot = bpy.data.objects.new(named, None)
            scene.collection.objects.link(spot)
            spot.location = at
            ready.append(spot)
    for letter in "ABCDEF":
        rig = bpy.data.objects["Renne.%s.Rig" % letter]
        spot = bpy.data.objects.new("Renne_" + letter, None)
        scene.collection.objects.link(spot)
        spot.location = turn @ rig.matrix_world.translation
        ready.append(spot)
        print("TAILLE", spot.name, [round(v, 2) for v in spot.location])
    save("traineau", ready, export_animations=False)


def deer():
    rig = bpy.data.objects["Renne.A.Rig"]
    skin = bpy.data.objects["Renne.A.Peau"]
    picture(next(n.image for n in skin.material_slots[0].material.node_tree.nodes if n.type == "TEX_IMAGE" and any(l.to_socket.name == "Base Color" for l in n.outputs[0].links)), "renne", 1024, 86)
    clip = rig.animation_data.action
    clip.name = "renne"
    for other in list(bpy.data.actions):
        if other != clip:
            bpy.data.actions.remove(other)
    rig.parent = None
    rig.matrix_world = Matrix.Identity(4)
    bpy.context.view_layer.update()
    harness = strapped(rig, [o for o in rig.children if o.type in ("MESH", "CURVE") and o != skin], "Harnais", 1500)
    coat = strapped(rig, [skin], "Peau", 5200)
    coat.data.shade_smooth()
    for _, curve in curves_of(clip):
        if not curve.data_path.startswith("pose.bones"): # Il reste à sa place, attelé.
            for key in curve.keyframe_points:
                key.co.y = key.handle_left.y = key.handle_right.y = 1.0 if "scale" in curve.data_path else 0.0
    for spot in [o for o in rig.children if o.type == "EMPTY"]:
        print("TAILLE", spot.name, spot.parent_bone, [round(v, 2) for v in spot.matrix_world.translation])
    rig.name = "Os"
    save("renne", [rig, coat, harness], export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True, export_def_bones=False, export_optimize_animation_size=True)


def driver(rig, skin, clips, file):
    """clips : le début du nom de chaque mouvement, et son nom dans le jeu."""
    print("TAILLE", file, [round(v, 3) for v in (bpy.data.objects["Sleigh_Root"].matrix_world.inverted() @ rig.matrix_world).to_scale()], [round(v, 3) for v in (bpy.data.objects["Sleigh_Root"].matrix_world.inverted() @ rig.matrix_world).translation])
    kept = {}
    for start, new in clips.items():
        kept[next(c for c in bpy.data.actions if c.name.startswith(start) and any(s.identifier == "OB" + rig.name for s in c.slots) and c not in kept)] = new
    for clip in list(bpy.data.actions):
        if clip in kept:
            clip.name = "tmp" + kept[clip]
        else:
            bpy.data.actions.remove(clip)
    for clip in list(bpy.data.actions):
        clip.name = clip.name[3:]
    rig.animation_data.action = bpy.data.actions["marche"]
    rig.animation_data.action_slot = bpy.data.actions["marche"].slots[0]
    for thing in (rig, skin):
        for one in list(thing.animation_data.drivers) if thing.animation_data else []:
            thing.animation_data.drivers.remove(one)
        thing.hide_viewport = thing.hide_render = False
    rig.parent = None
    rig.matrix_world = Matrix.Identity(4)
    if skin.data.shape_keys:
        print("FORMES", [k.name for k in skin.data.shape_keys.key_blocks])
    save(file, [rig, skin], export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True, export_def_bones=False, export_optimize_animation_size=True)


def kind():
    skin = bpy.data.objects["Père Noël gentil"]
    picture(next(n.image for n in skin.material_slots[0].material.node_tree.nodes if n.type == "TEX_IMAGE" and any(l.to_socket.name == "Base Color" for l in n.outputs[0].links)), "pere_noel", 1024)
    driver(bpy.data.objects["Rig · Père Noël gentil"], skin, {"01": "marche", "02": "course", "03": "saut", "04": "ski", "05": "accroupi", "Conducteur": "conduite"}, "pere_noel")


def wicked():
    skin = bpy.data.objects["Père Noël • modèle original"]
    skin.name = "Mesh_0"
    driver(bpy.data.objects["Rig Père Noël"], skin, {"01": "marche", "02": "course", "03": "engloutir", "05": "conduite"}, "noel")


# --- POD ---------------------------------------------------------------------------------------

BRANDS = ("SONY", "PS •", "Symbole •")


def pod():
    pad = bpy.data.objects["MANETTE PS3 • Déplacer la console"]
    groups = {"Coque": [], "Hublot": [], "Manette": [], "Dehors": []}
    things = []
    for thing in list(bpy.data.objects):
        if thing.type not in ("MESH", "CURVE", "FONT") or thing.hide_render or thing.name.startswith(BRANDS):
            continue
        if thing.name.startswith(("Voûte", "Étoile", "CTRL", "WGT", "Planète")) or (thing.parent and thing.parent != pad):
            continue
        things.append(thing)
        for change in thing.modifiers:
            if change.type == "BEVEL":
                change.segments = 1
                if max(thing.dimensions) < 0.13:
                    change.show_viewport = False
            elif change.type == "WEIGHTED_NORMAL":
                change.show_viewport = False
        if thing.type == "FONT":
            thing.data.resolution_u = 2
        elif thing.type == "CURVE":
            thing.data.resolution_u = min(thing.data.resolution_u, 6)
            thing.data.bevel_resolution = min(thing.data.bevel_resolution, 2)
    view = bpy.context.evaluated_depsgraph_get()
    view.update()
    for thing in things:
        piece = plain(thing, view)
        if triangles(piece) == 0:
            continue
        if triangles(piece) > 900 and thing.type != "CURVE" and not thing.name.startswith(("Coque mono", "Hublot •")):
            lighten(piece, max(500, triangles(piece) * 0.4))
        if "disque de verre" in thing.name:
            groups["Hublot"].append(piece)
        elif thing.parent == pad:
            groups["Manette"].append(piece)
        elif thing.name.startswith("Extérieur"):
            groups["Dehors"].append(piece)
        else:
            groups["Coque"].append(piece)
    ready = []
    for key, pieces in groups.items():
        whole = join(pieces, key)
        if key == "Manette":
            at = pad.matrix_world.translation
            whole.data.transform(Matrix.Translation(-at))
            whole.location = at
        ready.append(whole)
        print("MATIERES", key, [s.material.name for s in whole.material_slots])
    save("pod", ready, export_animations=False)


# --- Joueur -------------------------------------------------------------------------

MOVES = {"01": "coucou", "02": "marche", "03": "course", "04": "saut", "05": "saut_marche", "06": "saut_course", "07": "accroupi", "08": "roulade", "09": "glissade", "10": "attente", "18": "ski_depart", "19": "ski", "20": "ski_frein", "21": "envol", "22": "vol", "23": "atterrissage"}
SITS = {"Assis • Boucle": "assis", "S’asseoir": "asseoir", "Se relever": "relever"}
ENTRIES = {"Berline de police": "voiture_police", "Ferrari 458 Italia": "ferrari_458", "Ferrari F40": "ferrari_f40", "Lamborghini Huracán": "huracan", "Porsche 911 (992)": "porsche_911", "Porsche 911 S Targa 1972": "porsche_ancienne", "Vieille Porsche": "porsche_vieille"}
ENTRIES = {"Voiture • Entrer • " + k: "entrer_" + v for k, v in ENTRIES.items()} ## Il ouvre la portière et s'assoit.
EXTRA = SITS | ENTRIES
HOOD = {"Capuche • Rabattre": "capuche_moins", "Capuche • Relever": "capuche_plus"}
KEYS = {"moufles": "Moufles", "bottes": "Bottes", "la doudoune": "Doudoune", "le bonnet": "Bonnet", "Clignement": "Clignement"}
TALL = 1.8


def bake(body, name, change, size=1024, raw=False):
    """La peau peinte dans une seule image : la laine, le jean et le cuir, avec les yeux.
    raw : des nombres exacts, à calculer ensuite, plutôt qu'une image à enregistrer."""
    if bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    image = bpy.data.images.new(name, size, size, alpha=raw, float_buffer=raw, is_data=raw)
    for slot in body.material_slots:
        tree = slot.material.node_tree
        paint = tree.nodes.new("ShaderNodeEmission")
        kind = slot.material.name
        source = change(tree, kind.startswith("Peau")) if raw or not kind.startswith("Bouche") else None
        if source is None:
            paint.inputs["Color"].default_value = (0.02, 0.008, 0.008, 1)
        else:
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
    bpy.ops.object.bake(type="EMIT", margin=0 if raw else 12)
    if raw:
        return numpy.array(image.pixels[:], dtype=numpy.float32).reshape(size, size, 4)
    if DARK: # L'intérieur de la bouche, sans place à lui dans l'image.
        dots = numpy.array(image.pixels[:], dtype=numpy.float32).reshape(size, size, 4)
        x, y = DARK
        dots[y - 4:y + 5, x - 4:x + 5, :3] = (0.05, 0.02, 0.02)
        image.pixels = dots.ravel().tolist()
    image.filepath_raw = f"{OUT}/{name}.jpg"
    image.file_format = "JPEG"
    image.save(quality=90)


DARK = [] ## Un coin libre de l'image.


def around(tree, paint, keep=None):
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
    if keep:
        mix.inputs["Color1"].default_value = keep
    else:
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


def leather(tree, skin):
    """Le cuir, sans sa couleur, que le joueur choisit."""
    if not skin:
        return around(tree, (0.62, 0.62, 0.62, 1))
    shade = tree.nodes["Color Ramp.001"].outputs["Color"]
    grain = tree.nodes.new("ShaderNodeMapRange")
    tree.links.new(tree.nodes["Voronoi Texture"].outputs["Distance"], grain.inputs["Value"])
    grain.inputs["From Max"].default_value = 0.5
    grain.inputs["To Min"].default_value = 0.72
    grain.inputs["To Max"].default_value = 1.0
    both = tree.nodes.new("ShaderNodeMixRGB")
    both.blend_type = "MULTIPLY"
    both.inputs["Fac"].default_value = 1
    tree.links.new(shade, both.inputs["Color1"])
    tree.links.new(grain.outputs["Result"], both.inputs["Color2"])
    return both.outputs["Color"]


def constant(tree, value):
    made = tree.nodes.new("ShaderNodeRGB")
    made.outputs[0].default_value = value
    return made.outputs[0]


def pattern(body, tint, file, wide=(0.045, 0.075)):
    """Le motif : des fleurs posées sur tout le corps, sans couture d'un morceau à l'autre.
    Rouge, l'ombre des pétales ; vert, le cœur ; bleu, là où le cuir prend sa couleur."""
    size = 1024
    where = bake(body, "ou", lambda tree, skin: tree.nodes.new("ShaderNodeNewGeometry").outputs["Position"], size, True)
    way = bake(body, "vers", lambda tree, skin: tree.nodes.new("ShaderNodeNewGeometry").outputs["Normal"], size, True)
    filled = where[..., 3] > 0.5
    spots = where[..., :3]
    turns = way[..., :3] / numpy.maximum(numpy.linalg.norm(way[..., :3], axis=2, keepdims=True), 1e-6)
    drawing = bpy.data.images.load(f"{OUT}/fleur.png")
    drawing.colorspace_settings.name = "Non-Color"
    petals = numpy.array(drawing.pixels[:], dtype=numpy.float32).reshape(256, 256, 4)
    out = numpy.zeros((size, size, 4), dtype=numpy.float32)
    out[..., 3] = 1
    out[..., 2] = tint
    dice = numpy.random.default_rng(24)
    ys, xs = numpy.nonzero(filled & (tint > 0.9))
    order = dice.permutation(len(ys))
    placed = []
    for k in order:
        at, up = spots[ys[k], xs[k]], turns[ys[k], xs[k]]
        face = at[1] < -0.1 and 0.02 < at[2] < 0.36 and abs(at[0]) < 0.2 # Le visage reste libre.
        size_here = dice.uniform(*wide)
        if face or any(numpy.linalg.norm(at - other) < size_here + more + 0.03 for other, more in placed):
            continue
        placed.append((at, size_here))
        side = numpy.cross(up, (0, 0, 1) if abs(up[2]) < 0.9 else (1, 0, 0))
        side /= numpy.linalg.norm(side)
        high = numpy.cross(up, side)
        spin = dice.uniform(0, math.tau)
        side, high = side * math.cos(spin) + high * math.sin(spin), high * math.cos(spin) - side * math.sin(spin)
        gap = spots - at
        near = filled & (numpy.abs(gap @ up) < 0.05) & (turns @ up > 0.1)
        u, v = gap @ side / size_here, gap @ high / size_here
        near &= (numpy.abs(u) < 1) & (numpy.abs(v) < 1) & (tint > 0.9)
        px = ((u[near] * 0.5 + 0.5) * 255).astype(int)
        py = ((v[near] * 0.5 + 0.5) * 255).astype(int)
        dot = petals[py, px]
        solid = dot[:, 3] > 0.4
        cell = out[near]
        cell[solid, :2] = dot[solid, :2]
        out[near] = cell
    print("FLEURS", len(placed))
    for _ in range(6): # Déborde un peu des morceaux : pas de liseré.
        for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            moved = numpy.roll(out, step, axis)
            fresh = numpy.roll(filled, step, axis) & ~filled
            out[fresh] = moved[fresh]
            filled = filled | fresh
    image = bpy.data.images.new("motif", size, size, is_data=True)
    image.pixels = out.ravel().tolist()
    image.scale(512, 512)
    image.filepath_raw = f"{OUT}/{file}.png"
    image.file_format = "PNG"
    image.save()


def tidy(piece):
    """Des faces de raccord, minuscules, s'étalent sur toute l'image et l'effaceraient :
    elles prennent le tissu d'une face voisine."""
    import bmesh
    mesh = bmesh.new()
    mesh.from_mesh(piece.data)
    layer = mesh.loops.layers.uv.active
    spread = {f: max((l[layer].uv - l.link_loop_next[layer].uv).length / max(l.edge.calc_length(), 1e-4) for l in f.loops) for f in mesh.faces}
    usual = sorted(spread.values())[len(spread) // 2]
    wild = {f for f in mesh.faces if spread[f] > usual * 5}
    for face in wild:
        side = next((l for l in face.loops for o in l.edge.link_loops if o.face not in wild and o.face.material_index == face.material_index), None)
        if side:
            # Le reflet de la face voisine, de l'autre côté de leur arête commune.
            other = next(o for o in side.edge.link_loops if o.face not in wild and o.face.material_index == face.material_index)
            start, end = other.vert.co, other.link_loop_next.vert.co
            long = max((end - start).length, 1e-6)
            way = (end - start) / long
            begin = other[layer].uv.copy()
            along = (other.link_loop_next[layer].uv - begin) / long
            def place(co):
                run = (co - start).dot(way)
                return run, (co - start - way * run).length
            far = max(other.face.loops, key=lambda l: place(l.vert.co)[1])
            run, high = place(far.vert.co)
            into = (far[layer].uv - begin - along * run) / max(high, 1e-6)
            for loop in face.loops:
                a, h = place(loop.vert.co)
                loop[layer].uv = begin + along * min(max(a, 0.0), long) + into * min(h, high)
            continue
        near = [l for v in face.verts for l in v.link_loops if l.face not in wild and l.face.material_index == face.material_index]
        spot = near[0][layer].uv.copy() if near else face.loops[0][layer].uv.copy()
        for loop in face.loops:
            loop[layer].uv = spot
    print("RACCORDS", piece.name, len(wild), len(mesh.faces))
    mesh.to_mesh(piece.data)
    mesh.free()


def hero():
    scene = bpy.context.scene
    root = bpy.data.objects["RÉGLAGES • joueur"]
    rig = bpy.data.objects["RIG • joueur"]
    jaw = bpy.data.objects["PIVOT • Mâchoire du joueur"]
    family = [o for o in bpy.data.objects if o.parent in (root, rig, jaw)]
    for thing in family + [root]:
        if thing.animation_data:
            for one in list(thing.animation_data.drivers):
                thing.animation_data.drivers.remove(one)
        for one in thing.constraints:
            one.influence = 0
        thing.hide_viewport = False
        thing.hide_set(False)
        if thing.type == "MESH" and thing.data.shape_keys and thing.data.shape_keys.animation_data:
            for one in list(thing.data.shape_keys.animation_data.drivers):
                thing.data.shape_keys.animation_data.drivers.remove(one)
            for key in thing.data.shape_keys.key_blocks[1:]:
                key.value = 0
    jaw.rotation_euler = (0, 0, 0)
    for clip in bpy.data.actions: # La capuche suit une courbe à elle, que le jeu rejoue.
        if clip.name in HOOD:
            for bag, curve in curves_of(clip):
                if "Capuche" in curve.data_path:
                    a, b = clip.frame_range
                    print("CAPUCHE", HOOD[clip.name], [round(curve.evaluate(a + (b - a) * k / 16), 2) for k in range(17)])
                    bag.fcurves.remove(curve)
    rig.data.pose_position = "REST"
    rig.animation_data.action = None
    # L'os de la mâchoire, au pivot du modèle.
    bpy.context.view_layer.update()
    pivot = jaw.matrix_world.translation.copy()
    print("CHARNIERE", [round(v, 3) for v in pivot])
    bpy.ops.object.select_all(action="DESELECT")
    rig.hide_viewport = False
    rig.hide_set(False)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    bone = rig.data.edit_bones.new("Mâchoire")
    bone.head = rig.matrix_world.inverted() @ pivot
    bone.tail = bone.head + Vector((0, -0.1, 0))
    bone.parent = rig.data.edit_bones["Tête"]
    # Relevée, la capuche suit la tête aux deux tiers : le jeu tourne cet os.
    hooded = rig.data.edit_bones.new("Cagoule")
    hooded.head = rig.data.edit_bones["Cou"].head
    hooded.tail = hooded.head + Vector((0, 0, 0.1))
    hooded.parent = rig.data.edit_bones["Poitrine"]
    bpy.ops.object.mode_set(mode="OBJECT")
    view = bpy.context.evaluated_depsgraph_get()
    view.update()
    root.name, rig.name = "Joueur", "Os"
    ready = [rig]

    def loose(thing):
        """Le même, sans dépendre de personne, attaché à son os s'il en avait un."""
        piece = thing.copy()
        piece.data = thing.data.copy()
        bpy.context.scene.collection.objects.link(piece)
        where = thing.matrix_world.copy()
        piece.modifiers.clear()
        piece.parent = None
        piece.matrix_world = Matrix.Identity(4)
        if piece.data.shape_keys:
            piece.data.transform(where, shape_keys=True)
        else:
            piece.data.transform(where)
        only = "Mâchoire" if thing.parent == jaw else thing.parent_bone if thing.parent_type == "BONE" else None
        if only:
            piece.vertex_groups.clear()
            piece.vertex_groups.new(name=only).add(range(len(piece.data.vertices)), 1.0, "REPLACE")
        return piece

    def finish(whole, smooth=True):
        if smooth:
            whole.data.shade_smooth()
        whole.parent = rig
        whole.modifiers.clear()
        whole.modifiers.new("os", "ARMATURE").object = rig
        ready.append(whole)

    # --- La peau : le corps, la tête et la mâchoire partagent la même image.
    skin = [loose(next(o for o in family if o.name == n)) for n in ("Corps • joueur", "Tête • Partie supérieure", "Mâchoire • Partie inférieure")]
    for piece in skin:
        if piece.data.shape_keys:
            for key in piece.data.shape_keys.key_blocks[1:]:
                key.name = next(new for old, new in KEYS.items() if old in key.name)
        tidy(piece)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    scene.cycles.device = "CPU"
    copies = []
    for piece in skin:
        twin = piece.copy()
        twin.data = piece.data.copy()
        if twin.data.shape_keys:
            twin.shape_key_clear()
        bpy.context.scene.collection.objects.link(twin)
        copies.append(twin)
    whole = join(copies, "tout")
    import bmesh
    inside = [i for i, s in enumerate(whole.material_slots) if s.material.name.startswith("Bouche")]
    cut = bmesh.new() # L'intérieur de la bouche se peindrait par-dessus la peau.
    cut.from_mesh(whole.data)
    bmesh.ops.delete(cut, geom=[f for f in cut.faces if f.material_index in inside], context="FACES")
    cut.to_mesh(whole.data)
    cut.free()
    filled = bake(whole, "plein", lambda tree, on: constant(tree, (1, 1, 1, 1)), 1024, True)[..., 3] > 0.5
    # Un carré libre pour l'intérieur de la bouche.
    around_it = filled.astype(int).cumsum(0).cumsum(1)
    free = next((x, y) for y in range(24, 1000, 8) for x in range(24, 1000, 8) if around_it[y + 20, x + 20] - around_it[y - 21, x + 20] - around_it[y + 20, x - 21] + around_it[y - 21, x - 21] == 0)
    DARK.extend(free)
    print("BOUCHE", free)
    bake(whole, "joueur_laine", wool)
    bake(whole, "joueur_jean", jean)
    bake(whole, "joueur_cuir", leather)
    tint = bake(whole, "teinte", lambda tree, on: constant(tree, (1, 1, 1, 1)) if on else (around(tree, (1, 1, 1, 1), (0, 0, 0, 1)) if "Image Texture" in tree.nodes else constant(tree, (0, 0, 0, 1))), 1024, True)[..., 0]
    pattern(whole, numpy.clip(tint, 0, 1), "joueur_motif")
    bpy.data.objects.remove(whole)
    for piece in skin:
        dark = [i for i, s in enumerate(piece.material_slots) if s.material.name.startswith("Bouche")]
        spots = piece.data.uv_layers.active.data
        for face in piece.data.polygons:
            if face.material_index in dark:
                for corner in face.loop_indices:
                    spots[corner].uv = ((free[0] + 0.5) / 1024, (free[1] + 0.5) / 1024)
        piece.data.materials.clear()
        piece.data.materials.append(bpy.data.materials.get("peau") or bpy.data.materials.new("peau"))
        for face in piece.data.polygons:
            face.material_index = 0
    # Ce que couvrent les bottes, les gants et le sweat devient des morceaux à part.
    body, head, chin = skin
    body_mods = next(o for o in family if o.name == "Corps • joueur").modifiers
    words = {"Pieds": "VIS •", "Mains": "Gants •", "Buste": "Sweat •"}
    under = {}
    for part, word in words.items():
        index = next(g.index for g in body.vertex_groups if g.name.startswith(word))
        limit = next(m.threshold for m in body_mods if m.type == "MASK" and m.vertex_group.startswith(word))
        under[part] = {v.index for v in body.data.vertices if any(g.group == index and g.weight > limit for g in v.groups)}
        print("MASQUE", part, limit, len(under[part]))
    kinds = []
    for face in body.data.polygons:
        kinds.append(tuple(p for p in words if any(v in under[p] for v in face.vertices)))
    for word in words.values():
        body.vertex_groups.remove(next(g for g in body.vertex_groups if g.name.startswith(word)))
    for kind in sorted(set(kinds)):
        part = body.copy()
        part.data = body.data.copy()
        bpy.context.scene.collection.objects.link(part)
        cut = bmesh.new()
        cut.from_mesh(part.data)
        cut.faces.ensure_lookup_table()
        bmesh.ops.delete(cut, geom=[f for f in cut.faces if kinds[f.index] != kind], context="FACES")
        cut.to_mesh(part.data)
        cut.free()
        name = "_".join(kind) or "Corps"
        if name == "Corps":
            part = join([part, head], "Corps")
        part.name = part.data.name = name
        print("TRIANGLES", name, triangles(part))
        finish(part)
    chin.name = chin.data.name = "Machoire"
    if chin.data.shape_keys:
        chin.shape_key_clear()
    finish(chin)

    # --- Les accessoires.
    clothes = next(o for o in family if o.name == "Bonnet en maille").material_slots[0].material
    for node in clothes.node_tree.nodes:
        if node.type == "TEX_IMAGE" and any(l.to_socket.name == "Base Color" for l in node.outputs[0].links):
            picture(node.image, "joueur_habits", 1024)

    def worn(name, words, most, smooth=True, keep=(), shades=None):
        pieces = []
        for thing in family:
            if thing.type not in ("MESH", "CURVE") or not any(word in thing.name for word in words):
                continue
            for change in thing.modifiers:
                change.show_viewport = change.type in keep # Ni épaisseur, invisible, ni pose.
                if change.type == "BEVEL":
                    change.segments = 1
                elif change.type == "SUBSURF":
                    change.levels = 1
            if thing.type == "CURVE":
                thing.data.resolution_u = 3
                thing.data.bevel_resolution = 1
            view.update()
            piece = plain(thing, view)
            only = "Mâchoire" if thing.parent == jaw else thing.parent_bone if thing.parent_type == "BONE" else None
            if only:
                piece.vertex_groups.new(name=only).add(range(len(piece.data.vertices)), 1.0, "REPLACE")
            elif not piece.vertex_groups:
                for group in thing.vertex_groups:
                    piece.vertex_groups.new(name=group.name)
            if shades:
                paint(piece, shades)
            pieces.append(piece)
        whole = join(pieces, name)
        lighten(whole, most)
        finish(whole, smooth)
        return whole

    def paint(piece, shades):
        """Des nuances de gris, que le jeu teinte."""
        layer = piece.data.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        for face in piece.data.polygons:
            name = piece.data.materials[face.material_index].name
            tone = next((t for w, t in shades.items() if w in name), 1.0)
            for corner in face.loop_indices:
                layer.data[corner].color = (tone, tone, tone, 1)
        piece.data.color_attributes.active_color = layer
        piece.data.materials.clear()
        piece.data.materials.append(bpy.data.materials.get("tissu") or bpy.data.materials.new("tissu"))
        for face in piece.data.polygons:
            face.material_index = 0

    # Les bottes gardent leur image : le jeu les reteint, comme le modèle.
    boots = next(o for o in family if o.name == "Botte gauche").material_slots[0].material
    picture(boots.node_tree.nodes["Image Texture"].image, "joueur_bottes", 512)
    DARK.clear()

    def flowers(whole, file):
        """Le même motif de fleurs, sur un habit."""
        twin = whole.copy()
        twin.data = whole.data.copy()
        twin.modifiers.clear()
        twin.parent = None
        bpy.context.scene.collection.objects.link(twin)
        pattern(twin, numpy.ones((1024, 1024)), file)
        bpy.data.objects.remove(twin)
    shades = {"Molleton": 0.9, "Bords": 0.76, "Doublure": 0.66, "Surpiq": 1.0}
    cap = worn("Bonnet", ["Bonnet"], 900)
    mitts = worn("Moufles", ["Moufle "], 1900)
    coat = worn("Doudoune", ["Doudoune", "Manche "], 3000)
    twins = []
    for one in (cap, mitts, coat): # Tous trois se partagent une image.
        twin = one.copy()
        twin.data = one.data.copy()
        bpy.context.scene.collection.objects.link(twin)
        twins.append(twin)
    whole = join(twins, "habits")
    flowers(whole, "joueur_motif_habits")
    bpy.data.objects.remove(whole)
    worn("Bottes", ["Botte "], 2400)
    worn("Gants", ["Gant en cuir"], 2600, keep=("SUBSURF",), shades={"Gants": 1.0})
    sweat = worn("Sweat", ["Sweat • " + w for w in ("biais", "bord", "cordon", "devant", "manche", "poche", "poignet")], 7000, shades=shades)
    while sweat.data.uv_layers: # Il n'a pas de quoi porter une image : on le déplie.
        sweat.data.uv_layers.remove(sweat.data.uv_layers[0])
    sweat.data.uv_layers.new(name="UVMap")
    bpy.ops.object.select_all(action="DESELECT")
    sweat.select_set(True)
    bpy.context.view_layer.objects.active = sweat
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    flowers(sweat, "joueur_motif_sweat")
    worn("Lunettes", ["Cerclage", "Branche", "monture"], 1100)
    worn("Verres", ["Verre miroir"], 900)
    worn("Brindille", ["Brindille"], 300)
    worn("Skis", ["Ski •", "Fixation stylisée"], 1500, smooth=False, keep=("BEVEL",))
    worn("Aile", ["Barre de contrôle", "Bord d’attaque", "Dragonne", "Montant", "Ourlet", "Poignée textile", "Quille", "Traverse", "Voile delta"], 4200, smooth=False, keep=("SOLIDIFY",))
    # La capuche : ses trois formes, avec son épaisseur.
    pieces = []
    for thing in [o for o in family if o.name in ("Sweat • capuche rabattue", "Sweat • ourlet de capuche")]:
        for change in thing.modifiers:
            change.show_viewport = change.type == "SOLIDIFY"
        keys = thing.data.shape_keys.key_blocks
        states = []
        for on in (None, "Capuche relevée", "Soulever la capuche"):
            for key in keys[1:]:
                key.value = 1.0 if key.name == on else 0.0
            bpy.context.view_layer.update()
            states.append(plain(thing, bpy.context.evaluated_depsgraph_get()))
        base = states[0]
        for name, state in zip(("Relevee", "Soulevee"), states[1:]):
            if not base.data.shape_keys:
                base.shape_key_add(name="Base")
            made = base.shape_key_add(name=name)
            for v in state.data.vertices:
                made.data[v.index].co = v.co
            bpy.data.objects.remove(state)
        if not base.vertex_groups:
            for group in thing.vertex_groups:
                base.vertex_groups.new(name=group.name)
        paint(base, shades)
        pieces.append(base)
    whole = join(pieces, "Capuche")
    high = whole.data.shape_keys.key_blocks["Relevee"]
    index = whole.vertex_groups.new(name="Cagoule").index
    names = {g.index: g.name for g in whole.vertex_groups}
    collar = min(p.co.z for p in high.data)
    for v in whole.data.vertices: # Son col reste cousu au sweat.
        much = min(1, max(0, (high.data[v.index].co.z - collar - 0.03) / 0.14))
        others = [g for g in v.groups if names[g.group] in ("Poitrine", "Cou")]
        total = sum(g.weight for g in others) or 1
        for g in others:
            g.weight *= (1 - much) / total
        whole.vertex_groups[index].add([v.index], much, "REPLACE")
    finish(whole)

    # Les mouvements : le personnage avance dans le jeu, pas dans l'animation.
    for clip in list(bpy.data.actions):
        if clip.name[:2] not in MOVES and clip.name not in HOOD and clip.name not in EXTRA:
            bpy.data.actions.remove(clip)
            continue
        for bag, curve in curves_of(clip):
            if "Portière" in curve.data_path and clip.name in ENTRIES:
                print("CAPUCHE portière", ENTRIES[clip.name], [round(curve.evaluate(f)) for f in range(1, int(clip.frame_range[1]), 12)])
            if not curve.data_path.startswith("pose.bones"):
                bag.fcurves.remove(curve)
        clip.name = HOOD.get(clip.name) or EXTRA.get(clip.name) or MOVES[clip.name[:2]]
        if clip.name.startswith("entrer_"):
            continue # Le jeu suit son chemin jusqu'au siège.
        for _, curve in curves_of(clip): # La racine a son Z local vers l'arrière, et son Y vers le haut.
            if curve.data_path == 'pose.bones["Racine"].location' and curve.array_index != 1:
                first, last = curve.evaluate(clip.frame_range[0]), curve.evaluate(clip.frame_range[1])
                print("AVANCE", clip.name, curve.array_index, round(last - first, 3), "en", clip.frame_range[1] - clip.frame_range[0])
                for key in curve.keyframe_points:
                    key.co.y = key.handle_left.y = key.handle_right.y = 0
    rig.data.pose_position = "POSE"
    rig.animation_data.action = bpy.data.actions["attente"]
    rig.animation_data.action_slot = bpy.data.actions["attente"].slots[0]
    save("joueur", ready, export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True, export_frame_step=2, export_def_bones=False, export_morph=True, export_morph_normal=False, export_vertex_color="ACTIVE")


name = bpy.path.basename(bpy.data.filepath)[:-6]
WORKS = {"Fleur": flower, "Jetski": jetski, "KIT Neige": kit, "POD": pod, "Joueur": hero, "Traineaux du Père Noel": sleigh, **{n: (lambda n=n: car(n)) for n in CARS}, **{n: (lambda n=n: small(n)) for n in SMALL}, **{n: (lambda n=n: folk(n)) for n in FOLK}}
if name in WORKS:
    WORKS[name]()
elif "Rig Père Noël" in bpy.data.objects:
    noel()
elif "Lotus" in bpy.data.objects:
    lotus()
else:
    ball()
