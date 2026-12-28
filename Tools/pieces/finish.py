"""Turn the renders of render_flat.py (made at 512 pixels) into the pictures of the app, with a soft
shadow that stays inside the square:

    python finish.py <folder with renders> <look> <Pieces folder of the assets>
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SIZE = 384
source, look, target = sys.argv[1:4]


def finish(piece):
    k = SIZE / 200
    whole = lambda *v: tuple(round(x * k) for x in v)
    piece = piece.convert('RGBA').resize(whole(194, 194), Image.LANCZOS)
    cast = Image.new('L', (SIZE, SIZE))
    cast.paste(piece.getchannel('A'), whole(7, 3))
    ground = Image.new('L', (SIZE, SIZE))
    ImageDraw.Draw(ground).ellipse(whole(38, 154, 187, 192), fill=170)
    cast = cast.filter(ImageFilter.GaussianBlur(6 * k)).point(lambda v: int(v * .34))
    shadow = ImageChops.lighter(cast, ground.filter(ImageFilter.GaussianBlur(4.5 * k)))
    # Nothing is left at the edge of the square, so no line shows there.
    inside = Image.new('L', (SIZE, SIZE))
    ImageDraw.Draw(inside).rectangle(whole(3, 3, 196, 196), fill=255)
    shadow = ImageChops.multiply(shadow, inside.filter(ImageFilter.GaussianBlur(1.4 * k)))
    picture = Image.new('RGBA', (SIZE, SIZE), (20, 10, 4, 0))
    picture.putalpha(shadow)
    picture.alpha_composite(piece, whole(3, 0))
    return picture


for side in 'wb':
    for role in 'KQRBNP':
        folder = os.path.join(target, f'{side}{role}.imageset')
        os.makedirs(folder, exist_ok=True)
        finish(Image.open(os.path.join(source, f'{look}-{side}{role}.png'))).save(
            os.path.join(folder, f'{side}{role}.png'))
