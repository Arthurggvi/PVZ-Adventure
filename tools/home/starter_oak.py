"""起始小屋地板的整块铺装图。全年龄静止和斜视时保留清楚的木板节奏。"""
import numpy as np
from PIL import Image, ImageFilter

# 正方形的米制采样范围与 FloorOak 的顶面 UV 一致。
RESOLUTION = 1536
HALF_SPAN = 2.705


def _band_noise(rng, width, depth, samples_u, samples_v):
    """不周期重复的相关颜料场，沿长轴拉伸。"""
    cells = rng.integers(0, 256, (samples_v, samples_u), dtype=np.uint8)
    image = Image.fromarray(cells).resize((width, depth), Image.Resampling.BICUBIC)
    return (np.asarray(image, dtype=np.float32) - 127.5) / 127.5


def _paint_board(rng, width, depth, timber):
    # 避免等间隔细条纹；长距离变化来自多尺度、独立随机的生长曲线。
    rows, columns = np.indices((depth, width), dtype=np.float32)
    u = (columns + .5) / width
    v = (rows + .5) / depth
    warp = _band_noise(rng, width, depth, 4, 4)
    coordinate = u + warp * .043
    knot = np.zeros_like(u)
    if rng.random() < .26:
        # 圆节把周围的染色纤维推弯，纹路宽松，缩小时可自然进入 mip。
        ku, kv = rng.uniform(.24, .78), rng.uniform(.18, .87)
        nearby = np.exp(-((u - ku) * 4.4) ** 2 - ((v - kv) * 5.8) ** 2)
        coordinate += (u - ku) * nearby * rng.uniform(.30, .49)
        radius = ((u - ku) * 7.4) ** 2 + ((v - kv) * 39.) ** 2
        knot = -13.0 * np.exp(-radius * 3.0) + 2.8 * np.exp(-((radius - .66) * 2.4) ** 2)
    bands = np.interp(coordinate, np.linspace(-.1, 1.1, 13), rng.uniform(-9, 7, 13))
    growth = np.interp(coordinate, np.linspace(-.05, 1.05, 27), rng.uniform(-4.8, 4.8, 27))
    pores = _band_noise(rng, width, depth, 33, 19)
    pigment = bands + growth + knot + warp * 4.2 + pores * 2.3
    # 由木材收边和油蜡的柔和纹理表达凹缝，细缝随斜视过滤。
    end_edge = np.minimum(rows, depth - 1 - rows)
    side_edge = np.minimum(columns, width - 1 - columns)
    edge = np.minimum(side_edge, end_edge * 1.12)
    width_px = RESOLUTION / (2. * HALF_SPAN) * .010
    pigment -= 21.5 * np.exp(-((edge + .12) / width_px) ** 2)
    pigment += 3.0 * np.exp(-((side_edge - width_px * 1.40) / (width_px * .61)) ** 2)
    variation = (1.0, .86, .72)
    return np.clip(timber + pigment[:, :, None] * variation, 0, 255)


def write_oak(path):
    rng = np.random.default_rng(29701)
    image = np.empty((RESOLUTION, RESOLUTION, 3), dtype=np.float32)
    palette = np.array(((154, 119, 87), (149, 113, 82), (161, 125, 95), (148, 116, 90),
                        (158, 122, 89), (153, 116, 84)), dtype=np.float32)
    origin = 0
    column = 0
    while origin < RESOLUTION:
        end = min(RESOLUTION, origin + int(rng.uniform(.031, .049) * RESOLUTION))
        start = 0
        previous = -1
        while start < RESOLUTION:
            if start == 0:
                fraction = (.19, .33, .26, .13)[column % 4]
            else:
                fraction = rng.uniform(.24, .41)
            cut = min(RESOLUTION, start + int(fraction * RESOLUTION))
            if RESOLUTION - cut < 65:
                cut = RESOLUTION
            material = int(rng.integers(len(palette)))
            if material == previous:
                material = (material + 1) % len(palette)
            timber = palette[material] + rng.uniform(-3., 3.)
            image[start:cut, origin:end] = _paint_board(rng, end - origin, cut - start, timber)
            previous = material
            start = cut
        origin = end
        column += 1
    pos = (np.arange(RESOLUTION, dtype=np.float32) + .5) / RESOLUTION
    margin = np.minimum(pos, 1.0 - pos) * HALF_SPAN * 2.0
    # 轻微的墙脚接触暗部和大尺度胶质色差，不预烘家具阴影。
    base_ao = np.exp(-margin / .22)
    indirect = 1.0 - base_ao[:, None] * .16 - base_ao[None, :] * .16
    wash = _band_noise(rng, RESOLUTION, RESOLUTION, 8, 8)
    image = image * indirect[:, :, None] + wash[:, :, None] * 2.5
    result = Image.fromarray(np.clip(image + .5, 0, 255).astype(np.uint8))
    result.filter(ImageFilter.GaussianBlur(.43)).save(path, optimize=True)
