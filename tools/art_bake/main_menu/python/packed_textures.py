"""无损发布建筑 RG8 蒙版和四组接收光共用的 R32F 图集。"""
from pathlib import Path

import numpy as np

from .texture_regions import CANVAS, bounds


# 港口须保持全画幅的双线性舍入，其余建筑使用 R/G 非零区域加两像素边界。
ENTRY_MASKS = tuple(f"entry_assets/{name}.png" for name in ("home", "library", "shop", "research", "harbor"))
# 逻辑名保持稳定，制作目录及旧包仍可通过同一名称提供 RGBA32F。
RECEIVER = "attenuation_maps/receivers.rgba32f"


def _view(pixels, rect):
    """返回 [x,y,w,h] 在给定像素平面中的视图，保留所有通道。"""
    x, y, width, height = rect
    return pixels[y:y + height, x:x + width]


def _support(plane):
    """全零的单个光组或入口可由一个零 texel 表示。"""
    return bounds(plane) if plane.any() else [0, 0, 1, 1]


def _entry_mask(key, source):
    """保留源图 R/G 字节，逐字节核对裁切结果能重建全画幅蒙版。"""
    width, height = CANVAS # 原画像素尺寸。
    if source.shape[:2] != (height, width):
        raise ValueError(f"{key}: expected the original canvas size")
    full = [0, 0, width, height] # 其它格式或有用的蓝色、透明度沿用原生保存路径。
    if source.ndim != 3 or source.shape[2] not in (3, 4) or source.dtype != np.uint8:
        return full, None
    if source[:, :, 2].any() or (source.shape[2] == 4 and np.any(source[:, :, 3] != 255)):
        return full, None
    rg = source[:, :, :2] # 不经颜色空间或灰度转换。
    rect = full if key == "entry_assets/harbor.png" else _support(np.any(rg, axis=2))
    packed = np.ascontiguousarray(_view(rg, rect)) # 紧密交错的 RG8。
    restored = np.zeros_like(rg) # 裁切范围以外必须能用零值恢复。
    _view(restored, rect)[:] = packed
    if not np.array_equal(restored, rg):
        raise ValueError(f"{key}: full-canvas RG bytes differ")
    return rect, packed


def _receiver_atlas(source):
    """用浮点位模式搬移四个通道，验证图集与元数据可恢复完整原图。"""
    width, height = CANVAS # 旧最近邻纹理先按原画联合支持域裁切。
    if source.shape != (height, width, 4) or source.dtype != np.dtype("<f4") or not np.isfinite(source).all():
        raise ValueError(f"{RECEIVER}: expected finite full-canvas RGBA32F")
    words = source.view("<u4") # 连同符号位保留全部 32 位，不做浮点算术。
    region = _support(np.any(words, axis=2)) # 与旧采样一致的原画坐标和 clamp 边界。
    local = _view(words, region) # 每张源矩形均相对这个裁切域。
    channels = [_support(local[:, :, i] != 0) for i in range(4)] # RGBA 顺序固定。
    atlas_width, atlas_height = 0, 0 # 上排放 G/A，下排放 R/B，每排高度取最大值。
    for row in ((1, 3), (0, 2)): # 当前批准素材得出 1312×872，素材调整后仍由源范围决定。
        row_width = 0
        for channel in row: # 六元组尾部是该光组在图集中的像素起点。
            channel_rect = channels[channel]
            channel_rect.extend((row_width, atlas_height))
            row_width += channel_rect[2]
        atlas_width = max(atlas_width, row_width)
        atlas_height += max(channels[channel][3] for channel in row)

    atlas = np.zeros((atlas_height, atlas_width), dtype="<u4") # 未占用像素初始化为正零。
    for channel, placement in enumerate(channels): # 保留该光组矩形内的所有来源位。
        x, y, w, h, dest_x, dest_y = placement
        atlas[dest_y:dest_y + h, dest_x:dest_x + w] = local[y:y + h, x:x + w, channel]

    restored = np.zeros_like(words, subok=False) # 从最终图集反向还原到完整的四通道原画。
    local_restored = _view(restored, region)
    for channel, placement in enumerate(channels): # 重叠或缺失的有效数据都会在下方核对出错。
        x, y, w, h, dest_x, dest_y = placement
        local_restored[y:y + h, x:x + w, channel] = atlas[dest_y:dest_y + h, dest_x:dest_x + w]
    if not np.array_equal(restored, words):
        raise ValueError(f"{RECEIVER}: reconstructed RGBA32F bits differ")
    return region, {"size": [atlas_width, atlas_height], "channels": channels}, atlas


def prepare(directory: Path, read_pixels):
    """在单次发布目录暂存六张纹理；返回逻辑名、源矩形及图集布局。"""
    inputs, regions = {}, {} # 清单只交给离线保存器，游戏中不读临时文件。

    def stage(key, pixels, image_format):
        path = directory / (key.replace("/", "__") + ".raw") # 每个输入仅存一份紧凑像素。
        pixels.tofile(path)
        inputs[key] = {"file": str(path), "size": [pixels.shape[1], pixels.shape[0]], "format": image_format}

    for key in ENTRY_MASKS: # 矩形保留原画坐标，港口显式记录全画幅。
        regions[key], pixels = _entry_mask(key, read_pixels(key))
        if pixels is not None:
            stage(key, pixels, "RG8")
    regions[RECEIVER], atlas_layout, pixels = _receiver_atlas(read_pixels(RECEIVER))
    stage(RECEIVER, pixels, "RF")
    return inputs, regions, atlas_layout
