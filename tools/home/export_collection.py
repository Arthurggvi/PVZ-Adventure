"""从家具藏品的模型源生成独立 GLB 与可校验的家园目录。"""
import argparse
from importlib import import_module
import json
import math
from pathlib import Path

from furniture_models import compile_furniture
from starter_gltf import Scene
from starter_walls import build_living_left


FAMILIES = ('media', 'household', 'ambient', 'decor', 'building', 'outdoor')
GROUP_BOUNDARIES = {
    'media': ((9, "电子设备"), (17, "乐器")),
    'household': ((9, "沙发与座椅"), (18, "桌柜"), (26, "卫浴"), (35, "厨房")),
    'ambient': ((10, "灯具"), (17, "水族装饰"), (26, "植物装饰"), (34, "毛绒玩具")),
    'decor': ((9, "墙面装饰"), (19, "生活杂物"), (27, "艺术收藏")),
    'building': ((10, "建筑构件"),),
    'outdoor': ((9, "户外与阳台"),),
    'workshop': ((3, "特殊家具"),),
}


def quoted(value):
    return json.dumps(value, ensure_ascii=False)


def coordinates(values):
    return ', '.join(f"{float(part):.4f}".rstrip('0').rstrip('.') for part in values)


def upward(value):
    return math.ceil(value * 1000 - 1.e-7) / 1000


def descriptor(data, bounds):
    x, y, z = (upward(value) for value in bounds)
    fields = [
        '"name": ' + quoted(data["name"]),
        '"category": &' + quoted(data.get("category", "furniture")),
        f'"size": Vector2({coordinates((x, z))})',
        f'"height": {y:g}',
    ]
    for key in ('group', 'video', 'sound'):
        if key in data:
            fields.append(f'"{key}": {quoted(data[key])}')
    if "mount" in data:
        fields.append('"mount": &' + quoted(data["mount"]))
    for key in ("tabletop", "rug"):
        if data.get(key):
            fields.append(f'"{key}": true')
    for key in ('mount_height', 'top_height', 'light_energy', 'light_height_ratio'):
        if key in data:
            fields.append(f'"{key}": {float(data[key]):g}')
    for key, encode in (('screen', 'Vector2'), ('top', 'Rect2'), ('light', 'Color')):
        if key in data:
            fields.append(f'"{key}": {encode}({coordinates(data[key])})')
    if data.get("motion"):
        lines = [json.dumps(track, ensure_ascii=False, separators=(", ", ": ")) for track in data["motion"]]
        fields.append('"motion": [\n\t\t' + ",\n\t\t".join(lines) + "\n\t]")
    return '{' + ', '.join(fields) + '}'


def validate_motion(identity, scene, tracks):
    """每条轨都必须指向该家具的真实部件，并使用已实现的曲线。"""
    parts = {node["name"] for node in scene.doc["nodes"] if node["name"].startswith("Motion") and "mesh" in node}
    registered = set()
    for track in tracks:
        if len(track) not in (5, 6):
            raise ValueError(f"{identity} has an invalid motion track: {track}")
        name, axis, amount, duration, style, *delay = track
        if name not in parts or axis not in {"x", "y", "z", "rx", "ry", "rz", "sx", "sy", "sz"}:
            raise ValueError(f"{identity} has an invalid motion target: {track}")
        if style not in {"press", "open", "swing", "spin", "idle", "loop"}:
            raise ValueError(f"{identity} has an invalid motion curve: {track}")
        if duration <= 0 or any(not math.isfinite(value) for value in (amount, duration, *delay)):
            raise ValueError(f"{identity} has an invalid motion timing: {track}")
        if style in {"spin", "loop"} and (axis[0] != "r" or amount % 360):
            raise ValueError(f"{identity} spins must use full turns: {track}")
        registered.add(name)
    if registered != parts:
        raise ValueError(f"{identity} has motion parts without any track: {parts - registered}")


def export(output, catalog, families, selected, free_only):
    output.mkdir(parents=True, exist_ok=True)
    items = {}
    total_bytes = 0
    for family in families:
        source = import_module(f"catalog_{family}_models")
        if set(source.ITEMS) != set(source.BUILDERS):
            raise ValueError(f"Each model in {family} needs one catalog entry")
        for index, (identity, data) in enumerate(source.ITEMS.items()):
            if (selected and identity not in selected) or (free_only and data.get("mount")):
                continue
            if identity in items:
                raise ValueError(f"Duplicate furniture ID: {identity}")
            scene, bounds = compile_furniture(identity, source.BUILDERS[identity], compact=True)
            validate_motion(identity, scene, data.get("motion", ()))
            model = output / f"{identity}.glb"
            scene.write(model)
            total_bytes += model.stat().st_size
            group = next(label for limit, label in GROUP_BOUNDARIES[family] if index < limit)
            items[identity] = descriptor({"group": group, **data}, bounds)
        if family == "building" and "quartz_picture_window" in items:
            wall = Scene("LivingRoomTallWindow")
            build_living_left(wall, tall_window=True)
            wall.write(output / "collection_left_tall_wall.glb")
        if family == "building" and "spiral_staircase" in items:
            source.spiral_installation().write(output / "collection_spiral_structure.glb")
    if not items or (selected and set(items) != set(selected)):
        raise ValueError(f"Unknown or missing furniture IDs: {set(selected) - set(items)}")
    lines = [
        "## 家园家具藏品。由 tools/home/export_collection.py 从模型和配置生成。",
        "extends RefCounted",
        "",
        "## 按陈列序列保存稳定物品身份与真实米制尺寸。",
        "const ASSETS := {",
        *[f'\t&{quoted(identity)}: {spec},' for identity, spec in items.items()],
        "}",
    ]
    catalog.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"COLLECTION {len(items)} {total_bytes} model bytes")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--catalog", required=True, type=Path)
    # 工作台单独导出目录和缩略图，既有图集的序号不受影响。
    parser.add_argument("--families", nargs="+", choices=GROUP_BOUNDARIES, default=list(FAMILIES))
    parser.add_argument("--ids", nargs="*", default=[])
    parser.add_argument("--free-stands", action="store_true")
    args = parser.parse_args()
    export(args.output, args.catalog, args.families, args.ids, args.free_stands)


if __name__ == "__main__":
    main()
