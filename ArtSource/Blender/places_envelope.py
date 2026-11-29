# The mailbox cell as a letter, like the mail mark on the game's map, on the same materials
# and studio as places_real.py.
# blender --background --factory-startup --python places_envelope.py -- <out> <res> <samples> <names>
import os

src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "places_real.py"), encoding="utf-8").read()
exec(src.split("for name in WHICH:")[0])
render = "for name in WHICH:" + src.split("for name in WHICH:")[1]

W, H = 1.2, 0.8  # half width and half height of the letter


def letter(seal):
    paper = surface((0.93, 0.78, 0.47), 0.62, 0, 0.08, 0.86, 3.5, 0.12)
    flap = surface((0.98, 0.86, 0.58), 0.55, 0, 0.1, 0.88, 3.5, 0.12)
    fold = surface((0.45, 0.28, 0.09), 0.7, 0, 0, 0.8, 6, 0.1)
    outline = [(-W, -H), (W, -H), (W, H), (-W, H)]
    prism(outline, 0.2, paper, 0.0, 0.045)
    # the two lower folds running in to the middle
    for s in (-1, 1):
        prism([(s * (W - 0.03), -H + 0.03), (s * 0.06, -0.02), (s * (W - 0.03), H - 0.1)][::s], 0.035, paper, -0.108, 0.014)
        tube([(s * (W - 0.04), -0.1, -H + 0.05), (s * 0.1, -0.13, -0.04)], 0.018, fold, 8)
    prism([(-W + 0.04, -H + 0.02), (W - 0.04, -H + 0.02), (0.0, 0.04)], 0.05, paper, -0.125, 0.018)
    tube([(-W + 0.06, -0.155, -H + 0.04), (0.0, -0.158, 0.05), (W - 0.06, -0.155, -H + 0.04)], 0.018, fold, 8, 1)
    # the flap closed over the top
    tip = -0.2
    prism([(-W, H), (0.0, tip), (W, H)], 0.07, flap, -0.17, 0.025)
    tube([(-W + 0.02, -0.21, H - 0.03), (0.0, -0.215, tip + 0.02), (W - 0.02, -0.21, H - 0.03)], 0.022, fold, 8, 1)
    tube([(x, -0.11, z) for x, z in outline + [outline[0]]], 0.026, fold, 8, 1, 1.0, 40)
    if seal:
        wax = surface((0.55, 0.012, 0.008), 0.28, 0, 0.5, 0.65, 4, 0.2)
        c = V(0.0, -0.22, tip + 0.1)
        lathe([(0.36, -0.02), (0.39, 0.03), (0.34, 0.09), (0.27, 0.1), (0.24, 0.07), (0.0, 0.075)], wax, c, (0, -1, 0), 22, 60)
        gold = GOLD()
        torus(c + V(0, -0.09, 0), 0.17, 0.022, gold)
        for i in range(8):
            a = i / 8 * TAU
            ln = 0.16 if i % 2 == 0 else 0.1
            tube([c + V(0, -0.095, 0), c + V(math.cos(a) * ln, -0.095, math.sin(a) * ln)], [0.035, 0.002], gold, 4, 6, 0.6, 20)


def mail_sealed():
    with group((0, 0, 0), -13):
        letter(True)


def mail_plain():
    with group((0, 0, 0), -13):
        letter(False)


exec(render)
