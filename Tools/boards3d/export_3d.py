"""Turns a design of render_3d.py into files for RealityKit: python export_3d.py <design> <out dir> [light]

Writes <design>.usdz (the board and one of each piece, a square being 5 cm),
<design>-light.hdr (the studio lights, for image-based lighting) and shadow.png.
Same MODELS and FONT variables as render_3d.py.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
import numpy as np
from mathutils import Matrix
from PIL import Image, ImageDraw, ImageFilter
import render_3d as r3

design, out = sys.argv[1:3]
work = os.path.join(out, 'textures-' + design)
os.makedirs(work, exist_ok=True)
SCALE = .05
NAMES = dict(zip('PRNBQK', ('pawn', 'rook', 'knight', 'bishop', 'queen', 'king')))
BUDGET = {'P': 6000, 'R': 8000, 'N': 14000, 'B': 8000, 'Q': 12000, 'K': 11000}
# Heights of the metal ring on the pieces of each design that has one.
RING = {'damascus': (.10, .17), 'marble': (.10, .19), 'modern': (.10, .15)}

r3.FEN = 'KQRBNP2/8/8/8/8/8/8/kqrbnp2'
r3.DESIGNS[design]()
scene = bpy.context.scene
scene.render.engine = 'CYCLES'


def pick(objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def named(prefix):
    return [o for o in scene.collection.objects if o.name.split('.')[0] == prefix and not o.hide_render]


# ---- light, as seen from the middle of the board ---------------------------
def light():
    hidden = [o for o in scene.collection.objects if o.type != 'LIGHT' and not o.hide_render]
    for o in hidden:
        o.hide_render = True
    # Cycles hides its lamps from cameras, so each becomes a glowing plane.
    panels = []
    for o in [o for o in scene.collection.objects if o.type == 'LIGHT']:
        d = o.data
        high = d.size_y if d.shape == 'RECTANGLE' else d.size
        glow = r3.plain('glow', '#000000')
        glow.set(**{'Emission Color': (*d.color, 1), 'Emission Strength': d.energy / (math.pi * d.size * high)})
        w, h = d.size / 2, high / 2
        p = r3.add('panel', [(-w, -h, 0), (w, -h, 0), (w, h, 0), (-w, h, 0)], [(0, 1, 2, 3)], glow)
        p.matrix_world = o.matrix_world.copy()
        p.location, p.rotation_euler = o.location, o.rotation_euler
        panels.append(p)
    cam = bpy.data.objects.new('pano', bpy.data.cameras.new('pano'))
    cam.data.type, cam.data.panorama_type = 'PANO', 'EQUIRECTANGULAR'
    cam.location, cam.rotation_euler = (0, 0, .5), (math.pi / 2, 0, 0)
    scene.collection.objects.link(cam)
    scene.camera = cam
    r = scene.render
    r.resolution_x, r.resolution_y = 1024, 512
    scene.cycles.samples = 32
    r.image_settings.file_format = 'HDR'
    r.filepath = os.path.join(out, f'{design}-light.hdr')
    bpy.ops.render.render(write_still=True)
    for o in [cam] + panels:
        bpy.data.objects.remove(o)
    for o in hidden:
        o.hide_render = False


light()
if 'light' in sys.argv[3:]:
    sys.exit()

# ---- geometry --------------------------------------------------------------
for o in named('table') + [o for o in scene.collection.objects if o.type == 'LIGHT']:
    bpy.data.objects.remove(o)
for o in list(scene.collection.objects):
    if not o.hide_render:
        pick([o])
        bpy.ops.object.convert(target='MESH')


def emit(mat):
    """Makes a material shine in its own base colour, which is what is baked."""
    n, l = mat.node_tree.nodes, mat.node_tree.links
    b = n['Principled BSDF'].inputs['Base Color']
    e = n.new('ShaderNodeEmission')
    if b.is_linked:
        l.new(b.links[0].from_socket, e.inputs[0])
    else:
        e.inputs[0].default_value = b.default_value
    l.new(e.outputs[0], n['Material Output'].inputs['Surface'])


def bake(objs, name, w, h):
    """Bakes the colour of these objects to one picture, along their 'bake' UVs."""
    im = bpy.data.images.new(name, w, h)
    for m in {m for o in objs for m in o.data.materials}:
        emit(m)
        t = m.node_tree.nodes.new('ShaderNodeTexImage')
        t.image = im
        m.node_tree.nodes.active = t
    for o in objs:
        layers = o.data.uv_layers
        layers.active = layers['bake']
    pick(objs)
    scene.cycles.samples = 4
    bpy.ops.object.bake(type='EMIT', margin=8, use_clear=True)
    return saved(im, name)


def saved(im, name):
    path = os.path.join(work, name + '.jpg')
    px = np.empty(len(im.pixels), np.float32)
    im.pixels.foreach_get(px)
    a = px.reshape(im.size[1], im.size[0], 4)[::-1, :, :3]
    Image.fromarray((a.clip(0, 1) * 255 + .5).astype(np.uint8)).save(path, quality=90)
    return bpy.data.images.load(path)


def surface(name, like, im=None):
    """A plain material that USD can hold, with the shine of the one it replaces."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    a, b = like.node_tree.nodes['Principled BSDF'].inputs, n['Principled BSDF'].inputs
    for k in ('Roughness', 'Metallic', 'Coat Weight', 'Coat Roughness'):
        b[k].default_value = a[k].default_value
    if im:
        t = n.new('ShaderNodeTexImage')
        t.image = im
        l.new(t.outputs[0], b['Base Color'])
    else:
        b['Base Color'].default_value = a['Base Color'].default_value
    return m


def finish(objs, name, mats=None):
    """Joins objects into one, keeping only the baked UVs."""
    for o in objs:
        o.parent = None
        layers = o.data.uv_layers
        for k in [x.name for x in layers if x.name != 'bake' and 'bake' in layers]:
            layers.remove(layers[k])
        if len(layers):
            layers[0].name = 'st'
        if mats:
            o.data.materials.clear()
            for m in mats:
                o.data.materials.append(m)
    pick(objs)
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.object
    o.data.transform(Matrix.Scale(SCALE, 4) @ o.matrix_world)
    o.matrix_world = Matrix.Identity(4)
    o.name = o.data.name = name
    return o


def write_uv(me, uvs):
    layer = me.uv_layers.new(name='bake')
    layer.data.foreach_set('uv', np.asarray(uvs, np.float32).ravel())


board = []

# The squares, seen from above. Two finishes, so two meshes on one picture.
squares = named('box')
for o in squares:
    me = o.data
    write_uv(me, [((me.vertices[l.vertex_index].co.x + o.location.x + 4) / 8,
                   (me.vertices[l.vertex_index].co.y + o.location.y + 4) / 8) for l in me.loops])
kinds = {}
for o in squares:
    kinds.setdefault(o.data.materials[0], []).append(o)
im = bake(squares, 'squares', 2048, 2048)
for i, (mat, objs) in enumerate(kinds.items()):
    board.append(finish(objs, f'squares_{i}', [surface(f'squares_{i}', mat, im)]))

# The frame: wood is baked, the inlay is a tile that repeats, metal is plain.
kinds = {}
for o in named('frame'):
    kinds.setdefault(o.data.materials[0], []).append(o)
for i, (mat, objs) in enumerate(kinds.items()):
    key = mat.name.split('.')[0]
    if key == 'inlay':
        src = bpy.data.images['inlay']
        px = np.empty(len(src.pixels), np.float32)
        src.pixels.foreach_get(px)
        a = px.reshape(1024, 1024, 4)[::-1, :, :3].clip(0, 1)
        a = np.where(a <= .0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - .055)
        path = os.path.join(work, 'inlay.png')
        Image.fromarray((a * 255 + .5).astype(np.uint8)).resize((512, 512), Image.LANCZOS).save(path)
        for o in objs:
            uv = o.data.uv_layers[0]
            for d in uv.data:
                d.uv = (d.uv[0] * 2, d.uv[1] * 2)
        board.append(finish(objs, 'inlay', [surface('inlay', mat, bpy.data.images.load(path))]))
    elif mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].is_linked:
        for side, o in enumerate(objs):
            me = o.data
            ends = [math.dist(me.vertices[f.vertices[0]].co, me.vertices[f.vertices[1]].co) for f in me.polygons]
            run = np.concatenate([[0], np.cumsum([(me.vertices[f.vertices[0]].co - me.vertices[f.vertices[1]].co).cross(
                (me.vertices[f.vertices[3]].co - me.vertices[f.vertices[0]].co).normalized()).length for f in me.polygons])])
            wide = max(abs(d.uv[0]) for d in me.uv_layers[0].data)
            uvs = []
            for k, f in enumerate(me.polygons):
                for j, li in enumerate(f.loop_indices):
                    along = me.uv_layers[0].data[li].uv[0]
                    v = run[k] if j in (0, 3) else run[k + 1]
                    uvs.append(((along / wide + 1) / 2, (side + .02 + .96 * v / run[-1]) / 4))
            write_uv(me, uvs)
        board.append(finish(objs, 'rail', [surface('rail', mat, bake(objs, 'rail', 4096, 1024))]))
    else:
        board.append(finish(objs, f'trim_{i}', [surface(key, mat)]))
text = named('t')
if text:
    mat = text[0].data.materials[0]
    board.append(finish(text, 'letters', [surface('letters', mat)]))

# The pieces, each standing on the origin.
pieces = []
for color, letters in (('white', 'PRNBQK'), ('black', 'prnbqk')):
    for ch in letters:
        o = named(f'piece_{ch}')[0]
        mat = o.data.materials[0]
        cross = named(f'cross_{ch}')
        for c in cross:
            c.data.transform(Matrix.Translation((0, 0, c.location.z)))
            c.data.transform(Matrix.Rotation(-o.rotation_euler.z, 4, 'Z'))
            c.location = o.location
        if cross:
            pick([o] + cross)
            bpy.ops.object.join()
        tris = sum(len(f.vertices) - 2 for f in o.data.polygons)
        if tris > BUDGET[ch.upper()]:
            d = o.modifiers.new('d', 'DECIMATE')
            d.ratio = BUDGET[ch.upper()] / tris
            pick([o])
            bpy.ops.object.convert(target='MESH')
        ring = RING.get(design)
        metal = None
        if ring:
            bm = bmesh.new()
            bm.from_mesh(o.data)
            for z in ring:
                bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, z), plane_no=(0, 0, 1))
            for f in bm.faces:
                f.material_index = int(ring[0] < f.calc_center_median().z < ring[1])
            bm.to_mesh(o.data)
            bm.free()
            g = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED' and n.name != 'Principled BSDF')
            metal = bpy.data.materials.new('ring')
            metal.use_nodes = True
            for k in ('Base Color', 'Metallic', 'Roughness'):
                metal.node_tree.nodes['Principled BSDF'].inputs[k].default_value = g.inputs[k].default_value
        while len(o.data.uv_layers):
            o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.uv_layers.new(name='bake')
        pick([o])
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=.004)
        bpy.ops.object.mode_set(mode='OBJECT')
        index = [f.material_index for f in o.data.polygons]
        name = f'{color}_{NAMES[ch.upper()]}'
        if mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].is_linked:
            o.data.materials.clear()
            o.data.materials.append(mat)
            new = surface(name, mat, bake([o], name, 1024, 1024))
        else:
            new = surface(name, mat)
        o.location = (0, 0, 0)
        o = finish([o], name, [new] + ([metal] if metal else []))
        o.data.polygons.foreach_set('material_index', index)
        pieces.append(o)

for o in list(scene.collection.objects):
    if o not in board and o not in pieces:
        bpy.data.objects.remove(o)
root = bpy.data.objects.new('board', None)
scene.collection.objects.link(root)
for o in board:
    o.parent = root
bpy.ops.object.select_all(action='SELECT')
bpy.ops.wm.usd_export(filepath=os.path.join(out, design + '.usdz'), selected_objects_only=True, export_animation=False,
                      export_uvmaps=True, export_normals=True, export_materials=True, generate_preview_surface=True,
                      convert_orientation=True, export_global_forward_selection='NEGATIVE_Z', export_global_up_selection='Y',
                      root_prim_path='/' + design, export_textures_mode='NEW', convert_world_material=False)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(work, 'scene.blend'))

s = Image.new('L', (1024, 1024))
half = (4.6 if design != 'damascus' else 5.26) / 16 * 1024
ImageDraw.Draw(s).rounded_rectangle((512 - half + 8, 512 - half + 14, 512 + half + 8, 512 + half + 14), 12, fill=150)
s = s.filter(ImageFilter.GaussianBlur(26))
im = Image.new('RGBA', s.size)
im.putalpha(s)
im.save(os.path.join(out, f'{design}-shadow.png'))
for o in board + pieces:
    print('OUT', o.name, len(o.data.polygons), [round(x, 3) for x in o.dimensions])
