"""Renders piece pictures for the flat board: python render_flat.py <wood|royal|stone> <out dir> <size> <samples> [letters]

The turned pieces are modelled here, stout and with large heads so that they can
be told apart on a phone. The knight is from Staunton-Pieces (MIT). Same MODELS
and FONT variables as render_3d.py of the 3D boards.
"""
import math, os, sys
look, out, size, samples = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
only = sys.argv[5] if len(sys.argv) > 5 else 'PRNBQK'
here = os.path.dirname(os.path.abspath(__file__))
sys.argv[3:] = []
sys.path[:0] = [os.path.join(here, d) for d in ('../3d-boards', '../boards3d')]
import render_3d as r3
import bpy
import bmesh
from mathutils import Vector
from PIL import Image, ImageFilter

scene = r3.scene
TILT = math.radians(17)

# Outlines from the foot up, as (radius, height). A None starts a sharp edge.
FOOT = [(.0, .0), (.355, .0), None, (.36, .015), (.36, .07), (.345, .09), None, (.325, .095), (.335, .12), (.325, .155), (.285, .175), None, (.27, .18)]


def foot(k):
    return [p and (p[0] * k, p[1]) for p in FOOT]


BODY = {
    'P': foot(.86) + [(.20, .24), (.135, .33), (.115, .40), None, (.19, .415), (.205, .435), (.19, .455), None, (.12, .465)]
         + [(.185 * math.cos(a), .615 + .185 * math.sin(a)) for a in [math.radians(d) for d in (-52, -30, -10, 10, 30, 50, 70, 90)]],
    'R': foot(.97) + [(.225, .25), (.19, .36), (.18, .47), (.185, .52), None, (.25, .535), (.26, .555), (.25, .575), None, (.225, .58),
                      (.245, .62), None, (.275, .63), (.28, .80), None, (.20, .80), None, (.19, .745), (.0, .745)],
    'B': foot(.95) + [(.205, .26), (.145, .37), (.118, .48), None, (.215, .50), (.235, .52), (.215, .54), None, (.135, .545), (.165, .565), (.15, .585), None, (.115, .59),
                      (.17, .635), (.198, .70), (.19, .77), (.145, .85), (.08, .915), (.045, .935), None,
                      (.058, .95), (.066, .975), (.055, 1.0), (.0, 1.02)],
    'Q': foot(1.02) + [(.225, .27), (.16, .40), (.128, .54), None, (.235, .56), (.255, .58), (.235, .60), None, (.145, .605), (.175, .625), (.155, .645), None, (.13, .65),
                       (.15, .72), (.195, .80), (.262, .885), None, (.225, .885), (.17, .87), None, (.15, .90), (.09, .935), None,
                       (.06, .945), (.082, .975), (.08, 1.01), (.05, 1.04), (.0, 1.047)],
    'K': foot(1.02) + [(.23, .27), (.165, .40), (.135, .54), None, (.24, .56), (.26, .58), (.24, .60), None, (.15, .605), (.18, .625), (.16, .645), None, (.135, .65),
                       (.165, .74), (.225, .85), None, (.235, .86), (.235, .885), None, (.21, .89), (.13, .93), (.055, .95), None, (.0, .95)],
}
SEGMENTS = 128
WIDE = 1.12


def smooth(points):
    """A soft curve through each run of points between sharp edges."""
    runs, run = [], []
    for p in points + [None]:
        if p is None:
            runs.append(run)
            run = [run[-1]]
        else:
            run.append(p)
    line = [runs[0][0]]
    for run in runs:
        for i in range(len(run) - 1):
            a, b, c, d = run[max(i - 1, 0)], run[i], run[i + 1], run[min(i + 2, len(run) - 1)]
            for s in range(1, 9):
                t = s / 8
                line.append(tuple(max(.5 * (2 * b[k] + (c[k] - a[k]) * t + (2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) * t * t
                                            + (3 * b[k] - a[k] - 3 * c[k] + d[k]) * t ** 3), 0) for k in (0, 1)))
    return line


def turned(letter):
    line = smooth(BODY[letter])
    v, f = [], []
    for r, z in line:
        for s in range(SEGMENTS):
            a = 2 * math.pi * s / SEGMENTS
            v.append((max(r * WIDE, .0004) * math.cos(a), max(r * WIDE, .0004) * math.sin(a), z))
    for i in range(len(line) - 1):
        for s in range(SEGMENTS):
            t = (s + 1) % SEGMENTS
            f.append((i * SEGMENTS + s, i * SEGMENTS + t, (i + 1) * SEGMENTS + t, (i + 1) * SEGMENTS + s))
    f.append(tuple(reversed(range(SEGMENTS))))
    n = (len(line) - 1) * SEGMENTS
    f.append(tuple(range(n, n + SEGMENTS)))
    o = r3.add(letter, v, f, r3.plain('x', '#FFFFFF'))
    return o


cutters = []


def matte(material):
    """For the faces inside a cut, which are flat and would mirror the lights."""
    m = material.copy()
    for node in m.node_tree.nodes:
        if node.type == 'BSDF_PRINCIPLED':
            for name, value in (('Roughness', 1), ('Coat Weight', 0), ('Specular IOR Level', 0)):
                for link in list(node.inputs[name].links):
                    m.node_tree.links.remove(link)
                node.inputs[name].default_value = value
    return m


def cut(o, w, d, h, loc, turn=0, tilt=0):
    c = r3.box(*loc, w, d, h, r3.plain('x', '#FFFFFF'), 0)
    c.rotation_euler = (0, tilt, turn)
    m = o.modifiers.new('cut', 'BOOLEAN')
    m.operation, m.object, m.solver = 'DIFFERENCE', c, 'EXACT'
    m.material_mode = 'TRANSFER'
    c.hide_render = True
    cutters.append(c)


def join(o, w, d, h, loc, turn=0):
    c = r3.box(*loc, w, d, h, r3.plain('x', '#FFFFFF'), .014)
    c.data.transform(c.matrix_basis)
    c.matrix_basis.identity()
    return c


def ball(r, loc):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=32, ring_count=16)
    b = bpy.context.object
    b.data.shade_smooth()
    return b


def build(letter):
    if letter == 'N':
        r3.SHAPES['N'] = ('Knight', .94, 1.42)
        src = r3.shape('N')
        o = src.copy()
        o.data = src.data.copy()
        o.location = (0, 0, 0)
        o.hide_render = False
        o.rotation_euler.z = math.radians(float(os.environ.get('TURN', 88)))
        scene.collection.objects.link(o)
        return [o]
    o = turned(letter)
    more = []
    if letter == 'R':
        for k in range(3):
            cut(o, .7, .085, .2, (0, 0, .846), math.radians(60 * k))
    if letter == 'B':
        cut(o, .035, .5, .24, (.14, 0, .86), 0, math.radians(32))
    if letter == 'Q':
        for k in range(8):
            a = math.radians(22.5 + 45 * k)
            more.append(ball(.045, (.252 * WIDE * math.cos(a), .252 * WIDE * math.sin(a), .915)))
    if letter == 'K':
        more = [join(o, .078, .070, .21, (0, 0, 1.035)), join(o, .215, .062, .075, (0, 0, 1.055))]
    m = o.modifiers.new('b', 'BEVEL')
    m.width, m.segments, m.limit_method, m.angle_limit = .006, 2, 'ANGLE', math.radians(50)
    o.data.shade_smooth()
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.shade_auto_smooth(angle=math.radians(38))
    return [o] + more


RING = (.095, .172)


def outline(path, color):
    """A thin soft edge, dark round light pieces and light round dark ones."""
    im = Image.open(path).convert('RGBA')
    a = im.getchannel('A')
    k = im.width / 200
    edge = a.filter(ImageFilter.GaussianBlur(1.3 * k)).point(lambda v: min(255, int(v * 2.1)))
    under = Image.new('RGBA', im.size, (58, 32, 14, 0) if color == 'w' else (255, 236, 205, 0))
    under.putalpha(edge.point(lambda v: int(v * (.75 if color == 'w' else .30))))
    under.alpha_composite(im)
    under.save(path)


if look == 'wood':
    mats = {'w': r3.wood('box', '#C48A45', '#DDB06C', '#EBCB90', vertical=True, rough=.3, coat=.5, tone=0),
            'b': r3.wood('ebony', '#1A0D08', '#33190F', '#4B2717', vertical=True, rough=.26, coat=.6)}
elif look == 'royal':
    mats = {'w': r3.banded(r3.plain('ivory', '#EAD7B2', rough=.24, coat=.6), '#E0AE52', *RING),
            'b': r3.banded(r3.plain('onyx', '#17181C', rough=.16, coat=.8), '#E0AE52', *RING)}
else:
    mats = {'w': r3.marble('white', '#EFE6D4', '#DACDB6', '#A08C6E', scale=2.5, amount=.6),
            'b': r3.marble('green', '#12302F', '#1D4644', '#5E8A84', scale=3, amount=.5)}
if look == 'royal':
    for m in mats.values():
        m.b.inputs['Subsurface Weight'].default_value = .08

r3.world('#F4EFE8', .38)
r3.area((-2.6, -3.0, 3.8), 150, 1.5, '#FFF3E0', look=(0, 0, .5))
r3.area((3.0, -2.2, 1.6), 34, 1.8, '#E4F0FF', look=(0, 0, .5))
rims = [(( 2.2, 2.2, 2.2), 130), ((-2.4, 2.0, 1.8), 110)]
for loc, e in rims:
    r3.area(loc, e, 1.2, look=(0, 0, .6))
# From behind, for the dark pieces only: they need an edge on dark squares.
behind = [o for o in scene.collection.objects if o.type == 'LIGHT'][-len(rims):]

cam = bpy.data.objects.new('c', bpy.data.cameras.new('c'))
scene.collection.objects.link(cam)
scene.camera = cam
cam.data.type, cam.data.ortho_scale = 'ORTHO', 1.27
d = Vector((0, -math.cos(TILT), math.sin(TILT)))
cam.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
up = cam.rotation_euler.to_matrix() @ Vector((0, 1, 0))
cam.location = d * 6 + up * .487
r = scene.render
r.engine = 'CYCLES'
r.film_transparent = True
r.resolution_x = r.resolution_y = size
r.image_settings.color_mode = 'RGBA'
scene.cycles.samples = samples
scene.cycles.use_denoising = True
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Medium High Contrast'
for letter in only:
    cutters.clear()
    parts = build(letter)
    for color, m in mats.items():
        for o in behind:
            o.hide_render = color == 'w'
            # The flat floors of the rook's notches would mirror them.
            o.visible_glossy = letter != 'R'
        scene.view_settings.exposure = (.55 if look == 'wood' else 1.0) if color == 'w' else 0
        for p in parts:
            p.data.materials.clear()
            p.data.materials.append(m.m)
        for c in cutters:
            c.data.materials.clear()
            c.data.materials.append(matte(m.m))
        r.filepath = os.path.join(out, f'{look}-{color}{letter}.png')
        bpy.ops.render.render(write_still=True)
        outline(r.filepath, color)
    for p in parts:
        bpy.data.objects.remove(p)
