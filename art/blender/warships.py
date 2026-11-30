"""Procedural warships (ocean cut-away) and plastic board pieces.

Run: blender -b -P art/blender/warships.py
Outputs game/assets/models/warship_<id>.glb and piece_<id>.glb
Ships: bow toward +X, waterline at z=0, real-world metres.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import bpy
import bmesh
from mathutils import Vector
import common as C

GREY = (0.36, 0.39, 0.42)
DARK = (0.16, 0.17, 0.18)


def mats():
    return {
        "hull": C.material("HullGrey", GREY, 0.25, 0.55),
        "anti": C.material("AntiFoul", (0.35, 0.05, 0.04), 0.1, 0.6),
        "deck": C.material("Deck", (0.22, 0.21, 0.19), 0.0, 0.85),
        "super": C.material("Superstructure", (0.47, 0.5, 0.53), 0.25, 0.45),
        "dark": C.material("DarkMetal", DARK, 0.7, 0.35),
        "black": C.material("Boot", (0.03, 0.03, 0.03), 0.0, 0.6),
        "glass": C.material("Glass", (0.05, 0.1, 0.14), 0.9, 0.08),
        "white": C.material("Marking", (0.85, 0.85, 0.8), 0.0, 0.7),
        "lamp": C.material("NavLamp", (1.0, 0.85, 0.5), 0.0, 0.3, emission=(1.0, 0.8, 0.45), emission_strength=6.0),
    }


class Hull:
    def __init__(self, L, B, draft, freeboard, stern_w=0.78, sheer=0.35, rake=1.0, fine=0.55):
        self.L, self.B, self.draft, self.fb = L, B, draft, freeboard
        self.stern_w, self.sheer, self.rake, self.fine = stern_w, sheer, rake, fine

    def width(self, t):
        if t < 0.12:
            return self.stern_w + (1 - self.stern_w) * (t / 0.12) ** 0.5
        if t > self.fine:
            u = (t - self.fine) / (1 - self.fine)
            return max(0.015, math.cos(u * math.pi / 2) ** 0.9)
        return 1.0

    def top(self, t):
        return self.fb * (1 + self.sheer * max(0.0, (t - 0.6) / 0.4) ** 2)

    def bottom(self, t):
        b = -self.draft
        if t > 0.85:
            b *= 1 - 0.75 * (t - 0.85) / 0.15
        if t < 0.06:
            b *= 0.55 + 0.45 * t / 0.06
        return b

    def deck_z(self, x):
        t = min(1, max(0, (x + self.L / 2) / self.L))
        return self.top(t)

    def half_beam(self, x):
        t = min(1, max(0, (x + self.L / 2) / self.L))
        return self.B / 2 * self.width(t)

    def build(self, m, sections=48, pts=18):
        bm = bmesh.new()
        rows = []
        for i in range(sections + 1):
            t = i / sections
            x0 = -self.L / 2 + t * self.L
            w = self.width(t)
            top, bot = self.top(t), self.bottom(t)
            row = []
            for j in range(pts + 1):
                phi = math.pi * j / pts
                c = math.cos(phi)
                y = (self.B / 2) * w * math.copysign(abs(c) ** 0.3, c)
                s = math.sin(phi)
                z = top - (top - bot) * (s ** 2.2)
                zf = (z - bot) / max(0.001, top - bot)
                x = x0
                if t > 0.8:
                    x -= self.rake * self.L * 0.035 * (1 - zf) * ((t - 0.8) / 0.2)
                row.append(bm.verts.new((x, -y, z)))  # j=0 starboard (-Y)
            rows.append(row)
        faces = []
        for i in range(sections):
            for j in range(pts):
                a, b, c2, d = rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1]
                try:
                    faces.append(bm.faces.new((a, b, c2, d)))
                except ValueError:
                    pass
        stern = bm.faces.new(list(reversed(rows[0])))
        deck_loop = [r[0] for r in rows] + [r[pts] for r in reversed(rows)]
        deck = bm.faces.new(list(reversed(deck_loop)))
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        obj = C.mesh_obj("hull", bm)
        for key in ("hull", "anti", "deck", "black"):
            obj.data.materials.append(m[key])
        for p in obj.data.polygons:
            zc = p.center.z
            if p.normal.z > 0.95 and zc > self.fb * 0.9:
                p.material_index = 2
            elif zc < -0.15:
                p.material_index = 1
            elif zc < 0.35:
                p.material_index = 3
            else:
                p.material_index = 0
            p.use_smooth = True
        mod = obj.modifiers.new("EdgeSplit", "EDGE_SPLIT")
        mod.split_angle = math.radians(50)
        return obj


def turret(m, x, z, size, barrels=3, aft=False, y=0.0):
    objs = []
    objs.append(C.cylinder("barbette", size * 0.55, size * 0.35, (x, y, z + size * 0.17), m["super"], 28))
    house = C.box("turret", (size * 1.25, size, size * 0.42), (x, y, z + size * 0.5), m["super"], bevel=size * 0.08)
    objs.append(house)
    sgn = -1 if aft else 1
    house.location.x += -sgn * size * 0.15
    blen = size * 2.0
    spread = size * 0.26
    for b in range(barrels):
        by = y + (b - (barrels - 1) / 2) * spread
        bx = x + sgn * (size * 0.35 + blen / 2)
        objs.append(C.cylinder("barrel", size * 0.07, blen, (bx, by, z + size * 0.5), m["dark"], 12,
                               rot=(0, math.pi / 2, 0), radius2=size * 0.055))
    return objs


def funnel(m, x, z, r, h, y=0.0):
    f = C.cylinder("funnel", r, h, (x, y, z + h / 2), m["super"], 20)
    f.scale = (1.35, 1, 1)
    f.rotation_euler = (0, -0.12, 0)
    cap = C.cylinder("funnel_cap", r * 1.05, h * 0.1, (x - h * 0.06, y, z + h * 0.98), m["black"], 20)
    cap.scale = (1.35, 1, 1)
    return [f, cap]


def mast(m, x, z, h, y=0.0):
    objs = [C.cylinder("mast", h * 0.018, h, (x, y, z + h / 2), m["dark"], 8)]
    objs.append(C.box("yard", (h * 0.02, h * 0.45, h * 0.02), (x, y, z + h * 0.78), m["dark"]))
    objs.append(C.box("radar", (h * 0.05, h * 0.22, h * 0.09), (x + h * 0.03, y, z + h * 0.92), m["dark"]))
    objs.append(C.sphere("lamp", h * 0.02, (x, y, z + h * 1.0), m["lamp"]))
    return objs


def tower(m, x, z, w, d, tiers):
    objs = []
    zc = z
    for i, (tw, td, th) in enumerate(tiers):
        objs.append(C.box("tower%d" % i, (w * tw, d * td, th), (x, 0, zc + th / 2), m["super"], bevel=min(th, w * tw) * 0.08))
        # bridge windows
        objs.append(C.box("win%d" % i, (w * tw * 0.04, d * td * 0.85, th * 0.22), (x + w * tw / 2, 0, zc + th * 0.7), m["glass"]))
        zc += th
    return objs, zc


def battleship(m):
    h = Hull(220, 32, 10, 9, stern_w=0.7, rake=1.2)
    objs = [h.build(m)]
    dz = lambda x: h.deck_z(x)
    objs += turret(m, 62, dz(62), 13, 3)
    objs += turret(m, 44, dz(44) + 4.5, 13, 3)
    objs.append(C.cylinder("raise", 7.5, 4.5, (44, 0, dz(44) + 2.25), m["super"], 28))
    objs += turret(m, -66, dz(-66), 13, 3, aft=True)
    t, top = tower(m, 18, dz(18), 30, 22, [(1.0, 1.0, 6), (0.8, 0.8, 6), (0.55, 0.6, 7), (0.35, 0.4, 6), (0.2, 0.25, 5)])
    objs += t
    objs += mast(m, 14, top, 22)
    objs += funnel(m, -8, dz(-8) + 6, 5.5, 16)
    objs.append(C.box("aft_house", (40, 20, 6), (-14, 0, dz(-14) + 3), m["super"], bevel=0.6))
    objs += mast(m, -38, dz(-38) + 6, 18)
    for side in (-1, 1):
        for xx in (5, -22):
            objs += turret(m, xx, dz(xx) + 6, 5, 2, y=side * 11)
    return objs, h


def cruiser(m):
    h = Hull(170, 19, 7, 7, stern_w=0.72)
    objs = [h.build(m)]
    dz = h.deck_z
    objs += turret(m, 52, dz(52), 9, 3)
    objs += turret(m, 38, dz(38) + 3, 9, 3)
    objs.append(C.cylinder("raise", 5, 3, (38, 0, dz(38) + 1.5), m["super"], 24))
    objs += turret(m, -55, dz(-55), 9, 3, aft=True)
    t, top = tower(m, 16, dz(16), 22, 14, [(1.0, 1.0, 5), (0.75, 0.8, 5), (0.5, 0.6, 5), (0.3, 0.4, 4)])
    objs += t
    objs += mast(m, 12, top, 18)
    objs += funnel(m, -4, dz(-4) + 4, 3.6, 13)
    objs += funnel(m, -18, dz(-18) + 4, 3.6, 12)
    objs.append(C.box("aft_house", (36, 12, 4), (-12, 0, dz(-12) + 2), m["super"], bevel=0.4))
    objs += mast(m, -34, dz(-34) + 4, 14)
    return objs, h


def destroyer(m):
    h = Hull(130, 13, 4.5, 5.5, stern_w=0.75, rake=1.4, fine=0.5)
    objs = [h.build(m)]
    dz = h.deck_z
    objs += turret(m, 40, dz(40), 6, 1)
    objs += turret(m, 30, dz(30) + 2.2, 6, 1)
    objs.append(C.cylinder("raise", 3.2, 2.2, (30, 0, dz(30) + 1.1), m["super"], 20))
    objs += turret(m, -48, dz(-48), 6, 1, aft=True)
    t, top = tower(m, 16, dz(16), 16, 10, [(1.0, 1.0, 4), (0.7, 0.8, 4), (0.4, 0.5, 3)])
    objs += t
    objs += mast(m, 12, top, 14)
    objs += funnel(m, 0, dz(0) + 3, 2.6, 9)
    objs.append(C.box("house", (30, 9, 3), (-8, 0, dz(-8) + 1.5), m["super"], bevel=0.3))
    for xx in (-20, -30):
        objs.append(C.cylinder("tubes", 2.0, 1.2, (xx, 0, dz(xx) + 0.6), m["super"], 16))
        for k in range(3):
            objs.append(C.cylinder("tube", 0.35, 8, (xx, -1.0 + k, dz(xx) + 1.6), m["dark"], 10, rot=(0, math.pi / 2, 0.3)))
    return objs, h


def submarine(m):
    objs = []
    L, R = 105, 5.2
    body = C.sphere("sub_hull", 1.0, (0, 0, -1.2), m["black"], scale=(L / 2, R, R), segs=40, rings=20)
    objs.append(body)
    sail = C.box("sail", (14, 3.2, 9), (18, 0, 6.5), m["black"], bevel=1.2, segments=4)
    objs.append(sail)
    objs.append(C.box("planes", (3.5, 13, 0.5), (19, 0, 7.5), m["black"], bevel=0.2))
    objs.append(C.box("rudder", (5, 0.6, 9), (-L / 2 + 3, 0, -1), m["black"], bevel=0.25))
    objs.append(C.box("stern_planes", (5, 14, 0.6), (-L / 2 + 4, 0, -1.2), m["black"], bevel=0.25))
    objs.append(C.cylinder("periscope", 0.3, 5, (20, 0, 13), m["dark"], 8))
    objs.append(C.cylinder("mast2", 0.4, 4, (16, 0, 12.5), m["dark"], 8))
    objs.append(C.sphere("lamp", 0.4, (18, 0, 11.3), m["lamp"]))
    objs.append(C.box("deckstrip", (60, 3.5, 0.3), (0, 0, 3.95), m["deck"], bevel=0.1))
    h = Hull(L, R * 2, R, R)
    return objs, h


def carrier(m):
    h = Hull(255, 34, 11, 14, stern_w=0.8, sheer=0.1, rake=0.8, fine=0.62)
    objs = [h.build(m)]
    fd_z = h.deck_z(0) + 6
    # flight deck: overhang slab with angled port extension
    deck = C.box("flight_deck", (270, 46, 1.6), (6, 2, fd_z), m["deck"], bevel=0.3)
    objs.append(deck)
    angled = C.box("angled_deck", (120, 22, 1.6), (-20, 26, fd_z), m["deck"], rot=(0, 0, math.radians(9)), bevel=0.3)
    objs.append(angled)
    objs.append(C.box("hangar", (200, 30, 6), (0, 0, h.deck_z(0) + 2.6), m["hull"], bevel=0.4))
    for i in range(13):
        objs.append(C.box("cl", (6, 0.6, 0.1), (-110 + i * 18, 2, fd_z + 0.85), m["white"]))
    objs.append(C.box("edge_l", (260, 0.5, 0.1), (6, -19, fd_z + 0.85), m["white"]))
    objs.append(C.box("edge_r", (110, 0.5, 0.1), (-20, 36, fd_z + 0.85), m["white"], rot=(0, 0, math.radians(9))))
    t, top = tower(m, 25, fd_z + 0.8, 26, 9, [(1.0, 1.0, 7), (0.85, 1.0, 6), (0.6, 0.9, 6), (0.4, 0.7, 5)])
    for o in t:
        o.location.y -= 20
    objs += t
    objs += mast(m, 22, top, 20, y=-20)
    # parked aircraft silhouettes
    for i in range(7):
        x = 90 - i * 14
        objs.append(C.box("plane_body", (12, 1.6, 1.4), (x, -12, fd_z + 1.5), m["super"], bevel=0.4))
        objs.append(C.box("plane_wing", (3.5, 11, 0.3), (x + 1, -12, fd_z + 1.6), m["super"], bevel=0.1))
        objs.append(C.box("plane_tail", (2, 4, 0.3), (x - 5.5, -12, fd_z + 1.7), m["super"], bevel=0.1))
    return objs, h


BUILDERS = {
    "carrier": (carrier, 5),
    "battleship": (battleship, 4),
    "cruiser": (cruiser, 3),
    "submarine": (submarine, 3),
    "destroyer": (destroyer, 2),
}


def build_warship(ship_id):
    C.reset()
    m = mats()
    fn, _cells = BUILDERS[ship_id]
    objs, hull = fn(m)
    ship = C.join(objs, ship_id)
    C.export("warship_%s.glb" % ship_id, [ship])
    return ship


def build_piece(ship_id):
    """Chunky plastic toy version: fits n cells of 0.1 m, beam ~0.075 m."""
    C.reset()
    m = mats()
    fn, cells = BUILDERS[ship_id]
    objs, hull = fn(m)
    ship = C.join(objs, ship_id)
    # The joined object inherits the first part's origin (the submarine's hull sits
    # 1.2 m below the waterline). Bake it so vertex edits below are in waterline space.
    C.apply_transform(ship)
    # Cut below a shallow waterline so it sits flat on the board.
    me = ship.data
    bm = bmesh.new()
    bm.from_mesh(me)
    cut_z = -hull.draft * 0.25
    res = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                                 plane_co=(0, 0, cut_z), plane_no=(0, 0, 1), clear_inner=True)
    edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    if edges:
        bmesh.ops.holes_fill(bm, edges=edges, sides=0)
    bm.to_mesh(me)
    bm.free()
    # Plastic material: whole piece one colour (Godot can tint it).
    me.materials.clear()
    me.materials.append(C.material("Plastic", (0.42, 0.45, 0.48), 0.0, 0.35, clearcoat=0.6))
    for p in me.polygons:
        p.material_index = 0
    length = cells * 0.1 - 0.018
    dims = ship.dimensions
    sx = length / dims.x
    sy = 0.072 / max(dims.y, 0.001)
    sz = sx * 1.9
    for v in me.vertices:
        v.co.z -= cut_z
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    # center on x
    xs = [v.co.x for v in me.vertices]
    cx = (max(xs) + min(xs)) / 2
    for v in me.vertices:
        v.co.x -= cx
    me.update()
    ship.name = "piece_" + ship_id
    C.export("piece_%s.glb" % ship_id, [ship])


if __name__ == "__main__":
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS)
    for sid in only:
        build_warship(sid)
        build_piece(sid)
