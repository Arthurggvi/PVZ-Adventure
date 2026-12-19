"""离线绘制海滨小屋的共享底色与粗糙度图集。使用固定种子。"""
import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

# 扩边隔开各低频材质的 mip，避免深色玻璃等相邻单元串色。
CELL = 512
PAD = 24
SIZE = CELL - PAD * 2
ATLAS = CELL * 4
FINISHES = (
    "limestone", "plaster", "wall_tile", "timber",
    "entry", "granite", "earth", "porcelain",
    "glaze", "card", "tape", "ink",
    "weave", "graphite", "metal", "rubber",
)
REPEAT = {"limestone", "plaster", "entry", "earth", "graphite"}


def atlas_uv(finish, u, v):
    if finish == "oak_room":
        return u, v
    slot = FINISHES.index(finish)
    if finish in REPEAT:
        # 墙面沿连续米制坐标采样，灰浆分块处保持笔触一致。
        u = .5 + u / 7.
        v = .78 - v / 4.8
    return ((slot % 4 * CELL + PAD + min(1., max(0., u)) * (SIZE - 1) + .5) / ATLAS,
            (slot // 4 * CELL + PAD + min(1., max(0., v)) * (SIZE - 1) + .5) / ATLAS)


def _field(rng, width, height):
    values = rng.integers(0, 255, (height, width), dtype=np.uint8)
    image = Image.fromarray(values).resize((SIZE, SIZE), Image.Resampling.BICUBIC)
    return (np.asarray(image, dtype=float) - 127.) / 127.


def _coat(name, seed, rgb):
    rng = np.random.default_rng(seed)
    grain = _field(rng, 6, 7) * 7.0 + _field(rng, 24, 33) * 3.3 + _field(rng, 95, 87) * 1.8
    if name == "plaster":
        grain = _field(rng, 8, 7) * 4.6 + _field(rng, 29, 33) * 2.9 + _field(rng, 96, 88) * 1.35
    elif name == "timber":
        grain += _field(rng, 27, 4) * 14.0 + _field(rng, 67, 9) * 5.5
    elif name in ("card", "tape"):
        grain += _field(rng, 32, 7) * 4.2 + _field(rng, 89, 23) * 1.5
    elif name == "wall_tile":
        grain = _field(rng, 7, 11) * 4.4 + _field(rng, 26, 39) * 2.1
    elif name == "weave":
        # 随机织纹明暗只在近景中可辨，避开规则网格干涉。
        grain = _field(rng, 7, 7) * 2.4 + _field(rng, 85, 112) * 2.9 + _field(rng, 133, 97) * 1.6
    elif name == "metal":
        grain = grain * .28 + _field(rng, 2, 11) * 8.2
    elif name in ("ink", "glaze", "graphite"):
        grain *= .45
    shift = np.asarray((1.0, .91, .78))
    pixels = np.clip(np.asarray(rgb) + grain[:, :, None] * shift, 0, 255).astype(np.uint8)
    return Image.fromarray(pixels).convert("RGBA")


def _marks(image, name, seed):
    marks = Image.new("RGBA", image.size)
    brush = ImageDraw.Draw(marks)
    rng = random.Random(seed)
    if name in ("limestone", "plaster", "entry", "granite", "porcelain", "wall_tile", "earth"):
        # 灰泥与陶土保留批刮、擦痕和零散针孔。纹理密度与施工材料对应。
        for index in range(83):
            x, y = rng.randrange(-32, SIZE), rng.randrange(SIZE)
            length = rng.randint(24, 137) if name in ("wall_tile", "plaster") else rng.randint(8, 48)
            width = rng.randint(2, 12) if name == "plaster" else rng.randint(1, 5)
            color = (242, 216, 182, 22) if index % 4 > 1 else (84, 69, 56, 23)
            if name in ("plaster", "wall_tile"):
                color = (*color[:3], 9 + index % 5)
            brush.polygon([(x, y), (x + length * .35, y - width), (x + length, y - width * .7),
                           (x + length * .73, y + width * .3), (x + length * .21, y + width)], fill=color)
        if name in ("wall_tile", "limestone", "granite", "entry", "porcelain"):
            for index in range(122):
                x, y = rng.randrange(SIZE), rng.randrange(SIZE)
                width = rng.randint(1, 6)
                color = (242, 206, 156, 30) if index % 4 == 0 else (84, 65, 52, rng.randint(14, 41))
                brush.ellipse((x, y, x + width, y + max(1, width // 2)), fill=color)
    elif name == "timber":
        for _ in range(43):
            x, start = rng.randrange(SIZE), rng.randrange(-150, SIZE)
            end = start + rng.randrange(67, 335)
            arc = rng.uniform(1., 5.)
            line = [(x + math.sin(y * .013 + x) * arc, y) for y in range(start, end, 7)]
            brush.line(line, fill=(70, 47, 34, rng.randint(13, 37)), width=rng.choice([2, 2, 3]))
        for x, y, size in ((128, 177, 35), (303, 371, 31), (390, 71, 21)):
            for ring in range(1, 4):
                brush.arc((x - ring * 4, y - size * ring * .5, x + ring * 4, y + size * ring * .5),
                          29, 323, fill=(79, 54, 39, 34), width=3)
    elif name == "glaze":
        # 海天的色带分布及浅色倒影，范围柔和，不画硬高光白条。
        brush.polygon(((0, 140), (SIZE, 58), (SIZE, 91), (0, 166)), fill=(171, 215, 210, 79))
        brush.polygon(((0, 405), (SIZE, 223), (SIZE, SIZE), (0, SIZE)), fill=(30, 73, 89, 72))
    elif name in ("weave", "card", "rubber"):
        for _ in range(156):
            x, y = rng.randrange(SIZE), rng.randrange(SIZE)
            brush.line((x, y, x + rng.randrange(3, 10), y + rng.randrange(-2, 4)),
                       fill=(203, 194, 174, rng.randrange(7, 23)), width=2)
    if name == "wall_tile":
        brush.rounded_rectangle((1, 1, SIZE - 2, SIZE - 2), radius=12, outline=(84, 108, 102, 76), width=8)
        brush.rounded_rectangle((8, 8, SIZE - 9, SIZE - 9), radius=11, outline=(235, 231, 204, 62), width=4)
    blur = 3.4 if name == "glaze" else (1.8 if name in ("plaster", "wall_tile") else .75)
    return Image.alpha_composite(image, marks.filter(ImageFilter.GaussianBlur(blur))).convert("RGB")


def _pack(tile, slot, atlas):
    border = ((PAD, PAD), (PAD, PAD), (0, 0))
    padded = np.pad(np.asarray(tile), border, mode="edge")
    atlas.paste(Image.fromarray(padded), (slot % 4 * CELL, slot // 4 * CELL))


def write_atlas(albedo_path, roughness_path):
    palette = (
        (186, 172, 146), (196, 185, 163), (153, 157, 146), (133, 98, 69),
        (156, 150, 136), (150, 143, 126), (135, 120, 100), (199, 196, 179),
        (76, 137, 146), (167, 134, 96), (187, 163, 120), (60, 58, 49),
        (75, 78, 81), (63, 70, 76), (108, 115, 117), (43, 48, 51),
    )
    roughness = (.84, .94, .74, .68, .91, .87, .93, .55, .35, .95, .67, .91, .93, .62, .52, .91)
    albedo = Image.new("RGB", (ATLAS, ATLAS))
    finish = Image.new("RGB", (ATLAS, ATLAS))
    for slot, (name, rgb, rough) in enumerate(zip(FINISHES, palette, roughness)):
        paint = _marks(_coat(name, 9481 + slot, rgb), name, 612 + slot)
        _pack(paint, slot, albedo)
        values = np.asarray(paint, dtype=np.float32).mean(axis=2)
        packed = np.zeros((SIZE, SIZE, 3), dtype=np.uint8)
        # glTF 材质使用 G 表示粗糙度、B 表示金属度。色差仅轻微影响表面反射。
        packed[:, :, 0] = 255
        packed[:, :, 1] = np.clip(np.round(rough * 255. - (values - values.mean()) * .51), 0, 255).astype(np.uint8)
        packed[:, :, 2] = 255 if name == "metal" else (46 if name == "graphite" else 0)
        _pack(packed, slot, finish)
    albedo.save(albedo_path, optimize=True)
    finish.resize((ATLAS // 2, ATLAS // 2), Image.Resampling.BOX).save(roughness_path, optimize=True)
