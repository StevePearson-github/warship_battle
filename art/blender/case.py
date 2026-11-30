"""The electronic game unit: a tray (own ocean + console) and a hinged lid (target grid).

Run: blender -b -P art/blender/case.py
Output: game/assets/models/game_case.glb with objects:
  tray      - origin at hinge line, sits on table (Godot: z 0..1.5 toward player)
  lid       - modelled lying flat behind the hinge, inner face at z=0 (Godot rotates it up)
  btn_fire, btn_a, btn_b - console buttons (separate so they can animate)
  peg       - in its own file peg.glb
  missile   - in its own file missile.glb
Blender -Y == Godot +Z (toward player).
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import bpy
import bmesh
from mathutils import Vector
import common as C

W = 1.36          # width (x)
D = 1.50          # depth (tray extends toward player)
H = 0.09          # tray height
WELL = 1.06       # grid well size
WELL_C = 0.88     # well centre distance from hinge
WELL_DEPTH = 0.025
LID_H = 0.07


def mats():
    return {
        "shell": C.material("ShellNavy", (0.025, 0.06, 0.16), 0.0, 0.28, clearcoat=0.8),
        "shell_dark": C.material("ShellDark", (0.012, 0.025, 0.06), 0.0, 0.4),
        "chrome": C.material("Chrome", (0.85, 0.87, 0.9), 1.0, 0.12),
        "well": C.material("WellFloor", (0.02, 0.1, 0.22), 0.0, 0.5),
        "glass": C.material("DisplayGlass", (0.01, 0.02, 0.02), 0.2, 0.05),
        "grille": C.material("Grille", (0.02, 0.02, 0.025), 0.3, 0.6),
        "red": C.material("ButtonRed", (0.75, 0.04, 0.03), 0.0, 0.25, clearcoat=1.0),
        "amber": C.material("ButtonAmber", (0.9, 0.5, 0.02), 0.0, 0.3, clearcoat=1.0),
        "gold": C.material("LogoGold", (0.95, 0.68, 0.18), 1.0, 0.25),
        "rubber": C.material("Rubber", (0.02, 0.02, 0.02), 0.0, 0.9),
    }


def rounded_slab(name, sx, sy, sz, loc, mat, radius):
    o = C.box(name, (sx, sy, sz), loc, mat)
    mod = o.modifiers.new("Bevel", "BEVEL")
    mod.width = radius
    mod.segments = 5
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(30)
    C.apply_modifiers(o)
    return o


def build_tray(m):
    tray = rounded_slab("tray", W, D, H, (0, -D / 2, H / 2), m["shell"], 0.035)
    well = C.box("cut", (WELL, WELL, WELL_DEPTH * 2), (0, -WELL_C, H), None)
    C.boolean(tray, well)
    floor = C.box("well_floor", (WELL, WELL, 0.004), (0, -WELL_C, H - WELL_DEPTH + 0.001), m["well"])
    # Chrome trim around the well lip.
    trim = []
    t = 0.012
    for (sx, sy, x, y) in [
        (WELL + 2 * t, t, 0, -WELL_C + WELL / 2 + t / 2),
        (WELL + 2 * t, t, 0, -WELL_C - WELL / 2 - t / 2),
        (t, WELL, WELL / 2 + t / 2, -WELL_C),
        (t, WELL, -WELL / 2 - t / 2, -WELL_C),
    ]:
        trim.append(C.box("trim", (sx, sy, 0.004), (x, y, H + 0.002), m["chrome"], bevel=0.0015))
    # Console wedge along the hinge.
    bm = bmesh.new()
    x0, x1 = -W / 2 + 0.05, W / 2 - 0.05
    yb, yf = -0.03, -0.27
    zb_top, zf_top = 0.19, 0.115
    v = [bm.verts.new(p) for p in [
        (x0, yb, H - 0.01), (x1, yb, H - 0.01), (x1, yf, H - 0.01), (x0, yf, H - 0.01),
        (x0, yb, zb_top), (x1, yb, zb_top), (x1, yf, zf_top), (x0, yf, zf_top)]]
    for f in [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]:
        bm.faces.new([v[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    console = C.mesh_obj("console", bm, m["shell_dark"])
    mod = console.modifiers.new("Bevel", "BEVEL")
    mod.width = 0.012
    mod.segments = 4
    C.apply_modifiers(console)
    # Slope frame: display + grille + button bed.
    slope_angle = math.atan2(zb_top - zf_top, yb - yf)
    def on_slope(x, t, lift=0.002):
        # t: 0 front .. 1 back along the slope
        y = yf + (yb - yf) * t
        z = zf_top + (zb_top - zf_top) * t + lift
        return (x, y, z)
    rot = (slope_angle, 0, 0)
    disp = C.box("display_bezel", (0.5, 0.17, 0.008), on_slope(-0.02, 0.5), m["shell"], rot=rot, bevel=0.004)
    glass = C.box("display_glass", (0.46, 0.13, 0.004), on_slope(-0.02, 0.5, 0.006), m["glass"], rot=rot)
    grille = C.cylinder("grille", 0.075, 0.006, on_slope(0.45, 0.5, 0.0), m["grille"], 40, rot=rot)
    dots = []
    for ring, count in [(0.02, 6), (0.04, 12), (0.06, 18)]:
        for k in range(count):
            a = 2 * math.pi * k / count
            lx, lt = math.cos(a) * ring, math.sin(a) * ring / 0.245
            dots.append(C.cylinder("hole", 0.0055, 0.004, on_slope(0.45 + lx, 0.5 + lt, 0.003), m["rubber"], 8, rot=rot))
    ring = C.cylinder("grille_ring", 0.082, 0.004, on_slope(0.45, 0.5, -0.001), m["chrome"], 40, rot=rot)
    # Button sockets (buttons exported separately).
    sockets = []
    for name, x in [("a", -0.52), ("b", -0.42)]:
        sockets.append(C.cylinder("socket_" + name, 0.03, 0.006, on_slope(x, 0.5, 0.0), m["chrome"], 28, rot=rot))
    # Hinge knuckles along the back edge.
    hinges = []
    for x in (-0.5, -0.17, 0.17, 0.5):
        hinges.append(C.cylinder("hinge", 0.022, 0.16, (x, 0.0, H), m["chrome"], 20, rot=(0, math.pi / 2, 0)))
    # Rubber feet.
    feet = []
    for x in (-W / 2 + 0.08, W / 2 - 0.08):
        for y in (-0.08, -D + 0.08):
            feet.append(C.cylinder("foot", 0.03, 0.01, (x, y, -0.004), m["rubber"], 16))
    # Front grip notch decoration.
    grip = C.box("grip", (0.3, 0.02, 0.025), (0, -D + 0.004, H * 0.55), m["chrome"], bevel=0.008)
    parts = [tray, floor, console, disp, glass, grille, ring, grip] + trim + dots + sockets + hinges + feet
    out = C.join(parts, "tray")
    C.apply_transform(out)
    # Buttons as separate objects.
    btn_fire = C.cylinder("btn_fire", 0.034, 0.022, on_slope(-0.52, 0.5, 0.012), m["red"], 32, rot=rot, radius2=0.03)
    btn_fire.name = "btn_fire"
    btn_b = C.cylinder("btn_b", 0.024, 0.016, on_slope(-0.42, 0.5, 0.01), m["amber"], 28, rot=rot, radius2=0.021)
    btn_b.name = "btn_b"
    return [out, btn_fire, btn_b]


def build_lid(m):
    # Lid lies flat behind the hinge (Blender +Y), inner face at z = 0.
    lid = rounded_slab("lid", W, D, LID_H, (0, D / 2, -LID_H / 2), m["shell"], 0.03)
    well = C.box("cut", (WELL, WELL, WELL_DEPTH * 2), (0, WELL_C, 0), None)
    C.boolean(lid, well)
    floor = C.box("lid_floor", (WELL, WELL, 0.004), (0, WELL_C, -WELL_DEPTH + 0.001), m["shell_dark"])
    trim = []
    t = 0.012
    for (sx, sy, x, y) in [
        (WELL + 2 * t, t, 0, WELL_C + WELL / 2 + t / 2),
        (WELL + 2 * t, t, 0, WELL_C - WELL / 2 - t / 2),
        (t, WELL, WELL / 2 + t / 2, WELL_C),
        (t, WELL, -WELL / 2 - t / 2, WELL_C),
    ]:
        trim.append(C.box("trim", (sx, sy, 0.004), (x, y, 0.002), m["chrome"], bevel=0.0015))
    # Logo plate between hinge and well (inner face).
    plate = C.box("plate", (0.9, 0.14, 0.004), (0, 0.17, 0.002), m["shell_dark"], bevel=0.003)
    logo = text_mesh("WARSHIP BATTLE", 0.075, (0, 0.17, 0.004), m["gold"], depth=0.003)
    # Outer face emblem (visible when closed): text + chevrons.
    emb = text_mesh("WARSHIP BATTLE", 0.12, (0, D / 2, -LID_H - 0.001), m["gold"], depth=0.003, flip=True)
    stripe1 = C.box("stripe", (W * 0.82, 0.012, 0.003), (0, D / 2 - 0.12, -LID_H - 0.001), m["gold"])
    stripe2 = C.box("stripe", (W * 0.82, 0.012, 0.003), (0, D / 2 + 0.12, -LID_H - 0.001), m["gold"])
    sub = text_mesh("ELECTRONIC NAVAL COMMAND", 0.035, (0, D / 2 - 0.2, -LID_H - 0.001), m["chrome"], depth=0.002, flip=True)
    hinges = []
    for x in (-0.335, 0.0, 0.335):
        hinges.append(C.cylinder("hinge", 0.02, 0.16, (x, 0.0, -0.01), m["chrome"], 20, rot=(0, math.pi / 2, 0)))
    lid = C.join([lid, floor, plate, logo, emb, stripe1, stripe2, sub] + trim + hinges, "lid")
    C.apply_transform(lid)
    return lid


def text_mesh(text, size, loc, mat, depth=0.003, flip=False):
    curve = bpy.data.curves.new("txt", "FONT")
    curve.body = text
    curve.size = size
    curve.extrude = depth / 2
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    obj = bpy.data.objects.new("txt", curve)
    C.link(obj)
    obj.location = loc
    if flip:
        # On the underside: face -Z and read correctly from below.
        obj.rotation_euler = (math.pi, 0, 0)
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.view_layer.objects.active
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return obj


def build_peg():
    C.reset()
    m = C.material("PegPlastic", (0.9, 0.9, 0.9), 0.0, 0.3, clearcoat=0.5)
    shaft = C.cylinder("shaft", 0.006, 0.03, (0, 0, -0.015), m, 16)
    collar = C.cylinder("collar", 0.0115, 0.006, (0, 0, 0.003), m, 24, bevel=0.0015)
    stem = C.cylinder("stem", 0.0085, 0.016, (0, 0, 0.014), m, 20, radius2=0.0075)
    head = C.sphere("head", 0.0105, (0, 0, 0.024), m, scale=(1, 1, 0.8), segs=24, rings=12)
    peg = C.join([shaft, collar, stem, head], "peg")
    C.export("peg.glb", [peg])


def build_missile():
    C.reset()
    body_m = C.material("MissileBody", (0.82, 0.83, 0.8), 0.4, 0.35)
    dark = C.material("MissileDark", (0.08, 0.08, 0.09), 0.6, 0.4)
    band = C.material("MissileBand", (0.8, 0.55, 0.05), 0.2, 0.4)
    L, R = 7.0, 0.32
    body = C.cylinder("body", R, L * 0.72, (0, 0, 0), body_m, 24, rot=(0, math.pi / 2, 0))
    nose = C.cylinder("nose", R, L * 0.2, (L * 0.46, 0, 0), dark, 24, rot=(0, math.pi / 2, 0), radius2=0.02)
    tail = C.cylinder("nozzle", R * 0.8, L * 0.08, (-L * 0.4, 0, 0), dark, 20, rot=(0, math.pi / 2, 0), radius2=R * 0.6)
    b = C.cylinder("band", R * 1.02, 0.18, (L * 0.25, 0, 0), band, 24, rot=(0, math.pi / 2, 0))
    fins = []
    for k in range(4):
        a = k * math.pi / 2
        f = C.box("fin", (0.9, 0.04, 0.55), (-L * 0.3, 0, 0), dark, bevel=0.01)
        f.location = (-L * 0.3, math.sin(a) * (R + 0.25), math.cos(a) * (R + 0.25))
        f.rotation_euler = (a, 0, 0)
        fins.append(f)
        g = C.box("canard", (0.4, 0.03, 0.3), (0, 0, 0), dark, bevel=0.01)
        g.location = (L * 0.18, math.sin(a) * (R + 0.12), math.cos(a) * (R + 0.12))
        g.rotation_euler = (a, 0, 0)
        fins.append(g)
    missile = C.join([body, nose, tail, b] + fins, "missile")
    C.export("missile.glb", [missile])


if __name__ == "__main__":
    C.reset()
    m = mats()
    tray_parts = build_tray(m)
    lid = build_lid(m)
    C.export("game_case.glb", tray_parts + [lid])
    build_peg()
    build_missile()
