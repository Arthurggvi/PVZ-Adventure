"""将 ImageGen 绘制的园丁贴图母版按固定图格打包进游戏资源。"""

from argparse import ArgumentParser
from pathlib import Path

from PIL import Image


def pack_sheet(source: Path, output: Path, columns: int, rows: int, tile_size: int) -> None:
    """分别重采样每个图格，避免插值跨到相邻表情或发束。"""
    with Image.open(source) as master:
        rgb = master.convert("RGB")  # 引擎使用不透明的 sRGB 颜色图。
    span_x, span_y = rgb.size  # ImageGen 母版分辨率可高于运行时贴图。
    if abs((span_x * rows) / (span_y * columns) - 1.0) > .025:
        raise ValueError(f"母版比例应与 {columns}×{rows} 格布局一致 {source}")

    atlas = Image.new("RGB", (columns * tile_size, rows * tile_size))  # 图格保持顺序与连续排布。
    for row in range(rows):
        for column in range(columns):
            left, right = (round(x * span_x / columns) for x in (column, column + 1))
            top, bottom = (round(y * span_y / rows) for y in (row, row + 1))
            tile = rgb.crop((left, top, right, bottom)).resize(
                (tile_size, tile_size), Image.Resampling.LANCZOS
            )  # 只重采样，不重新绘制五官或发流。
            atlas.paste(tile, (column * tile_size, row * tile_size))
    atlas.save(output, optimize=True)


def main() -> None:
    """读取两张绘制母版，输出 Godot 角色场景所用的图集。"""
    parser = ArgumentParser(description=__doc__)  # 使用现有 ImageGen 产物即可重建运行时贴图。
    parser.add_argument("face_master", type=Path, help="普通、眨眼、哭泣横排的绘制母版")
    parser.add_argument("hair_master", type=Path, help="四列三行的发束绘制母版")
    parser.add_argument("output", type=Path, help="输出目录")
    args = parser.parse_args()  # 两张母版都必须保留固定的分格顺序。
    args.output.mkdir(parents=True, exist_ok=True)
    pack_sheet(args.face_master, args.output / "gardener_face_atlas.png", 3, 1, 512)
    pack_sheet(args.hair_master, args.output / "gardener_hair_paint.png", 4, 3, 256)


if __name__ == "__main__":
    main()
