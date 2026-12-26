"""Prépare pour le jeu les deux modèles du propriétaire du projet, faits dans Blender :
le Père Noël (assets/noel.glb, noel_*.jpg) et la Ball (assets/ball.glb).

    blender -b --disable-autoexec "Père Noel Horreur.blend" -P tools/modeles.py -- assets
    blender -b --disable-autoexec "Ball.blend" -P tools/modeles.py -- assets

Les fichiers .blend ne sont pas modifiés. La Ball prend les couleurs du jeu (voir
Rifle.LOOKS) et un flocon d'or : le dessin d'origine ressemblait trop à celui d'un
autre jeu.
"""
import math
import sys

import bpy
from mathutils import Matrix, Vector

OUT = sys.argv[-1]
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


noel() if "Rig Père Noël" in bpy.data.objects else ball()
