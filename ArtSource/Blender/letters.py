import bpy, bmesh, math, random, sys
from mathutils import Vector, Matrix, noise

args = sys.argv[sys.argv.index("--") + 1:]
OUT, RES, SAMPLES, WHICH = args[0], int(args[1]), int(args[2]), args[3]
TAU = math.tau


def V(x, z, y=0.0):
    return Vector((x, y, z))          # picture plane is X/Z, negative Y is toward the camera


# ---------------------------------------------------------------- materials
def new_mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m, m.node_tree.nodes, m.node_tree.links


def crystal_mat(name, deep, bright, glow):
    m, N, L = new_mat(name)
    bsdf = N["Principled BSDF"]
    coord = N.new("ShaderNodeTexCoord")
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(coord.outputs["Generated"], sep.inputs[0])
    nz = N.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 3.0
    L.new(coord.outputs["Object"], nz.inputs["Vector"])
    add = N.new("ShaderNodeMath"); add.operation = "ADD"
    L.new(sep.outputs["Z"], add.inputs[0]); L.new(nz.outputs["Fac"], add.inputs[1])
    half = N.new("ShaderNodeMath"); half.operation = "MULTIPLY"; half.inputs[1].default_value = 0.62
    L.new(add.outputs[0], half.inputs[0])
    ramp = N.new("ShaderNodeValToRGB")
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.18, (*deep, 1)
    e[1].position, e[1].color = 0.88, (*bright, 1)
    L.new(half.outputs[0], ramp.inputs[0])
    L.new(ramp.outputs[0], bsdf.inputs["Base Color"])
    L.new(ramp.outputs[0], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = glow
    bsdf.inputs["Roughness"].default_value = 0.04
    bsdf.inputs["IOR"].default_value = 1.6
    bsdf.inputs["Transmission Weight"].default_value = 0.88
    bsdf.inputs["Coat Weight"].default_value = 0.4
    return m


def paint_mat(name, rough, scale=0.0, bump=0.0, glow=0.0):
    """Material that takes its colour from the mesh's painted colours (or a flat colour)."""
    m, N, L = new_mat(name)
    bsdf = N["Principled BSDF"]
    att = N.new("ShaderNodeAttribute"); att.attribute_name = "col"
    L.new(att.outputs["Color"], bsdf.inputs["Base Color"])
    L.new(att.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = glow
    bsdf.inputs["Roughness"].default_value = rough
    if bump:
        coord = N.new("ShaderNodeTexCoord")
        nz = N.new("ShaderNodeTexNoise"); nz.inputs["Scale"].default_value = scale; nz.inputs["Detail"].default_value = 6
        L.new(coord.outputs["Object"], nz.inputs["Vector"])
        bp = N.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = bump; bp.inputs["Distance"].default_value = 0.02
        L.new(nz.outputs["Fac"], bp.inputs["Height"])
        L.new(bp.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def make_object(name, verts, faces, mat, colors=None, smooth=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    if colors:
        att = me.color_attributes.new("col", "FLOAT_COLOR", "POINT")
        for i, c in enumerate(colors):
            att.data[i].color = (*c, 1)
    for p in me.polygons:
        p.use_smooth = smooth
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


# ---------------------------------------------------------------- crystals
def crystal(base, direction, length, radius, mat, rng):
    sides = 6
    tip = min(length * 0.42, radius * rng.uniform(1.5, 2.3))
    twist = rng.uniform(0, TAU)
    jitter = [rng.uniform(0.82, 1.18) for _ in range(sides)]
    verts, faces = [], []
    for z, s in ((0.0, 0.62), (length - tip, 1.0)):
        for i in range(sides):
            a = twist + i * TAU / sides
            dz = rng.uniform(-0.03, 0.03) * length if z else 0
            verts.append(Vector((math.cos(a) * radius * s * jitter[i], math.sin(a) * radius * s * jitter[i], z + dz)))
    verts.append(Vector((rng.uniform(-.25, .25) * radius, rng.uniform(-.25, .25) * radius, length)))
    verts.append(Vector((0, 0, -radius * 0.5)))
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((i, j, sides + j, sides + i))
        faces.append((sides + i, sides + j, 2 * sides))
        faces.append((j, i, 2 * sides + 1))
    ob = make_object("crystal", verts, faces, mat)
    d = Vector(direction).normalized()
    ob.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    ob.location = base
    bev = ob.modifiers.new("bevel", "BEVEL")
    bev.width = radius * 0.09
    bev.segments = 1
    return ob


def cluster_stroke(a, b, mats, rng, step=0.17, spread=0.09, main=0.152):
    """Many crystals growing along one stroke of a letter, from a toward b."""
    a, b = V(*a), V(*b)
    run = b - a
    length = run.length
    axis = run.normalized()
    side = Vector((-axis.z, 0, axis.x))
    # a spine of larger crystals keeps the letter readable
    n = max(2, round(length / 0.42))
    for i in range(n):
        t = i / n
        p = a + run * t + side * rng.uniform(-0.025, 0.025) + Vector((0, rng.uniform(-.03, .05), 0))
        crystal(p - axis * 0.06, axis + side * rng.uniform(-.09, .09), length / n * 1.42, main * rng.uniform(.9, 1.1), mats[i % len(mats)], rng)
    # smaller ones crowding around the spine
    count = int(length / step * 2)
    for i in range(count):
        t = (i + rng.random()) / count * 0.9
        s = 1 if i % 2 else -1
        p = a + run * t + side * s * rng.uniform(0.4, 1.0) * spread + Vector((0, rng.uniform(-.17, .08), 0))
        d = axis + side * s * rng.uniform(.12, .5) + Vector((0, rng.uniform(-.42, .12), 0))
        crystal(p, d, rng.uniform(.22, .44), rng.uniform(.052, .096), mats[rng.randrange(len(mats))], rng)


def rock_shards(point, spread_dir, mats, rng, count=6, size=1.0):
    base = V(*point)
    for i in range(count):
        a = math.atan2(spread_dir[1], spread_dir[0]) + rng.uniform(-1.15, 1.15)
        d = Vector((math.cos(a), rng.uniform(-.5, .2), math.sin(a)))
        crystal(base + Vector((rng.uniform(-.07, .07), rng.uniform(-.12, .05), rng.uniform(-.06, .06))), d,
                rng.uniform(.2, .4) * size, rng.uniform(.045, .078) * size, mats[rng.randrange(len(mats))], rng)


# ---------------------------------------------------------------- vines and leaves
def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def tube(path, r0, r1, dark, lite, mat, seed=0, steps=220, sides=14):
    verts, cols, faces = [], [], []
    pts = [path(i / steps) for i in range(steps + 1)]
    normal = Vector((0, -1, 0))
    for i, p in enumerate(pts):
        t = i / steps
        tan = (pts[min(i + 1, steps)] - pts[max(i - 1, 0)]).normalized()
        normal = (normal - tan * normal.dot(tan))
        normal = normal.normalized() if normal.length > 1e-6 else tan.orthogonal().normalized()
        bi = tan.cross(normal)
        r = r0 + (r1 - r0) * t
        r *= 1 + 0.16 * noise.noise(Vector((t * 17, seed, 0)))
        if t > 0.965:
            r *= max(0.12, (1 - t) / 0.035)
        for k in range(sides):
            a = k / sides * TAU
            ridge = 0.5 + 0.5 * math.sin(a * 3 + t * 23 + seed)
            verts.append(p + (normal * math.cos(a) + bi * math.sin(a)) * r * (1 + 0.1 * ridge))
            grain = noise.noise(Vector((t * 24, math.cos(a) * 2 + seed, math.sin(a) * 2)))
            cols.append(mix(dark, lite, min(1, max(0, 0.45 * ridge + 0.75 * grain + 0.12))))
    for i in range(steps):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    faces.append(tuple(range(sides))[::-1])
    faces.append(tuple(steps * sides + k for k in range(sides)))
    return make_object("vine", verts, faces, mat, cols, True)


def leaf(base, ang, length, width, mat, tilt=0.0, bend=0.0, tone=0.0, depth=0.0):
    nu, nv = 60, 30
    a = math.radians(ang)
    ax = Vector((math.cos(a), 0, math.sin(a)))
    px = Vector((-math.sin(a), 0, math.cos(a)))
    front = Vector((0, -1, 0))
    roll = Matrix.Rotation(tilt, 3, ax)
    base = V(base[0], base[1], depth)
    verts, cols, faces = [], [], []
    for i in range(nu + 1):
        u = i / nu
        w = math.sin(math.pi * u ** 0.7) ** 0.9 * (1 - 0.12 * u) if 0 < u < 1 else 0.0
        w *= 1 + 0.09 * (((u * 11) % 1) - 0.5) * min(1, u * 3)
        for j in range(nv + 1):
            s = j / nv * 2 - 1
            vein = 1.0 if abs(((u * 5.5 - abs(s) * 1.5 + 10) % 1) - 0.5) < 0.075 and abs(s) < 0.85 else 0.0
            mid = max(0.0, 1 - abs(s) / (0.12 * (1 - u) + 0.03))
            raise_ = 0.2 * abs(s) * w + 0.17 * math.sin(math.pi * u) - 0.03 * mid - 0.012 * vein
            across = roll @ (px * (s * w * width + bend * u * u * length * 0.3))
            up = roll @ (front * raise_ * length * 0.55)
            verts.append(base + ax * (u * length) + across + up)
            tint = min(1, max(0, u * 0.7 + tone + 0.25 * noise.noise(Vector((u * 5, s * 3, ang * 0.1))) + 0.05))
            c = mix((0.006, 0.07, 0.008), (0.17, 0.46, 0.018), tint)
            c = mix(c, (0.5, 0.75, 0.12), min(1, mid * 0.85 + vein * 0.45 * (1 - abs(s))))
            cols.append(c)
    for i in range(nu):
        for j in range(nv):
            k = i * (nv + 1) + j
            faces.append((k, k + 1, k + nv + 2, k + nv + 1))
    return make_object("leaf", verts, faces, mat, cols, True)


def catmull(points):
    P = [V(*p) for p in points]
    P = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]
    n = len(P) - 3

    def f(t):
        i = min(int(t * n), n - 1)
        u = t * n - i
        p0, p1, p2, p3 = P[i:i + 4]
        return 0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (-p0 + 3 * p1 - 3 * p2 + p3) * u ** 3)
    return f


def twine(path, radius, turns, phase, depth=1.0):
    def f(t):
        p = path(t)
        tan = (path(min(1, t + .004)) - path(max(0, t - .004))).normalized()
        side = Vector((-tan.z, 0, tan.x)).normalized()
        q = phase + t * turns * TAU
        return p + side * radius * math.sin(q) + Vector((0, -radius * depth * math.cos(q), 0))
    return f


def curl(x, z, ang, reach, turns, way, y=-0.05):
    def f(t):
        px, pz = x, z
        n = 90
        for i in range(1, int(n * t) + 1):
            q = i / n
            s = math.radians(ang) + way * turns * TAU * q * q
            px += math.cos(s) * reach / n * (1 - .6 * q)
            pz += math.sin(s) * reach / n * (1 - .6 * q)
        return Vector((px, y - 0.08 * t, pz))
    return f


# ---------------------------------------------------------------- scene
def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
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
    sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 24
    sc.cycles.transmission_bounces = 24
    sc.cycles.glossy_bounces = 12
    sc.render.resolution_x = sc.render.resolution_y = RES
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"

    world = bpy.data.worlds.new("w")
    sc.world = world
    world.use_nodes = True
    N, L = world.node_tree.nodes, world.node_tree.links
    coord = N.new("ShaderNodeTexCoord")
    vor = N.new("ShaderNodeTexVoronoi"); vor.inputs["Scale"].default_value = 3.2
    L.new(coord.outputs["Generated"], vor.inputs["Vector"])
    grey = N.new("ShaderNodeRGBToBW")
    L.new(vor.outputs["Color"], grey.inputs[0])
    ramp = N.new("ShaderNodeValToRGB")
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.28, (0.012, 0.008, 0.02, 1)
    e[1].position, e[1].color = 0.82, (1.5, 1.35, 1.6, 1)
    mid = ramp.color_ramp.elements.new(0.55); mid.color = (0.14, 0.1, 0.2, 1)
    L.new(grey.outputs[0], ramp.inputs[0])
    L.new(ramp.outputs[0], N["Background"].inputs["Color"])
    N["Background"].inputs["Strength"].default_value = 0.62

    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.8
    cam = bpy.data.objects.new("cam", cam_data)
    cam.location = (0, -10, 0)
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.collection.objects.link(cam)
    sc.camera = cam

    def lamp(loc, energy, size, color):
        d = bpy.data.lights.new("l", "AREA")
        d.energy, d.size, d.color = energy, size, color
        o = bpy.data.objects.new("l", d)
        o.location = loc
        o.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)

    lamp((-2.6, -3.0, 2.6), 130, 1.4, (1.0, 0.96, 0.92))
    lamp((3.0, -2.2, 0.4), 45, 1.6, (0.75, 0.82, 1.0))
    lamp((1.8, 1.6, 1.8), 120, 0.7, (1.0, 0.65, 1.0))
    lamp((-1.8, 1.4, -1.6), 90, 0.9, (0.55, 0.45, 1.0))
    lamp((0.2, -2.4, -2.6), 25, 1.0, (1.0, 0.8, 0.9))


def mats():
    return dict(
        crystals=[crystal_mat("amethyst", (0.025, 0.0, 0.1), (0.8, 0.035, 0.66), 0.11),
                  crystal_mat("magenta", (0.12, 0.0, 0.13), (0.98, 0.1, 0.74), 0.17),
                  crystal_mat("violet", (0.012, 0.002, 0.14), (0.36, 0.05, 0.85), 0.09)],
        vine=paint_mat("vine", 0.6, 28, 0.55),
        leaf=paint_mat("leaf", 0.42, 40, 0.18, 0.04))


BARK = ((0.018, 0.008, 0.002), (0.2, 0.1, 0.022))
STEM = ((0.006, 0.03, 0.002), (0.13, 0.27, 0.025))
YOUNG = ((0.03, 0.09, 0.004), (0.32, 0.52, 0.04))


def build_M(m):
    rng = random.Random(11)
    C = m["crystals"]
    cluster_stroke((-.8, -.9), (-.72, .84), C, rng)
    cluster_stroke((-.72, .84), (.0, -.16), C, rng, main=.142, spread=.075)
    cluster_stroke((.72, .84), (.0, -.16), C, rng, main=.142, spread=.075)
    cluster_stroke((.8, -.9), (.72, .84), C, rng)
    rock_shards((-.82, -.86), (-.85, .35), C, rng, 6, 1.05)
    rock_shards((.82, -.86), (.85, .35), C, rng, 6, 1.05)


def build_H(m):
    V_, L_ = m["vine"], m["leaf"]
    left = catmull([(-.56, -.96), (-.72, -.46), (-.6, 0), (-.54, .46), (-.68, .88)])
    right = catmull([(.68, -.88), (.54, -.46), (.6, 0), (.72, .46), (.56, .96)])
    bar = catmull([(-.62, -.07), (-.3, .09), (0, 0), (.3, -.09), (.62, .07)])
    for n, (p, turns) in enumerate(((left, 2.4), (right, 2.4), (bar, 1.7))):
        tube(twine(p, .062, turns, n), .082, .06, *BARK, V_, n)
        tube(twine(p, .072, turns, n + 2.1), .064, .066, *STEM, V_, n + 3)
        tube(twine(p, .09, turns * 1.2, n + 4.2), .032, .028, *YOUNG, V_, n + 6)
    for i, (x, z, a, way) in enumerate(((-.68, .86, 112, 1), (.68, -.86, -68, 1), (-.56, -.94, 250, -1), (.56, .94, 70, -1))):
        tube(curl(x, z, a, .95, 1.2, way), .052, .008, *STEM, V_, 20 + i)
        tube(curl(x, z, a - way * 36, .56, 1.3, -way, -.1), .022, .006, *YOUNG, V_, 30 + i)
    spots = [(-.68, .6, 152, .46, .16), (-.55, .74, 48, .3, .24), (-.7, .2, 196, .4, .02), (-.54, .34, 18, .26, .2),
             (-.64, -.38, 214, .52, .04), (-.56, -.62, -28, .32, .14), (.68, -.6, -28, .46, .06), (.55, -.74, 228, .3, .12),
             (.7, -.2, 16, .4, .14), (.54, -.34, 198, .26, .02), (.64, .38, 34, .52, .18), (.56, .62, 152, .32, .1),
             (-.2, .1, 104, .36, .2), (.06, -.02, -76, .38, .06), (.28, -.1, 62, .26, .16)]
    for i, (x, z, a, ln, tone) in enumerate(spots):
        leaf((x, z), a, ln, ln * .34, L_, tilt=(.35 if i % 2 else -.35), bend=(.4 if i % 3 else -.4), tone=tone, depth=-.12 - .006 * i)


def build_D(m):
    rng = random.Random(5)
    C, V_, L_ = m["crystals"], m["vine"], m["leaf"]
    outline = [(-.62, .8), (-.16, .81), (.26, .66), (.56, .36), (.66, 0), (.56, -.36), (.26, -.66), (-.16, -.81), (-.62, -.8)]
    cluster_stroke((-.65, -.95), (-.65, .93), C, rng, main=.165, spread=.075)
    for a, b in zip(outline, outline[1:]):
        cluster_stroke(a, b, C, rng, step=.17, spread=.062, main=.14)
    rock_shards((-.68, -.88), (-.8, -.3), C, rng, 4, .85)
    bowl = catmull(outline)
    spine = catmull([(-.65, -.86), (-.67, -.3), (-.63, .3), (-.65, .84)])
    tube(twine(spine, .23, 1.6, .6, 1.3), .046, .032, *BARK, V_, 1)
    tube(twine(bowl, .215, 2.4, 2.4, 1.3), .046, .02, *STEM, V_, 2)
    tube(curl(.6, -.58, -30, .8, 1.25, -1, -.24), .026, .006, *STEM, V_, 4)
    tube(curl(-.64, .92, 128, .7, 1.2, 1, -.24), .026, .006, *STEM, V_, 5)
    for i, (x, z, a, ln, tone) in enumerate(((-.74, -.74, 222, .5, .02), (-.82, -.36, 178, .34, .12), (.42, .72, 50, .46, .18),
                                             (.78, .3, 6, .32, .08), (.46, -.7, -52, .36, .05), (-.78, .46, 156, .32, .16))):
        leaf((x, z), a, ln, ln * .36, L_, tilt=(.35 if i % 2 else -.35), bend=(-.4 if i % 2 else .4), tone=tone, depth=-.32 - .008 * i)


def build_g(m):
    rng = random.Random(21)
    C = m["crystals"]
    for i, (ang, ln, r, x) in enumerate(((90, 1.75, .3, 0), (118, 1.3, .23, -.18), (62, 1.35, .24, .2), (146, .95, .17, -.34),
                                         (35, .9, .17, .36), (102, .85, .17, -.05), (74, .75, .15, .1), (168, .55, .12, -.4), (12, .55, .12, .42))):
        a = math.radians(ang)
        crystal(Vector((x, -.04 * i, -.78)), (math.cos(a), -.18 - .04 * i, math.sin(a)), ln, r, C[i % 3], rng)


def build_l(m):
    V_, L_ = m["vine"], m["leaf"]
    tube(catmull([(-.8, -1.0), (-.52, -.72), (-.36, -.46)]), .07, .045, *STEM, V_, 3)
    leaf((-.42, -.56), 50, 1.65, .55, L_, tilt=.25, bend=-.25, tone=.14)
    leaf((-.48, -.66), 2, .95, .33, L_, tilt=-.3, bend=.4, tone=0, depth=.08)
    tube(curl(-.55, -.75, 165, .8, 1.2, -1, -.1), .035, .007, *STEM, V_, 4)


def build_b(m):
    V_, L_ = m["vine"], m["leaf"]
    y = lambda x: -.06 + .1 * (x / 1.2) ** 2
    pts = [(x / 10, y(x / 10)) for x in (-12, -8, -4, 0, 4, 8, 12)]
    p = catmull(pts)
    tube(twine(p, .035, 3.2, 0), .05, .05, *BARK, V_, 1)
    tube(twine(p, .042, 3.2, math.pi), .032, .032, *STEM, V_, 2)
    for i, (x, a, ln, tone) in enumerate(((-.9, 222, .3, 0), (-.56, -68, .24, .1), (-.2, 248, .22, 0), (.22, -56, .23, .12), (.58, -112, .25, .02), (.94, -40, .32, .06))):
        leaf((x, y(x)), a, ln, ln * .36, L_, tilt=(.3 if i % 2 else -.3), bend=(-.5 if x < 0 else .5), tone=tone, depth=-.09)
    tube(curl(-1.18, y(-1.2), 150, .62, 1.35, -1), .03, .006, *STEM, V_, 6)
    tube(curl(1.18, y(1.2), 30, .62, 1.35, 1), .03, .006, *STEM, V_, 7)

def build_p(m):
    V_ = m["vine"]
    leather = paint_mat("leather", 0.5, 22, 0.7)
    gold = paint_mat("gold", 0.24)
    gold.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = 1.0
    # (height, radius) profile of a drawstring pouch, bottom to ruffled mouth
    prof = [(-.9, .02), (-.88, .38), (-.78, .66), (-.55, .82), (-.25, .83), (.05, .68), (.27, .43), (.38, .27), (.45, .25), (.55, .37), (.72, .52), (.8, .5)]
    shape = catmull([(r, h) for h, r in prof])
    rings, sides = 90, 96
    verts, cols, faces = [], [], []
    for i in range(rings + 1):
        p = shape(i / rings)
        r, h = max(0.01, p.x), p.z
        for k in range(sides):
            a = k / sides * TAU
            gather = math.exp(-((h - .42) / .24) ** 2)
            fold = 1 + gather * .17 * math.sin(a * 11) + (.1 * math.sin(a * 7 + 1) if h > .55 else 0)
            lump = 1 + .06 * noise.noise(Vector((math.cos(a) * 2, math.sin(a) * 2, h * 2.5)))
            lift = .05 * math.sin(a * 7 + 1) if h > .6 else 0
            verts.append(Vector((math.cos(a) * r * fold * lump, math.sin(a) * r * fold * lump * .72, h + lift)))
            g = min(1, max(0, .5 + .8 * noise.noise(Vector((math.cos(a) * 3, math.sin(a) * 3, h * 4))) + .18 * math.sin(a * 11) * gather))
            cols.append(mix((0.05, 0.018, 0.005), (0.36, 0.16, 0.04), g))
    for i in range(rings):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    make_object("bag", verts, faces, leather, cols, True)
    G = ((0.75, 0.42, 0.05), (1.0, 0.72, 0.2))
    for n, z in enumerate((.36, .47)):
        ring = lambda t, z=z, n=n: Vector((math.cos(t * TAU + n) * .3, math.sin(t * TAU + n) * .23, z + .018 * math.sin(t * TAU * 2 + n)))
        tube(ring, .042, .042, *G, gold, n, 160)
    for n, x in enumerate((-.2, .16)):
        tail = catmull_y([(x * .6, -.24, .4), (x * 1.4, -.62, .16), (x * 2.1, -.7, -.18), (x * 2.4, -.7, -.4)])
        tube(tail, .032, .024, *G, gold, 3 + n, 80)
        crystal(tail(1.0) + Vector((0, -.02, .02)), (x * .4, -.2, -1), .24, .075, m["crystals"][n], random.Random(n))


def catmull_y(points):
    flat = catmull([(p[0], p[2]) for p in points])
    deep = catmull([(p[1], p[2]) for p in points])
    return lambda t: Vector((flat(t).x, deep(t).x, flat(t).z))


def build_c(m):
    rng = random.Random(8)
    crystal(Vector((-.42, 0, -.78)), (.48, -.2, 1), 1.9, .36, m["crystals"][1], rng)


def build_f(m):
    leaf((-.82, -.7), 42, 2.25, .74, m["leaf"], tilt=.3, bend=-.2, tone=.2)
    tube(catmull([(-1.0, -.95), (-.9, -.82), (-.78, -.66)]), .06, .045, *STEM, m["vine"], 2)


# ---------------------------------------------------------------- bold letters, readable small
def solid(mats_):
    """Deep, saturated stone with strong light and dark faces, so it reads rich when tiny."""
    shades = (((0.018, 0.0, 0.05), (0.62, 0.0, 0.42)), ((0.09, 0.0, 0.07), (0.95, 0.012, 0.55)),
              ((0.01, 0.0, 0.07), (0.28, 0.0, 0.6)))
    for m, (deep, bright) in zip(mats_, shades):
        nodes = m.node_tree.nodes
        ramp = next(n for n in nodes if n.type == "VALTORGB")
        e = ramp.color_ramp.elements
        e[0].position, e[0].color = 0.34, (*deep, 1)
        e[1].position, e[1].color = 0.8, (*bright, 1)
        b = nodes["Principled BSDF"]
        b.inputs["Transmission Weight"].default_value = 0.12
        b.inputs["Emission Strength"].default_value = 0.22
        b.inputs["Roughness"].default_value = 0.16
        b.inputs["Coat Weight"].default_value = 0.25
    return mats_


def moody():
    """Dimmer surroundings and a hard key light: darker darks, brighter edges."""
    sc = bpy.context.scene
    sc.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.16
    for o in sc.collection.objects:
        if o.type == "LIGHT":
            o.data.energy *= 1.35 if o.location.x < 0 and o.location.z > 0 else 0.6

def stroke_bold(a, b, C, rng, r=0.215):
    a, b = V(*a), V(*b)
    run = b - a
    axis = run.normalized()
    side = Vector((-axis.z, 0, axis.x))
    n = max(2, round(run.length / 0.55))
    for i in range(n):
        p = a + run * (i / n) + side * rng.uniform(-.015, .015)
        crystal(p - axis * 0.08, axis + side * rng.uniform(-.05, .05), run.length / n * 1.5, r * rng.uniform(.95, 1.06), C[i % 2], rng)
    for i in range(n):
        s = 1 if i % 2 else -1
        p = a + run * ((i + .5) / n) + side * s * .09 + Vector((0, -.16, 0))
        crystal(p, axis + side * s * .22 + Vector((0, -.25, 0)), rng.uniform(.34, .46), r * .55, C[(i + 1) % 2], rng)


def build_N(m):
    moody()
    rng = random.Random(3)
    C = solid(m["crystals"])
    stroke_bold((-.78, -.9), (-.72, .82), C, rng)
    stroke_bold((-.72, .82), (0, -.2), C, rng, .19)
    stroke_bold((.72, .82), (0, -.2), C, rng, .19)
    stroke_bold((.78, -.9), (.72, .82), C, rng)


def build_I(m):
    moody()
    V_, L_ = m["vine"], m["leaf"]
    bright = ((0.008, 0.05, 0.001), (0.16, 0.55, 0.004))
    left = catmull([(-.62, -.92), (-.68, -.44), (-.64, 0), (-.6, .44), (-.66, .88)])
    right = catmull([(.66, -.88), (.6, -.44), (.64, 0), (.68, .44), (.62, .92)])
    bar = catmull([(-.64, -.04), (-.3, .06), (0, 0), (.3, -.06), (.64, .04)])
    for n, p in enumerate((left, right, bar)):
        tube(twine(p, .075, 1.6, n), .135, .115, *BARK, V_, n)
        tube(twine(p, .09, 1.6, n + math.pi), .125, .115, *bright, V_, n + 3)
    for i, (x, z, a, ln, tone) in enumerate(((-.72, .72, 150, .56, .3), (.72, .72, 34, .56, .34), (-.74, -.62, 214, .56, .18),
                                             (.74, -.62, -34, .56, .22), (-.54, .6, 46, .42, .36), (.54, -.52, 226, .42, .28), (0, .02, 66, .4, .34))):
        leaf((x, z), a, ln, ln * .42, L_, tilt=(.25 if i % 2 else -.25), bend=(.3 if i % 2 else -.3), tone=tone, depth=-.2 - .008 * i)


def build_E(m):
    moody()
    rng = random.Random(5)
    C, V_, L_ = solid(m["crystals"]), m["vine"], m["leaf"]
    bright = ((0.008, 0.05, 0.001), (0.18, 0.58, 0.004))
    outline = [(-.62, .82), (-.04, .82), (.42, .66), (.67, .32), (.72, 0), (.67, -.32), (.42, -.66), (-.04, -.82), (-.62, -.82)]
    # straight spine, then one smooth bowl of crystals laid nose to tail
    for i, (z0, z1) in enumerate(((-1.0, -.24), (-.34, .42), (.32, 1.0))):
        crystal(V(-.64, z0, -.05), (0, 0, 1), z1 - z0 + .06, .235, C[i % 2], rng)
    bowl = catmull([(-.58, .76), (-.04, .8), (.42, .62), (.68, .24), (.68, -.24), (.42, -.62), (-.04, -.8), (-.58, -.76)])
    for i in range(7):
        p, q = bowl(i / 7), bowl((i + 1) / 7)
        d = (q - p).normalized()
        crystal(p - d * .07, d, (q - p).length * 1.42, .2, C[(i + 1) % 2], rng)
    tube(twine(bowl, .15, 1.5, 2.0, 1.7), .06, .038, *bright, V_, 2)
    tube(twine(catmull([(-.66, -.86), (-.66, 0), (-.66, .86)]), .22, 1.1, .8, 1.35), .062, .048, *bright, V_, 1)
    for i, (x, z, a, ln, tone) in enumerate(((-.76, -.76, 222, .54, .22), (.46, .72, 52, .52, .34), (.76, -.34, -18, .42, .26), (-.8, .54, 156, .42, .3))):
        leaf((x, z), a, ln, ln * .42, L_, tilt=(.25 if i % 2 else -.25), bend=(-.3 if i % 2 else .3), tone=tone, depth=-.34 - .008 * i)

def build_q(m):
    moody()
    gold = paint_mat("gold", 0.22, glow=0.12)
    gold.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = 0.85
    leather = paint_mat("leather", 0.34, 16, 0.35, 0.06)
    prof = [(-.95, .02), (-.93, .46), (-.8, .78), (-.55, .9), (-.28, .84), (-.04, .6), (.12, .34), (.2, .24), (.28, .24), (.4, .44), (.52, .56)]
    shape = catmull([(r, h) for h, r in prof])
    rings, sides = 70, 80
    verts, cols, faces = [], [], []
    for i in range(rings + 1):
        p = shape(i / rings)
        r, h = max(.01, p.x), p.z
        for k in range(sides):
            a = k / sides * TAU
            gather = math.exp(-((h - .26) / .2) ** 2)
            fold = 1 + gather * .14 * math.sin(a * 9) + (.12 * math.sin(a * 6) if h > .36 else 0)
            verts.append(Vector((math.cos(a) * r * fold, math.sin(a) * r * fold * .75, h)))
            g = min(1, max(0, .62 + .25 * math.sin(a * 9) * gather + .35 * (h + .3)))
            cols.append(mix((0.09, 0.002, 0.0), (0.72, 0.035, 0.0), g))
    for i in range(rings):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    make_object("pouch", verts, faces, leather, cols, True)
    G = ((1.0, 0.5, 0.0), (1.0, 0.78, 0.06))
    ring = lambda t: Vector((math.cos(t * TAU) * .33, math.sin(t * TAU) * .26, .22))
    tube(ring, .1, .1, *G, gold, 1, 120)

    def coin(x, z, y, tilt, lean, r=.27):
        n = 48
        vs, cs, fs = [], [], []
        turn = Matrix.Rotation(tilt, 3, "Y") @ Matrix.Rotation(lean, 3, "X")
        for depth in (-.05, .05):
            for k in range(n):
                a = k / n * TAU
                vs.append(Vector((x, y, z)) + turn @ Vector((math.cos(a) * r, depth, math.sin(a) * r)))
                cs.append((1.0, 0.66, 0.02))
        for k in range(n):
            j = (k + 1) % n
            fs.append((k, j, n + j, n + k))
        fs.append(tuple(range(n)))
        fs.append(tuple(range(2 * n - 1, n - 1, -1)))
        make_object("coin", vs, fs, gold, cs)
        rim_ = lambda t: Vector((x, y, z)) + turn @ Vector((math.cos(t * TAU) * r * .74, -.06, math.sin(t * TAU) * r * .74))
        tube(rim_, .028, .028, (1.0, 0.8, 0.15), (1.0, 0.9, 0.35), gold, 2, 80)

    coin(-.26, .66, .05, .3, -.2)
    coin(.3, .64, .1, -.45, -.1)
    coin(.02, .8, -.02, .05, -.25, .3)
    coin(.34, -.5, -.82, -.25, 0, .36)


for letter in WHICH:
    setup()
    {"M": build_M, "H": build_H, "D": build_D, "g": build_g, "l": build_l, "b": build_b, "p": build_p, "c": build_c, "f": build_f, "N": build_N, "I": build_I, "E": build_E, "q": build_q}[letter](mats())
    bpy.context.scene.render.filepath = OUT + "/" + letter + ".png"
    bpy.ops.render.render(write_still=True)
    print("RENDERED", letter)
