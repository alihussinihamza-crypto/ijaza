#!/usr/bin/env python3
"""يولّد خامات العالم: إسفلت، طابوق عراقي، لبخ، مقرنص رصيف، باب محل معدني.

كلها أصلية، محسوبة هنا من ضجيج وأشكال هندسية، بلا صورة ولا مصدر خارجي.
كل خامة 512x512 تتكرر بلا حافة، وقنواتها الأربع:
  R: تفصيل اللون (0.5 محايد، يُضرب به لون الرأس)
  G, B: ميل السطح على المحورين (0.5 مستوٍ)، يحسبه المظلّل عمودياً بلا مماسات
  A: قناع خاص بالخامة (شقوق الإسفلت، مونة الطابوق، فواصل المقرنص)

    python3 tools/make_textures.py        (يحتاج numpy و Pillow)
ثم: godot --headless --import
"""
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 512
OUT = Path(__file__).resolve().parent.parent / "assets" / "textures" / "world"
rng = np.random.default_rng(20261130)


def tile_noise(cells: int, octaves: int = 4, gain: float = 0.5) -> np.ndarray:
    """ضجيج قيم متكرر بلا حافة، بين 0 و 1."""
    total = np.zeros((SIZE, SIZE))
    amplitude, norm = 1.0, 0.0
    for _ in range(octaves):
        grid = rng.random((cells, cells))
        ys = np.linspace(0, cells, SIZE, endpoint=False)
        xs = np.linspace(0, cells, SIZE, endpoint=False)
        y0 = np.floor(ys).astype(int)
        x0 = np.floor(xs).astype(int)
        fy = ys - y0
        fx = xs - x0
        fy = fy * fy * (3 - 2 * fy)
        fx = fx * fx * (3 - 2 * fx)
        y1 = (y0 + 1) % cells
        x1 = (x0 + 1) % cells
        a = grid[np.ix_(y0, x0)]
        b = grid[np.ix_(y0, x1)]
        c = grid[np.ix_(y1, x0)]
        d = grid[np.ix_(y1, x1)]
        layer = (a * (1 - fx) + b * fx) * (1 - fy)[:, None] + (c * (1 - fx) + d * fx) * fy[:, None]
        total += layer * amplitude
        norm += amplitude
        amplitude *= gain
        cells *= 2
    return total / norm


def slopes(height: np.ndarray, strength: float) -> tuple[np.ndarray, np.ndarray]:
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    return np.clip(0.5 - dx, 0, 1), np.clip(0.5 - dy, 0, 1)


def save(name: str, detail: np.ndarray, height: np.ndarray, mask: np.ndarray, strength: float) -> None:
    gx, gy = slopes(height, strength)
    stack = np.stack([np.clip(detail, 0, 1), gx, gy, np.clip(mask, 0, 1)], axis=-1)
    Image.fromarray((stack * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT / f"{name}.png")
    print(f"  {name}.png")


def asphalt() -> None:
    # حصى ناعم وخشن، بقع أغمق، وشقوق رفيعة متعرجة.
    fine = rng.random((SIZE, SIZE))
    stones = tile_noise(64, 2)
    blotch = tile_noise(4, 3)
    speck = (fine > 0.93).astype(float) * 0.5 + (fine < 0.06).astype(float) * -0.35
    warp = tile_noise(8, 3)
    ridge = np.abs(tile_noise(6, 4) - 0.5) * 2.0
    cracks = np.clip(1.0 - ridge * 26.0 - (warp < 0.52) * 2.0, 0, 1)
    detail = 0.5 + (stones - 0.5) * 0.34 + speck * 0.22 + (blotch - 0.5) * 0.16 - cracks * 0.1
    height = stones * 0.6 + fine * 0.4 - cracks * 0.6
    save("asphalt", detail, height, cracks, 1.6)


def brick() -> None:
    # طابوق عراقي: 8 طابوقات في العرض و 16 صفاً، كل صف مزاح نصف طابوقة، ومونة غائرة.
    cols, rows = 8, 16
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    row = (y * rows // SIZE)
    shift = (row % 2) * (SIZE // cols // 2)
    xs = (x + shift) % SIZE
    col = xs * cols // SIZE
    u = (xs * cols / SIZE) % 1.0
    v = (y * rows / SIZE) % 1.0
    mortar = np.clip(np.maximum((np.abs(u - 0.5) - 0.455) / 0.03, (np.abs(v - 0.5) - 0.40) / 0.07), 0, 1)
    tone = rng.random((rows, cols))[row, col]
    grain = tile_noise(48, 3)
    chips = (rng.random((SIZE, SIZE)) > 0.985).astype(float)
    detail = 0.5 + (tone - 0.5) * 0.3 + (grain - 0.5) * 0.14 - chips * 0.12
    detail = detail * (1 - mortar) + 0.66 * mortar
    height = (1 - mortar) * (0.8 + grain * 0.2) - chips * 0.2
    save("brick", detail, height, mortar, 2.2)


def plaster() -> None:
    # لبخ: خشونة ناعمة، بقع رطوبة عريضة، وشعيرات.
    fine = tile_noise(96, 2)
    lumps = tile_noise(16, 4)
    stains = tile_noise(3, 3)
    hair = np.clip(1.0 - np.abs(tile_noise(5, 4) - 0.5) * 60.0, 0, 1)
    detail = 0.5 + (fine - 0.5) * 0.12 + (lumps - 0.5) * 0.12 + (stains - 0.5) * 0.14 - hair * 0.035
    height = fine * 0.5 + lumps * 0.5 - hair * 0.15
    save("plaster", detail, height, hair, 1.3)


def paver() -> None:
    # مقرنص: بلاطات 20x10 سم بتعشيق متعامد (كل خلية 2x2 فيها بلاطتان أفقيتان ثم عموديتان).
    cells = 8
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    cu = x * cells / SIZE
    cv = y * cells / SIZE
    ci = np.floor(cu).astype(int)
    cj = np.floor(cv).astype(int)
    fu = cu - ci
    fv = cv - cj
    flip = (ci + cj) % 2 == 0
    a = np.where(flip, fu, fv)
    b = np.where(flip, fv, fu)
    half = (b > 0.5).astype(int)
    b2 = (b * 2.0) % 1.0
    joint = np.clip(np.maximum((np.abs(a - 0.5) - 0.465) / 0.03, (np.abs(b2 - 0.5) - 0.43) / 0.06), 0, 1)
    tone = rng.random((cells, cells, 2))[cj % cells, ci % cells, half]
    grain = tile_noise(64, 2)
    detail = 0.5 + (tone - 0.5) * 0.22 + (grain - 0.5) * 0.1
    detail = detail * (1 - joint) + 0.3 * joint
    height = (1 - joint) * (0.85 + grain * 0.15)
    save("paver", detail, height, joint, 2.0)


def shutter() -> None:
    # باب محل معدني لفّاف: شرائح أفقية محدّبة، وخدوش وغبار.
    slats = 12
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    v = (y * slats / SIZE) % 1.0
    bulge = np.sin(v * np.pi)
    groove = np.clip((np.abs(v - 0.5) - 0.44) / 0.06, 0, 1)
    streak = tile_noise(4, 3)[:, :1].repeat(SIZE, axis=1) * 0.0 + tile_noise(32, 2)
    dust = tile_noise(5, 3)
    scratch = (rng.random((SIZE, 1)) > 0.97).astype(float).repeat(SIZE, axis=1) * (rng.random((SIZE, SIZE)) > 0.4)
    detail = 0.42 + bulge * 0.2 - groove * 0.25 + (streak - 0.5) * 0.06 + (dust - 0.5) * 0.14 - scratch * 0.08
    height = bulge - groove * 0.5
    save("shutter", detail, height, groove, 1.4)


if __name__ == "__main__":
    import sys

    OUT.mkdir(parents=True, exist_ok=True)
    print("world textures ->", OUT)
    # الإسفلت والطابوق واللبخ والمقرنص صارت صوراً (tools/make_photo_assets.py). هذه النسخ المحسوبة بدائل:
    # لا تُكتب فوق الصور إلا بطلب صريح (--all).
    if "--all" in sys.argv:
        asphalt()
        brick()
        plaster()
        paver()
    shutter()
