# Encodes the Thmanyah fonts for the app, since their licence doesn't allow passing on
# the files. AppFont.swift decodes them in memory. It keeps honest people honest: no
# encoding can hide a font from someone who takes the app apart.
# python3 Tools/fonts/pack_fonts.py
import pathlib

ROOT = pathlib.Path(__file__).parents[2]
MASK = 2**64 - 1

def mix(data):
    """The same step encodes and decodes: XOR with the numbers of SplitMix64."""
    state, out = len(data), bytearray()
    for start in range(0, len(data), 8):
        state = (state + 0x9E3779B97F4A7C15) & MASK
        z = ((state ^ state >> 30) * 0xBF58476D1CE4E5B9) & MASK
        z = ((z ^ z >> 27) * 0x94D049BB133111EB) & MASK
        key = (z ^ z >> 31).to_bytes(8, 'little')
        out += bytes(a ^ b for a, b in zip(data[start:start + 8], key))
    return bytes(out)

for name in ['Thmanyah-Serif-Display-Bold', 'Thmanyah-Sans-Medium']:
    font = (ROOT / 'Fonts' / f'{name}.woff2').read_bytes()
    packed = mix(font)
    assert mix(packed) == font
    (ROOT / 'Chess/Resources/Fonts' / f'{name}.packed').write_bytes(packed)
