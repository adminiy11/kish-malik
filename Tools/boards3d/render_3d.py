"""Renders 3D chess board designs: python render_3d.py <design> <out.png> [width] [samples]

Set MODELS to Source/Staunton of github.com/clarkerubber/Staunton-Pieces (MIT)
and FONT to a .ttf for the coordinates. Needs `pip install bpy numpy pillow`.
"""
import math, os, random, sys
import bpy
import numpy as np
from mathutils import Vector

DESIGN, OUT = sys.argv[1:3]
WIDTH = int(sys.argv[3]) if sys.argv[3:] and sys.argv[3].isdigit() else 600
SAMPLES = int(sys.argv[4]) if len(sys.argv) > 4 else 32
MODELS = os.environ['MODELS']
FONT = os.environ['FONT']
FEN = 'r1bqkbnr/1ppp1ppp/p1n5/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R'

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
random.seed(4)


def lin(h):
    """sRGB hex to the linear colour Blender wants."""
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return (*[x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c], 1)


# ---- materials -------------------------------------------------------------

class Mat:
    def __init__(self, name, rough=.4, metal=0, coat=0, **inputs):
        self.m = bpy.data.materials.new(name)
        self.m.use_nodes = True
        self.n, self.l = self.m.node_tree.nodes, self.m.node_tree.links
        self.b = self.n['Principled BSDF']
        self.set(Roughness=rough, Metallic=metal)
        self.b.inputs['Coat Weight'].default_value = coat
        self.b.inputs['Coat Roughness'].default_value = .06
        for k, v in inputs.items():
            self.b.inputs[k.replace('_', ' ')].default_value = v

    def set(self, **kw):
        for k, v in kw.items():
            self.b.inputs[k].default_value = v

    def node(self, kind, inputs=None, **attrs):
        x = self.n.new(kind)
        for k, v in attrs.items():
            setattr(x, k, v)
        for k, v in (inputs or {}).items():
            if hasattr(v, 'is_output'):
                self.l.new(v, x.inputs[k])
            else:
                x.inputs[k].default_value = v
        return x

    def math(self, op, a, b=0.0):
        return self.node('ShaderNodeMath', {0: a, 1: b}, operation=op).outputs[0]

    def ramp(self, fac, stops):
        r = self.node('ShaderNodeValToRGB', {'Fac': fac})
        e = r.color_ramp.elements
        while len(e) < len(stops):
            e.new(.5)
        for el, (p, c) in zip(e, stops):
            el.position, el.color = p, lin(c)
        return r.outputs['Color']

    def mix(self, fac, a, b):
        x = self.node('ShaderNodeMix', data_type='RGBA')
        for s, v in ((x.inputs[0], fac), (x.inputs[6], a), (x.inputs[7], b)):
            if hasattr(v, 'is_output'):
                self.l.new(v, s)
            else:
                s.default_value = v
        return x.outputs[2]

    def coords(self, uv=False, scale=(1, 1, 1)):
        """Texture space that differs from object to object, so no two squares match."""
        c = self.node('ShaderNodeTexCoord').outputs['UV' if uv else 'Object']
        r = self.node('ShaderNodeObjectInfo').outputs['Random']
        off = self.node('ShaderNodeCombineXYZ', {0: self.math('MULTIPLY', r, 37.), 1: self.math('MULTIPLY', r, 91.), 2: self.math('MULTIPLY', r, 13.)})
        return self.node('ShaderNodeMapping', {'Vector': c, 'Location': off.outputs[0], 'Scale': scale}).outputs[0]

    def color(self, socket):
        self.l.new(socket, self.b.inputs['Base Color'])


def wood(name, dark, mid, light, uv=False, vertical=False, rough=.34, coat=.35, tone=.16):
    m = Mat(name, rough=rough, coat=coat)
    s = (1.1, 1.1, .16) if vertical else (.16, 1.1, 1.1)
    p = m.coords(uv, s)
    warp = m.node('ShaderNodeTexNoise', {'Vector': p, 'Scale': 1.7, 'Detail': 3}).outputs[0]
    rings = m.node('ShaderNodeTexNoise', {'Vector': p, 'Scale': 7, 'Detail': 6, 'Distortion': 1.4}).outputs[0]
    fine = m.node('ShaderNodeTexNoise', {'Vector': p, 'Scale': 60, 'Detail': 3}).outputs[0]
    f = m.math('ADD', m.math('MULTIPLY', rings, .62), m.math('ADD', m.math('MULTIPLY', fine, .22), m.math('MULTIPLY', warp, .16)))
    c = m.ramp(f, [(.36, dark), (.5, mid), (.64, light)])
    r = m.node('ShaderNodeObjectInfo').outputs['Random']
    hsv = m.node('ShaderNodeHueSaturation', {'Color': c, 'Value': m.math('ADD', m.math('MULTIPLY', r, tone), 1 - tone / 2)})
    m.color(hsv.outputs[0])
    bump = m.node('ShaderNodeBump', {'Height': fine, 'Strength': .05, 'Distance': .02})
    m.l.new(bump.outputs[0], m.b.inputs['Normal'])
    return m


def marble(name, base, cloud, vein, scale=1., amount=1., rough=.12, uv=False):
    m = Mat(name, rough=rough, coat=.5)
    p = m.coords(uv)
    clouds = m.node('ShaderNodeTexNoise', {'Vector': p, 'Scale': 1.3 * scale, 'Detail': 6}).outputs[0]
    c = m.ramp(clouds, [(.35, base), (.72, cloud)])
    for k, (s, w, a) in enumerate(((.9, .018, .9), (2.3, .012, .5))):
        n = m.node('ShaderNodeTexNoise', {'Vector': p, 'Scale': s * scale, 'Detail': 9, 'Roughness': .6, 'Distortion': .7 + k}).outputs[0]
        d = m.math('ABSOLUTE', m.math('SUBTRACT', n, .5))
        line = m.math('MULTIPLY', m.math('MAXIMUM', m.math('SUBTRACT', 1., m.math('DIVIDE', d, w)), 0.), a * amount)
        c = m.mix(line, c, lin(vein))
    m.color(c)
    return m


def plain(name, color, **kw):
    return Mat(name, Base_Color=lin(color), **kw)


def metal(name, color, rough=.22):
    return plain(name, color, metal=1, rough=rough)


def banded(m, ring, lo, hi):
    """Gives a piece a metal ring between two heights, in the same mesh."""
    z = m.node('ShaderNodeSeparateXYZ', {0: m.node('ShaderNodeTexCoord').outputs['Object']}).outputs[2]
    on = m.math('MULTIPLY', m.math('GREATER_THAN', z, lo), m.math('LESS_THAN', z, hi))
    g = m.n.new('ShaderNodeBsdfPrincipled')
    g.inputs['Base Color'].default_value = lin(ring)
    g.inputs['Metallic'].default_value, g.inputs['Roughness'].default_value = 1, .2
    x = m.node('ShaderNodeMixShader', {0: on, 1: m.b.outputs[0], 2: g.outputs[0]})
    m.l.new(x.outputs[0], m.n['Material Output'].inputs['Surface'])
    return m


def star_inlay(period):
    """Eight-point stars and crosses, as on inlaid Damascene boxes. Drawn here."""
    n = 1024
    y, x = (np.mgrid[0:n, 0:n] + .5) / n - .5
    wide = np.maximum(abs(x), abs(y)) - .5 / math.sqrt(2)
    turned = (abs(x) + abs(y)) / math.sqrt(2) - .5 / math.sqrt(2)
    star = np.minimum(wide, turned)
    small = np.minimum(np.maximum(abs(x), abs(y)) - .15, (abs(x) + abs(y)) / math.sqrt(2) - .15)
    qx, qy = .5 - abs(x), .5 - abs(y)
    gem = (qx + qy) / math.sqrt(2) - .10
    img = np.zeros((n, n, 4), np.float32)
    ebony, pearl, bone, red = (np.array(lin(c)) for c in ('#2A1710', '#EFE9DD', '#D9BE86', '#7A2F1C'))
    img[:] = ebony
    img[star < 0] = red
    img[star < -.035] = pearl
    img[small < .035] = ebony
    img[small < 0] = bone
    img[gem < 0] = pearl
    img[abs(star) < .016] = bone
    im = bpy.data.images.new('inlay', n, n, float_buffer=True)
    im.colorspace_settings.name = 'Linear Rec.709'
    im.pixels.foreach_set(img.ravel())
    m = Mat('inlay', rough=.2, coat=.6)
    p = m.node('ShaderNodeMapping', {'Vector': m.node('ShaderNodeTexCoord').outputs['UV'], 'Scale': (1 / period, 1 / period, 1)}).outputs[0]
    t = m.node('ShaderNodeTexImage', {'Vector': p}, image=im).outputs[0]
    sheen = m.node('ShaderNodeTexNoise', {'Vector': m.coords(True), 'Scale': 5, 'Detail': 2}).outputs[0]
    tint = m.ramp(sheen, [(.35, '#FFE3EA'), (.5, '#FFFFFF'), (.65, '#D5F3EC')])
    x = m.node('ShaderNodeMix', data_type='RGBA', blend_type='MULTIPLY')
    x.inputs[0].default_value = 1
    m.l.new(t, x.inputs[6]); m.l.new(tint, x.inputs[7])
    m.color(x.outputs[2])
    return m


# ---- shapes ----------------------------------------------------------------

def add(name, verts, faces, mat, uvs=None, bevel=0, smooth=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    if uvs:
        layer = me.uv_layers.new()
        for i, uv in enumerate(uvs):
            layer.data[i].uv = uv
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    me.materials.append(mat.m)
    if bevel:
        b = o.modifiers.new('b', 'BEVEL')
        b.width, b.segments = bevel, 3
    if smooth:
        me.shade_smooth()
    return o


def box(x, y, z, w, d, h, mat, bevel=.012):
    v = [(sx * w / 2, sy * d / 2, sz * h / 2) for sz in (-1, 1) for sy in (-1, 1) for sx in (-1, 1)]
    f = [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)]
    o = add('box', v, f, mat, bevel=bevel)
    o.location = (x, y, z)
    return o


def frame(profile, mat, inner=4.0):
    """Sweeps a (distance out, height) outline round the board, mitred at the corners."""
    run = [0]
    for a, b in zip(profile, profile[1:]):
        run.append(run[-1] + math.dist(a, b))
    for side in range(4):
        t = side * math.pi / 2
        turn = lambda x, y: (x * math.cos(t) - y * math.sin(t), x * math.sin(t) + y * math.cos(t))
        v = [(*turn(s * (inner + d), -(inner + d)), z) for d, z in profile for s in (-1, 1)]
        f, uv = [], []
        for i in range(len(profile) - 1):
            f.append((2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1))
            a, b = inner + profile[i][0], inner + profile[i + 1][0]
            uv += [(-a, profile[i][0]), (-b, profile[i + 1][0]), (b, profile[i + 1][0]), (a, profile[i][0])]
        add('frame', v, f, mat, uvs=uv)


def letters(mat, at, z, size=.27):
    font = bpy.data.fonts.load(FONT)
    for i in range(8):
        for text, x, y in (('abcdefgh'[i], i - 3.5, -at), (str(i + 1), -at, i - 3.5)):
            c = bpy.data.curves.new('t', 'FONT')
            c.body, c.font, c.size, c.extrude = text, font, size, .004
            c.align_x, c.align_y = 'CENTER', 'CENTER'
            o = bpy.data.objects.new('t', c)
            o.location = (x, y, z)
            c.materials.append(mat.m)
            scene.collection.objects.link(o)


# Height of each piece in squares, and how much wider than the model it is made.
SHAPES = {'P': ('Pawn', .90, 1.36), 'R': ('Rook', 1.00, 1.22), 'N': ('Knight', 1.14, 1.20),
          'B': ('Bishop', 1.24, 1.28), 'Q': ('Queen', 1.42, 1.36), 'K': ('King', 1.46, 1.36)}
meshes = {}


def shape(letter):
    if letter not in meshes:
        name, height, wide = SHAPES[letter]
        bpy.ops.wm.stl_import(filepath=f'{MODELS}/{name}/{name}.STL')
        o = bpy.context.object
        me = o.data
        a = np.empty(len(me.vertices) * 3, np.float32)
        me.vertices.foreach_get('co', a)
        a = a.reshape(-1, 3)
        lo, hi = a.min(0), a.max(0)
        tall = int((hi - lo).argmax())
        c = a - (lo + hi) / 2
        c[:, tall] = a[:, tall] - lo[tall]
        c = {2: c, 1: np.stack([c[:, 0], -c[:, 2], c[:, 1]], 1), 0: np.stack([c[:, 1], c[:, 2], c[:, 0]], 1)}[tall]
        s = height / (hi - lo)[tall]
        c *= (s * wide, s * wide, s)
        me.vertices.foreach_set('co', c.ravel())
        me.update()
        bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
        print('PIECE', letter, 'foot', round(float(np.ptp(c[:, 0])), 2))
        meshes[letter] = o
        o.hide_render = True
        o.location.z = -50
    return meshes[letter]


def pieces(white, black):
    for r, row in enumerate(FEN.split('/')):
        f = 0
        for ch in row:
            if ch.isdigit():
                f += int(ch)
                continue
            src = shape(ch.upper())
            o = src.copy()
            o.name = f'piece_{ch}'
            o.data = src.data.copy()
            o.data.materials.clear()
            o.data.materials.append((white if ch.isupper() else black).m)
            o.hide_render = False
            o.location = (f - 3.5, 3.5 - r, 0)
            if ch in 'Kk':
                # The model's cross is too low to see from above.
                for w, h, up in ((.055, .26, .11), (.19, .055, .13)):
                    box(f - 3.5, 3.5 - r, 1.46 + up, w, .055, h, white if ch == 'K' else black, .012).name = f'cross_{ch}'
            if ch in 'Nn':
                o.rotation_euler.z = math.radians(60 if f < 4 else 100)
            scene.collection.objects.link(o)
            f += 1


def squares(light, dark, gap=0.0, bevel=.01, height=.2):
    for f in range(8):
        for r in range(8):
            o = box(f - 3.5, r - 3.5, -height / 2, 1 - gap, 1 - gap, height, dark if (f + r) % 2 == 0 else light, bevel)


def area(loc, energy, width, color='#FFFFFF', look=(0, 0, 0), tall=None):
    d = bpy.data.lights.new('l', 'AREA')
    d.energy, d.size, d.color = energy, width, lin(color)[:3]
    if tall:
        d.shape, d.size_y = 'RECTANGLE', tall
    o = bpy.data.objects.new('l', d)
    o.location = loc
    o.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(o)


def world(color, strength):
    w = scene.world = bpy.data.worlds.new('w')
    w.use_nodes = True
    w.node_tree.nodes['Background'].inputs[0].default_value = lin(color)
    w.node_tree.nodes['Background'].inputs[1].default_value = strength


def table(mat, z=-.62):
    add('table', [(-60, -60, z), (60, -60, z), (60, 60, z), (-60, 60, z)], [(0, 1, 2, 3)], mat)


MOULDED = [(0, -.2), (0, .03), (.02, .05), (.62, .05), (.68, .03), (.72, -.04), (.73, -.2), (.80, -.26), (.84, -.36), (.84, -.62)]
SLAB = [(0, -.2), (0, .0), (.50, .0), (.55, -.012), (.585, -.045), (.60, -.09), (.60, -.38), (.57, -.44), (.50, -.46)]


def strip(a, b, z, mat):
    frame([(a, z - .02), (a, z), (b, z), (b, z - .02)], mat)


# ---- designs ---------------------------------------------------------------

def walnut():
    brass = metal('brass', '#D9A94E')
    squares(wood('maple', '#C99A5E', '#E2BD84', '#EFD3A2'), wood('walnut', '#3E2113', '#653A22', '#85522F'))
    frame(MOULDED, wood('rail', '#2A150C', '#472717', '#5F3820', uv=True, tone=.05))
    strip(.07, .11, .056, brass)
    letters(brass, 4.37, .056, .34)
    pieces(wood('boxwood', '#B9803F', '#D8A864', '#E9C688', vertical=True, coat=.5),
           wood('ebony', '#0B0705', '#1C110C', '#2E1C13', vertical=True, rough=.28, coat=.6))
    table(plain('cloth', '#2B2420', rough=.75))
    world('#FFE9CF', .28)
    area((-10, 2, 9), 1500, 3.5, '#FFE3BD')
    area((7, 7, 5), 620, 3, '#FFF3E2')
    area((2, -10, 7), 130, 6, '#E4ECFF')


def marbled():
    gold = metal('gold', '#E3B45A', .16)
    squares(marble('carrara', '#E9E6E0', '#D3D1CD', '#8E9094', scale=.7, amount=.8), marble('graphite', '#3A3E45', '#4C5159', '#A9ABAE', scale=.7, amount=.45))
    frame(MOULDED, marble('rail', '#101114', '#1E2024', '#BFA36A', scale=.45, amount=.55, uv=True))
    strip(.05, .12, .058, gold)
    strip(.60, .63, .056, gold)
    letters(gold, 4.36, .056, .32)
    pieces(banded(marble('white', '#EFE3CB', '#DCCBAC', '#A99674', scale=2, amount=.5), '#E3B45A', .10, .19),
           banded(marble('black', '#0E0F11', '#1B1C20', '#77746C', scale=2, amount=.3), '#E3B45A', .10, .19))
    table(plain('floor', '#8C8780', rough=.6))
    world('#F3F1EE', .30)
    area((-10, 3, 9), 1350, 3.5, '#FFF3E2')
    area((8, 6, 5), 520, 3)
    area((0, -11, 7), 90, 6)


def glass():
    line = plain('line', '#7FD9E6', rough=.3, Emission_Color=lin('#6FD3E2'), Emission_Strength=2.2)
    squares(plain('light', '#8FB4C0', rough=.3, coat=.4), plain('dark', '#1D5566', rough=.25, coat=.4), gap=.02, bevel=.015)
    box(0, 0, -.16, 8.0, 8.0, .2, plain('under', '#7FD9E6', Emission_Color=lin('#59BED0'), Emission_Strength=.5), 0)
    frame(SLAB, plain('edge', '#0B1A20', rough=.08, coat=1.))
    strip(.035, .06, .006, line)
    letters(plain('ink', '#A8E4EC', Emission_Color=lin('#A8E4EC'), Emission_Strength=.8), 4.31, .006, .3)
    pieces(Mat('ice', rough=.07, coat=.5, Base_Color=lin('#F4FCFF'), Transmission_Weight=.58, IOR=1.45, Emission_Color=lin('#D8F4FF'), Emission_Strength=.09),
           Mat('smoke', rough=.06, coat=.6, Base_Color=lin('#0B2A38'), Transmission_Weight=.55, IOR=1.45))
    table(plain('night', '#0C1A20', rough=.75), z=-.46)
    world('#BFE6F0', .22)
    area((-10, 4, 9), 1300, 3.5, '#E6F7FF')
    area((8, 6, 5), 900, 3, '#7FD9E6')
    area((0, -10, 8), 260, 6, '#FFE6BE')


def modern():
    saffron = plain('saffron', '#E3A32B', rough=.45)
    squares(plain('light', '#D9D2C1', rough=.5), plain('dark', '#2C6974', rough=.5), bevel=.006)
    frame(SLAB, plain('rim', '#E4DECF', rough=.45))
    letters(plain('ink', '#2C6974', rough=.6), 4.30, .002, .3)
    pieces(banded(plain('chalk', '#F8F3E6', rough=.32, coat=.25), '#E3A32B', .10, .15),
           banded(plain('petrol', '#0E2C34', rough=.30, coat=.3), '#E3A32B', .10, .15))
    strip(.0, .03, .003, saffron)
    table(plain('paper', '#B9CBC9', rough=.8), z=-.46)
    world('#FFFFFF', .38)
    area((-10, 3, 9), 1300, 3, '#FFF1DC')
    area((8, 3, 8), 160, 6, '#E3F3FF')


def damascus():
    brass = metal('brass', '#D2A24A')
    bone = plain('bone', '#E7D3A6', rough=.35, coat=.3)
    rail = wood('rail', '#1E0F09', '#38190F', '#4C2517', uv=True, tone=.04)
    squares(wood('lemon', '#CFA468', '#E6C590', '#F3DDB3'), wood('rose', '#4A1C11', '#6E2D1B', '#8A4128'))
    frame([(0, -.2), (0, .03), (.02, .05), (1.04, .05), (1.10, .03), (1.14, -.04), (1.15, -.2), (1.22, -.26), (1.26, -.36), (1.26, -.62)], rail)
    strip(.04, .08, .056, bone)
    # Eight inlay repeats would break at the corners; .5 a star fits 4.5 + .5 exactly.
    frame([(.25, .03), (.25, .056), (.75, .056), (.75, .03)], star_inlay(.5))
    strip(.19, .235, .058, brass)
    strip(.765, .81, .058, brass)
    strip(.94, .97, .056, bone)
    pieces(banded(wood('box', '#BD8544', '#DBAD69', '#EBCB8E', vertical=True, coat=.5), '#D2A24A', .10, .17),
           banded(wood('dark', '#160805', '#2C100A', '#431A10', vertical=True, rough=.26, coat=.6), '#D2A24A', .10, .17))
    table(plain('cloth', '#17393F', rough=.8))
    world('#FFE8CC', .32)
    area((-10.5, 3, 9), 1600, 3.5, '#FFE2B8')
    area((8, 7, 5), 600, 3, '#FFF2DE')
    area((1, -11, 7), 130, 6, '#E8F0FF')


DESIGNS = {'walnut': walnut, 'marble': marbled, 'glass': glass, 'modern': modern, 'damascus': damascus}


def render():
    DESIGNS[DESIGN]()

    # ---- the player's view -----------------------------------------------------
    cam = bpy.data.objects.new('c', bpy.data.cameras.new('c'))
    scene.collection.objects.link(cam)
    scene.camera = cam
    if os.environ.get('CLOSE'):
        # A low look across the board, for the materials.
        cam.data.lens = 70
        target = Vector((.6, -1.3, .45))
        cam.location = (-6.2, -10.2, 4.6)
        cam.data.dof.use_dof = True
        cam.data.dof.focus_distance = (Vector((.2, -2.6, .5)) - cam.location).length
        cam.data.dof.aperture_fstop = .35
    else:
        cam.data.lens = 62
        elev, far = math.radians(56), 23 if DESIGN == 'damascus' else 21
        target = Vector((0, 0, .1))
        cam.location = target + far * Vector((0, -math.cos(elev), math.sin(elev)))
    cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()

    r = scene.render
    r.engine = 'CYCLES'
    r.resolution_x, r.resolution_y = WIDTH, int(WIDTH * float(os.environ.get('RATIO', .56 if os.environ.get('CLOSE') else .84)))
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 10
    scene.cycles.caustics_refractive = False
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    r.filepath = OUT
    bpy.ops.render.render(write_still=True)


if __name__ == '__main__':
    render()
