# The food and drink cell: the bread, cheese and apple of places_vendors.py, richer, with a
# drink behind them.
# blender --background --factory-startup --python places_food.py -- <out> <res> <samples> <names>
import os

src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "places_real.py"), encoding="utf-8").read()
exec(src.split("for name in WHICH:")[0])
render = "for name in WHICH:" + src.split("for name in WHICH:")[1]


def bread():
    crust = surface((0.66, 0.28, 0.035), 0.42, 0, 0.3, 0.42, 3.2, 0.55)
    crumb = surface((0.98, 0.76, 0.4), 0.75, 0, 0, 0.78, 11, 0.45)
    seared = surface((0.2, 0.055, 0.006), 0.5, 0, 0.2, 0.7, 8, 0.3)
    with group((-0.08, 0.2, 0.26), -14):
        ball((0, 0, 0), 0.62, crust, (1.75, 0.92, 0.94))
        for x in (-0.55, -0.02, 0.5):
            line = [(x - 0.2, -0.4, 0.43), (x, -0.56, 0.36), (x + 0.24, -0.5, 0.14)]
            tube([(a, b + 0.025, c) for a, b, c in line], [0.016, 0.115, 0.016], seared, 10, 14, 0.7)
            tube([(a, b - 0.012, c) for a, b, c in line], [0.01, 0.075, 0.01], crumb, 10, 14, 0.7)
        rng = random.Random(21)
        flour = surface((0.95, 0.9, 0.74), 0.9)
        for _ in range(70):
            a, e = rng.uniform(-2.7, -0.4), rng.uniform(0.25, 1.15)
            ball((math.cos(e) * math.cos(a) * 1.087, math.cos(e) * math.sin(a) * 0.575, math.sin(e) * 0.588), rng.uniform(0.008, 0.019), flour, (1, 0.6, 0.7), 0, 8)


def cheese():
    body = surface((1.0, 0.58, 0.02), 0.34, 0, 0.35, 0.8, 4, 0.18)
    rind = surface((0.82, 0.22, 0.004), 0.3, 0, 0.5, 0.75, 6, 0.1)
    hole = surface((0.55, 0.25, 0.004), 0.55)
    with group((-0.46, -0.52, -0.62), 4):
        prism([(-0.62, -0.38), (0.68, -0.38), (0.68, 0.06), (-0.62, 0.42)], 0.55, body, 0, 0.05)
        tube([(-0.62, 0.0, 0.425), (0.68, 0.0, 0.065)], 0.045, rind, 10, 2, 5.6)
        tube([(0.685, 0.0, -0.37), (0.685, 0.0, 0.06)], 0.04, rind, 10, 2, 6.4)
        for x, z, r in ((-0.36, -0.1, 0.12), (0.08, -0.2, 0.08), (0.42, -0.08, 0.1), (-0.05, 0.08, 0.055), (-0.46, 0.2, 0.055), (0.26, -0.27, 0.035), (-0.2, -0.29, 0.045)):
            torus((x, -0.277, z), r, 0.014, rind, (0, 1, 0), 32)
            ball((x, -0.272, z), r, hole, (1, 0.14, 1))


def apple():
    red = surface((0.62, 0.012, 0.008), 0.18, 0, 0.7, 0.5, 3, 0.04)
    with group((0.64, -0.55, -0.58), -8):
        lathe([(0.0, -0.4), (0.18, -0.46), (0.36, -0.34), (0.47, -0.06), (0.45, 0.18), (0.32, 0.36), (0.16, 0.4), (0.0, 0.3)], red, seg=56, smooth=70)
        tube([(0.0, 0, 0.3), (0.03, 0, 0.48), (0.12, 0, 0.6)], [0.035, 0.028, 0.022], DARKWOOD(), 8)
        leaf((0.07, -0.02, 0.5), (0.5, -0.1, 0.66), 0.14, surface((0.04, 0.3, 0.02), 0.4, 0, 0.3, 0.7, 8))


def bottle(at, s):
    body = crystal((0.006, 0.17, 0.045), 0.12, 0.06, 0.0, 0.35)
    cork = wood((0.2, 0.09, 0.025), (0.5, 0.28, 0.1), 2.0, 0.8)
    with group(at, -9, 0, 0, s):
        lathe([(0.0, -0.95), (0.38, -0.93), (0.42, -0.84), (0.42, 0.18), (0.36, 0.36), (0.17, 0.55), (0.14, 0.92), (0.17, 0.95), (0.17, 1.02), (0.0, 1.02)], body, seg=56, smooth=55)
        lathe([(0.1, 0.98), (0.125, 1.12), (0.135, 1.2), (0.0, 1.22)], cork, seg=32)
        torus((0, 0, 0.9), 0.155, 0.028, GOLD(), (0, 0, 1), 40)
        lathe([(0.43, -0.5), (0.432, 0.04), (0.425, 0.06)], surface((0.9, 0.76, 0.46), 0.7, 0, 0, 0.85, 6), seg=56)
        for z in (-0.5, 0.05):
            torus((0, 0, z), 0.432, 0.016, GOLD(), (0, 0, 1), 56)
        torus((0, -0.435, -0.22), 0.13, 0.024, GOLD(), (0, 1, 0), 32)
        gemstone((0, -0.445, -0.22), 0.075, crystal((0.55, 0.01, 0.02), 0.5), 0.55, 8, (0, -1, 0))


def board():
    top = wood((0.09, 0.032, 0.008), (0.33, 0.15, 0.04), 1.0, 0.42, "X")
    box((0.0, -0.22, -1.09), (2.5, 1.3, 0.17), top, 0.07)
    for x in (-1.12, 1.12):
        box((x, -0.22, -1.09), (0.14, 1.34, 0.2), GOLD(), 0.04)


def food_bottle():
    bottle((-0.86, 0.62, 0.22), 1.0)
    bread()
    cheese()
    apple()


def food_board():
    bottle((-0.86, 0.62, 0.22), 1.0)
    bread()
    cheese()
    apple()
    board()


exec(render)
