"""从进入原生包的同一批批准像素推导城镇绘制包络。"""
from collections.abc import Callable
from math import floor
from pathlib import Path

import numpy as np
from PIL import Image


def build_render_regions(size: tuple[int, int], read: Callable[[str], np.ndarray]) -> dict:
    """离线检查源像素，运行端直接读取母图坐标。"""
    width, height = size

    def bounds(mask: np.ndarray, padding: int = 0) -> list[int]:
        ys, xs = np.nonzero(mask)
        if not xs.size:
            return []
        x0, y0 = max(0, int(xs.min()) - padding), max(0, int(ys.min()) - padding)
        x1 = min(width, int(xs.max()) + padding + 1)
        y1 = min(height, int(ys.max()) + padding + 1)
        return [x0, y0, x1 - x0, y1 - y0]

    lights = np.zeros((height, width), dtype=bool)
    for name in ("attenuation_maps/receivers.rgba32f", "finish_maps/local_emission.png",
                 "finish_maps/source_halo.png"):
        lights |= np.any(read(name) != 0, axis=2)
    # 合并含有效像素的 64px 网格。每个矩形仍以原画坐标作最近邻采样。
    light_regions: list[list[int]] = []
    runs: dict[tuple[int, int], list[int]] = {}
    for y in range(0, height, 64):
        spans: list[tuple[int, int]] = []
        for x in range(0, width, 64):
            if not lights[y:y + 64, x:x + 64].any():
                continue
            right = min(x + 64, width)
            if spans and spans[-1][1] == x:
                spans[-1] = (spans[-1][0], right)
            else:
                spans.append((x, right))
        next_runs = {}
        for x, right in spans:
            rect = runs.pop((x, right), [x, y, right - x, 0])
            rect[3] = min(y + 64, height) - rect[1]
            next_runs[x, right] = rect
        light_regions.extend(runs.values())
        runs = next_runs
    light_regions.extend(runs.values())

    canopy = read("wind_assets/canopy_weights.png")
    wind_regions = [
        bounds(canopy[:, :, 0] != 0, 10),
        bounds(canopy[:, :, 1] != 0, 10),
        bounds(read("wind_assets/awning_support.png")[:, :, 0] != 0, 10),
    ]
    clean = read("assets/clean_light_uv.rgba32f")
    clean_mask = clean[:, :, 2] != 0
    water = read("assets/harbor_masks.png")[:, :, 2] != 0
    guide = np.any(read("entry_assets/harbor.png")[:, :, :2] != 0, axis=2)
    harbor_rect = bounds(water | clean_mask | guide)
    source_min_uv = float(clean[:, :, 0][clean_mask].min()) if clean_mask.any() else 1.0
    # 船旗及码头只在预乘内容非零的位置取光，另为双线性采样保留一圈像素。
    footprints = {
        "boat": ("assets/boat_premult.rgba32f", "wind_assets/boat_without_flag.rgba32f",
                 "wind_assets/flag_premult.rgba32f"),
        "fixed": ("assets/fixed_premult.rgba32f",),
    }
    for part, textures in footprints.items():
        support = np.zeros((height, width), dtype=bool)
        for name in textures:
            support |= np.any(read(name) != 0, axis=2)
        rect = bounds(support, 1)
        if not rect:
            continue
        x, y, w, h = rect
        uv = read(f"assets/{part}_light_uv.rgba32f")
        source_min_uv = min(source_min_uv, float(uv[y:y + h, x:x + w, 0].min()))

    return {
        "schema_version": 1,
        "canvas": [width, height],
        "wind": [region for region in wind_regions if region],
        "harbor": harbor_rect,
        "harbor_input_min_x": max(0, floor(source_min_uv * width) - 1),
        "window_lights": light_regions,
    }


def scan_source(workspace: Path) -> dict:
    """只读原始 PNG 和小端浮点技术场。"""
    with Image.open(workspace / "master_original.png") as master:
        size = master.size
        width, height = size

    def read(name: str) -> np.ndarray:
        path = workspace / name
        if name.endswith(".rgba32f"):
            return np.memmap(path, dtype="<f4", mode="r").reshape(height, width, 4)
        with Image.open(path) as png:
            if png.size != size:
                raise ValueError(f"{name}: 像素尺寸与母图不一致")
            # 调色板先展开；补齐缺省 Alpha，保持 shader 的采样语义。
            return np.array(png.convert("RGBA"))

    return build_render_regions((width, height), read)
