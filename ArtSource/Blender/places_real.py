# Realistic icon set for the Places honeycomb: real metals, wood, leather and stone, lit by a
# studio environment. blender --background --factory-startup --python places_real.py -- <out> <res> <samples> <names>
import bpy, bmesh, math, random, sys, os
from mathutils import Vector, Matrix, Euler, noise
from contextlib import contextmanager

args = sys.argv[sys.argv.index("--") + 1:]
OUT, RES, SAMPLES, WHICH = args[0], int(args[1]), int(args[2]), args[3].split(",")
TAU, PI = math.tau, math.pi
HDRI = os.path.join(os.path.dirname(bpy.app.binary_path), "%d.%d" % bpy.app.version[:2], "datafiles", "studiolights", "world", "interior.exr")
CACHE = {}


def V(*a):
    return Vector(a)


# ======================================================================== materials
def new_mat(name="m"):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    return m, nt.nodes, nt.links, nt.nodes["Principled BSDF"]


def coords(N, L, scale, kind="Object"):
    tc = N.new("ShaderNodeTexCoord")
    mp = N.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = scale
    L.new(tc.outputs[kind], mp.inputs["Vector"])
    return mp.outputs["Vector"]


def noisy(N, L, vec, scale, detail=6.0, rough=0.62):
    n = N.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = rough
    L.new(vec, n.inputs["Vector"])
    return n.outputs[0]


def ramp(N, L, fac, stops):
    r = N.new("ShaderNodeValToRGB")
    els = r.color_ramp.elements
    while len(els) < len(stops):
        els.new(0.5)
    for e, (p, c) in zip(els, stops):
        e.position, e.color = p, (*c, 1)
    L.new(fac, r.inputs["Fac"] if "Fac" in r.inputs else r.inputs[0])
    return r.outputs["Color"]


def remap(N, L, val, a, b, c, d):
    r = N.new("ShaderNodeMapRange")
    L.new(val, r.inputs[0])
    for i, v in enumerate((a, b, c, d)):
        r.inputs[i + 1].default_value = v
    return r.outputs[0]


def bump(N, L, bsdf, height, strength, dist=0.05):
    b = N.new("ShaderNodeBump")
    b.inputs["Strength"].default_value = strength
    b.inputs["Distance"].default_value = dist
    L.new(height, b.inputs["Height"])
    L.new(b.outputs["Normal"], bsdf.inputs["Normal"])


def scaled(c, k):
    return tuple(min(1.0, v * k) for v in c)


def cached(fn):
    def wrap(*a, **k):
        key = (fn.__name__, a, tuple(sorted(k.items())))
        if key not in CACHE:
            CACHE[key] = fn(*a, **k)
        return CACHE[key]
    return wrap


@cached
def metal(color, rough=0.28, grime=0.55, scale=3.0, dent=0.08):
    m, N, L, b = new_mat()
    v = coords(N, L, (1, 1, 1))
    big = noisy(N, L, v, scale)
    L.new(ramp(N, L, big, [(0.32, scaled(color, grime)), (0.62, color)]), b.inputs["Base Color"])
    fine = noisy(N, L, v, scale * 5)
    L.new(remap(N, L, fine, 0.3, 0.75, rough * 0.7, rough * 1.5), b.inputs["Roughness"])
    b.inputs["Metallic"].default_value = 1.0
    bump(N, L, b, noisy(N, L, v, scale * 9, 3), dent, 0.03)
    return m


def STEEL():
    return metal((0.56, 0.60, 0.66), 0.24)


def BRIGHT():
    return metal((0.78, 0.82, 0.88), 0.16, 0.75)


def IRON():
    return metal((0.115, 0.12, 0.135), 0.42, 0.5, 4.0, 0.25)


def GOLD():
    return metal((0.95, 0.62, 0.2), 0.24, 0.55)


def BRASS():
    return metal((0.78, 0.5, 0.2), 0.3, 0.45)


def COPPER():
    return metal((0.82, 0.36, 0.2), 0.3, 0.5)


@cached
def wood(dark, light, scale=1.0, rough=0.42, along="Z"):
    m, N, L, b = new_mat()
    st = {"Z": (16, 16, 1.3), "X": (1.3, 16, 16)}[along]
    v = coords(N, L, tuple(s * scale for s in st))
    g = noisy(N, L, v, 1.0, 8, 0.65)
    L.new(ramp(N, L, g, [(0.34, dark), (0.5, light), (0.58, scaled(dark, 1.5)), (0.7, light)]), b.inputs["Base Color"])
    L.new(remap(N, L, g, 0.3, 0.7, rough * 1.4, rough * 0.8), b.inputs["Roughness"])
    bump(N, L, b, g, 0.25, 0.03)
    return m


def OAK():
    return wood((0.07, 0.025, 0.008), (0.27, 0.12, 0.035))


def ASH():
    return wood((0.19, 0.085, 0.025), (0.5, 0.27, 0.09))


def DARKWOOD():
    return wood((0.025, 0.01, 0.005), (0.11, 0.042, 0.015))


@cached
def leather(color, rough=0.48, grain=22.0):
    m, N, L, b = new_mat()
    v = coords(N, L, (1, 1, 1))
    L.new(ramp(N, L, noisy(N, L, v, 4.5), [(0.3, scaled(color, 0.55)), (0.7, color)]), b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    vo = N.new("ShaderNodeTexVoronoi")
    vo.inputs["Scale"].default_value = grain
    L.new(v, vo.inputs["Vector"])
    bump(N, L, b, vo.outputs[0], 0.35, 0.03)
    return m


@cached
def stone(color, scale=3.0, strength=0.7):
    m, N, L, b = new_mat()
    v = coords(N, L, (1, 1, 1))
    n = noisy(N, L, v, scale, 10, 0.7)
    L.new(ramp(N, L, n, [(0.32, scaled(color, 0.45)), (0.5, color), (0.7, scaled(color, 1.45))]), b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.78
    bump(N, L, b, noisy(N, L, v, scale * 3.5, 8, 0.75), strength, 0.08)
    return m


@cached
def surface(color, rough=0.5, metalness=0.0, coat=0.0, mottling=0.72, scale=5.0, rise=0.1):
    m, N, L, b = new_mat()
    v = coords(N, L, (1, 1, 1))
    L.new(ramp(N, L, noisy(N, L, v, scale), [(0.3, scaled(color, mottling)), (0.7, color)]), b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metalness
    b.inputs["Coat Weight"].default_value = coat
    bump(N, L, b, noisy(N, L, v, scale * 7, 4), rise, 0.02)
    return m


@cached
def cloth(color, thread=34.0):
    m, N, L, b = new_mat()
    v = coords(N, L, (1, 1, 1))
    L.new(ramp(N, L, noisy(N, L, v, 5), [(0.3, scaled(color, 0.75)), (0.7, color)]), b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.85
    w = N.new("ShaderNodeTexWave")
    w.inputs["Scale"].default_value = thread / 6
    w.inputs["Distortion"].default_value = 1.5
    L.new(v, w.inputs["Vector"])
    bump(N, L, b, w.outputs[0], 0.35, 0.025)
    return m


@cached
def crystal(color, glow=0.35, rough=0.07, metalness=0.6, through=0.12):
    m, N, L, b = new_mat()
    if metalness:
        glow *= 0.22
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metalness
    b.inputs["Transmission Weight"].default_value = through
    b.inputs["IOR"].default_value = 1.55
    b.inputs["Coat Weight"].default_value = 0.5
    b.inputs["Emission Color"].default_value = (*color, 1)
    b.inputs["Emission Strength"].default_value = glow
    return m


@cached
def glass(tint=(0.75, 0.9, 1.0), alpha=0.22):
    """Thin glass: mostly see-through, with bright reflections."""
    m, N, L, b = new_mat()
    b.inputs["Base Color"].default_value = (*tint, 1)
    b.inputs["Roughness"].default_value = 0.03
    b.inputs["Metallic"].default_value = 0.0
    b.inputs["IOR"].default_value = 1.5
    lw = N.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.35
    L.new(remap(N, L, lw.outputs["Facing"], 0.0, 1.0, alpha * 0.5, 0.9), b.inputs["Alpha"])
    return m


@cached
def glow(color, strength=2.0):
    m, N, L, b = new_mat()
    b.inputs["Base Color"].default_value = (*scaled(color, 0.35), 1)
    b.inputs["Emission Color"].default_value = (*color, 1)
    b.inputs["Emission Strength"].default_value = strength
    return m


@cached
def flame_mat(strength=2.2, kind="fire"):
    m = bpy.data.materials.new("flame")
    m.use_nodes = True
    N, L = m.node_tree.nodes, m.node_tree.links
    N.remove(N["Principled BSDF"])
    out = N["Material Output"]
    tc = N.new("ShaderNodeTexCoord")
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Generated"], sep.inputs[0])
    wob = noisy(N, L, coords(N, L, (3, 3, 1.6)), 1.4, 3)
    add = N.new("ShaderNodeMath")
    add.operation = "ADD"
    L.new(sep.outputs["Z"], add.inputs[0])
    L.new(remap(N, L, wob, 0.25, 0.75, -0.28, 0.28), add.inputs[1])
    col = ramp(N, L, add.outputs[0], [(0.02, (1.0, 0.82, 0.35)), (0.3, (1.0, 0.45, 0.02)), (0.62, (0.9, 0.12, 0.0)), (0.95, (0.35, 0.01, 0.0))])
    em = N.new("ShaderNodeEmission")
    L.new(col, em.inputs["Color"])
    em.inputs["Strength"].default_value = strength
    tr = N.new("ShaderNodeBsdfTransparent")
    mix = N.new("ShaderNodeMixShader")
    L.new(remap(N, L, add.outputs[0], 0.45, 1.02, 0.96, 0.05), mix.inputs[0])
    L.new(tr.outputs[0], mix.inputs[1])
    L.new(em.outputs[0], mix.inputs[2])
    L.new(mix.outputs[0], out.inputs["Surface"])
    return m


# ======================================================================== geometry
def link(verts, faces, material, smooth=38, bevel=0.0, segs=2):
    me = bpy.data.meshes.new("m")
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("o", me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(material)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(smooth))
    if bevel:
        mod = ob.modifiers.new("b", "BEVEL")
        mod.width, mod.segments, mod.limit_method = bevel, segs, "ANGLE"
        mod.harden_normals = False
    return ob


@contextmanager
def group(loc=(0, 0, 0), ry=0.0, rx=0.0, rz=0.0, s=1.0):
    """Everything built inside is tilted, moved and sized together (angles in degrees)."""
    col = bpy.context.scene.collection
    before = {o.name for o in col.objects}
    yield
    bpy.context.view_layer.update()
    scale = Matrix.Diagonal((*((s, s, s) if isinstance(s, (int, float)) else s), 1))
    M = Matrix.Translation(loc) @ Euler((math.radians(rx), math.radians(ry), math.radians(rz))).to_matrix().to_4x4() @ scale
    for o in [o for o in col.objects if o.name not in before]:
        o.matrix_world = M @ o.matrix_world


def prism(pts, depth, material, y=0.0, bevel=0.025, smooth=38):
    n = len(pts)
    verts = [(x, y - depth / 2, z) for x, z in pts] + [(x, y + depth / 2, z) for x, z in pts]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    faces += [((i + 1) % n, i, i + n, (i + 1) % n + n) for i in range(n)]
    return link(verts, faces, material, smooth, bevel)


def box(c, size, material, bevel=0.035, ry=0.0, rx=0.0, rz=0.0):
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    R = Euler((math.radians(rx), math.radians(ry), math.radians(rz))).to_matrix()
    verts = [Vector(c) + R @ V(sx * hx, sy * hy, sz * hz) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return link(verts, faces, material, 38, bevel, 3)


def lathe(profile, material, at=(0, 0, 0), axis=(0, 0, 1), seg=64, smooth=38, flute=0, flute_depth=0.0, bevel=0.0):
    """Turns a [(radius, height)] outline round an axis."""
    a = Vector(axis).normalized()
    q = a.to_track_quat("Z", "Y")
    o = Vector(at)
    verts, faces = [], []
    for r, h in profile:
        for i in range(seg):
            t = i / seg * TAU
            rr = r
            if flute:
                rr = r * (1 - flute_depth * max(0.0, math.cos(t * flute)) ** 24)
            verts.append(o + q @ V(math.cos(t) * rr, math.sin(t) * rr, h))
    for j in range(len(profile) - 1):
        for i in range(seg):
            k = (i + 1) % seg
            faces.append((j * seg + i, j * seg + k, (j + 1) * seg + k, (j + 1) * seg + i))
    if profile[0][0] > 1e-4:
        faces.append(tuple(range(seg - 1, -1, -1)))
    if profile[-1][0] > 1e-4:
        faces.append(tuple((len(profile) - 1) * seg + i for i in range(seg)))
    return link(verts, faces, material, smooth, bevel)


def ball(c, r, material, s=(1, 1, 1), ry=0.0, seg=48):
    R = Euler((0, math.radians(ry), 0)).to_matrix()
    rings = seg // 2
    verts, faces = [], []
    for j in range(rings + 1):
        ph = -PI / 2 + PI * j / rings
        for i in range(seg):
            th = i / seg * TAU
            p = V(math.cos(ph) * math.cos(th) * r * s[0], math.cos(ph) * math.sin(th) * r * s[1], math.sin(ph) * r * s[2])
            verts.append(Vector(c) + R @ p)
    for j in range(rings):
        for i in range(seg):
            k = (i + 1) % seg
            faces.append((j * seg + i, j * seg + k, (j + 1) * seg + k, (j + 1) * seg + i))
    return link(verts, faces, material, 80)


def spline(pts, steps=14):
    pts = [Vector(p) for p in pts]
    if len(pts) < 3:
        return [pts[0].lerp(pts[-1], i / steps) for i in range(steps + 1)]
    out = []
    for i in range(len(pts) - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for k in range(steps):
            t = k / steps
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out.append(pts[-1])
    return out


def tube(points, radii, material, seg=20, steps=14, flat=1.0, smooth=60):
    """A round (or flattened) sweep along a smooth path; radii is one number or one per point."""
    path = spline(points, steps)
    if isinstance(radii, (int, float)):
        radii = [radii] * len(points)
    n = len(path)
    verts, faces = [], []
    side = None
    for i, p in enumerate(path):
        t = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
        if side is None:
            side = t.orthogonal().normalized() if abs(t.y) > 0.9 else t.cross(V(0, 1, 0)).normalized()
        side = (side - t * side.dot(t)).normalized()
        up = t.cross(side).normalized()
        f = i / (n - 1) * (len(radii) - 1)
        k = min(int(f), len(radii) - 2)
        r = radii[k] + (radii[k + 1] - radii[k]) * (f - k)
        for s in range(seg):
            a = s / seg * TAU
            d = side * math.cos(a) * r + up * math.sin(a) * r
            d.y *= flat
            verts.append(p + d)
    for i in range(n - 1):
        for s in range(seg):
            u = (s + 1) % seg
            faces.append((i * seg + s, i * seg + u, (i + 1) * seg + u, (i + 1) * seg + s))
    faces.append(tuple(range(seg - 1, -1, -1)))
    faces.append(tuple((n - 1) * seg + s for s in range(seg)))
    return link(verts, faces, material, smooth)


def torus(c, R, r, material, axis=(0, 1, 0), seg=72, sq=(1, 1)):
    q = Vector(axis).normalized().to_track_quat("Z", "Y")
    m = 16
    verts, faces = [], []
    for i in range(seg):
        a = i / seg * TAU
        for k in range(m):
            b = k / m * TAU
            p = V((R + r * math.cos(b)) * math.cos(a) * sq[0], (R + r * math.cos(b)) * math.sin(a) * sq[1], r * math.sin(b))
            verts.append(Vector(c) + q @ p)
    for i in range(seg):
        j = (i + 1) % seg
        for k in range(m):
            l = (k + 1) % m
            faces.append((i * m + k, j * m + k, j * m + l, i * m + l))
    return link(verts, faces, material, 70)


def edged(outer, inner, thick, material, y=0.0, edge=0.006):
    """A forged blade: thin at the 'outer' outline, rising to flat faces inside 'inner' (same point count)."""
    n = len(outer)
    verts = [(x, y - edge, z) for x, z in outer] + [(x, y - thick, z) for x, z in inner]
    verts += [(x, y + edge, z) for x, z in outer] + [(x, y + thick, z) for x, z in inner]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
        faces.append((2 * n + j, 2 * n + i, 3 * n + i, 3 * n + j))
        faces.append((j, i, 2 * n + i, 2 * n + j))
    faces.append(tuple(range(n, 2 * n)))
    faces.append(tuple(range(4 * n - 1, 3 * n - 1, -1)))
    return link(verts, faces, material, 22)


def sword_blade(z0, length, half, thick, material, tip=0.28, taper=0.72, y=0.0, fuller=True):
    """An upright double-edged blade with a centre ridge."""
    stations = [(0.0, 1.0), (0.12, 0.96), (0.55, (1 + taper) / 2), (1 - tip, taper), (1 - tip * 0.5, taper * 0.68), (1 - tip * 0.18, taper * 0.3), (1.0, 0.0)]
    verts, faces = [], []
    for f, w in stations:
        z = z0 + f * length
        hw, t = max(half * w, 0.001), thick * (0.35 + 0.65 * w)
        verts += [(-hw, y, z), (-hw * 0.28, y - t, z), (0, y - t * (0.55 if fuller and f < 1 - tip else 1.0), z),
                  (hw * 0.28, y - t, z), (hw, y, z), (hw * 0.28, y + t, z), (0, y + t * 0.6, z), (-hw * 0.28, y + t, z)]
    for j in range(len(stations) - 1):
        for i in range(8):
            k = (i + 1) % 8
            faces.append((j * 8 + i, j * 8 + k, (j + 1) * 8 + k, (j + 1) * 8 + i))
    faces.append(tuple(range(7, -1, -1)))
    return link(verts, faces, material, 14)


def wrap(z0, z1, radius, material, turns=9, thick=0.034, core=None):
    """A leather-bound grip along Z."""
    lathe([(radius * 0.9, z0), (radius * 0.9, z1)], core or material, seg=32)
    pts = []
    n = int(turns * 12)
    for i in range(n + 1):
        t = i / n
        a = t * turns * TAU
        pts.append((math.cos(a) * radius, math.sin(a) * radius, z0 + (z1 - z0) * t))
    tube(pts, thick, material, 10, 2)


def rivet(p, r, material):
    ball(p, r, material, (1, 0.7, 1), 0, 20)


def rock(c, r, material, seed=1, s=(1, 1, 1), rough=0.28, sub=4, sharp=True):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    off = V(seed * 3.17, seed * 1.31, seed * 2.23)
    for v in bm.verts:
        d = noise.noise(v.co * 1.5 + off) * rough * 1.6 + noise.noise(v.co * 3.6 + off) * rough * 0.5
        p = v.co * (1 + d) * r
        v.co = Vector(c) + V(p.x * s[0], p.y * s[1], p.z * s[2])
    verts = [v.co.copy() for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return link(verts, faces, material, 24 if sharp else 70)


def gemstone(c, r, material, h=1.5, sides=6, axis=(0, 0, 1)):
    q = Vector(axis).normalized().to_track_quat("Z", "Y")
    verts = []
    for hz, rr in ((-h * 0.5, 0.55), (h * 0.22, 1.0)):
        for i in range(sides):
            a = i / sides * TAU + 0.3
            verts.append(Vector(c) + q @ V(math.cos(a) * r * rr, math.sin(a) * r * rr, hz * r))
    verts.append(Vector(c) + q @ V(0, 0, (h * 0.22 + 0.85) * r))
    faces = [tuple(range(sides - 1, -1, -1))]
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((i, j, sides + j, sides + i))
        faces.append((sides + i, sides + j, 2 * sides))
    return link(verts, faces, material, 0)


def leaf(base, tip, half, material, lift=0.08, curl=0.12, serr=0.0, n=14):
    """A leaf or feather: a pointed blade with a raised midrib."""
    a, b = Vector(base), Vector(tip)
    d = b - a
    side = d.cross(V(0, 1, 0))
    if side.length < 1e-4:
        side = V(1, 0, 0)
    side.normalize()
    verts, faces = [], []
    for i in range(n + 1):
        t = i / n
        w = half * math.sin(PI * min(1.0, t * 0.92 + 0.03) ** 0.75) * (1 - serr * (i % 2))
        if i == n:
            w = 0.001
        p = a + d * t + V(0, -curl * math.sin(PI * t), 0)
        verts += [p - side * w, p + V(0, -lift * (1 - t * 0.7), 0), p + side * w]
    for i in range(n):
        k = i * 3
        faces += [(k, k + 1, k + 4, k + 3), (k + 1, k + 2, k + 5, k + 4)]
    return link(verts, faces, material, 50)


def flame(base, height, width, seed=1, strength=2.2, lean=0.0):
    strength *= 0.62
    rng = random.Random(seed)
    ph = rng.random() * 6
    prof = []
    seg, rings = 28, 26
    verts, faces = [], []
    for j in range(rings + 1):
        t = j / rings
        r = width * (math.sin(PI * (0.16 + 0.84 * t)) ** 1.25) * (1 - t * 0.35) + 0.002
        cx = math.sin(t * 5 + ph) * width * 0.45 * t + lean * t * t
        for i in range(seg):
            a = i / seg * TAU
            k = 1 + 0.28 * math.sin(a * 3 + t * 9 + ph) * t
            verts.append(V(base[0] + cx + math.cos(a) * r * k, base[1] + math.sin(a) * r * k * 0.55, base[2] + t * height))
    for j in range(rings):
        for i in range(seg):
            m = (i + 1) % seg
            faces.append((j * seg + i, j * seg + m, (j + 1) * seg + m, (j + 1) * seg + i))
    return link(verts, faces, flame_mat(strength), 70)


def spark(c, r, color=(1.0, 0.75, 0.3), strength=5.0):
    c = Vector(c)
    for ax, ln in ((V(1, 0, 0), r), (V(0, 0, 1), r * 1.5)):
        tube([c - ax * ln, c, c + ax * ln], [0.001, r * 0.13, 0.001], glow(color, strength), 8, 8)


# ======================================================================== shared pieces
def haft(z0, z1, r, material=None, butt=True, band=True):
    material = material or OAK()
    lathe([(r * 0.9, z0), (r, z0 + 0.1), (r * 0.86, (z0 + z1) / 2), (r * 0.95, z1)], material)
    if butt:
        lathe([(0, z0 - 0.09), (r * 1.1, z0 - 0.04), (r * 1.25, z0 + 0.04), (r * 0.98, z0 + 0.12)], BRASS())
    if band:
        torus((0, 0, z0 + 0.62), r * 0.98, 0.022, BRASS(), (0, 0, 1))


def coin(c, r, axis=(0.1, -0.5, 1)):
    lathe([(0, -0.022), (r * 0.92, -0.022), (r, -0.012), (r, 0.012), (r * 0.92, 0.022), (r * 0.78, 0.012), (0, 0.012)], GOLD(), c, axis, 40)


def arming_sword(blade=1.75, half=0.14, grip=0.5, guard=0.46, gem=(0.55, 0.01, 0.02), grip_color=(0.16, 0.025, 0.012)):
    sword_blade(0.0, blade, half, 0.045, BRIGHT())
    for s in (-1, 1):
        tube([(0, 0, -0.07), (s * guard * 0.55, 0, -0.08), (s * guard, 0, 0.04)], [0.095, 0.058, 0.034], GOLD())
        ball((s * guard, 0, 0.045), 0.058, GOLD())
    box((0, 0, -0.06), (0.22, 0.17, 0.17), GOLD(), 0.05)
    gemstone((0, -0.105, -0.06), 0.055, crystal(gem, 0.5), 0.6, 8, (0, -1, 0))
    wrap(-0.16 - grip, -0.15, 0.062, leather(grip_color), int(grip * 15), 0.024)
    z = -0.16 - grip
    torus((0, 0, z), 0.068, 0.024, GOLD(), (0, 0, 1))
    lathe([(0, z - 0.25), (0.07, z - 0.22), (0.12, z - 0.13), (0.105, z - 0.055), (0.055, z - 0.01), (0.05, z)], GOLD(), seg=8, smooth=20)


def pickaxe_head(z):
    pts = [(-0.98, 0, z - 0.3), (-0.62, 0, z - 0.02), (-0.2, 0, z + 0.1), (0.2, 0, z + 0.1), (0.62, 0, z - 0.02), (0.98, 0, z - 0.3)]
    tube(pts, [0.004, 0.05, 0.095, 0.095, 0.05, 0.004], STEEL(), 6, 12, 0.85, 20)
    box((0, 0, z + 0.08), (0.28, 0.24, 0.3), IRON(), 0.05)
    for dz in (-0.06, 0.06):
        rivet((0, -0.125, z + 0.08 + dz), 0.032, BRASS())


def hammer_head(z, w=0.8, h=0.34):
    box((0, 0, z), (w * 0.46, h * 0.95, h), STEEL(), 0.045)
    for s in (-1, 1):
        box((s * w * 0.31, 0, z), (w * 0.17, h * 0.8, h * 0.84), IRON(), 0.03)
        box((s * w * 0.45, 0, z), (w * 0.12, h * 0.9, h * 0.94), STEEL(), 0.06)
    box((0, -h * 0.49, z), (w * 0.2, 0.025, h * 0.55), BRASS(), 0.012)


def anvil_body():
    steel = metal((0.17, 0.19, 0.23), 0.3, 0.5, 4.0, 0.2)
    prism([(-0.5, 0.42), (0.86, 0.42), (0.86, 0.2), (0.42, 0.12), (0.25, -0.06), (0.27, -0.24), (0.62, -0.4), (0.66, -0.58),
           (0.34, -0.58), (0.2, -0.47), (-0.2, -0.47), (-0.34, -0.58), (-0.66, -0.58), (-0.62, -0.4), (-0.27, -0.24), (-0.22, -0.04), (-0.5, 0.14)], 0.46, steel, 0, 0.04)
    tube([(-0.48, 0, 0.3), (-0.8, 0, 0.31), (-1.08, 0, 0.36), (-1.3, 0, 0.43)], [0.17, 0.125, 0.065, 0.006], steel)
    box((0.17, 0, 0.455), (1.36, 0.5, 0.085), metal((0.5, 0.55, 0.62), 0.17, 0.6), 0.02)
    box((0.66, -0.08, 0.5), (0.13, 0.13, 0.012), surface((0.01, 0.01, 0.012), 0.9), 0.003)


# ======================================================================== places
def forge():
    rng = random.Random(3)
    st = lambda i: stone(((0.17, 0.15, 0.14), (0.22, 0.19, 0.17), (0.13, 0.12, 0.125))[i % 3], 3.0, 0.9)
    for i in range(9):
        a = math.radians(-2 + i * 23)
        box((math.cos(a) * 0.76, rng.uniform(-0.03, 0.03), -0.02 + math.sin(a) * 0.76), (0.4, 0.66, 0.285), st(i), 0.05, -(math.degrees(a)) + rng.uniform(-3, 3))
    for s in (-1, 1):
        for k in range(3):
            box((s * 0.76 + rng.uniform(-0.02, 0.02), 0, -0.24 - k * 0.265), (0.42, 0.68, 0.25), st(k + s + 1), 0.05, rng.uniform(-2, 2))
    for k, (x, w) in enumerate(((-0.74, 0.62), (-0.08, 0.66), (0.6, 0.66))):
        box((x, -0.02, -1.05), (w, 0.82, 0.24), st(k + 1), 0.045)
    for k in range(2):
        box((0.28, 0.05, 0.95 + k * 0.22), (0.42 - k * 0.04, 0.46, 0.2), st(k), 0.045, rng.uniform(-3, 3))
    box((0.28, 0.05, 1.35), (0.5, 0.54, 0.08), IRON(), 0.02)
    box((0, 0.3, -0.35), (1.3, 0.1, 1.3), surface((0.012, 0.006, 0.004), 0.95), 0.0)
    for i in range(26):
        rock((rng.uniform(-0.45, 0.45), rng.uniform(-0.2, 0.15), -0.86 + rng.uniform(-0.03, 0.12)), rng.uniform(0.06, 0.13),
             glow((1.0, 0.18, 0.0), rng.uniform(1.0, 4.0)) if i % 3 else surface((0.02, 0.012, 0.01), 0.8), i, sub=2)
    for x, h, w, s in ((-0.2, 0.9, 0.2, 2), (0.18, 0.72, 0.17, 5), (0.0, 1.08, 0.23, 8), (-0.36, 0.48, 0.12, 4), (0.37, 0.45, 0.11, 7)):
        flame((x, -0.08 - h * 0.08, -0.86), h, w, s, 2.4)
    box((0, -0.38, -0.9), (1.14, 0.08, 0.09), IRON(), 0.02)
    for x in (-0.5, 0, 0.5):
        rivet((x, -0.43, -0.9), 0.028, STEEL())


def anvil():
    anvil_body()
    lathe([(0.66, -1.34), (0.62, -1.22), (0.58, -0.6), (0.56, -0.58)], wood((0.04, 0.016, 0.006), (0.2, 0.085, 0.025)), flute=14, flute_depth=0.09)
    lathe([(0.555, -0.585), (0, -0.578)], ASH())
    torus((0, 0, -0.78), 0.598, 0.04, IRON(), (0, 0, 1))
    torus((0, 0, -1.14), 0.622, 0.04, IRON(), (0, 0, 1))
    for x, z, r in ((0.3, 0.8, 0.11), (0.62, 1.0, 0.07), (-0.02, 0.98, 0.055), (0.74, 0.68, 0.05)):
        spark((x, -0.3, z), r)


def fire():
    rng = random.Random(11)
    bark = wood((0.015, 0.007, 0.004), (0.11, 0.045, 0.015), 1.2, 0.75)
    for ang, tilt, y in ((0, 68, -0.1), (60, 70, 0.12), (118, 66, 0.0), (178, 72, 0.14), (238, 68, -0.16), (302, 70, 0.02)):
        a = math.radians(ang)
        foot = V(math.cos(a) * 0.82, math.sin(a) * 0.62, -0.76)
        head = V(-math.cos(a) * 0.1, -math.sin(a) * 0.08, -0.2)
        d = (head - foot)
        lathe([(0.12, 0), (0.132, 0.1), (0.105, d.length)], bark, foot, d, 36, flute=9, flute_depth=0.12)
        lathe([(0.108, -0.006), (0, -0.012)], ASH(), foot, d, 36)
    for i in range(10):
        a = i / 10 * TAU + 0.2
        rock((math.cos(a) * 0.96, math.sin(a) * 0.66, -0.82), 0.2 + rng.random() * 0.05, stone((0.2, 0.19, 0.19), 4.0), i, (1.05, 0.9, 0.72))
    for i in range(22):
        rock((rng.uniform(-0.5, 0.5), rng.uniform(-0.35, 0.25), -0.78), rng.uniform(0.05, 0.1), glow((1.0, 0.22, 0.0), rng.uniform(1.2, 4.0)), i + 20, sub=2)
    for x, y, h, w, s in ((0.0, -0.1, 1.75, 0.34, 2), (-0.28, -0.22, 1.05, 0.22, 6), (0.28, -0.2, 1.2, 0.22, 9), (0.05, -0.4, 0.75, 0.2, 12)):
        flame((x, y, -0.72), h, w, s, 2.0)
    for x, z in ((-0.42, 0.8), (0.36, 0.96), (0.5, 0.44), (-0.16, 1.14), (-0.56, 0.28)):
        ball((x, -0.3, z), 0.024, glow((1.0, 0.5, 0.05), 6))


def mailbox():
    paint = surface((0.015, 0.075, 0.26), 0.34, 0.55, 0.4, 0.6, 3.5, 0.18)
    arch = [(-0.66, -0.38), (0.66, -0.38), (0.66, 0.24)] + [(0.66 * math.cos(a), 0.24 + 0.5 * math.sin(a)) for a in (PI * i / 24 for i in range(1, 24))] + [(-0.66, 0.24)]
    prism(arch, 0.8, paint, 0, 0.03)
    ring = [(x, z) for x, z in arch]
    for y in (-0.4, 0.4):
        tube([(x, y, z) for x, z in ring + [ring[0]]], 0.038, BRASS(), 12, 3)
    prism([(x * 0.76, 0.02 + (z - 0.02) * 0.76) for x, z in arch], 0.07, paint, -0.43, 0.02)
    box((0, -0.475, 0.04), (0.62, 0.04, 0.075), surface((0.004, 0.004, 0.006), 0.9), 0.012)
    box((0, -0.47, 0.04), (0.74, 0.03, 0.16), BRASS(), 0.02)
    box((0, -0.488, 0.04), (0.6, 0.025, 0.06), surface((0.004, 0.004, 0.006), 0.9), 0.006)
    with group((0.07, -0.55, 0.2), 12):
        box((0, 0, 0), (0.5, 0.025, 0.32), surface((0.82, 0.7, 0.46), 0.8, 0, 0, 0.8, 7), 0.006)
        for s in (-1, 1):
            tube([(s * 0.245, -0.018, 0.155), (0, -0.018, -0.02)], 0.006, surface((0.35, 0.26, 0.15), 0.8), 8)
        lathe([(0.075, 0), (0.07, 0.025), (0.045, 0.035), (0, 0.03)], surface((0.4, 0.006, 0.006), 0.3, 0, 0.4), (0, -0.015, -0.02), (0, -1, 0), 24, flute=7, flute_depth=0.07)
    for x in (-0.55, 0.55):
        for z in (-0.26, 0.2):
            rivet((x, -0.41, z), 0.035, GOLD())
    box((0, 0.02, -0.82), (0.2, 0.22, 0.86), OAK(), 0.025)
    for s in (-1, 1):
        tube([(s * 0.09, 0.0, -0.86), (s * 0.34, 0.0, -0.62), (s * 0.4, 0.0, -0.42)], [0.05, 0.045, 0.035], IRON())
    box((0, 0, -0.42), (1.1, 0.66, 0.07), OAK(), 0.02)
    tube([(0.7, -0.2, -0.02), (0.7, -0.2, 0.86)], 0.032, IRON())
    prism([(0.72, 0.84), (1.12, 0.82), (1.02, 0.7), (1.12, 0.58), (0.72, 0.56)], 0.05, surface((0.5, 0.012, 0.01), 0.35, 0.4, 0.3), -0.2, 0.012)
    ball((0.7, -0.2, 0.9), 0.055, GOLD())
    ball((0.7, -0.235, -0.02), 0.07, BRASS())


def inn():
    staves = wood((0.09, 0.03, 0.008), (0.36, 0.16, 0.04))
    lathe([(0.6, -0.92), (0.63, -0.6), (0.61, -0.2), (0.55, 0.3), (0.54, 0.46), (0.48, 0.46), (0.47, 0.3)], staves, flute=11, flute_depth=0.055, seg=132)
    for z, r in ((-0.86, 0.62), (-0.66, 0.634), (0.16, 0.575), (0.38, 0.557)):
        lathe([(r - 0.01, z - 0.055), (r + 0.02, z - 0.045), (r + 0.022, z + 0.045), (r - 0.012, z + 0.055)], metal((0.42, 0.43, 0.46), 0.3, 0.45), seg=96)
        for a in (-100, -62):
            t = math.radians(a)
            rivet((math.cos(t) * (r + 0.025), math.sin(t) * (r + 0.025), z), 0.024, BRASS())
    tube([(0.56, 0, 0.22), (0.92, 0, 0.18), (1.04, 0, -0.18), (0.92, 0, -0.55), (0.58, 0, -0.66)], [0.09, 0.105, 0.11, 0.1, 0.085], staves, 20, 14, 0.8)
    for p in ((0.62, 0, 0.215), (0.64, 0, -0.65)):
        torus(p, 0.092, 0.022, BRASS(), (1, 0, 0))
    foam = surface((0.93, 0.86, 0.7), 0.62, 0, 0.1, 0.86, 9, 0.25)
    rng = random.Random(7)
    rock((0, 0, 0.5), 0.5, foam, 4, (1.05, 1.05, 0.46), 0.16, 5, False)
    for i in range(150):
        a, rr = rng.random() * TAU, math.sqrt(rng.random()) * 0.52
        ball((math.cos(a) * rr, math.sin(a) * rr, 0.52 + (0.55 - rr) * rng.uniform(0.25, 0.65)), rng.uniform(0.035, 0.1), foam, (1, 1, 1), 0, 20)
    for i, p in enumerate(spline([(-0.3, -0.47, 0.5), (-0.34, -0.57, 0.3), (-0.36, -0.6, 0.02)], 7)):
        ball(p + V(rng.uniform(-0.03, 0.03), 0, 0), max(0.035, 0.12 - i * 0.008) * rng.uniform(0.8, 1.15), foam, (1, 0.7, 1), 0, 20)


def gryphon_feather(base, direction, length, width, color):
    a = Vector(base)
    leaf(a, a + Vector(direction).normalized() * length, width, surface(color, 0.72, 0, 0.0, 0.62, 11, 0.25), 0.035, 0.03, 0.09, 14)


def flight():
    """A gryphon's head in profile: the flight master's mount."""
    path = [(0.48, 0.05, -0.72), (0.36, 0.03, -0.4), (0.22, 0, -0.04), (0.06, 0, 0.34), (-0.2, 0, 0.5), (-0.42, 0, 0.48)]
    radii = [0.62, 0.52, 0.45, 0.43, 0.34, 0.24]
    tube(path, radii, surface((0.4, 0.28, 0.14), 0.75, 0, 0.0, 0.7, 8, 0.2), 48, 16, 0.82, 80)
    rng = random.Random(5)
    pts = spline(path, 16)
    n = len(pts)
    # overlapping rows of feathers, tawny low on the neck and white on the head
    for row in range(14):
        f = row / 14 * 0.9
        i = int(f * (n - 1))
        p, t = pts[i], (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        k = min(int(f * 5), 4)
        r = radii[k] + (radii[k + 1] - radii[k]) * (f * 5 - k)
        side = t.cross(V(0, 1, 0)).normalized()
        count = 15
        for c in range(count):
            ang = -2.5 + 5.0 * (c + (row % 2) * 0.5) / count
            front = V(0, -1, 0)
            d = side * math.sin(ang) * r + front * math.cos(ang) * r * 0.84
            base = p + d * 1.015
            if (V(base.x, 0, base.z) - V(-0.17, 0, 0.55)).length < 0.2 and base.y < 0:
                continue
            u = min(1.0, max(0.0, f * 2.1 - 0.5))
            col = tuple(a + (b - a) * u for a, b in zip((0.2, 0.065, 0.012), (0.82, 0.8, 0.74)))
            col = tuple(round(v * rng.choice((0.85, 0.93, 1.0)), 2) for v in col)
            gryphon_feather(base, -t + V(0.12, -0.04, 0), 0.34 - f * 0.18, 0.07 - f * 0.025, col)
    for k, (z, ln, dx) in enumerate(((0.76, 0.85, 1.0), (0.63, 0.78, 1.0), (0.48, 0.66, 1.0), (0.84, 0.62, 0.7))):
        gryphon_feather((0.05 - k * 0.02, -0.28 + k * 0.03, z), (dx, 0.02, 0.62 - k * 0.2), ln, 0.1, ((0.42, 0.2, 0.06), (0.55, 0.3, 0.1), (0.7, 0.48, 0.2), (0.3, 0.13, 0.04))[k])
    horn = metal((0.93, 0.55, 0.09), 0.34, 0.6, 3.0, 0.1)
    tube([(-0.34, 0, 0.5), (-0.62, 0, 0.55), (-0.92, 0, 0.45), (-1.08, 0, 0.22), (-1.04, 0, -0.04)], [0.25, 0.22, 0.16, 0.08, 0.003], horn, 32, 16, 0.72, 70)
    tube([(-0.32, 0, 0.24), (-0.55, 0, 0.19), (-0.76, 0, 0.14), (-0.87, 0, 0.06)], [0.14, 0.1, 0.055, 0.004], metal((0.7, 0.34, 0.05), 0.4, 0.55), 28, 14, 0.7, 70)
    tube([(-0.33, -0.172, 0.36), (-0.55, -0.155, 0.31), (-0.8, -0.11, 0.24), (-0.96, -0.04, 0.12)], [0.012, 0.014, 0.012, 0.004], surface((0.05, 0.018, 0.004), 0.6), 8)
    ball((-0.52, -0.15, 0.56), 0.032, surface((0.07, 0.03, 0.008), 0.5), (1.9, 0.6, 0.7), -12)
    eye = V(-0.17, -0.37, 0.55)
    ball(eye + V(0, 0.015, 0), 0.115, surface((0.025, 0.012, 0.005), 0.5), (1.15, 0.5, 0.9))
    ball(eye + V(0, -0.025, 0), 0.083, crystal((1.0, 0.5, 0.0), 0.9, 0.05, 0.0, 0.5), (1, 0.6, 1))
    ball(eye + V(-0.012, -0.075, 0), 0.036, surface((0.002, 0.001, 0.001), 0.15, 0, 0.8), (1, 0.45, 1.25))
    ball(eye + V(-0.042, -0.092, 0.03), 0.012, glow((1, 1, 1), 3))
    tube([(-0.42, -0.31, 0.63), (-0.2, -0.43, 0.7), (0.02, -0.41, 0.65), (0.2, -0.33, 0.57)], [0.035, 0.065, 0.038, 0.004], surface((0.5, 0.3, 0.12), 0.6, 0, 0, 0.7, 12, 0.3), 16, 14, 0.75)


def bank():
    planks = wood((0.045, 0.016, 0.006), (0.2, 0.075, 0.02), 1.0, 0.45, "X")
    for k in range(3):
        box((0, 0, -0.66 + k * 0.265), (1.8, 0.96, 0.25), planks, 0.025)
    for k in range(7):
        a0 = PI * k / 7
        am = a0 + PI / 14
        box((0, -math.cos(am) * 0.47, 0.05 + math.sin(am) * 0.47), (1.8, 0.235, 0.11), planks, 0.022, 0, -(90 - math.degrees(am)))
    for x in (-0.91, 0.91):
        prism([(0, 0), (0, 0)] if False else [(x - 0.03, 0.03), (x + 0.03, 0.03), (x + 0.03, 0.42), (x - 0.03, 0.42)], 0.7, planks, 0, 0.02)
    trim = metal((0.8, 0.52, 0.17), 0.3, 0.4)
    for x in (-0.68, 0.68, -0.91, 0.91):
        w = 0.15 if abs(x) < 0.8 else 0.07
        box((x, -0.495, -0.4), (w, 0.05, 0.82), trim, 0.014)
        tube([(x, -math.cos(PI * i / 12) * 0.545, 0.05 + math.sin(PI * i / 12) * 0.545) for i in range(13)], w * 0.46, trim, 8, 4, 1.0, 40)
        for z in (-0.72, -0.4, -0.08):
            if abs(x) < 0.8:
                rivet((x, -0.53, z), 0.036, BRIGHT())
    box((0, -0.5, 0.03), (1.9, 0.06, 0.11), trim, 0.018)
    box((0, -0.5, -0.79), (1.9, 0.06, 0.09), trim, 0.018)
    prism([(-0.2, 0.14), (0.2, 0.14), (0.2, -0.22), (0, -0.36), (-0.2, -0.22)], 0.07, IRON(), -0.545, 0.02)
    torus((0, -0.59, -0.06), 0.11, 0.022, GOLD())
    ball((0, -0.59, -0.03), 0.04, surface((0.003, 0.002, 0.001), 0.9))
    box((0, -0.59, -0.095), (0.034, 0.02, 0.09), surface((0.003, 0.002, 0.001), 0.9), 0.006)
    rng = random.Random(2)
    for i in range(16):
        x = rng.uniform(0.28, 1.08) if i % 3 else rng.uniform(-1.05, -0.62)
        coin((x, -0.66 - rng.random() * 0.2, -0.82 + rng.random() * 0.09), rng.uniform(0.1, 0.13), (rng.uniform(-0.35, 0.35), rng.uniform(-0.75, -0.1), 1))


def auction():
    head = wood((0.05, 0.015, 0.006), (0.24, 0.085, 0.022), 1.0, 0.25)
    with group((-0.02, 0, 0.18), 45):
        lathe([(0.055, -1.45), (0.12, -1.4), (0.125, -1.3), (0.065, -1.2), (0.085, -0.95), (0.06, -0.45), (0.072, -0.12), (0.1, -0.02)], head)
        torus((0, 0, -1.2), 0.074, 0.025, GOLD(), (0, 0, 1))
        torus((0, 0, -0.12), 0.08, 0.025, GOLD(), (0, 0, 1))
        prof = [(0, -0.62), (0.24, -0.62), (0.28, -0.58), (0.28, -0.5), (0.22, -0.46), (0.25, -0.38), (0.31, -0.24), (0.325, 0), (0.31, 0.24), (0.25, 0.38), (0.22, 0.46), (0.28, 0.5), (0.28, 0.58), (0.24, 0.62), (0, 0.62)]
        lathe(prof, head, (0, 0, 0.26), (1, 0, 0), 72)
        for x in (-0.4, 0.4, 0):
            torus((x, 0, 0.26), 0.245 if x else 0.325, 0.032, GOLD(), (1, 0, 0))
    lathe([(0.6, -1.12), (0.63, -1.06), (0.63, -0.98), (0.55, -0.95), (0.5, -0.9), (0.5, -0.84), (0.44, -0.8), (0, -0.8)], head, (0.44, -0.1, 0), (0, 0, 1))
    torus((0.44, -0.1, -0.96), 0.57, 0.022, GOLD(), (0, 0, 1))


def repair():
    with group((0, -0.1, 0), 43):
        haft(-1.25, 0.72, 0.085, ASH(), True, False)
        wrap(-1.12, -0.6, 0.097, leather((0.2, 0.05, 0.015)), 8, 0.032)
        hammer_head(0.8, 0.98, 0.4)
    with group((0, 0.16, 0), -43):
        iron = metal((0.2, 0.21, 0.24), 0.35, 0.5)
        for s in (-1, 1):
            tube([(s * 0.24, s * 0.02, -1.3), (s * 0.17, s * 0.03, -0.55), (-s * 0.01, s * 0.04, 0.3), (-s * 0.19, s * 0.03, 0.62), (-s * 0.2, 0, 0.92), (-s * 0.05, 0, 1.12)],
                 [0.055, 0.058, 0.082, 0.068, 0.06, 0.035], iron, 12, 14, 1.0, 35)
        lathe([(0.095, -0.1), (0.11, -0.075), (0.11, 0.075), (0.095, 0.1)], BRASS(), (0, 0, 0.3), (0, 1, 0), 32)
        rivet((0, -0.12, 0.3), 0.05, BRIGHT())


def weapon():
    with group((0.34, 0.18, -0.28), -42):
        haft(-0.95, 1.18, 0.072, DARKWOOD(), True, False)
        wrap(-0.85, -0.42, 0.082, leather((0.03, 0.05, 0.18)), 7, 0.028)
        outer = [(-0.07, 1.14), (-0.42, 1.3), (-0.66, 1.22), (-0.76, 0.96), (-0.7, 0.66), (-0.5, 0.46), (-0.34, 0.74), (-0.07, 0.82)]
        inner = [(-0.08, 1.09), (-0.37, 1.2), (-0.54, 1.13), (-0.61, 0.95), (-0.57, 0.76), (-0.49, 0.64), (-0.34, 0.82), (-0.08, 0.87)]
        edged(outer, inner, 0.05, STEEL())
        box((0, 0, 0.98), (0.2, 0.2, 0.42), IRON(), 0.04)
        prism([(0.08, 1.08), (0.4, 0.98), (0.08, 0.88)], 0.07, STEEL(), 0, 0.02)
        lathe([(0.08, 1.18), (0.1, 1.24), (0, 1.44)], BRASS(), seg=8, smooth=20)
    with group((-0.24, -0.16, -0.32), 42):
        arming_sword(1.62, 0.15, 0.46, 0.44)


def klass():
    cover = leather((0.15, 0.02, 0.24), 0.36, 26)
    with group((0, 0, 0), 9, 0, -12):
        box((0.0, 0.2, 0), (1.5, 0.1, 1.94), cover, 0.035)
        box((0.0, -0.2, 0), (1.5, 0.1, 1.94), cover, 0.035)
        lathe([(0.25, -0.97), (0.25, 0.97)], cover, (-0.7, 0, 0), (0, 0, 1), 48, bevel=0.02)
        page = surface((0.85, 0.72, 0.46), 0.75, 0, 0, 0.82, 4)
        box((0.02, 0, 0), (1.36, 0.3, 1.82), page, 0.015)
        for k in range(9):
            y = -0.13 + k * 0.032
            tube([(0.702, y, -0.9), (0.702, y, 0.9)], 0.006, surface((0.4, 0.28, 0.12), 0.8), 6)
        for z in (-0.62, 0.62):
            torus((-0.7, 0, z), 0.262, 0.028, GOLD(), (0, 0, 1))
        for sx, sz in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
            cx, cz = sx * 0.73 if sx > 0 else -0.46, sz * 0.95
            d = -sx
            prism([(cx, cz), (cx + d * 0.36, cz), (cx + d * 0.27, cz - sz * 0.09), (cx + d * 0.09, cz - sz * 0.27), (cx, cz - sz * 0.36)], 0.05, GOLD(), -0.262, 0.014)
            rivet((cx + d * 0.09, -0.29, cz - sz * 0.09), 0.032, BRIGHT())
        c = V(0.11, -0.27, 0.02)
        torus(c, 0.39, 0.032, GOLD())
        torus(c, 0.29, 0.015, GOLD())
        for i in range(8):
            a = i / 8 * TAU
            ln = 0.52 if i % 2 == 0 else 0.4
            tube([c + V(math.cos(a) * 0.2, -0.008, math.sin(a) * 0.2), c + V(math.cos(a) * ln, -0.008, math.sin(a) * ln)], [0.045, 0.002], GOLD(), 4, 6, 0.6, 20)
        lathe([(0.2, 0), (0.18, 0.035), (0.15, 0.04)], GOLD(), c, (0, -1, 0), 40)
        gemstone(c + V(0, -0.075, 0), 0.14, crystal((0.05, 0.4, 1.0), 0.7), 0.55, 8, (0, -1, 0))
        box((0.68, -0.275, 0.02), (0.3, 0.05, 0.19), leather((0.2, 0.09, 0.02)), 0.02)
        box((0.57, -0.31, 0.02), (0.12, 0.04, 0.23), GOLD(), 0.02)


def prof():
    with group((0.12, 0.14, 0), 43):
        haft(-1.2, 0.82, 0.08, ASH())
        pickaxe_head(0.78)
    with group((-0.12, -0.16, 0), -43):
        haft(-1.2, 0.2, 0.08, DARKWOOD())
        wrap(-1.05, -0.62, 0.092, leather((0.22, 0.06, 0.015)), 7, 0.03)
        lathe([(0.1, 0.16), (0.12, 0.26), (0.085, 0.34)], BRASS())
        outer = [(-0.05, 0.32), (0.16, 0.5), (0.24, 0.78), (0.12, 1.04), (-0.16, 1.2), (-0.52, 1.18), (-0.82, 0.98), (-0.5, 1.04), (-0.24, 0.98), (-0.1, 0.8), (-0.1, 0.55), (-0.14, 0.38)]
        inner = [(-0.05, 0.37), (0.1, 0.53), (0.15, 0.77), (0.06, 0.98), (-0.18, 1.12), (-0.5, 1.12), (-0.68, 1.04), (-0.5, 1.09), (-0.2, 1.04), (-0.04, 0.82), (-0.06, 0.55), (-0.1, 0.42)]
        edged(outer, inner, 0.035, BRIGHT())


def innsign():
    iron = metal((0.075, 0.075, 0.085), 0.4, 0.55, 4.0, 0.25)
    tube([(-1.12, 0, 1.06), (1.0, 0, 1.06)], 0.05, iron)
    tube([(1.0, 0, 1.06), (1.18, 0, 1.12), (1.2, 0, 1.28), (1.06, 0, 1.33), (0.97, 0, 1.24), (1.04, 0, 1.18)], [0.048, 0.04, 0.032, 0.026, 0.02, 0.012], iron)
    tube([(-1.12, 0, 1.06), (-0.7, 0, 1.16), (-0.3, 0, 1.32), (-0.12, 0, 1.23), (-0.2, 0, 1.15)], [0.028, 0.03, 0.026, 0.02, 0.01], iron)
    ball((-1.17, 0, 1.06), 0.085, GOLD())
    for x in (-0.64, 0.64):
        for k, z in enumerate((0.95, 0.83, 0.71)):
            torus((x, 0, z), 0.062, 0.018, iron, (0, 1, 0) if k % 2 == 0 else (1, 0, 0), 32, (0.75, 1.2) if k % 2 == 0 else (1.2, 0.75))
    shield = [(-0.94, 0.62), (0.94, 0.62), (0.97, -0.16), (0.78, -0.55), (0.42, -0.86), (0, -1.08), (-0.42, -0.86), (-0.78, -0.55), (-0.97, -0.16)]
    prism(shield, 0.18, wood((0.06, 0.022, 0.007), (0.25, 0.105, 0.028)), 0.02, 0.03)
    field = [(x * 0.84, -0.14 + (z + 0.14) * 0.84) for x, z in shield]
    prism(field, 0.06, wood((0.006, 0.022, 0.075), (0.02, 0.085, 0.25)), -0.09, 0.012)
    tube([(x, -0.13, z) for x, z in field + [field[0]]], 0.032, GOLD(), 12, 1)
    tube([(x * 0.97, -0.09, -0.14 + (z + 0.14) * 0.97) for x, z in shield + [shield[0]]], 0.045, iron, 8, 1, 1.0, 40)
    for x, z in ((-0.84, 0.52), (0.84, 0.52), (-0.84, -0.18), (0.84, -0.18), (-0.5, -0.68), (0.5, -0.68), (0, -0.93), (0, 0.55)):
        rivet((x, -0.14, z), 0.042, BRASS())
    with group((-0.07, -0.25, -0.2), 0, 0, 0, 0.7):
        lathe([(0.35, -0.5), (0.4, -0.43), (0.37, -0.3), (0.34, 0.34), (0.36, 0.42), (0.3, 0.42)], GOLD(), flute=9, flute_depth=0.07, seg=108)
        for z in (-0.38, 0.28):
            torus((0, 0, z), 0.37, 0.036, GOLD(), (0, 0, 1))
        tube([(0.33, 0, 0.24), (0.62, 0, 0.18), (0.68, 0, -0.1), (0.56, 0, -0.3), (0.34, 0, -0.36)], 0.072, GOLD())
        rng = random.Random(9)
        foam = surface((0.95, 0.9, 0.76), 0.55, 0, 0.1, 0.9, 9, 0.2)
        for i in range(60):
            x = rng.uniform(-0.34, 0.34)
            ball((x, rng.uniform(-0.22, 0.15), 0.46 + rng.uniform(0, 0.24) * (1 - abs(x) * 1.6)), rng.uniform(0.07, 0.15), foam, (1, 1, 1), 0, 20)
        ball((-0.34, -0.2, 0.28), 0.085, foam, (0.9, 0.8, 1.5))


def stable():
    """A forged horseshoe round a brass paw: where hunters keep their pets."""
    iron = metal((0.42, 0.45, 0.52), 0.28, 0.5, 4.0, 0.22)
    outer, inner, mid = [], [], []
    for i in range(41):
        a = math.radians(-58 + i * 296 / 40)
        t = i / 40
        w = 0.34 - 0.07 * abs(t - 0.5) * 2
        outer.append((math.cos(a) * 1.08, 0.02 + math.sin(a) * 1.1))
        inner.append((math.cos(a) * (1.08 - w), 0.02 + math.sin(a) * (1.1 - w)))
        mid.append((math.cos(a) * (1.08 - w / 2), 0.02 + math.sin(a) * (1.1 - w / 2)))
    n = len(outer)
    verts = [(x, -0.14, z) for x, z in outer] + [(x, -0.14, z) for x, z in inner] + [(x, 0.14, z) for x, z in outer] + [(x, 0.14, z) for x, z in inner]
    faces = []
    for i in range(n - 1):
        j = i + 1
        faces += [(i, j, n + j, n + i), (2 * n + j, 2 * n + i, 3 * n + i, 3 * n + j),
                  (j, i, 2 * n + i, 2 * n + j), (n + i, n + j, 3 * n + j, 3 * n + i)]
    faces += [(0, n, 3 * n, 2 * n), (2 * n - 1, n - 1, 3 * n - 1, 4 * n - 1)]
    link(verts, faces, iron, 32, 0.04)
    tube([(x, -0.15, z) for x, z in mid[3:-3]], 0.022, IRON(), 8, 2)
    for i in (5, 10, 15, 25, 30, 35):
        x, z = mid[i]
        lathe([(0.075, 0), (0.06, 0.045), (0, 0.062)], BRIGHT(), (x, -0.15, z), (0, -1, 0), 4, 20)
    for i in (0, n - 1):
        x, z = mid[i]
        box((x, 0, z), (0.34, 0.34, 0.17), iron, 0.05, 32 if i == 0 else -32)
    gold = GOLD()
    ball((0.0, -0.05, -0.2), 0.34, gold, (1.12, 0.55, 0.9))
    ball((-0.2, -0.05, -0.36), 0.17, gold, (1.0, 0.7, 1.0))
    ball((0.2, -0.05, -0.36), 0.17, gold, (1.0, 0.7, 1.0))
    for x, z, a in ((-0.44, 0.12, -28), (-0.17, 0.38, -9), (0.17, 0.38, 9), (0.44, 0.12, 28)):
        ball((x, -0.05, z), 0.15, gold, (0.86, 0.65, 1.2), a)

# ======================================================================== weapons
def w_sword1():
    with group((-0.22, 0, -0.22), 45):
        arming_sword(1.7, 0.145, 0.46, 0.46)


def w_sword2():
    with group((-0.1, 0, -0.1), 45):
        sword_blade(0.3, 1.85, 0.215, 0.055, BRIGHT(), 0.22, 0.8)
        sword_blade(0.0, 0.42, 0.12, 0.06, IRON(), 0.02, 1.0, 0, False)
        for s in (-1, 1):
            tube([(s * 0.06, 0, 0.32), (s * 0.3, 0, 0.3), (s * 0.4, 0, 0.44)], [0.045, 0.03, 0.006], STEEL())
            tube([(0, 0, -0.08), (s * 0.4, 0, -0.1), (s * 0.66, 0, 0.0), (s * 0.78, 0, 0.17)], [0.11, 0.062, 0.05, 0.02], GOLD())
            ball((s * 0.79, 0, 0.19), 0.055, GOLD())
        box((0, 0, -0.07), (0.28, 0.2, 0.22), GOLD(), 0.06)
        gemstone((0, -0.13, -0.07), 0.085, crystal((0.0, 0.55, 1.0), 0.9), 0.6, 8, (0, -1, 0))
        wrap(-0.98, -0.18, 0.074, leather((0.015, 0.045, 0.2)), 12, 0.027)
        torus((0, 0, -0.58), 0.088, 0.022, GOLD(), (0, 0, 1))
        torus((0, 0, -0.98), 0.082, 0.028, GOLD(), (0, 0, 1))
        lathe([(0, -1.36), (0.08, -1.3), (0.16, -1.17), (0.13, -1.07), (0.065, -1.0)], GOLD(), seg=8, smooth=20)


def dagger(grip_color, gem):
    sword_blade(0.0, 1.12, 0.15, 0.045, BRIGHT(), 0.4, 0.9)
    for s in (-1, 1):
        tube([(0, 0, -0.06), (s * 0.2, 0, -0.07), (s * 0.34, 0, 0.1)], [0.085, 0.05, 0.012], GOLD())
    gemstone((0, -0.1, -0.06), 0.052, crystal(gem, 0.7), 0.6, 8, (0, -1, 0))
    wrap(-0.55, -0.14, 0.06, leather(grip_color), 7, 0.023)
    lathe([(0, -0.76), (0.06, -0.72), (0.105, -0.64), (0.065, -0.56)], GOLD(), seg=8, smooth=20)


def w_daggers():
    with group((0.26, 0.12, -0.16), -40):
        dagger((0.02, 0.14, 0.04), (0.05, 0.8, 0.15))
    with group((-0.26, -0.12, -0.16), 40):
        dagger((0.18, 0.02, 0.2), (0.75, 0.05, 0.9))


def axe_blade(side, k, z, material):
    outer = [(0.07, 0.17), (0.34, 0.34), (0.58, 0.54), (0.74, 0.34), (0.82, 0.0), (0.74, -0.34), (0.58, -0.54), (0.36, -0.32), (0.07, -0.15)]
    inner = [(0.08, 0.12), (0.32, 0.26), (0.52, 0.4), (0.62, 0.26), (0.67, 0.0), (0.62, -0.26), (0.52, -0.4), (0.34, -0.24), (0.08, -0.1)]
    f = lambda pts: [(side * x * k, z + zz * k) for x, zz in (pts if side > 0 else pts[::-1])]
    edged(f(outer), f(inner), 0.055, material)
    line = f([(0.2, 0.1), (0.42, 0.2), (0.5, 0.0), (0.42, -0.2), (0.2, -0.08)])
    tube([(x, -0.06, zz) for x, zz in line], 0.012, BRASS(), 8)


def w_axe1():
    with group((-0.12, 0, -0.1), 40):
        haft(-1.2, 1.12, 0.082, ASH())
        wrap(-1.08, -0.52, 0.094, leather((0.2, 0.035, 0.012)), 9, 0.031)
        axe_blade(-1, 1.02, 0.72, STEEL())
        box((0, 0, 0.72), (0.24, 0.23, 0.5), IRON(), 0.05)
        prism([(0.1, 0.86), (0.4, 0.72), (0.1, 0.58)], 0.09, IRON(), 0, 0.025)
        for z in (0.6, 0.84):
            rivet((0, -0.12, z), 0.038, BRASS())


def w_axe2():
    with group((-0.08, 0, -0.08), 40):
        haft(-1.45, 1.2, 0.085, DARKWOOD())
        wrap(-1.3, -0.62, 0.097, leather((0.05, 0.035, 0.025)), 11, 0.031)
        for s in (-1, 1):
            axe_blade(s, 1.16, 0.74, metal((0.4, 0.48, 0.62), 0.2, 0.55))
        box((0, 0, 0.74), (0.26, 0.25, 0.52), GOLD(), 0.06)
        gemstone((0, -0.15, 0.74), 0.095, crystal((0.7, 0.0, 0.02), 0.8), 0.6, 8, (0, -1, 0))
        lathe([(0.08, 1.2), (0.11, 1.27), (0, 1.62)], STEEL(), seg=8, smooth=20)
        for z in (0.1, 0.38):
            torus((0, 0, z), 0.095, 0.025, BRASS(), (0, 0, 1))


def w_mace1():
    with group((-0.1, 0, -0.1), 40):
        haft(-1.25, 0.7, 0.07, DARKWOOD())
        wrap(-1.12, -0.58, 0.082, leather((0.02, 0.07, 0.22)), 9, 0.029)
        steel = STEEL()
        for i in range(7):
            with group((0, 0, 0), 0, 0, i * 360 / 7 + 12):
                edged([(0.1, 0.48), (0.28, 0.62), (0.52, 0.9), (0.34, 1.06), (0.1, 1.16)], [(0.1, 0.55), (0.26, 0.66), (0.42, 0.9), (0.3, 1.0), (0.1, 1.08)], 0.035, steel)
        lathe([(0.09, 0.44), (0.16, 0.52), (0.14, 0.84), (0.17, 1.1), (0.09, 1.2), (0.06, 1.24), (0.1, 1.3), (0, 1.46)], IRON())
        for z in (0.5, 1.13):
            torus((0, 0, z), 0.158, 0.028, GOLD(), (0, 0, 1))


def w_mace2():
    with group((-0.05, 0, -0.05), 42):
        haft(-1.45, 0.6, 0.095, OAK())
        wrap(-1.3, -0.6, 0.108, leather((0.16, 0.05, 0.015)), 11, 0.034)
        box((0, 0, 0.92), (1.16, 0.62, 0.66), metal((0.19, 0.2, 0.24), 0.38, 0.45, 3.0, 0.35), 0.1)
        for x in (-0.42, 0.42):
            box((x, 0, 0.92), (0.16, 0.7, 0.74), GOLD(), 0.04)
            for z in (0.72, 1.12):
                rivet((x, -0.36, z), 0.04, BRIGHT())
        for s in (-1, 1):
            for z in (0.75, 1.09):
                for y in (-0.16, 0.16):
                    lathe([(0.105, 0), (0.07, 0.07), (0, 0.27)], STEEL(), (s * 0.57, y, z), (s, 0, 0), 4, 20)
        torus((0, -0.32, 0.92), 0.17, 0.035, GOLD())
        gemstone((0, -0.36, 0.92), 0.12, crystal((0.0, 0.65, 0.9), 1.0), 0.55, 8, (0, -1, 0))
        lathe([(0.13, 1.22), (0.16, 1.3), (0, 1.5)], GOLD(), seg=8, smooth=20)


def arrow(z0, z1, feather=(0.55, 0.015, 0.012), y=0.0):
    tube([(0, y, z0), (0, y, z1)], 0.032, ASH(), 12)
    edged([(-0.15, z1 - 0.04), (0, z1 + 0.34), (0.15, z1 - 0.04), (0, z1 + 0.05)], [(-0.07, z1 + 0.01), (0, z1 + 0.2), (0.07, z1 + 0.01), (0, z1 + 0.07)], 0.032, BRIGHT(), y)
    for s in (-1, 1):
        pts = [(s * 0.03, z0 + 0.04), (s * 0.18, z0 - 0.09), (s * 0.19, z0 + 0.24), (s * 0.03, z0 + 0.46)]
        prism(pts if s > 0 else pts[::-1], 0.016, surface(feather, 0.7, 0, 0, 0.6, 25, 0.4), y, 0.003)
    for z in (z0 + 0.05, z0 + 0.45, z1 - 0.04):
        torus((0, y, z), 0.036, 0.009, BRASS(), (0, 0, 1), 24)


def w_bow():
    with group((0, 0, 0), 45):
        limb = wood((0.07, 0.022, 0.006), (0.34, 0.13, 0.03), 1.0, 0.25)
        pts = [(-0.12, 0, 1.45), (0.06, 0, 1.32), (0.45, 0, 0.98), (0.66, 0, 0.48), (0.55, 0, 0.0), (0.66, 0, -0.48), (0.45, 0, -0.98), (0.06, 0, -1.32), (-0.12, 0, -1.45)]
        tube(pts, [0.025, 0.045, 0.075, 0.09, 0.095, 0.09, 0.075, 0.045, 0.025], limb, 16, 14, 0.7)
        with group((0.553, 0, -0.26)):
            wrap(0.0, 0.52, 0.098, leather((0.17, 0.03, 0.012)), 8, 0.029)
        for s in (-1, 1):
            tube([(-0.16, 0, s * 1.5), (0.0, 0, s * 1.37), (0.14, 0, s * 1.25)], [0.012, 0.05, 0.06], GOLD(), 12)
        string = surface((0.8, 0.76, 0.65), 0.6)
        tube([(-0.1, 0, 1.42), (-0.52, -0.02, 0.0)], 0.012, string, 8)
        tube([(-0.52, -0.02, 0.0), (-0.1, 0, -1.42)], 0.012, string, 8)
        with group((0, -0.13, 0), 90):
            arrow(-0.62, 1.06)


def w_crossbow():
    with group((0, 0, 0), 45):
        prism([(-0.13, 0.95), (0.13, 0.95), (0.13, -0.3), (0.1, -0.52), (0.24, -0.9), (0.26, -1.3), (-0.12, -1.34), (-0.18, -0.98), (-0.1, -0.55), (-0.13, -0.3)], 0.22, OAK(), 0.05, 0.06)
        box((0, -0.085, 0.38), (0.09, 0.04, 1.12), IRON(), 0.01)
        bow = metal((0.22, 0.26, 0.34), 0.24, 0.55)
        tube([(-1.06, -0.04, 0.42), (-0.82, -0.04, 0.72), (-0.42, -0.04, 0.93), (0, -0.04, 1.0), (0.42, -0.04, 0.93), (0.82, -0.04, 0.72), (1.06, -0.04, 0.42)], [0.028, 0.055, 0.08, 0.105, 0.08, 0.055, 0.028], bow, 12, 14, 0.6, 35)
        for x in (-1.07, 1.07):
            ball((x, -0.04, 0.41), 0.055, GOLD())
        string = surface((0.8, 0.76, 0.65), 0.6)
        for s in (-1, 1):
            tube([(s * 1.05, -0.09, 0.43), (0, -0.14, 0.02)], 0.013, string, 8)
        box((0, -0.04, 0.97), (0.34, 0.24, 0.17), BRASS(), 0.035)
        torus((0, 0.0, 1.19), 0.17, 0.032, IRON(), (0, 1, 0), 40, (1.15, 0.9))
        with group((0, -0.19, 0)):
            arrow(0.02, 1.24, (0.02, 0.12, 0.5))
        tube([(-0.12, 0, -0.34), (-0.3, 0, -0.46), (-0.28, 0, -0.66), (-0.13, 0, -0.68)], 0.028, IRON(), 10)
        for z in (-0.18, 0.5, -1.1):
            box((0, -0.02, z), (0.3, 0.28, 0.075), BRASS(), 0.018)


def w_gun():
    with group((0, 0, 0), -40):
        stock = wood((0.045, 0.015, 0.006), (0.25, 0.095, 0.024), 1.0, 0.25, "X")
        prism([(-1.5, -0.42), (-1.42, 0.06), (-1.02, 0.06), (-0.62, -0.02), (-0.4, 0.12), (0.88, 0.12), (0.9, -0.04), (0.2, -0.1), (-0.24, -0.16), (-0.52, -0.32), (-0.9, -0.34), (-1.26, -0.52)], 0.24, stock, 0, 0.07)
        prism([(-1.52, -0.43), (-1.44, 0.075), (-1.36, 0.075), (-1.43, -0.48)], 0.27, BRASS(), 0, 0.025)
        barrel = metal((0.23, 0.27, 0.35), 0.2, 0.6)
        lathe([(0.11, -0.42), (0.1, 0.3), (0.082, 1.32), (0.1, 1.34), (0.1, 1.45), (0.055, 1.45), (0.05, 1.36)], barrel, (0, 0, 0.2), (1, 0, 0), 8, 20)
        for x in (-0.28, 0.34, 0.84):
            lathe([(0.125, -0.035), (0.125, 0.035)], GOLD(), (x, 0, 0.17), (1, 0, 0), 32, bevel=0.012)
        tube([(0.1, 0, 0.0), (1.36, 0, 0.04)], 0.032, BRASS(), 12)
        box((-0.55, -0.135, 0.0), (0.5, 0.035, 0.17), BRASS(), 0.03)
        tube([(-0.68, -0.17, 0.0), (-0.72, -0.18, 0.28), (-0.56, -0.18, 0.4), (-0.48, -0.17, 0.3)], [0.055, 0.04, 0.034, 0.02], IRON(), 12)
        box((-0.37, -0.15, 0.24), (0.08, 0.09, 0.18), IRON(), 0.02)
        tube([(-0.3, -0.04, -0.14), (-0.34, -0.04, -0.38), (-0.6, -0.04, -0.46), (-0.72, -0.04, -0.3)], 0.026, BRASS(), 10)
        tube([(-0.47, -0.04, -0.16), (-0.5, -0.04, -0.28), (-0.44, -0.04, -0.34)], [0.03, 0.022, 0.008], IRON(), 10)
        for x, z in ((-0.72, -0.01), (-0.38, 0.0), (-1.05, -0.2)):
            rivet((x, -0.16, z), 0.032, BRIGHT())
        box((1.28, 0, 0.32), (0.05, 0.04, 0.06), GOLD(), 0.01)


def w_fist():
    with group((-0.05, 0, -0.1), 42):
        plate = metal((0.2, 0.23, 0.3), 0.3, 0.5)
        hide = leather((0.18, 0.055, 0.016))
        lathe([(0.36, -1.28), (0.4, -1.2), (0.31, -0.62), (0.32, -0.52)], plate, seg=48, bevel=0.01)
        for z in (-1.22, -0.56):
            torus((0, 0, z), 0.385 if z < -1 else 0.322, 0.035, GOLD(), (0, 0, 1))
        box((0, 0, -0.24), (0.8, 0.46, 0.58), hide, 0.18)
        box((0, -0.2, -0.2), (0.74, 0.12, 0.34), plate, 0.05)
        for x in (-0.25, 0, 0.25):
            blade = [(x - 0.02, 0.05), (x - 0.095, 0.4), (x - 0.06, 0.85), (x + 0.1, 1.22), (x + 0.32, 1.46), (x + 0.15, 1.05), (x + 0.1, 0.65), (x + 0.1, 0.05)]
            inner = [(x + 0.0, 0.1), (x - 0.05, 0.42), (x - 0.02, 0.84), (x + 0.11, 1.17), (x + 0.24, 1.33), (x + 0.11, 1.05), (x + 0.06, 0.66), (x + 0.07, 0.1)]
            edged(blade, inner, 0.035, BRIGHT(), -0.12 - x * 0.05)
            lathe([(0.12, -0.12), (0.13, 0.0), (0.09, 0.08)], GOLD(), (x + 0.03, -0.15, 0.04), (0, 0, 1), 20)
        for x in (-0.28, 0.0, 0.28):
            rivet((x, -0.275, -0.2), 0.048, BRASS())
        for z in (-0.95, -0.82):
            for x in (-0.18, 0.14):
                rivet((x, -0.34, z), 0.035, BRASS())


def w_polearm():
    with group((-0.1, 0, -0.14), 40):
        haft(-1.7, 0.75, 0.065, DARKWOOD())
        lathe([(0.1, 0.5), (0.085, 0.62), (0.095, 1.08)], IRON())
        for z in (0.52, 0.78, 1.06):
            torus((0, 0, z), 0.1, 0.024, GOLD(), (0, 0, 1))
        sword_blade(1.06, 0.78, 0.14, 0.05, BRIGHT(), 0.5, 0.95, 0, False)
        edged([(-0.07, 1.04), (-0.34, 1.2), (-0.54, 1.14), (-0.6, 0.86), (-0.52, 0.56), (-0.34, 0.42), (-0.26, 0.66), (-0.07, 0.7)],
              [(-0.08, 0.99), (-0.31, 1.11), (-0.43, 1.05), (-0.48, 0.86), (-0.43, 0.66), (-0.36, 0.57), (-0.27, 0.73), (-0.08, 0.76)], 0.045, STEEL())
        edged([(0.07, 1.0), (0.3, 0.98), (0.55, 1.06), (0.36, 0.84), (0.07, 0.78)], [(0.08, 0.96), (0.28, 0.93), (0.4, 0.96), (0.32, 0.87), (0.08, 0.82)], 0.035, STEEL())
        rng = random.Random(3)
        red = surface((0.5, 0.008, 0.008), 0.65, 0, 0, 0.55, 25, 0.35)
        for i in range(26):
            x = rng.uniform(-0.13, 0.13)
            tube([(x * 0.5, -0.07, 0.47), (x + 0.05, -0.13, 0.2), (x * 1.9 + 0.04, -0.12, -0.12 - rng.random() * 0.16)], [0.018, 0.016, 0.003], red, 6, 8)


def w_staff():
    with group((0, 0, -0.1), 34):
        bark = wood((0.035, 0.014, 0.005), (0.2, 0.09, 0.028), 1.0, 0.55)
        tube([(0.02, 0, -1.6), (-0.05, 0.02, -1.05), (0.06, 0, -0.5), (-0.03, -0.02, 0.05), (0.02, 0, 0.5)], [0.05, 0.075, 0.07, 0.085, 0.105], bark, 14)
        for s, y, top in ((-1, -0.03, 1.38), (1, 0.04, 1.3), (0.25, 0.3, 1.2)):
            tube([(0, 0, 0.45), (s * 0.34, y, 0.68), (s * 0.44, y, 1.02), (s * 0.25, y, top), (s * 0.08, y, top + 0.1)], [0.085, 0.07, 0.05, 0.028, 0.004], bark, 12)
        gemstone((0, -0.03, 0.93), 0.23, crystal((0.0, 0.32, 0.95), 2.2), 1.45, 6)
        for x, z, r, a in ((-0.58, 1.42, 0.065, -25), (0.62, 1.16, 0.08, 30), (0.45, 1.62, 0.05, 15), (-0.62, 0.72, 0.045, -40)):
            gemstone((x, -0.1, z), r, crystal((0.0, 0.5, 1.0), 3.5), 1.6, 5, (math.sin(math.radians(a)), 0, 1))
        for z in (-0.6, -0.5, 0.38, 0.46):
            torus((0.03 if z < 0 else 0.0, 0, z), 0.092 if z < 0 else 0.11, 0.02, GOLD(), (0, 0, 1))
        wrap(-0.45, -0.06, 0.088, leather((0.05, 0.02, 0.14)), 7, 0.026)
        lathe([(0, -1.82), (0.075, -1.64), (0.058, -1.55)], GOLD(), seg=8, smooth=20)


def throwing_knife():
    edged([(-0.17, 0.42), (-0.05, 0.12), (-0.07, 0.02), (0.07, 0.02), (0.05, 0.12), (0.17, 0.42), (0, 1.22)],
          [(-0.1, 0.43), (-0.025, 0.15), (-0.035, 0.06), (0.035, 0.06), (0.025, 0.15), (0.1, 0.43), (0, 1.02)], 0.04, BRIGHT())
    wrap(-0.5, 0.02, 0.05, leather((0.03, 0.025, 0.025)), 8, 0.02)
    torus((0, 0, -0.62), 0.1, 0.034, STEEL())
    torus((0, 0, 0.02), 0.058, 0.018, GOLD(), (0, 0, 1))


def w_thrown():
    for ang, y in ((-38, 0.14), (38, 0.07), (0, -0.04)):
        with group((math.sin(math.radians(ang)) * 0.12, y, -0.35 + math.cos(math.radians(ang)) * 0.1), ang):
            throwing_knife()
    lathe([(0.17, -0.05), (0.19, -0.02), (0.19, 0.02), (0.17, 0.05)], GOLD(), (0, -0.14, -0.42), (0, 1, 0), 48)
    gemstone((0, -0.22, -0.42), 0.1, crystal((0.7, 0.01, 0.02), 0.7), 0.6, 8, (0, -1, 0))


# ======================================================================== professions
def p_alchemy():
    outline = [(0.0, -1.0), (0.4, -0.99), (0.68, -0.8), (0.79, -0.5), (0.76, -0.2), (0.58, 0.08), (0.3, 0.27), (0.2, 0.42), (0.19, 0.82), (0.25, 0.88), (0.25, 0.94)]
    lathe(outline, glass((0.7, 0.92, 1.0), 0.16), seg=72, smooth=60)
    liquid = crystal((0.0, 0.62, 0.07), 0.8, 0.08, 0.0, 0.75)
    lathe([(0.0, -0.955), (0.39, -0.945), (0.645, -0.775), (0.745, -0.5), (0.72, -0.24), (0.66, -0.13), (0.0, -0.13)], liquid, seg=72, smooth=50)
    torus((0, 0, -0.125), 0.655, 0.016, glow((0.35, 1.0, 0.3), 1.6), (0, 0, 1))
    rng = random.Random(6)
    for i in range(22):
        a, rr = rng.uniform(-2.4, -0.7), rng.uniform(0.6, 0.76)
        ball((math.cos(a) * rr * rng.random(), math.sin(a) * 0.76, rng.uniform(-0.8, -0.2)), rng.uniform(0.016, 0.05), glow((0.5, 1.0, 0.35), 2.2))
    torus((0, 0, 0.93), 0.25, 0.035, glass((0.8, 0.95, 1.0), 0.5), (0, 0, 1))
    lathe([(0.17, 0.8), (0.2, 1.0), (0.23, 1.18), (0.19, 1.22), (0, 1.23)], wood((0.2, 0.09, 0.025), (0.5, 0.28, 0.1), 2.0, 0.8))
    for z, r in ((0.5, 0.215), (0.58, 0.21)):
        torus((0, 0, z), r, 0.03, leather((0.2, 0.07, 0.015)), (0, 0, 1))
    tube([(0.18, -0.12, 0.54), (0.4, -0.4, 0.4), (0.52, -0.55, 0.14)], 0.014, leather((0.2, 0.07, 0.015)), 8)
    with group((0.55, -0.62, -0.02), 24):
        box((0, 0, 0), (0.3, 0.03, 0.38), surface((0.8, 0.64, 0.36), 0.8, 0, 0, 0.75, 8), 0.04)
        torus((0, -0.025, 0.12), 0.035, 0.012, BRASS())
        for z in (0.0, -0.07):
            box((0, -0.02, z), (0.18, 0.008, 0.016), surface((0.1, 0.04, 0.01), 0.8), 0.002)
    for a in (-122, -112):
        t = math.radians(a)
        tube([(math.cos(t) * r * 1.012, math.sin(t) * r * 1.012, z) for r, z in ((0.68, -0.8), (0.79, -0.5), (0.76, -0.2), (0.6, 0.06))], [0.004, 0.022 if a == -122 else 0.009, 0.018 if a == -122 else 0.007, 0.002], glow((0.9, 0.98, 1.0), 1.3), 8)


def p_blacksmithing():
    with group((0.05, 0, -0.22)):
        anvil_body()
    with group((0.0, -0.3, 0.72), 74):
        haft(-1.15, 0.12, 0.07, ASH(), True, False)
        hammer_head(0.2, 0.74, 0.32)
    for x, z, r in ((-0.55, 0.52, 0.12), (-0.88, 0.76, 0.07), (-0.3, 0.8, 0.06), (-0.92, 0.38, 0.05)):
        spark((x, -0.4, z), r)


def p_cooking():
    iron = metal((0.07, 0.072, 0.08), 0.36, 0.55, 4.0, 0.2)
    lathe([(0.0, -0.9), (0.45, -0.86), (0.76, -0.62), (0.88, -0.3), (0.83, 0.02), (0.7, 0.2), (0.72, 0.28), (0.82, 0.32), (0.82, 0.39), (0.68, 0.39), (0.64, 0.24)], iron, seg=80)
    stew = surface((0.42, 0.13, 0.012), 0.22, 0, 0.5, 0.55, 5, 0.3)
    lathe([(0.67, 0.27), (0.0, 0.3)], stew, seg=64)
    rng = random.Random(8)
    for i in range(14):
        a, rr = rng.random() * TAU, math.sqrt(rng.random()) * 0.56
        rock((math.cos(a) * rr, math.sin(a) * rr, 0.3), rng.uniform(0.07, 0.12), surface(((0.75, 0.25, 0.01), (0.16, 0.38, 0.02), (0.7, 0.55, 0.24), (0.3, 0.07, 0.01))[i % 4], 0.35, 0, 0.4), i, (1, 1, 0.75), 0.14, 3, False)
    torus((0, 0, -0.18), 0.865, 0.03, BRASS(), (0, 0, 1))
    for s in (-1, 1):
        torus((s * 0.86, 0, 0.12), 0.13, 0.035, iron, (0, 1, 0))
    tube([(-0.9, 0.05, 0.16), (-0.66, 0.1, 0.82), (0, 0.12, 1.05), (0.66, 0.1, 0.82), (0.9, 0.05, 0.16)], 0.036, iron)
    for x, y in ((-0.5, -0.4), (0.5, -0.4), (0, 0.55)):
        lathe([(0.05, -1.16), (0.085, -1.1), (0.075, -0.8)], iron, (x, y, 0))
    tube([(0.2, -0.2, 0.28), (0.55, -0.35, 0.7), (0.86, -0.45, 1.02), (1.0, -0.48, 0.98)], [0.05, 0.045, 0.045, 0.03], ASH())
    for x, y, h, w, s in ((-0.34, -0.5, 0.42, 0.13, 1), (0.1, -0.55, 0.52, 0.15, 4), (0.45, -0.45, 0.36, 0.11, 7)):
        flame((x, y, -1.18), h, w, s, 1.8)
    steam = glass((1.0, 1.0, 1.0), 0.1)
    for x, k in ((-0.35, 1), (0.05, -1)):
        tube([(x, -0.2, 0.42), (x - 0.12 * k, -0.2, 0.68), (x + 0.08 * k, -0.2, 0.92), (x - 0.04 * k, -0.2, 1.16)], [0.015, 0.07, 0.055, 0.004], glow((0.62, 0.66, 0.75), 0.7), 10, 12, 0.3)


def p_enchanting():
    base = (0.0, 0, -0.62)
    for x, z, r, h, a, y, c in ((0.0, 0.22, 0.36, 2.0, 0, 0.0, (0.35, 0.04, 0.9)), (-0.48, -0.24, 0.21, 1.9, -30, -0.1, (0.6, 0.06, 0.85)), (0.5, -0.2, 0.23, 1.75, 34, -0.12, (0.12, 0.12, 0.95)),
                                (-0.2, -0.5, 0.14, 1.6, -52, -0.38, (0.25, 0.06, 0.9)), (0.24, -0.55, 0.13, 1.5, 48, -0.38, (0.55, 0.05, 0.8))):
        gemstone((x, y, z), r, crystal(c, 0.9), h, 6, (math.sin(math.radians(a)), -0.08, math.cos(math.radians(a))))
    rock((0, 0, -0.86), 0.46, stone((0.07, 0.065, 0.09), 5.0), 12, (1.5, 1.05, 0.55))
    gold = glow((1.0, 0.65, 0.18), 3.0)
    with group((0, -0.05, -0.04), 16, 74):
        torus((0, 0, 0), 1.02, 0.018, gold, (0, 0, 1), 128)
        torus((0, 0, 0), 0.9, 0.008, gold, (0, 0, 1), 128)
        for i in range(18):
            a = i / 18 * TAU
            box((math.cos(a) * 0.96, math.sin(a) * 0.96, 0), (0.03, 0.075, 0.012), gold, 0.0, 0, 0, math.degrees(a) + (20 if i % 3 else -35))
    for x, z, r in ((-0.85, 0.75, 0.11), (0.8, 0.88, 0.08), (0.95, 0.25, 0.05), (-0.65, 1.12, 0.055), (-1.02, 0.15, 0.05), (0.38, 1.18, 0.045)):
        spark((x, -0.2, z), r, (0.8, 0.45, 1.0), 6)


def gear(c, r, teeth, depth, material, rot=0.0, spokes=5):
    pts = []
    for i in range(teeth):
        a = i / teeth * TAU + rot
        for da, rr in ((0.0, 0.84), (0.14, 0.86), (0.28, 1.0), (0.56, 1.0), (0.7, 0.86), (0.86, 0.84)):
            b = a + da * TAU / teeth
            pts.append((math.cos(b) * r * rr, math.sin(b) * r * rr))
    ring = []
    n = len(pts)
    inner = r * 0.62
    verts, faces = [], []
    for x, z in pts:
        a = math.atan2(z, x)
        ring.append((math.cos(a) * inner, math.sin(a) * inner))
    for y in (-depth / 2, depth / 2):
        verts += [(c[0] + x, c[1] + y, c[2] + z) for x, z in pts]
        verts += [(c[0] + x, c[1] + y, c[2] + z) for x, z in ring]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
        faces.append((2 * n + j, 2 * n + i, 3 * n + i, 3 * n + j))
        faces.append((j, i, 2 * n + i, 2 * n + j))
        faces.append((n + i, n + j, 3 * n + j, 3 * n + i))
    link(verts, faces, material, 20, 0.014)
    for k in range(spokes):
        a = k / spokes * TAU + rot + 0.3
        box((c[0] + math.cos(a) * r * 0.4, c[1], c[2] + math.sin(a) * r * 0.4), (r * 0.52, depth * 0.62, r * 0.12), material, 0.018, -math.degrees(a))
    lathe([(r * 0.24, -depth * 0.62), (r * 0.24, depth * 0.62)], material, c, (0, 1, 0), 40, bevel=0.015)
    torus((c[0], c[1] - depth * 0.5, c[2]), r * 0.66, r * 0.028, material)
    lathe([(r * 0.11, 0), (r * 0.09, 0.07), (0, 0.09)], BRIGHT(), (c[0], c[1] - depth * 0.62, c[2]), (0, -1, 0), 6, 20)


def p_engineering():
    gear((-0.3, 0.0, -0.28), 0.86, 16, 0.24, BRASS(), 0.0, 6)
    gear((0.66, -0.06, 0.56), 0.52, 10, 0.2, STEEL(), 0.16, 4)
    gear((0.66, 0.14, -0.66), 0.36, 8, 0.16, COPPER(), 0.1, 3)
    with group((-0.62, -0.34, 0.72), 55):
        tube([(0, 0, -0.45), (0, 0, 0.34)], 0.055, BRIGHT(), 12)
        for s in (-1, 1):
            torus((0, 0, 0.45 * (1 if s > 0 else 1)), 0.13, 0.05, BRIGHT()) if s > 0 else torus((0, 0, -0.52), 0.1, 0.042, BRIGHT())
        box((0, -0.0, 0.57), (0.09, 0.13, 0.13), surface((0.001, 0.001, 0.001), 1.0), 0.0)
    for x, z in ((0.14, 0.0), (-0.75, 0.2)):
        ball((x, -0.34, z), 0.055, crystal((0.0, 0.75, 1.0), 2.0))


def p_firstaid():
    linen = cloth((0.82, 0.75, 0.58))
    with group((-0.14, 0, 0.06), 0, 0, -10):
        lathe([(0.0, -0.46), (0.7, -0.46), (0.76, -0.4), (0.76, 0.4), (0.7, 0.46), (0.0, 0.46)], linen, (0, 0, 0), (0, 1, 0), 80)
        pts = []
        for i in range(260):
            t = i / 259
            a = t * 5.0 * TAU
            pts.append((math.cos(a) * (0.08 + t * 0.62), -0.468, math.sin(a) * (0.08 + t * 0.62)))
        tube(pts, 0.012, surface((0.34, 0.24, 0.12), 0.9), 6, 1)
        prism([(0.36, -0.66), (0.78, -0.76), (1.22, -0.92), (1.3, -0.64), (0.88, -0.46), (0.62, -0.42)], 0.1, linen, -0.2, 0.025)
        for z in (-0.88, -0.78, -0.68):
            tube([(1.24, -0.22, z), (1.4, -0.24, z - 0.07)], 0.008, linen, 6)
    seal = surface((0.46, 0.008, 0.008), 0.28, 0, 0.5, 0.7, 4, 0.15)
    lathe([(0.43, 0), (0.42, 0.05), (0.36, 0.085), (0, 0.09)], seal, (0.24, -0.5, -0.1), (0, -1, 0), 64, flute=11, flute_depth=0.05)
    for sz in ((0.42, 0.14), (0.14, 0.42)):
        box((0.24, -0.6, -0.1), (sz[0], 0.05, sz[1]), surface((0.92, 0.86, 0.72), 0.4, 0, 0.3, 0.92), 0.022)
    with group((-0.8, -0.55, -0.55), -28):
        lathe([(0, -0.38), (0.15, -0.36), (0.16, 0.1), (0.07, 0.19), (0.07, 0.3)], glass((0.8, 0.95, 1.0), 0.22), seg=40, smooth=50)
        lathe([(0, -0.35), (0.128, -0.33), (0.132, -0.02), (0, -0.02)], crystal((0.75, 0.02, 0.03), 0.5, 0.07, 0.0, 0.75), seg=40, smooth=50)
        lathe([(0.062, 0.26), (0.085, 0.38), (0, 0.39)], ASH())


def p_fishing():
    m, N, L, b = new_mat("scales")
    tc = N.new("ShaderNodeTexCoord")
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Object"], sep.inputs[0])
    L.new(ramp(N, L, remap(N, L, sep.outputs["Z"], -0.45, 0.5, 0.0, 1.0), [(0.12, (0.85, 0.8, 0.62)), (0.38, (0.55, 0.62, 0.55)), (0.55, (0.03, 0.28, 0.24)), (0.85, (0.008, 0.06, 0.1))]), b.inputs["Base Color"])
    vo = N.new("ShaderNodeTexVoronoi")
    vo.inputs["Scale"].default_value = 13
    L.new(coords(N, L, (1, 0.7, 1.25)), vo.inputs["Vector"])
    bump(N, L, b, vo.outputs[0], 0.65, 0.06)
    b.inputs["Metallic"].default_value = 0.55
    b.inputs["Roughness"].default_value = 0.24
    b.inputs["Coat Weight"].default_value = 0.5
    fin = surface((0.8, 0.24, 0.02), 0.4, 0.2, 0.3, 0.55, 14, 0.5)
    with group((0, 0, 0), -18):
        tube([(-0.92, 0, 0.02), (-0.66, 0, 0.0), (-0.28, 0, -0.03), (0.2, 0, -0.01), (0.62, 0, 0.02), (0.9, 0, 0.0), (1.08, 0, -0.05)], [0.08, 0.17, 0.4, 0.47, 0.36, 0.2, 0.035], m, 48, 14, 0.55, 70)

        def rays(pts, y):
            prism(pts, 0.035, fin, y, 0.008)

        rays([(-0.86, 0.04), (-1.12, 0.34), (-1.46, 0.52), (-1.32, 0.18), (-1.2, 0.02), (-1.34, -0.16), (-1.44, -0.48), (-1.1, -0.3), (-0.86, -0.02)], 0)
        for s in (-1, 1):
            for k in range(5):
                tube([(-0.9, -0.025, 0.01 * s), (-1.34 + k * 0.07, -0.025, s * (0.46 - k * 0.1))], [0.016, 0.004], BRASS(), 6)
        rays([(-0.4, 0.3), (-0.28, 0.72), (-0.04, 0.6), (0.14, 0.66), (0.26, 0.54), (0.46, 0.4)], 0.02)
        rays([(-0.44, -0.28), (-0.5, -0.62), (-0.22, -0.5), (-0.02, -0.4)], 0.02)
        prism([(0.26, -0.14), (-0.08, -0.46), (0.08, -0.22), (0.02, -0.06)], 0.03, fin, -0.28, 0.008)
        tube([(0.52, -0.17, 0.3), (0.42, -0.215, 0.04), (0.5, -0.19, -0.24)], [0.008, 0.016, 0.008], surface((0.06, 0.1, 0.09), 0.4), 8)
        ball((0.76, -0.155, 0.08), 0.1, GOLD(), (1, 0.6, 1))
        ball((0.775, -0.215, 0.08), 0.055, surface((0.002, 0.002, 0.002), 0.1, 0, 1.0), (1, 0.6, 1))
        ball((0.755, -0.25, 0.115), 0.015, glow((1, 1, 1), 3))
        tube([(1.09, -0.05, -0.07), (0.98, -0.12, -0.1), (0.84, -0.14, -0.08)], [0.012, 0.014, 0.004], surface((0.03, 0.02, 0.015), 0.5), 8)
    tube([(1.06, -0.1, -0.32), (1.18, -0.1, 0.3), (1.0, -0.1, 0.82), (0.5, -0.1, 1.12)], 0.011, surface((0.82, 0.82, 0.86), 0.4), 8)
    tube([(1.07, -0.1, -0.3), (1.14, -0.1, -0.52), (1.02, -0.1, -0.68), (0.86, -0.1, -0.62), (0.86, -0.1, -0.5)], [0.03, 0.032, 0.03, 0.022, 0.003], BRIGHT(), 12)


def blossom(c, color, r=0.34, tilt=0.0):
    petal = surface(color, 0.42, 0, 0.25, 0.65, 8, 0.15)
    c = Vector(c)
    for ring, (count, ln, off, y) in enumerate(((8, 1.0, 0.0, 0.0), (6, 0.66, 0.4, -0.07))):
        for i in range(count):
            a = i / count * TAU + off + tilt
            leaf(c + V(math.cos(a) * r * 0.14, y, math.sin(a) * r * 0.14), c + V(math.cos(a) * r * ln, y - 0.08, math.sin(a) * r * ln), r * 0.27, petal, 0.03, 0.09, 0.0, 12)
    ball(c + V(0, -0.12, 0), r * 0.22, GOLD(), (1, 0.6, 1))
    for i in range(14):
        a = i * 2.4
        rr = r * 0.2 * math.sqrt(i / 14)
        ball(c + V(math.cos(a) * rr, -0.2, math.sin(a) * rr), r * 0.048, surface((0.95, 0.55, 0.02), 0.5))


def p_herbalism():
    green = surface((0.045, 0.3, 0.025), 0.42, 0, 0.3, 0.55, 7, 0.2)
    pale = surface((0.19, 0.46, 0.06), 0.45, 0, 0.25, 0.6, 7, 0.2)
    for top, y, s in (((-0.62, 0.0, 0.62), 0.0, 1), ((0.02, -0.05, 0.88), -0.05, 2), ((0.66, 0.05, 0.55), 0.05, 3)):
        tube([(-0.06 + s * 0.03, y, -1.12), (-0.04 + s * 0.02, y, -0.55), (top[0] * 0.5, y, 0.12), top], [0.055, 0.05, 0.038, 0.022], green, 10)
    for base, tip, w, mm, y in (((-0.14, -0.2), (-1.08, -0.06), 0.25, 0, 0.04), ((0.1, -0.26), (1.1, -0.2), 0.24, 1, 0.08), ((-0.2, 0.08), (-0.92, 0.5), 0.17, 1, 0.1),
                              ((0.22, 0.04), (0.98, 0.26), 0.17, 0, 0.12), ((0.0, 0.2), (0.38, 1.12), 0.16, 1, 0.14), ((-0.02, -0.46), (-0.82, -0.6), 0.18, 1, -0.08),
                              ((0.04, -0.5), (0.74, -0.68), 0.17, 0, -0.06), ((-0.05, 0.1), (-0.22, 1.2), 0.13, 0, 0.16)):
        a, bb = V(base[0], y, base[1]), V(tip[0], y, tip[1])
        leaf(a, bb, w, pale if mm else green, 0.06, 0.1, 0.1, 18)
        tube([a, a.lerp(bb, 0.5) + V(0, -0.15, 0), a.lerp(bb, 0.88) + V(0, -0.08, 0)], [0.018, 0.012, 0.003], pale, 8)
    blossom((-0.62, -0.14, 0.62), (0.42, 0.06, 0.72), 0.4, 0.2)
    blossom((0.05, -0.2, 0.86), (0.8, 0.03, 0.22), 0.44, 0.6)
    blossom((0.68, -0.1, 0.54), (0.06, 0.25, 0.82), 0.34, 0.1)
    twine = cloth((0.6, 0.4, 0.16), 60)
    for k in range(6):
        torus((-0.01, -0.0, -0.74 + k * 0.055), 0.14, 0.03, twine, (0.05, 0, 1))
    for s in (-1, 1):
        tube([(0, -0.16, -0.6), (s * 0.26, -0.24, -0.76), (s * 0.34, -0.22, -1.02)], [0.028, 0.025, 0.012], twine, 8)
        torus((s * 0.14, -0.18, -0.6), 0.1, 0.022, twine, (0, 1, 0.2), 40, (1.25, 0.6))


def p_leather():
    hide = leather((0.4, 0.17, 0.045), 0.5, 15)
    under = leather((0.55, 0.3, 0.1), 0.65, 20)
    pts = [(-1.0, 1.06), (-0.62, 0.9), (-0.34, 0.8), (0.0, 0.94), (0.34, 0.8), (0.62, 0.9), (1.0, 1.06), (0.92, 0.68), (0.68, 0.38), (0.66, 0.0), (0.74, -0.38), (1.06, -0.76),
           (0.88, -1.06), (0.56, -0.82), (0.3, -0.74), (0.0, -0.94), (-0.3, -0.74), (-0.56, -0.82), (-0.88, -1.06), (-1.06, -0.76), (-0.74, -0.38), (-0.66, 0.0), (-0.68, 0.38), (-0.92, 0.68)]
    fine = spline([(x, 0, z) for x, z in pts + [pts[0]]], 5)
    rng = random.Random(4)
    outline = [(p.x * (1 + rng.uniform(-0.018, 0.018)), p.z * (1 + rng.uniform(-0.018, 0.018))) for p in fine[:-1]]
    prism(outline, 0.1, hide, 0.06, 0.03)
    prism([(x * 0.76, z * 0.76) for x, z in pts], 0.05, under, -0.02, 0.018)
    thread = surface((0.9, 0.78, 0.52), 0.7)
    loop = [(x * 0.69, z * 0.69) for x, z in pts]
    for a, b in zip(loop, loop[1:] + loop[:1]):
        d = math.dist(a, b)
        k = max(1, int(d / 0.13))
        for i in range(k):
            p = [(a[j] + (b[j] - a[j]) * (i + 0.15) / k) for j in (0, 1)]
            q = [(a[j] + (b[j] - a[j]) * (i + 0.7) / k) for j in (0, 1)]
            tube([(p[0], -0.058, p[1]), (q[0], -0.058, q[1])], 0.016, thread, 8, 2)
    for x, z in pts[0:7:6] + [pts[11], pts[12], pts[18], pts[19]]:
        torus((x * 0.9, -0.02, z * 0.9), 0.06, 0.022, BRASS())
    with group((0.12, -0.3, -0.12), 48):
        lathe([(0, -0.78), (0.11, -0.74), (0.14, -0.58), (0.09, -0.36), (0.105, -0.18), (0.07, -0.12)], wood((0.1, 0.035, 0.01), (0.42, 0.2, 0.05), 1.0, 0.25))
        lathe([(0.085, -0.16), (0.09, -0.04), (0.055, 0.0)], GOLD())
        lathe([(0.05, 0.0), (0.03, 0.5), (0.001, 0.82)], BRIGHT(), seg=20)


def p_mining():
    with group((-0.28, 0.2, 0.1), 40):
        haft(-1.3, 0.78, 0.082, ASH())
        pickaxe_head(0.76)
    rng = random.Random(5)
    dark = stone((0.085, 0.075, 0.075), 4.0, 1.0)
    for x, y, z, r in ((0.4, -0.2, -0.82, 0.46), (0.9, -0.1, -0.92, 0.3), (-0.08, -0.15, -0.98, 0.28)):
        rock((x, y, z), r, dark, int(r * 100), (1.15, 0.9, 0.72))
    for x, y, z, r, a, h in ((0.42, -0.42, -0.5, 0.19, -6, 2.0), (0.78, -0.4, -0.66, 0.13, 32, 1.9), (0.06, -0.45, -0.68, 0.12, -38, 1.8), (0.6, -0.55, -0.82, 0.09, 12, 1.6), (0.22, -0.55, -0.86, 0.08, -16, 1.5)):
        gemstone((x, y, z), r, crystal((0.0, 0.6, 0.9), 0.9), h, 6, (math.sin(math.radians(a)), -0.1, math.cos(math.radians(a))))
    for i in range(14):
        rock((rng.uniform(-0.2, 1.1), -0.45 - rng.random() * 0.2, rng.uniform(-1.02, -0.78)), rng.uniform(0.025, 0.05), GOLD(), i, sub=1)
    spark((0.72, -0.7, -0.26), 0.1, (0.65, 0.95, 1.0), 5)


def p_skinning():
    with group((-0.06, 0, -0.06), 44):
        outer = [(-0.15, 0.0), (-0.17, 0.5), (-0.22, 0.86), (-0.12, 1.18), (0.12, 1.4), (0.42, 1.52), (0.34, 1.2), (0.36, 0.86), (0.28, 0.54), (0.14, 0.38), (0.16, 0.0)]
        inner = [(-0.07, 0.05), (-0.085, 0.5), (-0.12, 0.85), (-0.04, 1.12), (0.14, 1.28), (0.28, 1.36), (0.22, 1.18), (0.23, 0.86), (0.16, 0.58), (0.06, 0.42), (0.08, 0.05)]
        edged(outer, inner, 0.05, BRIGHT())
        tube([(-0.03, -0.056, 0.12), (-0.04, -0.056, 0.6), (-0.05, -0.056, 0.9)], [0.014, 0.014, 0.004], IRON(), 8)
        lathe([(0.1, -0.16), (0.17, -0.1), (0.18, -0.02), (0.13, 0.04)], GOLD())
        bone = surface((0.8, 0.66, 0.42), 0.38, 0, 0.35, 0.68, 6, 0.2)
        tube([(0.0, 0, -0.1), (-0.04, 0, -0.45), (-0.02, 0, -0.78), (0.1, 0, -1.08)], [0.135, 0.11, 0.13, 0.15], bone, 24, 14, 0.75)
        for z, x in ((-0.34, -0.035), (-0.62, -0.035), (-0.9, 0.03)):
            rivet((x, -0.1, z), 0.043, BRASS())
        torus((0.11, 0, -1.1), 0.145, 0.032, GOLD(), (-0.35, 0, 1))
        thong = leather((0.22, 0.08, 0.02))
        tube([(0.12, 0, -1.18), (0.3, -0.05, -1.4), (0.56, -0.05, -1.34), (0.5, -0.05, -1.12), (0.3, -0.04, -1.22)], 0.03, thong, 10)


def p_tailoring():
    silk = surface((0.55, 0.008, 0.12), 0.3, 0.25, 0.4, 0.7, 5, 0.1)
    with group((-0.18, 0, 0.02), -10):
        wood_end = wood((0.16, 0.065, 0.018), (0.48, 0.24, 0.065), 1.0, 0.28)
        lathe([(0.44, -0.62), (0.5, -0.4), (0.52, 0.0), (0.5, 0.4), (0.44, 0.62)], silk)
        for k in range(34):
            z = -0.62 + k * 0.0376
            r = 0.52 - 0.075 * (z / 0.62) ** 2
            torus((0, 0, z), r + 0.004, 0.018, silk, (0.012 * (k % 3 - 1), 0.008, 1), 80)
        for s in (-1, 1):
            lathe([(0.3, 0.6 * s), (0.66, 0.65 * s), (0.72, 0.72 * s), (0.7, 0.8 * s), (0.6, 0.86 * s), (0.3, 0.88 * s), (0.24, 0.84 * s), (0, 0.84 * s)], wood_end)
            torus((0, 0, 0.76 * s), 0.715, 0.018, GOLD(), (0, 0, 1))
    needle = metal((0.82, 0.86, 0.92), 0.12, 0.85)
    tube([(0.2, -0.78, -1.1), (0.66, -0.78, 0.02), (1.06, -0.72, 1.1)], [0.004, 0.04, 0.052], needle, 14)
    torus((1.015, -0.73, 0.99), 0.045, 0.017, needle, (0, 1, 0), 32, (0.6, 1.6))
    tube([(1.02, -0.78, 1.0), (1.16, -0.75, 0.6), (0.9, -0.7, 0.0), (1.06, -0.66, -0.55), (0.72, -0.6, -0.92), (0.3, -0.55, -0.7), (0.16, -0.5, -0.45)], 0.022, silk, 10)


# ======================================================================== the honeycomb cell (grey; the page tints it)
def hex_loop(r, corner, steps=8):
    inner = r - corner / math.cos(PI / 6)
    out = []
    for i in range(6):
        a = PI / 2 + i * PI / 3
        centre = V(math.cos(a) * inner, 0, math.sin(a) * inner)
        for k in range(steps + 1):
            b = a - PI / 6 + k * (PI / 3) / steps
            out.append((centre + V(math.cos(b), 0, math.sin(b)) * corner, i))
    return out


def hex_band(profile, material, smooth=28):
    """profile: (radius, height-toward-camera) steps swept round the hexagon."""
    loops = [[(p + V(0, -h, 0)) for p, _ in hex_loop(r, 0.035)] for r, h in profile]
    n = len(loops[0])
    verts = [v for l in loops for v in l]
    faces = []
    for j in range(len(loops) - 1):
        for i in range(n):
            k = (i + 1) % n
            faces.append((j * n + i, j * n + k, (j + 1) * n + k, (j + 1) * n + i))
    return link(verts, faces, material, smooth)


def cell_rim():
    m = surface((0.72, 0.72, 0.72), 0.26, 0.75, 0.2, 0.82, 4, 0.04)
    hex_band([(0.992, 0.0), (0.985, 0.055), (0.962, 0.085), (0.925, 0.085), (0.912, 0.04), (0.9, 0.035), (0.885, 0.065), (0.872, 0.0)], m)
    hex_band([(0.815, 0.0), (0.806, 0.026), (0.797, 0.026), (0.788, 0.0)], m)
    for i in range(6):
        a = PI / 2 + i * PI / 3
        ball((math.cos(a) * 0.905, -0.075, math.sin(a) * 0.905), 0.028, m, (1, 0.7, 1))


def cell_fill():
    m = surface((0.7, 0.7, 0.7), 0.55, 0.2, 0.0, 0.84, 2.5, 0.12)
    prof = [(0.9, 0.0), (0.86, 0.012), (0.7, 0.042), (0.45, 0.068), (0.2, 0.08), (0.04, 0.083)]
    hex_band(prof, m, 60)
    loop = [(p + V(0, -0.0832, 0)) for p, _ in hex_loop(0.045, 0.035)]
    link(loop, [tuple(range(len(loop)))], m, 0)


# ======================================================================== scene and render
def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    CACHE.clear()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = d.type == "OPTIX"
        sc.cycles.device = "GPU"
    except Exception as ex:
        print("GPU unavailable:", ex)
    sc.cycles.samples, sc.cycles.use_denoising = SAMPLES, True
    sc.cycles.transparent_max_bounces = 24
    sc.render.resolution_x = sc.render.resolution_y = RES
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    for vt in ("Khronos PBR Neutral", "Standard"):
        try:
            sc.view_settings.view_transform = vt
            break
        except TypeError:
            pass
    return sc


def world(sc, strength, turn=0.0):
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    N, L = w.node_tree.nodes, w.node_tree.links
    env = N.new("ShaderNodeTexEnvironment")
    env.image = bpy.data.images.load(HDRI)
    tc = N.new("ShaderNodeTexCoord")
    mp = N.new("ShaderNodeMapping")
    mp.inputs["Rotation"].default_value = (0, 0, math.radians(turn))
    L.new(tc.outputs["Generated"], mp.inputs["Vector"])
    L.new(mp.outputs["Vector"], env.inputs["Vector"])
    bg = N["Background"]
    L.new(env.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = strength


def area(sc, loc, energy, size, color):
    d = bpy.data.lights.new("l", "AREA")
    d.energy, d.size, d.color = energy, size, color
    o = bpy.data.objects.new("l", d)
    o.location = loc
    o.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(o)


def frame_camera(sc, margin=0.955):
    """Looks from slightly above and one side, then zooms so the object fills the picture."""
    cd = bpy.data.cameras.new("c")
    cd.lens, cd.sensor_width = 100, 36
    cam = bpy.data.objects.new("c", cd)
    pitch, turn = math.radians(13), math.radians(-17)
    direction = V(math.sin(turn) * math.cos(pitch), math.cos(turn) * math.cos(pitch), -math.sin(pitch))
    cam.location = -direction * 11
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam)
    sc.camera = cam
    bpy.context.view_layer.update()
    inv = cam.matrix_world.inverted()
    deps = bpy.context.evaluated_depsgraph_get()
    xs, ys = [], []
    for o in sc.collection.objects:
        if o.type != "MESH":
            continue
        ev = o.evaluated_get(deps)
        M = inv @ o.matrix_world
        for v in ev.data.vertices:
            p = M @ v.co
            xs.append(p.x / -p.z)
            ys.append(p.y / -p.z)
    half = max(max(xs) - min(xs), max(ys) - min(ys)) / 2
    cd.lens = 36 * 0.5 * margin / half
    cd.shift_x = (max(xs) + min(xs)) / 2 * cd.lens / 36
    cd.shift_y = (max(ys) + min(ys)) / 2 * cd.lens / 36


for name in WHICH:
    sc = setup()
    fn = globals()["klass" if name == "class" else name]
    if name.startswith("cell_"):
        world(sc, 0.35)
        fn()
        cd = bpy.data.cameras.new("c")
        cd.type, cd.ortho_scale = "ORTHO", 2.0
        cam = bpy.data.objects.new("c", cd)
        cam.location, cam.rotation_euler = (0, -8, 0), (math.radians(90), 0, 0)
        sc.collection.objects.link(cam)
        sc.camera = cam
        for loc, e, size in (((-1.6, -2.2, 2.0), 60, 0.9), ((2.0, -2.5, -0.6), 14, 1.5), ((0.4, -1.2, 1.6), 12, 0.4)):
            area(sc, loc, e, size, (1, 1, 1))
        sc.view_settings.view_transform = "Standard"
    else:
        world(sc, 0.5, 35)
        fn()
        sc.view_settings.exposure = 0.38
        frame_camera(sc)
        area(sc, (-3.0, -3.4, 2.8), 150, 1.4, (1.0, 0.94, 0.85))    # warm key
        area(sc, (3.4, -2.4, -0.2), 28, 2.4, (0.72, 0.82, 1.0))     # cool fill
        area(sc, (2.6, 1.8, 2.2), 260, 0.8, (0.65, 0.8, 1.0))       # rim from behind
        area(sc, (-2.8, 1.6, 0.4), 120, 0.8, (1.0, 0.75, 0.5))      # warm rim, other side
    sc.render.filepath = OUT + "/" + name + ".png"
    bpy.ops.render.render(write_still=True)
    print("RENDERED", name, flush=True)
