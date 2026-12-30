"""Draws the six light leaks (assets/textures/leak_0*.png).

A crack in the back of a camera burns the film from one side: nearly white at
the very edge, then yellow, then orange, and red where it dies out, because the
red-sensitive layer is reached first. It is uneven along its length and gone
well before the middle of the frame.

    python3 tool/textures/gen_leaks.py
"""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, gaussian_filter1d

W, H = 768, 576


def wave(rng, n, scale):
    x = gaussian_filter1d(rng.standard_normal(n), scale, mode='wrap')
    return (x - x.min()) / (x.max() - x.min())


def film(heat):
    """How the three layers burn, from the last trace to the hottest edge."""
    r = 1 - np.exp(-3.2 * heat)
    g = 1 - np.exp(-1.35 * np.maximum(heat - 0.10, 0) ** 1.35)
    b = 1 - np.exp(-0.55 * np.maximum(heat - 0.55, 0) ** 1.6)
    return np.stack([r, g, b], -1)


def side(rng, reach, power, streaks=0.0):
    """From the right-hand side, [reach] of the width deep at its deepest."""
    x = 1 - (np.arange(W) + 0.5) / W
    depth = reach * (0.35 + 0.65 * wave(rng, H, 70))
    level = 0.45 + 0.55 * wave(rng, H, 45)
    heat = np.exp(-((x[None, :] / depth[:, None]) ** 1.5) * 2.6) * level[:, None] * power
    if streaks:
        heat *= 1 - streaks * wave(rng, H, 5)[:, None]
    return heat


def corner(rng, reach, power):
    x = 1 - (np.arange(W) + 0.5) / W
    y = 1 - (np.arange(H) + 0.5) / H
    d = np.hypot(x[None, :], y[:, None] * H / W)
    a = np.arctan2(y[:, None] * H / W, x[None, :]) / (np.pi / 2)
    ragged = 0.7 + 0.3 * np.interp(a, np.linspace(0, 1, 200), wave(rng, 200, 22))
    return np.exp(-((d / (reach * ragged)) ** 1.6) * 2.4) * power


def slit(rng, at, width, power):
    """A thin line of light let in by the film door."""
    x = (np.arange(W) + 0.5) / W
    centre = at + 0.012 * (wave(rng, H, 120) - 0.5)
    band = np.exp(-(((x[None, :] - centre[:, None]) / width) ** 2))
    return band * (0.3 + 0.7 * wave(rng, H, 80))[:, None] * power


def main():
    rng = np.random.default_rng(1999)
    leaks = [
        side(rng, 0.34, 1.9),
        side(rng, 0.22, 2.6, 0.35),
        corner(rng, 0.42, 2.4),
        side(rng, 0.14, 2.2) + slit(rng, 0.80, 0.022, 0.7),
        corner(rng, 0.30, 1.8) + side(rng, 0.16, 1.4),
        side(rng, 0.45, 1.2, 0.25),
    ]
    for i, heat in enumerate(leaks):
        rgb = film(gaussian_filter(heat, 4))
        rgb += (rng.random((H, W, 1)) - 0.5) / 255  # no banding
        out = Image.fromarray((rgb.clip(0, 1) * 255).round().astype('uint8'))
        out.save(f'assets/textures/leak_0{i}.png', optimize=True)


if __name__ == '__main__':
    main()
