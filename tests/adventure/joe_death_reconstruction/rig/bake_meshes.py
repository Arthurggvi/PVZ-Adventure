"""公共骨长坐标烘焙：所有姿态共用区域并集框，骨起点与末点在纹理格点中严格配准。"""
from pathlib import Path
import json
import numpy as np
from PIL import Image
from pose_mapping import BONES, bone_axes, frame_positions, normalized, oriented_bounds, rig_regions, world_scale

## 工作目录与网格精度：4×4格对应25顶点、32三角形。
ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "assets"
CELLS = 4
## 只处理已有同源PNG与原始标注，不创建姿态图片。
ids = sorted(int(path.stem[-2:]) for path in ART.glob("joe_pose_??.png"))
assert 0 in ids and 1 in ids and len(ids) >= 5, "需要原00及四个校正姿态"
meta = {index: json.loads((ART / f"joe_pose_{index:02d}_anchors.json").read_text()) for index in ids}  # 原标注。
images = {}  # 原始RGBA像素。
masks = {}  # 新骨段分区。
filled = {}  # 原分区缺漏的可见像素数量。
result = {"format": "bone_frames_v3", "grid_cells": CELLS, "ids": ids, "poses": [], "regions": []}  # 公共骨长坐标资源根。
for index in ids:  # 加载各原始姿态。
    image = Image.open(ART / f"joe_pose_{index:02d}.png").convert("RGBA")  # 同源姿态纹理。
    rgba = np.asarray(image)  # 分区校验的原像素。
    original_mask = np.asarray(Image.open(ART / f"joe_pose_{index:02d}_regions.png"))  # 只读原分区。
    assert original_mask.shape == rgba.shape[:2], "区域图与源图尺寸不一致"
    filled[index] = int(np.sum((rgba[:, :, 3] > 0) & (original_mask == 0)))
    masks[index] = rig_regions(original_mask, rgba[:, :, 3], meta[index])
    images[index] = rgba
    Image.fromarray(masks[index]).save(ART / f"rig_regions_{index:02d}.png")
    webp = ART / f"joe_pose_{index:02d}.webp"  # 沿用无损同源纹理路径。
    if not webp.exists() or not np.array_equal(np.asarray(Image.open(webp).convert("RGBA")), rgba):
        image.save(webp, lossless=True, method=6)
    anchors = {name: normalized(np.asarray([point], float), meta[index], index)[0].round(4).tolist() for name, point in meta[index]["anchors"].items()}  # 保持原锚点归一化。
    result["poses"].append({"id": index, "file": webp.name, "mask": f"rig_regions_{index:02d}.png", "size": list(image.size), "anchors": anchors})

def make_grid(cells):
    # 衣摆使用更密格点，使地面接触不牵动整块衣料。
    units = np.array([(x / cells, y / cells) for y in range(cells + 1) for x in range(cells + 1)], float)
    triangles = []
    for y in range(cells):
        for x in range(cells):
            first = y * (cells + 1) + x
            below = first + cells + 1
            triangles.extend([[first, first + 1, below], [first + 1, below + 1, below]])
    return units, np.asarray(triangles, np.int32)
checks = []  # 每区域每姿态的像素覆盖记录。
empty_frames = []  # 由同骨其他姿态推算的空框。
for region, endpoints in BONES.items():  # 13个骨区域分别建立跨姿态公共坐标。
    units, indices = make_grid(12 if region == 8 else 4)
    bounds_by_pose = {index: oriented_bounds(masks[index], meta[index], index, region) for index in ids}  # 含2源像素余量的实际框。
    start, end = endpoints  # 公共骨轴的语义端点。
    lengths = {index: float(np.linalg.norm(np.asarray(meta[index]["anchors"][end]) - meta[index]["anchors"][start])) * world_scale(index) for index in ids}  # 各姿态世界骨长。
    assert min(lengths.values()) > 1e-6, "注册骨轴不能退化"
    normalized_boxes = [bounds_by_pose[index] / lengths[index] for index in ids if bounds_by_pose[index] is not None]  # 各图像素范围转成无量纲骨长坐标。
    boxes = np.asarray(normalized_boxes) if normalized_boxes else np.array([[-0.01, -0.01, 1.01, 0.01]])  # 同骨全部为空时的有限细框。
    union = np.r_[boxes[:, :2].min(axis=0), boxes[:, 2:].max(axis=0)]  # 所有姿态唯一公共区域并集框。
    entry = {"id": region, "bones": list(endpoints), "registration_bounds": union.tolist(), "units": units.tolist(), "frames": [], "positions": [], "uvs": [], "indices": indices.ravel().tolist()}  # 运行时约定数据，额外记录注册框。
    for index in ids:  # 按目标自身骨轴构造。
        origin, basis, angle = bone_axes(meta[index], region)  # 本图实际骨轴。
        bounds = union * lengths[index]  # 同一注册框只乘本姿态骨长，禁止分别归一化bbox。
        if bounds_by_pose[index] is None:
            empty_frames.append([index, region])
        frame = {"origin": normalized(np.asarray([origin]), meta[index], index)[0].round(6).tolist(), "angle": round(angle, 9), "bounds": np.asarray(bounds).round(12).tolist()}  # 世界单位公共骨框。
        assert np.allclose(np.asarray(frame["bounds"]) / lengths[index], union, atol=1e-10), "跨姿态注册框不一致"
        positions = frame_positions(units, frame)  # 保留端点位置供检查和旧工具读取。
        local = np.asarray(frame["bounds"][:2]) + units * (np.asarray(frame["bounds"][2:]) - frame["bounds"][:2])  # 骨框局部坐标。
        pixels = origin + (local / world_scale(index)) @ basis.T  # 逆回本张纹理原像素。
        size = np.array([images[index].shape[1], images[index].shape[0]])  # 完整源纹理尺寸。
        entry["frames"].append(frame)
        entry["positions"].append(positions.round(6).tolist())
        entry["uvs"].append((pixels / size).round(8).tolist())
        edge_a = positions[indices[:, 1]] - positions[indices[:, 0]]  # 第一有向边。
        edge_b = positions[indices[:, 2]] - positions[indices[:, 0]]  # 第二有向边。
        area = edge_a[:, 0] * edge_b[:, 1] - edge_a[:, 1] * edge_b[:, 0]  # 有符号双倍面积。
        assert np.all(area > 1e-8), f"区域{region}姿态{index}退化或翻面"
        rows, columns = np.where(masks[index] == region)  # 待完整覆盖的可见像素。
        if len(rows):
            actual = (np.column_stack((columns, rows)) - origin) @ basis * world_scale(index)  # 像素中心骨轴坐标。
            margin = 0.5 * np.abs(basis[:, 0]).sum() * world_scale(index)  # 像素四角的投影半径。
            box = np.asarray(frame["bounds"])  # 最终量化后的框。
            assert np.all(actual.min(axis=0) - margin >= box[:2] - 1e-5), f"区域{region}姿态{index}低边未覆盖"
            assert np.all(actual.max(axis=0) + margin <= box[2:] + 1e-5), f"区域{region}姿态{index}高边未覆盖"
        checks.append({"pose": index, "region": region, "pixels": int(len(rows)), "flipped": int(np.sum(area <= 0))})
    result["regions"].append(entry)

for index in ids:  # 全部可见像素恰好一次归属。
    visible = images[index][:, :, 3] > 0  # 原图非零透明度像素。
    assert np.array_equal(masks[index] > 0, visible), f"姿态{index}覆盖不是100%"
    assert np.isin(masks[index], [0] + list(BONES)).all(), f"姿态{index}含未知区域"
    assert sum(check["pixels"] for check in checks if check["pose"] == index) == int(visible.sum()), "像素计数不守恒"
output = ART / "pose_meshes.json"  # 最终烘焙数据。
temporary = output.with_suffix(".json.tmp")  # 验证后原子替换，避免读到半份数据。
temporary.write_text(json.dumps(result, separators=(",", ":")), encoding="utf-8")
temporary.replace(output)
report = {"format": result["format"], "poses": ids, "regions": len(BONES), "vertices_per_frame": sum(len(r["units"]) for r in result["regions"]), "triangles_per_frame": sum(len(r["indices"])//3 for r in result["regions"]), "json_bytes": output.stat().st_size, "mask_bytes": {index: (ART / f"rig_regions_{index:02d}.png").stat().st_size for index in ids}, "visible_pixels": {index: int((images[index][:, :, 3] > 0).sum()) for index in ids}, "filled_unlabelled_pixels": filled, "empty_frames": empty_frames, "coverage": "100% including pixel corners", "registration": "shared bounds divided by bone length", "flipped_triangles": 0}  # 实测覆盖与配准摘要。
print(json.dumps(report, ensure_ascii=False))
