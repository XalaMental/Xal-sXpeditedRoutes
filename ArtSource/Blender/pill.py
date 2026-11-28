import bpy, math, sys
from mathutils import Vector

OUT = sys.argv[sys.argv.index("--") + 1]
HALF, R = 0.5, 0.44                      # straight half-length and end radius of the pill


def reset(resx, resy, width):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 96
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = resx, resy
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.5, 0.5, 0.5, 1)
    bg.inputs["Strength"].default_value = 0.55
    cd = bpy.data.cameras.new("c"); cd.type = "ORTHO"; cd.ortho_scale = width
    c = bpy.data.objects.new("c", cd); c.location = (0, -8, 0); c.rotation_euler = (math.radians(90), 0, 0)
    sc.collection.objects.link(c); sc.camera = c
    for loc, e, size in (((-1.6, -2.2, 2.0), 55, 0.9), ((2.0, -2.5, -0.6), 14, 1.5), ((0.4, -1.2, 1.6), 10, 0.4)):
        d = bpy.data.lights.new("l", "AREA"); d.energy, d.size = e, size
        o = bpy.data.objects.new("l", d); o.location = loc
        o.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)
    return sc


def mat(value, rough, metal=0.0, coat=0.0):
    m = bpy.data.materials.new("m"); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (value, value, value, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    return m


def mesh(verts, faces, material):
    me = bpy.data.meshes.new("m"); me.from_pydata(verts, [], faces); me.update()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(material)
    o = bpy.data.objects.new("o", me); bpy.context.collection.objects.link(o)
    return o


def stadium(t, half, r):
    """Point and outward direction at t (0..1) around a pill outline in the X/Z picture plane."""
    arc, line = math.pi * r, 2 * half
    d = t * (2 * arc + 2 * line)
    if d < line:
        return Vector((-half + d, 0, -r)), Vector((0, 0, -1))
    d -= line
    if d < arc:
        a = -math.pi / 2 + d / r
        n = Vector((math.cos(a), 0, math.sin(a)))
        return Vector((half, 0, 0)) + n * r, n
    d -= arc
    if d < line:
        return Vector((half - d, 0, r)), Vector((0, 0, 1))
    d -= line
    a = math.pi / 2 + d / r
    n = Vector((math.cos(a), 0, math.sin(a)))
    return Vector((-half, 0, 0)) + n * r, n


def rim(material, r, tube):
    N, S = 240, 24
    verts, faces = [], []
    for i in range(N):
        p, n = stadium(i / N, HALF, r)
        for k in range(S):
            a = k / S * math.tau
            verts.append(p + n * math.cos(a) * tube + Vector((0, math.sin(a) * tube, 0)))
    for i in range(N):
        for k in range(S):
            j, m = (k + 1) % S, (i + 1) % N
            faces.append((i * S + k, m * S + k, m * S + j, i * S + j))
    mesh(verts, faces, material)


def cushion(material, r, depth):
    """The inside of the pill: gently domed, so light rolls across it."""
    N, rings = 240, 20
    verts, faces = [], []
    for j in range(rings):
        s = 1 - j / rings
        for i in range(N):
            p, n = stadium(i / N, HALF, r)
            core = Vector((max(-HALF, min(HALF, p.x)), 0, 0))
            q = core + (p - core) * s
            verts.append(q + Vector((0, -depth * math.sqrt(max(0, 1 - s ** 4)), 0)))
    for j in range(rings - 1):
        for i in range(N):
            m = (i + 1) % N
            faces.append((j * N + i, j * N + m, (j + 1) * N + m, (j + 1) * N + i))
    faces.append(tuple((rings - 1) * N + i for i in range(N)))
    mesh(verts, faces, material)


def render(name):
    bpy.context.scene.render.filepath = OUT + "/" + name + ".png"
    bpy.ops.render.render(write_still=True)
    print("RENDERED", name)


reset(256, 128, 2.2)
rim(mat(0.8, 0.28, 0.35, 0.3), R, 0.075)
render("PillRim")

reset(256, 128, 2.2)
cushion(mat(0.85, 0.35, 0.0, 0.5), R - 0.04, 0.12)
render("PillFill")

reset(128, 128, 1.1)
bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, radius=0.43)
ball = bpy.context.object
ball.scale = (1, 0.6, 1)
bpy.ops.object.shade_smooth()
ball.data.materials.append(mat(0.88, 0.22, 0.1, 0.6))
render("PillKnob")
