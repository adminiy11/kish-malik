"""Computes the app's sounds from scratch: python make_sounds.py <out dir>. Needs numpy.

A piece set down on a wooden board is a short knock: a few damped tones of the
board, a brighter and shorter set from the piece, and a click of noise.
"""
import sys, wave
import numpy as np

SR = 44100
rng = np.random.default_rng(7)


def tones(freqs, decays, gains, length):
    t = np.arange(int(SR * length)) / SR
    return sum(g * np.sin(2 * np.pi * f * t + rng.uniform(0, .6)) * np.exp(-t / d) for f, d, g in zip(freqs, decays, gains))


def noise(length, decay, low, high):
    n = int(SR * length)
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    spec *= np.exp(-(np.maximum(low - f, 0) / (low * .3 + 1)) ** 2 - (np.maximum(f - high, 0) / (high * .4)) ** 2)
    x = np.fft.irfft(spec, n)
    return x / abs(x).max() * np.exp(-np.arange(n) / SR / decay)


def knock(pitch=1., bright=1., length=.22):
    board = tones(np.array([176, 312, 468, 705]) * pitch, [.045, .032, .022, .014], [1, .75, .45, .28], length)
    piece = tones(np.array([1180, 1890, 2740, 3960]) * pitch, [.011, .008, .006, .004], np.array([.42, .3, .2, .12]) * bright, length)
    click = noise(length, .0035, 900, 6500) * .5 * bright
    x = board + piece + click
    x[:44] *= np.linspace(0, 1, 44)
    return x


def bell(freq, length, gain=1.):
    """A soft wooden bar, as on a marimba."""
    x = tones([freq, freq * 3.93, freq * 9.2], [length * .28, length * .07, length * .02], [1, .22, .07], length) * gain
    x[:88] *= np.linspace(0, 1, 88)
    return x


def mix(*parts):
    n = max(int(SR * at) + len(x) for at, x in parts)
    out = np.zeros(n)
    for at, x in parts:
        i = int(SR * at)
        out[i:i + len(x)] += x
    return out


C5, E5, G5, C6, A4, F4, D5 = 523.25, 659.26, 783.99, 1046.5, 440., 349.23, 587.33
SOUNDS = {
    'move': (knock(), .62),
    'capture': (mix((0, knock(1.32, 1.7, .16) * .8), (.055, knock(.88, 1.1))), .78),
    'castle': (mix((0, knock(1.04)), (.12, knock(.93))), .66),
    'check': (mix((0, knock(1.)), (.05, bell(D5 * 2, .5, .55))), .66),
    'promote': (mix((0, knock(1.)), (.06, bell(G5, .5, .5)), (.15, bell(C6, .7, .55))), .66),
    'start': (mix((0, bell(C5, .5, .7)), (.11, bell(G5, .8, .7))), .5),
    'win': (mix((0, bell(C5, .6, .7)), (.12, bell(E5, .6, .7)), (.24, bell(G5, .7, .75)), (.38, bell(C6, 1.2, .8))), .6),
    'lose': (mix((0, bell(A4, .7, .8)), (.2, bell(F4, 1.1, .8))), .5),
    'draw': (mix((0, bell(D5, .6, .7)), (.18, bell(D5, .9, .6))), .5),
    'warning': (mix((0, bell(F4 * 2, .3, .7)), (.13, bell(D5, .5, .7))), .5),
    'lowtime': (mix((0, bell(1320, .16, .5)), (.14, bell(1320, .16, .5))), .45),
}

for name, (x, peak) in SOUNDS.items():
    x = np.tanh(x / abs(x).max() * 1.25)
    x = x / abs(x).max() * peak
    fade = min(len(x), 600)
    x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(f'{sys.argv[1]}/{name}.wav', 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype('<i2').tobytes())
    print(f'{name:8} {len(x) / SR:.2f}s peak {peak} rms {np.sqrt((x ** 2).mean()):.3f} centre {(np.fft.rfftfreq(len(x), 1 / SR) * abs(np.fft.rfft(x))).sum() / abs(np.fft.rfft(x)).sum():.0f} Hz')
