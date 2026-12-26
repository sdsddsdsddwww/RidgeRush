"""Blender 4.5 headless asset builder for Ridge Rush (峰境狂飙).

Generates stylized, chunky "clay-toy" GLB models:
  rider_ski.glb / rider_bike.glb / rider_wingsuit.glb   - athlete models (face -Y in Blender -> +Z in Godot)
  pine.glb / pine_snow.glb                              - pine trees
  balloon.glb                                           - hot-air balloon
  kicker.glb                                            - wooden launch ramp (lip at -Y, entry at +Y)
  gate_arch.glb                                         - inflatable checkpoint arch (opening along Y)
  flag.glb                                              - feather flag

Run:
  blender.exe --background --factory-startup --python tools/blender_build_assets.py
"""
import bpy
import math
import os
from mathutils import Vector

ROOT = "E:/GODOT/RidgeRush"
OUT = os.path.join(ROOT, "assets", "models")
os.makedirs(OUT, exist_ok=True)


def srgb(hexstr):
    h = hexstr.lstrip("#")
    vals = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    out = []
    for c in vals:
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (out[0], out[1], out[2], 1.0)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.engine = 'BLENDER_EEVEE_NEXT'


def make_mat(name, hexcol, rough=0.55, metal=0.0, emis=None, emis_strength=0.0):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = srgb(hexcol)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emis is not None:
        ec = bsdf.inputs.get("Emission Color") or bsdf.inputs.get("Emission")
        if ec is not None:
            ec.default_value = srgb(emis)
        es = bsdf.inputs.get("Emission Strength")
        if es is not None:
            es.default_value = emis_strength
    return m


def assign_mat(ob, mat):
    if ob.data is not None:
        ob.data.materials.clear()
        ob.data.materials.append(mat)


def smooth(ob):
    if ob.type == 'MESH' and len(ob.data.polygons) > 0:
        ob.data.polygons.foreach_set('use_smooth', [True] * len(ob.data.polygons))
        ob.data.update()


def select_only(ob):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)


def apply_mods(ob):
    if ob.type != 'MESH':
        return
    select_only(ob)
    for mod in list(ob.modifiers):
        try:
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except Exception as exc:
            print("WARN modifier apply failed", ob.name, mod.name, exc)


def apply_scale(ob):
    select_only(ob)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    ob.select_set(False)


def add_ellipsoid(name, center, radii, mat, rot=(0, 0, 0), segs=24, rings=14):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=center)
    ob = bpy.context.object
    ob.name = name
    ob.scale = Vector(radii)
    apply_scale(ob)
    smooth(ob)
    assign_mat(ob, mat)
    ob.rotation_euler = rot
    return ob


def add_rbox(name, center, size, bevel, mat, rot=(0, 0, 0), segs=4):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center)
    ob = bpy.context.object
    ob.name = name
    ob.scale = Vector(size)
    apply_scale(ob)
    if bevel > 0.0:
        mod = ob.modifiers.new("Bevel", 'BEVEL')
        mod.width = min(bevel, min(size) * 0.46)
        mod.segments = segs
        mod.limit_method = 'ANGLE'
        mod.angle_limit = math.radians(40.0)
        wn = ob.modifiers.new("WeightedNormal", 'WEIGHTED_NORMAL')
        wn.keep_sharp = True
        apply_mods(ob)
    smooth(ob)
    assign_mat(ob, mat)
    ob.rotation_euler = rot
    return ob


def add_cyl(name, p1, p2, r, mat, verts=18, bevel=0.0, segs=3, r2=None):
    p1 = Vector(p1)
    p2 = Vector(p2)
    d = p2 - p1
    length = d.length
    mid = (p1 + p2) * 0.5
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=length, location=mid)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=length, location=mid)
    ob = bpy.context.object
    ob.name = name
    ob.rotation_euler = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_euler()
    if bevel > 0.0:
        mod = ob.modifiers.new("Bevel", 'BEVEL')
        mod.width = bevel
        mod.segments = segs
        mod.limit_method = 'ANGLE'
        mod.angle_limit = math.radians(40.0)
        wn = ob.modifiers.new("WeightedNormal", 'WEIGHTED_NORMAL')
        wn.keep_sharp = True
        apply_mods(ob)
    smooth(ob)
    assign_mat(ob, mat)
    return ob


def add_torus(name, center, major, minor, mat, rot=(0, 0, 0), major_seg=28, minor_seg=12, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=major_seg, minor_segments=minor_seg, location=center)
    ob = bpy.context.object
    ob.name = name
    if scale != (1, 1, 1):
        ob.scale = Vector(scale)
        apply_scale(ob)
    smooth(ob)
    assign_mat(ob, mat)
    ob.rotation_euler = rot
    return ob


def add_mesh(name, verts, faces, mat, smooth_shade=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    assign_mat(ob, mat)
    if smooth_shade:
        smooth(ob)
    return ob


def add_cone(name, center, r1, r2, depth, mat, verts=10):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=center)
    ob = bpy.context.object
    ob.name = name
    smooth(ob)
    assign_mat(ob, mat)
    return ob


def export_glb(name, join_name=None):
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    if join_name and meshes:
        bpy.ops.object.select_all(action='DESELECT')
        for m in meshes:
            m.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        bpy.ops.object.join()
        ob = bpy.context.object
        ob.name = join_name
        ob.select_set(False)
    path = os.path.join(OUT, name)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format='GLB',
        use_selection=False,
        export_apply=True,
        export_yup=True,
        export_animations=False,
        export_materials='EXPORT',
        export_cameras=False,
        export_lights=False,
        export_extras=False,
    )
    tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
    print("EXPORTED", path, os.path.getsize(path), "faces~", tris)


# ---------------------------------------------------------------------------
# Shared palette
# ---------------------------------------------------------------------------
def palette():
    return {
        "orange": make_mat("OrangeJacket", "FF5A1F", rough=0.5),
        "orange2": make_mat("OrangeDeep", "E8431A", rough=0.5),
        "lime": make_mat("LimeAccent", "B6FF3B", rough=0.4),
        "cyan": make_mat("CyanGlow", "35E0FF", rough=0.2, emis="35E0FF", emis_strength=1.4),
        "cyan_solid": make_mat("CyanSolid", "19B9FF", rough=0.4),
        "cream": make_mat("Cream", "FFF1DC", rough=0.55),
        "white": make_mat("SnowWhite", "F7FAFF", rough=0.4),
        "navy": make_mat("Navy", "16204A", rough=0.55),
        "slate": make_mat("Slate", "2A3558", rough=0.5),
        "skin": make_mat("Skin", "F2B58C", rough=0.6),
        "dark": make_mat("Rubber", "16181F", rough=0.7),
        "silver": make_mat("Silver", "C9D4E3", rough=0.3, metal=0.7),
        "yellow": make_mat("Yellow", "FFD23F", rough=0.45),
        "wood": make_mat("Wood", "C9803E", rough=0.65),
        "wood_dark": make_mat("WoodDark", "8E5527", rough=0.7),
        "green": make_mat("PineGreen", "2E6B4F", rough=0.7),
        "green2": make_mat("PineLight", "43A06E", rough=0.7),
        "pink": make_mat("Pink", "FF3E8A", rough=0.45),
        "red": make_mat("Red", "E63A3A", rough=0.5),
        "teal": make_mat("Teal", "1E7A8A", rough=0.5),
    }


# ---------------------------------------------------------------------------
# Riders
# ---------------------------------------------------------------------------
def build_rider_ski():
    reset()
    P = palette()
    # Skis (bright yellow with upturned orange tips)
    for sx in (-0.17, 0.17):
        add_rbox("Ski", (sx, -0.12, 0.035), (0.13, 1.75, 0.045), 0.02, P["yellow"])
        add_rbox("SkiTip", (sx, -1.04, 0.105), (0.13, 0.30, 0.045), 0.02, P["orange"], rot=(math.radians(32), 0, 0))
        add_rbox("SkiTail", (sx, 0.80, 0.06), (0.13, 0.22, 0.045), 0.02, P["orange"], rot=(math.radians(-18), 0, 0))
        add_rbox("Binding", (sx, -0.02, 0.12), (0.17, 0.34, 0.12), 0.03, P["dark"])
        # Boots
        add_rbox("Boot", (sx, -0.02, 0.24), (0.18, 0.34, 0.20), 0.06, P["slate"])
        add_rbox("BootCuff", (sx, 0.02, 0.36), (0.19, 0.20, 0.14), 0.05, P["orange"])
    # Legs (crouched ski tuck)
    for sx in (-0.145, 0.145):
        add_cyl("Thigh", (sx, 0.06, 0.80), (sx * 1.15, -0.22, 0.60), 0.105, P["navy"], bevel=0.03)
        add_cyl("Shin", (sx * 1.15, -0.22, 0.60), (sx, 0.0, 0.36), 0.09, P["navy"], bevel=0.03)
        add_ellipsoid("KneePad", (sx * 1.15, -0.24, 0.60), (0.105, 0.10, 0.105), P["orange"])
    # Pelvis + torso leaning forward
    add_ellipsoid("Hips", (0, 0.06, 0.84), (0.23, 0.17, 0.15), P["navy"])
    add_rbox("Torso", (0, -0.09, 1.04), (0.48, 0.32, 0.52), 0.12, P["orange"], rot=(math.radians(24), 0, 0))
    add_rbox("ChestStripe", (0, -0.245, 1.06), (0.50, 0.06, 0.12), 0.03, P["cream"], rot=(math.radians(24), 0, 0))
    add_ellipsoid("Backpack", (0, 0.21, 1.12), (0.20, 0.11, 0.24), P["teal"], rot=(math.radians(24), 0, 0))
    # Arms reaching forward with ski poles
    for sx in (-1, 1):
        sh = (sx * 0.25, -0.10, 1.19)
        el = (sx * 0.37, -0.28, 1.04)
        hd = (sx * 0.34, -0.54, 0.98)
        add_ellipsoid("Shoulder", sh, (0.12, 0.12, 0.12), P["orange"])
        add_cyl("UpperArm", sh, el, 0.085, P["orange"], bevel=0.025)
        add_ellipsoid("Elbow", el, (0.085, 0.085, 0.085), P["cream"])
        add_cyl("ForeArm", el, hd, 0.075, P["orange"], bevel=0.025)
        add_ellipsoid("Glove", hd, (0.085, 0.10, 0.085), P["navy"])
        # pole (points backward-down)
        tip = (sx * 0.50, 0.42, 0.10)
        add_cyl("Pole", hd, tip, 0.018, P["silver"])
        add_torus("PoleBasket", (sx * 0.475, 0.22, 0.27), 0.07, 0.018, P["dark"], rot=(math.radians(72), 0, sx * math.radians(-8)), major_seg=14, minor_seg=6)
        add_ellipsoid("PoleGrip", (sx * 0.335, -0.60, 1.00), (0.045, 0.075, 0.045), P["dark"])
    # Scarf
    add_torus("Scarf", (0, -0.16, 1.28), 0.165, 0.065, P["pink"], rot=(math.radians(24), 0, 0), major_seg=20, minor_seg=10)
    add_rbox("ScarfTail", (0.16, 0.04, 1.26), (0.12, 0.34, 0.06), 0.025, P["pink"], rot=(math.radians(40), 0, math.radians(18)))
    # Head: face + helmet + goggles
    add_ellipsoid("Face", (0, -0.27, 1.44), (0.165, 0.16, 0.165), P["skin"])
    add_ellipsoid("Helmet", (0, -0.25, 1.49), (0.205, 0.215, 0.185), P["cream"])
    add_rbox("HelmetStripe", (0, -0.25, 1.60), (0.12, 0.34, 0.10), 0.035, P["orange"])
    add_rbox("GogglesFrame", (0, -0.415, 1.46), (0.30, 0.09, 0.135), 0.04, P["navy"])
    add_rbox("GogglesLens", (0, -0.442, 1.46), (0.25, 0.055, 0.10), 0.03, P["cyan"])
    add_torus("GoggleStrap", (0, -0.25, 1.48), 0.205, 0.028, P["navy"], rot=(math.radians(90), 0, 0), major_seg=22, minor_seg=8)
    export_glb("rider_ski.glb", "RiderSki")


def build_rider_bike():
    reset()
    P = palette()
    # Wheels
    for wy in (-0.66, 0.60):
        add_torus("Tire", (0, wy, 0.36), 0.30, 0.085, P["dark"], rot=(0, math.radians(90), 0), major_seg=28, minor_seg=12)
        add_torus("Rim", (0, wy, 0.36), 0.235, 0.028, P["lime"], rot=(0, math.radians(90), 0), major_seg=24, minor_seg=8)
        add_cyl("Hub", (-0.09, wy, 0.36), (0.09, wy, 0.36), 0.045, P["silver"])
        for k in range(6):
            ang = k * math.pi / 6.0
            dx = math.cos(ang) * 0.0
            dy = math.sin(ang) * 0.22
            dz = math.cos(ang) * 0.22
            add_cyl("Spoke", (0, wy - dy, 0.36 - dz), (0, wy + dy, 0.36 + dz), 0.012, P["silver"], verts=8)
    # Frame
    bb = (0, 0.05, 0.38)
    head_top = (0, -0.48, 1.02)
    head_low = (0, -0.50, 0.86)
    seat_top = (0, 0.30, 0.96)
    add_cyl("DownTube", bb, head_low, 0.045, P["lime"], bevel=0.012)
    add_cyl("SeatTube", bb, seat_top, 0.045, P["lime"], bevel=0.012)
    add_cyl("TopTube", (0, 0.27, 0.88), (0, -0.47, 0.95), 0.042, P["lime"], bevel=0.012)
    add_cyl("HeadTube", head_low, head_top, 0.055, P["teal"], bevel=0.015)
    for sx in (-0.075, 0.075):
        add_cyl("Fork", (sx * 0.5, -0.50, 0.88), (sx, -0.66, 0.36), 0.035, P["teal"], bevel=0.01)
        add_cyl("SeatStay", (sx * 0.4, 0.28, 0.84), (sx, 0.60, 0.36), 0.03, P["lime"])
        add_cyl("ChainStay", (sx * 0.5, 0.05, 0.38), (sx, 0.60, 0.36), 0.03, P["lime"])
    # Handlebar + stem
    add_cyl("Stem", head_top, (0, -0.56, 1.06), 0.035, P["silver"])
    add_cyl("Handlebar", (-0.36, -0.58, 1.08), (0.36, -0.58, 1.08), 0.032, P["dark"], bevel=0.01)
    add_cyl("GripL", (-0.36, -0.58, 1.08), (-0.22, -0.58, 1.08), 0.045, P["orange"], bevel=0.012)
    add_cyl("GripR", (0.36, -0.58, 1.08), (0.22, -0.58, 1.08), 0.045, P["orange"], bevel=0.012)
    # Saddle
    add_rbox("Saddle", (0, 0.32, 1.00), (0.18, 0.36, 0.07), 0.03, P["dark"])
    # Cranks + pedals
    add_cyl("Axle", (-0.10, 0.05, 0.38), (0.10, 0.05, 0.38), 0.035, P["silver"])
    add_cyl("CrankL", (-0.11, 0.05, 0.38), (-0.13, -0.09, 0.48), 0.022, P["silver"])
    add_cyl("CrankR", (0.11, 0.05, 0.38), (0.13, 0.19, 0.28), 0.022, P["silver"])
    add_rbox("PedalL", (-0.17, -0.09, 0.48), (0.14, 0.16, 0.035), 0.012, P["dark"])
    add_rbox("PedalR", (0.17, 0.19, 0.28), (0.14, 0.16, 0.035), 0.012, P["dark"])
    # Chainring
    add_torus("Chainring", (0.07, 0.05, 0.38), 0.11, 0.02, P["silver"], rot=(0, math.radians(90), 0), major_seg=18, minor_seg=6)
    # Rider (attack position, standing on pedals, leaning forward)
    for sx in (-1, 1):
        hip = (sx * 0.135, 0.20, 1.06)
        knee = (sx * 0.18, -0.10, 0.86)
        foot = (sx * 0.16, 0.02 if sx < 0 else 0.18, 0.54 if sx < 0 else 0.36)
        add_ellipsoid("HipJoint", hip, (0.115, 0.12, 0.115), P["slate"])
        add_cyl("Thigh", hip, knee, 0.095, P["slate"], bevel=0.028)
        add_ellipsoid("KneePad", knee, (0.10, 0.10, 0.10), P["lime"])
        add_cyl("Shin", knee, foot, 0.08, P["slate"], bevel=0.025)
        add_rbox("Shoe", (foot[0], foot[1] - 0.03, foot[2] + 0.045), (0.15, 0.30, 0.12), 0.04, P["orange"])
    add_ellipsoid("Hips", (0, 0.22, 1.10), (0.24, 0.18, 0.16), P["slate"])
    add_rbox("Torso", (0, -0.02, 1.30), (0.47, 0.31, 0.54), 0.12, P["red"], rot=(math.radians(42), 0, 0))
    add_rbox("JerseyStripe", (0, -0.17, 1.27), (0.49, 0.06, 0.14), 0.03, P["cream"], rot=(math.radians(42), 0, 0))
    add_rbox("NumberPlate", (0, -0.20, 1.34), (0.30, 0.03, 0.24), 0.012, P["yellow"], rot=(math.radians(42), 0, 0))
    for sx in (-1, 1):
        sh = (sx * 0.25, -0.06, 1.47)
        el = (sx * 0.34, -0.30, 1.32)
        hd = (sx * 0.29, -0.58, 1.12)
        add_ellipsoid("Shoulder", sh, (0.12, 0.12, 0.12), P["red"])
        add_cyl("UpperArm", sh, el, 0.085, P["red"], bevel=0.025)
        add_ellipsoid("Elbow", el, (0.085, 0.085, 0.085), P["cream"])
        add_cyl("ForeArm", el, hd, 0.075, P["red"], bevel=0.025)
        add_ellipsoid("Glove", hd, (0.09, 0.095, 0.095), P["dark"])
    # Full-face helmet
    add_ellipsoid("Face", (0, -0.20, 1.66), (0.155, 0.15, 0.15), P["skin"])
    add_ellipsoid("Helmet", (0, -0.20, 1.72), (0.215, 0.235, 0.20), P["cyan_solid"])
    add_rbox("HelmetStripe", (0, -0.20, 1.84), (0.10, 0.38, 0.09), 0.035, P["cream"])
    add_rbox("ChinGuard", (0, -0.365, 1.585), (0.26, 0.14, 0.13), 0.05, P["cyan_solid"], rot=(math.radians(-18), 0, 0))
    add_rbox("Visor", (0, -0.40, 1.70), (0.30, 0.08, 0.14), 0.035, P["navy"])
    add_rbox("VisorLens", (0, -0.43, 1.70), (0.25, 0.05, 0.10), 0.025, P["cyan"])
    export_glb("rider_bike.glb", "RiderBike")


def build_rider_wingsuit():
    reset()
    P = palette()
    # Legs
    for sx in (-1, 1):
        hip = (sx * 0.14, 0, 0.92)
        knee = (sx * 0.22, 0, 0.52)
        ankle = (sx * 0.28, 0, 0.14)
        add_ellipsoid("HipJoint", hip, (0.125, 0.125, 0.125), P["navy"])
        add_cyl("Thigh", hip, knee, 0.10, P["navy"], bevel=0.03)
        add_ellipsoid("KneePad", knee, (0.105, 0.105, 0.105), P["lime"])
        add_cyl("Shin", knee, ankle, 0.085, P["navy"], bevel=0.028)
        add_rbox("Boot", (ankle[0], -0.05, 0.08), (0.17, 0.32, 0.15), 0.05, P["slate"])
    add_ellipsoid("Hips", (0, 0, 0.98), (0.26, 0.19, 0.17), P["navy"])
    add_rbox("Torso", (0, 0, 1.30), (0.50, 0.32, 0.60), 0.14, P["orange"])
    add_rbox("ChestStripe", (0, -0.155, 1.32), (0.52, 0.05, 0.14), 0.025, P["cream"])
    add_rbox("ChestStripe2", (0, -0.155, 1.16), (0.52, 0.05, 0.10), 0.025, P["yellow"])
    # Arms spread wide
    for sx in (-1, 1):
        sh = (sx * 0.27, 0, 1.48)
        el = (sx * 0.66, 0, 1.42)
        wr = (sx * 1.02, 0, 1.36)
        add_ellipsoid("Shoulder", sh, (0.13, 0.13, 0.13), P["orange"])
        add_cyl("UpperArm", sh, el, 0.09, P["orange"], bevel=0.028)
        add_ellipsoid("Elbow", el, (0.09, 0.09, 0.09), P["yellow"])
        add_cyl("ForeArm", el, wr, 0.08, P["orange"], bevel=0.025)
        add_ellipsoid("Glove", wr, (0.09, 0.085, 0.085), P["dark"])
        # wing membrane (arm-torso) slightly curved in Y
        v = [
            (sx * 0.26, 0.07, 1.52),   # armpit top
            (sx * 0.64, 0.07, 1.46),   # under elbow
            (sx * 1.00, 0.06, 1.32),   # under wrist
            (sx * 0.42, 0.14, 1.00),   # wing tip bottom (swept back)
            (sx * 0.24, 0.10, 0.94),   # hip
        ]
        faces = [(0, 1, 4), (1, 2, 3), (1, 3, 4)]
        add_mesh("Membrane", v, faces, P["yellow"], smooth_shade=False)
    # Leg membrane
    v2 = [
        (0.16, 0.06, 0.96), (0.20, 0.06, 0.56), (0.27, 0.06, 0.16),
        (-0.27, 0.06, 0.16), (-0.20, 0.06, 0.56), (-0.16, 0.06, 0.96),
        (0, 0.10, 1.06), (0, 0.10, 0.50),
    ]
    f2 = [(0, 1, 7, 6), (1, 2, 7), (7, 4, 5, 6), (7, 3, 4)]
    add_mesh("LegMembrane", v2, f2, P["yellow"], smooth_shade=False)
    # Head
    add_ellipsoid("Face", (0, -0.01, 1.74), (0.165, 0.16, 0.165), P["skin"])
    add_ellipsoid("Helmet", (0, 0.01, 1.80), (0.21, 0.22, 0.19), P["cream"])
    add_rbox("HelmetStripe", (0, 0.01, 1.91), (0.11, 0.36, 0.09), 0.035, P["orange"])
    add_rbox("GogglesFrame", (0, -0.165, 1.76), (0.30, 0.09, 0.135), 0.04, P["navy"])
    add_rbox("GogglesLens", (0, -0.195, 1.76), (0.25, 0.055, 0.10), 0.03, P["cyan"])
    export_glb("rider_wingsuit.glb", "RiderWingsuit")


# ---------------------------------------------------------------------------
# Scenery props
# ---------------------------------------------------------------------------
def build_pine(snow=False):
    reset()
    P = palette()
    name = "pine_snow.glb" if snow else "pine.glb"
    add_cyl("Trunk", (0, 0, 0), (0, 0, 1.2), 0.24, P["wood_dark"], r2=0.17, verts=10)
    layers = [(1.75, 2.2, 2.1), (1.40, 2.0, 3.4), (1.0, 1.8, 4.6)]
    for i, (r, h, z) in enumerate(layers):
        mat = P["green"] if i % 2 == 0 else P["green2"]
        add_cone("Foliage%d" % i, (0, 0, z), r, 0.02, h, mat, verts=10)
        if snow:
            add_cone("SnowCap%d" % i, (0, 0, z + h * 0.20), r * 0.78, 0.02, h * 0.56, P["white"], verts=10)
    export_glb(name, "PineSnow" if snow else "Pine")


def build_balloon():
    reset()
    P = palette()
    # Envelope
    add_ellipsoid("Envelope", (0, 0, 11.6), (4.3, 4.3, 4.9), P["red"], segs=28, rings=18)
    add_cone("EnvelopeSkirt", (0, 0, 7.1), 2.5, 1.0, 2.0, P["orange"], verts=24)
    add_torus("Band1", (0, 0, 12.6), 4.15, 0.26, P["cream"], major_seg=32, minor_seg=10)
    add_torus("Band2", (0, 0, 9.9), 3.55, 0.24, P["yellow"], major_seg=32, minor_seg=10)
    add_cyl("Burner", (0, 0, 3.2), (0, 0, 4.4), 0.35, P["silver"])
    # Basket
    add_rbox("Basket", (0, 0, 1.1), (1.6, 1.6, 1.5), 0.16, P["wood"])
    add_torus("BasketRim", (0, 0, 1.86), 0.9, 0.10, P["wood_dark"], major_seg=18, minor_seg=8)
    # Ropes
    for sx, sy in ((0.65, 0.65), (-0.65, 0.65), (0.65, -0.65), (-0.65, -0.65)):
        add_cyl("Rope", (sx, sy, 1.8), (sx * 1.4, sy * 1.4, 6.4), 0.035, P["dark"], verts=8)
    export_glb("balloon.glb", "Balloon")


def build_kicker():
    reset()
    P = palette()
    half_w = 2.6
    front_y = -3.0   # launch lip
    back_y = 3.0     # low entry
    peak = 2.2
    slices = 12
    top_v = []
    for i in range(slices + 1):
        t = i / float(slices)
        y = front_y + (back_y - front_y) * t
        z = peak * (1.0 - t) ** 1.75
        top_v.append((y, z))
    verts = []
    faces = []
    for (y, z) in top_v:
        verts.append((-half_w, y, z))
        verts.append((half_w, y, z))
    for i in range(slices):
        a = i * 2
        b = a + 1
        c = a + 2
        d = a + 3
        faces.append((a, c, d, b))
    n = len(verts)
    # side walls (left, right) + back wall + bottom
    for side in (-1, 1):
        base = len(verts)
        for (y, z) in top_v:
            verts.append((side * half_w, y, z))
        for i in range(slices):
            verts.append((side * half_w, top_v[i][0], 0.0))
        # build triangle fan strip from top edge to bottom line
        for i in range(slices):
            t0 = base + i
            t1 = base + i + 1
            b0 = base + (slices + 1) + i
            b1 = base + (slices + 1) + i + 1
            if side < 0:
                faces.append((t0, b0, b1, t1))
            else:
                faces.append((t0, t1, b1, b0))
    # front lip face (vertical drop at y=front_y)
    base = len(verts)
    verts.append((-half_w, front_y, 0.0))
    verts.append((half_w, front_y, 0.0))
    faces.append((0, 1, base + 1, base))
    # back wall (low, z=0) - close with bottom
    add_mesh("Deck", verts, faces, P["wood"], smooth_shade=False)
    # Side rails (orange beams following the arc)
    for sx in (-half_w, half_w):
        add_cyl("Rail", (sx, back_y - 0.1, 0.18), (sx, front_y + 0.4, peak * 0.72), 0.16, P["orange"], bevel=0.05)
        add_ellipsoid("PostFoot", (sx, back_y - 0.1, 0.10), (0.22, 0.35, 0.16), P["orange"])
    # Striped lip panel
    add_rbox("LipBar", (0, front_y + 0.08, peak - 0.05), (half_w * 2.0, 0.22, 0.30), 0.08, P["yellow"])
    add_rbox("LipChevron", (0, front_y + 0.55, peak * 0.86), (half_w * 1.6, 0.22, 0.26), 0.07, P["cream"], rot=(math.radians(-32), 0, 0))
    # support legs under the deck
    for sx in (-half_w * 0.55, half_w * 0.55):
        add_cyl("Leg", (sx, front_y + 1.2, 0), (sx, front_y + 1.2, 1.55), 0.14, P["wood_dark"], bevel=0.03)
        add_cyl("Leg2", (sx, 0.6, 0), (sx, 0.6, 1.25), 0.14, P["wood_dark"], bevel=0.03)
    export_glb("kicker.glb", "Kicker")


def build_gate_arch():
    reset()
    P = palette()
    # opening along Y: pylons at x = +-4.3
    for sx in (-4.3, 4.3):
        add_cyl("Pylon", (sx, 0, 0), (sx, 0, 5.2), 0.52, P["orange"], bevel=0.16, segs=4)
        add_cyl("PylonBand", (sx, 0, 1.6), (sx, 0, 2.2), 0.56, P["cream"], bevel=0.12)
        add_rbox("Foot", (sx, 0, 0.25), (1.5, 1.5, 0.7), 0.25, P["orange2"])
    add_rbox("TopBeam", (0, 0, 5.9), (10.4, 1.0, 1.35), 0.36, P["orange"])
    add_rbox("Banner", (0, -0.05, 5.9), (3.8, 1.08, 1.0), 0.28, P["cream"])
    add_rbox("BannerTag", (0, -0.12, 5.9), (1.4, 1.16, 0.55), 0.22, P["yellow"])
    for sx in (-3.3, 3.3):
        add_ellipsoid("Light", (sx, -0.52, 5.9), (0.28, 0.12, 0.28), P["cyan"])
    export_glb("gate_arch.glb", "GateArch")


def build_flag():
    reset()
    P = palette()
    add_cyl("Pole", (0, 0, 0), (0, 0, 3.4), 0.05, P["silver"], verts=10)
    add_ellipsoid("PoleTop", (0, 0, 3.45), (0.10, 0.10, 0.10), P["yellow"])
    v = [(0, 0, 3.3), (1.4, 0.06, 3.05), (0.9, 0.04, 2.7), (0, 0, 2.42)]
    f = [(0, 1, 2), (0, 2, 3)]
    add_mesh("Cloth", v, f, P["orange"], smooth_shade=False)
    export_glb("flag.glb", "Flag")


def main():
    build_rider_ski()
    build_rider_bike()
    build_rider_wingsuit()
    build_pine(snow=False)
    build_pine(snow=True)
    build_balloon()
    build_kicker()
    build_gate_arch()
    build_flag()
    print("ALL_RIDGE_ASHETS_DONE")


if __name__ == "__main__":
    main()