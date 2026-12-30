#!/usr/bin/env python3
"""Build the colour LUT of every photo camera.

Each LUT is a 33^3 grid packed as a 1089x33 strip (red on a tile's x, green on
y, blue picks the tile). Colour and tone only: light, noise and sharpening are
in shaders/look.frag.

A camera is described by, in the order they are applied:
  mix     3x3 matrix in linear light: how much each layer or sensor colour
          leaks into the others
  r, g, b tone curve per channel, as (in, out) points on the encoded 0-1
          scale. Channels that part ways in the shadows or highlights give a
          film its tint there.
  hues    [(centre, width, chroma x, hue shift, lightness x)] in OKLCH degrees:
          pink 0, red 29, skin 50-65, yellow 110, green 142, cyan 195,
          sky 240-255, blue 264, magenta 328
  sat     overall chroma

Re-run to regenerate:  python3 tool/lut/make_photo_luts.py [output folder]
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 33
OUT = Path(__file__).resolve().parents[2] / "assets" / "luts"

CAMERAS = {
    # CCD compact. Tones and colour follow files from real 1999-2008 compacts:
    # close to neutral, reds and blues pushed, skin a little pink, cool
    # shadows, highlights that just run out.
    "digi03": dict(
        mix=[(1.08, -0.05, -0.03), (-0.02, 1.05, -0.03), (0.00, -0.06, 1.06)],
        r=[(0, 0.008), (0.10, 0.084), (0.25, 0.240), (0.50, 0.522), (0.75, 0.800), (0.92, 0.970), (1, 1)],
        g=[(0, 0.012), (0.10, 0.090), (0.25, 0.246), (0.50, 0.526), (0.75, 0.801), (0.92, 0.968), (1, 1)],
        b=[(0, 0.022), (0.10, 0.108), (0.25, 0.270), (0.50, 0.550), (0.75, 0.816), (0.92, 0.973), (1, 1)],
        hues=[(32, 26, 0.90, 5, 1.02), (58, 24, 0.95, -3, 1.02), (142, 40, 1.00, 4, 0.98), (255, 36, 1.05, -3, 0.98)],
        sat=1.03,
    ),
    # Single-use film camera: fast colour negative, cheap one-hour scan. Warm
    # and punchy, shadows drift green, blacks never quite black.
    "disposable": dict(
        mix=[(1.08, -0.05, -0.03), (-0.04, 1.08, -0.04), (-0.02, -0.08, 1.10)],
        r=[(0, 0.050), (0.10, 0.098), (0.25, 0.232), (0.50, 0.540), (0.75, 0.815), (0.92, 0.945), (1, 0.985)],
        g=[(0, 0.058), (0.10, 0.110), (0.25, 0.246), (0.50, 0.528), (0.75, 0.790), (0.92, 0.922), (1, 0.965)],
        b=[(0, 0.052), (0.10, 0.100), (0.25, 0.222), (0.50, 0.480), (0.75, 0.730), (0.92, 0.862), (1, 0.905)],
        hues=[(29, 30, 0.94, 5, 1.00), (60, 26, 1.02, 0, 1.02), (142, 42, 0.86, -8, 0.96), (250, 40, 0.92, -8, 0.96)],
        sat=1.06,
    ),
    # Instant print: low contrast, creamy whites, blacks that stay a soft
    # teal-grey, blues that go powdery.
    "instant": dict(
        mix=[(0.97, 0.03, 0.00), (0.02, 0.96, 0.02), (0.01, 0.05, 0.94)],
        r=[(0, 0.070), (0.10, 0.122), (0.25, 0.262), (0.50, 0.548), (0.75, 0.805), (0.92, 0.930), (1, 0.965)],
        g=[(0, 0.088), (0.10, 0.146), (0.25, 0.282), (0.50, 0.540), (0.75, 0.782), (0.92, 0.908), (1, 0.945)],
        b=[(0, 0.098), (0.10, 0.158), (0.25, 0.288), (0.50, 0.518), (0.75, 0.735), (0.92, 0.850), (1, 0.885)],
        hues=[(40, 34, 1.02, 0, 1.01), (142, 45, 0.78, 8, 0.99), (250, 44, 0.86, -16, 1.03)],
        sat=0.90,
    ),
    # 35mm compact, good lab: flattering warm skin, greens eased towards
    # olive, soft highlights, a little blue left in the shadows.
    "point_and_shoot_35": dict(
        mix=[(1.03, -0.02, -0.01), (-0.01, 1.03, -0.02), (-0.01, -0.03, 1.04)],
        r=[(0, 0.058), (0.10, 0.128), (0.25, 0.286), (0.50, 0.582), (0.75, 0.838), (0.92, 0.955), (1, 0.988)],
        g=[(0, 0.060), (0.10, 0.132), (0.25, 0.286), (0.50, 0.562), (0.75, 0.812), (0.92, 0.936), (1, 0.974)],
        b=[(0, 0.080), (0.10, 0.156), (0.25, 0.292), (0.50, 0.508), (0.75, 0.728), (0.92, 0.852), (1, 0.900)],
        hues=[(29, 26, 0.96, 6, 1.02), (58, 28, 1.02, -2, 1.04), (142, 44, 0.64, -14, 1.00), (250, 44, 0.80, -10, 1.03)],
        sat=0.94,
    ),
    # Cinema negative balanced for lamplight: cool in daylight, neutral under
    # bulbs, teal shadows, warm lights left alone.
    "cine_800": dict(
        mix=[(1.04, -0.02, -0.02), (-0.02, 1.05, -0.03), (-0.02, -0.03, 1.05)],
        r=[(0, 0.006), (0.10, 0.046), (0.25, 0.146), (0.50, 0.412), (0.75, 0.742), (0.92, 0.928), (1, 0.986)],
        g=[(0, 0.046), (0.10, 0.118), (0.25, 0.264), (0.50, 0.530), (0.75, 0.790), (0.92, 0.930), (1, 0.976)],
        b=[(0, 0.078), (0.10, 0.172), (0.25, 0.344), (0.50, 0.612), (0.75, 0.832), (0.92, 0.938), (1, 0.970)],
        hues=[(29, 30, 1.10, 3, 1.01), (60, 28, 1.06, 0, 1.03), (142, 45, 0.78, 24, 0.99), (250, 44, 0.92, -14, 0.98)],
        sat=0.94,
    ),
    # Panchromatic 400-speed black and white, a touch warm in the paper.
    "mono_400": dict(
        mono=(0.30, 0.56, 0.14),
        r=[(0, 0.022), (0.10, 0.074), (0.25, 0.210), (0.50, 0.530), (0.75, 0.822), (0.92, 0.955), (1, 0.990)],
        g=[(0, 0.022), (0.10, 0.074), (0.25, 0.209), (0.50, 0.527), (0.75, 0.818), (0.92, 0.950), (1, 0.985)],
        b=[(0, 0.024), (0.10, 0.076), (0.25, 0.208), (0.50, 0.520), (0.75, 0.806), (0.92, 0.935), (1, 0.970)],
    ),
    # --- Video ---
    # A home VHS tape: black sits above black, white stops short of white, and
    # reds and warm skin carry more colour than anything else.
    "vhs": dict(
        mix=[(1.08, -0.04, -0.04), (0.00, 0.99, 0.01), (0.03, 0.01, 0.96)],
        r=[(0, 0.075), (0.10, 0.128), (0.25, 0.262), (0.50, 0.560), (0.75, 0.800), (0.92, 0.905), (1, 0.930)],
        g=[(0, 0.062), (0.10, 0.112), (0.25, 0.246), (0.50, 0.538), (0.75, 0.782), (0.92, 0.893), (1, 0.918)],
        b=[(0, 0.085), (0.10, 0.138), (0.25, 0.268), (0.50, 0.535), (0.75, 0.765), (0.92, 0.880), (1, 0.910)],
        hues=[(25, 26, 1.00, 2, 1.00), (142, 42, 0.84, -10, 0.99), (255, 40, 0.86, 8, 0.98)],
        sat=0.98,
    ),
    # A turn-of-the-century DV camcorder: clean, a little cool, skies that
    # clip early to white, dense but coloured shadows.
    "minidv": dict(
        mix=[(1.03, -0.02, -0.01), (-0.02, 1.05, -0.03), (0.00, -0.05, 1.05)],
        r=[(0, 0.018), (0.10, 0.072), (0.25, 0.228), (0.50, 0.535), (0.75, 0.835), (0.88, 0.965), (1, 1)],
        g=[(0, 0.024), (0.10, 0.082), (0.25, 0.242), (0.50, 0.552), (0.75, 0.848), (0.88, 0.972), (1, 1)],
        b=[(0, 0.036), (0.10, 0.098), (0.25, 0.262), (0.50, 0.572), (0.75, 0.862), (0.88, 0.978), (1, 1)],
        hues=[(32, 28, 0.86, 3, 1.01), (142, 40, 0.98, 6, 0.99), (235, 40, 1.06, -8, 1.00)],
        sat=1.04,
    ),
    # The movie mode of the Digi '03: its colour, but a far shorter range.
    "digi03_video": dict(
        mix=[(1.06, -0.04, -0.02), (-0.03, 1.05, -0.02), (0.00, -0.06, 1.06)],
        r=[(0, 0.030), (0.10, 0.076), (0.25, 0.222), (0.50, 0.555), (0.75, 0.872), (0.86, 0.980), (1, 1)],
        g=[(0, 0.034), (0.10, 0.084), (0.25, 0.232), (0.50, 0.558), (0.75, 0.866), (0.86, 0.976), (1, 1)],
        b=[(0, 0.044), (0.10, 0.100), (0.25, 0.252), (0.50, 0.570), (0.75, 0.862), (0.86, 0.970), (1, 1)],
        hues=[(32, 26, 0.86, 4, 1.01), (62, 24, 0.94, -4, 1.02), (142, 40, 0.92, 4, 0.98), (255, 36, 1.04, -4, 0.98)],
        sat=1.0,
    ),
}


def curve(points):
    """Monotone cubic (Fritsch-Carlson) through the points."""
    x, y = map(np.array, zip(*points))
    h, d = np.diff(x), np.diff(y) / np.diff(x)
    m = np.concatenate([[d[0]], np.zeros(len(d) - 1), [d[-1]]])
    for i in range(1, len(d)):
        if d[i - 1] * d[i] > 0:
            w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])

    def f(v):
        v = np.clip(v, 0, 1)
        i = np.clip(np.searchsorted(x, v, side="right") - 1, 0, len(h) - 1)
        t = (v - x[i]) / h[i]
        return ((1 + 2 * t) * (1 - t) ** 2 * y[i] + t * (1 - t) ** 2 * h[i] * m[i]
                + t * t * (3 - 2 * t) * y[i + 1] + t * t * (t - 1) * h[i] * m[i + 1])

    return f


def to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((np.maximum(c, 0) + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    c = np.clip(c, 0, None)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


M1 = np.array([[0.4122214708, 0.5363325363, 0.0514459929],
               [0.2119034982, 0.6806995451, 0.1073969566],
               [0.0883024619, 0.2817188376, 0.6299787005]])
M2 = np.array([[0.2104542553, 0.7936177850, -0.0040720468],
               [1.9779984951, -2.4285922050, 0.4505937099],
               [0.0259040371, 0.7827717662, -0.8086757660]])


def to_oklch(rgb):
    lab = np.cbrt(to_linear(rgb) @ M1.T) @ M2.T
    return lab[..., 0], np.hypot(lab[..., 1], lab[..., 2]), np.degrees(np.arctan2(lab[..., 2], lab[..., 1])) % 360


def from_oklch(l, c, h):
    lab = np.stack([l, c * np.cos(np.radians(h)), c * np.sin(np.radians(h))], -1)
    return to_srgb((lab @ np.linalg.inv(M2).T) ** 3 @ np.linalg.inv(M1).T)


def build(p):
    axis = np.linspace(0, 1, SIZE)
    rgb = np.stack(np.meshgrid(axis, axis, axis, indexing="ij"), -1)
    if "mono" in p:
        grey = (rgb * np.array(p["mono"])).sum(-1)
        rgb = np.stack([curve(p[k])(grey) for k in "rgb"], -1)
    else:
        rgb = to_srgb(to_linear(rgb) @ np.array(p["mix"]).T)
        rgb = np.stack([curve(p[k])(rgb[..., i]) for i, k in enumerate("rgb")], -1)
        l, c, h = to_oklch(rgb)
        l0, c0, h0 = l.copy(), c.copy(), h.copy()
        for centre, width, chroma, shift, light in p["hues"]:
            d = np.abs((h0 - centre + 180) % 360 - 180)
            # Fade out on near-greys, whose hue means nothing.
            w = np.exp(-0.5 * (d / width) ** 2) * np.clip(c0 / 0.06, 0, 1)
            c = c * (1 + (chroma - 1) * w)
            h = h + shift * w
            l = l * (1 + (light - 1) * w)
        rgb = from_oklch(l, c * p["sat"], h)
    rgb = np.clip(rgb, 0, 1)
    strip = np.zeros((SIZE, SIZE * SIZE, 3), np.uint8)
    for b in range(SIZE):
        strip[:, b * SIZE:(b + 1) * SIZE] = np.round(rgb[:, :, b].transpose(1, 0, 2) * 255)
    return Image.fromarray(strip, "RGB")


if __name__ == "__main__":
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
    for name, camera in CAMERAS.items():
        build(camera).save(out / f"{name}.png", optimize=True)
        print("wrote", out / f"{name}.png")
