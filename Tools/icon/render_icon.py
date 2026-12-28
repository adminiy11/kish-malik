"""Renders app icon ideas: python render_icon.py <star|pair|inlay> <out.png> <size> <samples> [dark]

Uses ../3d-boards/render_3d.py, with the same MODELS and FONT variables.
"""
import math, os, sys
idea, out, size, samples = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
dark = 'dark' in sys.argv[5:]
here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(here, d) for d in ('../3d-boards', '../boards3d')]
import render_3d as r3
import bpy
from mathutils import Vector

scene = r3.scene
TURN = float(os.environ.get('TURN', 75))


def star(outer, depth, y, mat, turn=0.0, z=0.0, bevel=.02):
    """An eight-point star, standing upright and facing the viewer."""
    v = []
    for i in range(16):
        a = math.pi / 8 * i + turn
        rad = outer if i % 2 == 0 else outer * math.cos(math.pi / 4) / math.cos(math.pi / 8)
        v.append((rad * math.sin(a), rad * math.cos(a)))
    pts = [(x, y, h + z) for x, h in v] + [(x, y + depth, h + z) for x, h in v]
    faces = [tuple(range(16)), tuple(reversed(range(16, 32)))] + [(i, i + 16, (i + 1) % 16 + 16, (i + 1) % 16) for i in range(16)]
    o = r3.add('star', pts, [f[::-1] for f in faces], mat, bevel=bevel)
    return o


def knight(mat, x, turn, high=1.0, y=0.0, z=0.0, flip=False):
    src = r3.shape('N')
    o = src.copy()
    o.data = src.data.copy()
    o.data.materials.clear()
    o.data.materials.append(mat.m)
    o.hide_render = False
    o.location = (x, y, z)
    o.rotation_euler.z = math.radians(turn)
    o.scale = (-high if flip else high, high, high)
    scene.collection.objects.link(o)


def wall(mat, y):
    r3.add('wall', [(-9, y, -9), (9, y, -9), (9, y, 9), (-9, y, 9)], [(0, 1, 2, 3)], mat, uvs=[(-9, -9), (9, -9), (9, 9), (-9, 9)])


r3.SHAPES['N'] = ('Knight', 1.9, 1.28)
petrol, deep = ('#0E2B31', '#091D22') if dark else ('#1F5F6B', '#164A55')
brass = r3.metal('brass', '#E0AE52', .2)
light = r3.banded(r3.wood('box', '#CF9C5C', '#E8C48A', '#F6DFB2', vertical=True, coat=.5), '#E0AE52', .19, .31)
ebony = r3.banded(r3.wood('ebony', '#0B0705', '#1C110C', '#2E1C13', vertical=True, rough=.28, coat=.6), '#E0AE52', .19, .31)
mid = .95
if idea == 'star':
    wall(r3.plain('wall', petrol, rough=.5), 1.25)
    star(1.46, .3, .95, brass, z=mid)
    star(1.35, .3, .92, r3.plain('enamel', deep, rough=.6), z=mid)
    knight(light, 0, TURN)
elif idea == 'pair':
    wall(r3.plain('wall', petrol, rough=.5), 1.4)
    knight(ebony, .47, -TURN, 1.0, y=.45, flip=True)
    knight(light, -.36, TURN, 1.0)
else:
    tile = r3.star_inlay(1.5)
    wall(tile, 1.25)
    star(1.46, .3, .95, brass, z=mid)
    star(1.35, .3, .92, r3.wood('rose', '#4A1C11', '#6E2D1B', '#8A4128'), z=mid)
    knight(light, 0, TURN)

r3.world('#FFF1DE', .25 if dark else .45)
r3.area((-4, -5, 5), 330 if dark else 420, 2.2, '#FFE9CC', look=(0, 0, 1))
r3.area((4.5, -2, 3), 130, 2, '#D9F2FF', look=(0, 0, 1))
r3.area((2.5, .6, 5), 120, 1.5, '#FFFFFF', look=(0, 0, 1))

cam = bpy.data.objects.new('c', bpy.data.cameras.new('c'))
scene.collection.objects.link(cam)
scene.camera = cam
cam.data.lens = 100
target = Vector((0, 0, mid + .07))
cam.location = target + Vector((0, -8.1, .9))
cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()
r = scene.render
r.engine = 'CYCLES'
r.resolution_x = r.resolution_y = size
scene.cycles.samples = samples
scene.cycles.use_denoising = True
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Medium High Contrast'
r.image_settings.color_mode = 'RGB'
r.filepath = out
bpy.ops.render.render(write_still=True)
