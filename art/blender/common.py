"""Shared helpers for the procedural Blender asset scripts.

Axes: Blender is Z-up. The glTF exporter maps Blender (x, y, z) -> Godot (x, z, -y),
so Blender +X stays +X, Blender +Z becomes Godot +Y (up) and Blender -Y becomes
Godot +Z (toward the player / camera).
Ships are modelled with the bow toward +X and the waterline at z = 0.
"""
import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix

OUT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "models"))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)


def material(name, color, metallic=0.0, roughness=0.5, emission=None, emission_strength=0.0, clearcoat=0.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if clearcoat and "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = clearcoat
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return m


def link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj


def mesh_obj(name, bm, mat=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    link(obj)
    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def box(name, size, loc=(0, 0, 0), mat=None, bevel=0.0, segments=2, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    obj = mesh_obj(name, bm, mat)
    obj.location = loc
    if rot is not None:
        obj.rotation_euler = rot
    if bevel > 0:
        add_bevel(obj, bevel, segments)
    return obj


def cylinder(name, radius, depth, loc=(0, 0, 0), mat=None, verts=24, rot=None, radius2=None, bevel=0.0):
    bm = bmesh.new()
    r2 = radius if radius2 is None else radius2
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts,
                          radius1=radius, radius2=r2, depth=depth)
    obj = mesh_obj(name, bm, mat)
    obj.location = loc
    if rot is not None:
        obj.rotation_euler = rot
    if bevel > 0:
        add_bevel(obj, bevel, 2)
    smooth(obj)
    return obj


def sphere(name, radius, loc=(0, 0, 0), mat=None, scale=(1, 1, 1), segs=24, rings=12):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    obj = mesh_obj(name, bm, mat)
    obj.location = loc
    smooth(obj)
    return obj


def add_bevel(obj, width, segments=2, angle_deg=35):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle_deg)
    mod.harden_normals = False
    return mod


def boolean(obj, cutter, op="DIFFERENCE"):
    mod = obj.modifiers.new("Bool", "BOOLEAN")
    mod.operation = op
    mod.object = cutter
    mod.solver = "EXACT"
    apply_modifiers(obj)
    bpy.data.objects.remove(cutter, do_unlink=True)


def apply_modifiers(obj):
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    obj.select_set(True)
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def smooth(obj, auto_angle=40):
    for p in obj.data.polygons:
        p.use_smooth = True
    # Blender 4.1+: auto smooth via modifier node group; emulate by splitting sharp edges.
    mod = obj.modifiers.new("EdgeSplit", "EDGE_SPLIT")
    mod.split_angle = math.radians(auto_angle)
    mod.use_edge_sharp = True


def flat(obj):
    for p in obj.data.polygons:
        p.use_smooth = False


def join(objs, name):
    for o in objs:
        apply_modifiers(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    obj.data.name = name
    return obj


def parent_all(root_name, objs):
    root = bpy.data.objects.new(root_name, None)
    link(root)
    for o in objs:
        o.parent = root
    return root


def export(filename, objects=None):
    os.makedirs(OUT_DIR, exist_ok=True)
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            apply_modifiers(o)
    bpy.ops.object.select_all(action="DESELECT")
    targets = objects if objects is not None else list(bpy.context.scene.objects)
    for o in targets:
        o.select_set(True)
        for c in o.children_recursive:
            c.select_set(True)
    path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
    )
    print("exported", path)


def apply_transform(obj):
    """Bake location/rotation/scale into the mesh so the node exports with an identity transform."""
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
