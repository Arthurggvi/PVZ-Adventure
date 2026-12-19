"""第二步GPU资源烘焙：先运行bake_meshes.py，再运行本脚本；只填背景ID和补坐标变换。"""
import argparse
import json
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt
from pose_mapping import world_scale

## 默认读取现有骨架烘焙输出，不重新分区或修改源姿态。
DEFAULT_ASSETS = Path(__file__).resolve().parents[1] / "assets"
## ID0仅用于输入背景；输出每个像素必须属于13个已有骨段之一。
VALID_IDS = np.arange(1, 14, dtype=np.uint8)

## source是只读原分区；返回只填充原0值的新单通道uint8图。
def fill_background(source):
    if source.ndim != 2 or source.dtype != np.uint8:
        raise ValueError("rig_regions必须为单通道uint8")
    fixed = source > 0  # 作者已经指定的像素，绝不改变归属。
    if not np.any(fixed) or not np.isin(source[fixed], VALID_IDS).all():
        raise ValueError("原分区需要至少一个有效ID，且非0值必须为1..13")
    nearest = distance_transform_edt(~fixed, return_distances=False, return_indices=True)  # 最近非0区域的位置。
    result = source.copy()  # 独立输出数组，不改原mask。
    result[~fixed] = source[tuple(nearest[:, ~fixed])]
    if not np.array_equal(result[fixed], source[fixed]):
        raise AssertionError("原非0区域归属发生变化")
    if not np.isin(result, VALID_IDS).all():
        raise AssertionError("填充后仍存在空白或非法骨段ID")
    return result

## pose为已有JSON记录，meta为源标注；已有scale/offset保留并验证，不静默改比例。
def image_transform(pose, meta):
    transform = dict(pose.get("image_to_local", {}))  # 保留已有字段和自定义元数据。
    scale = float(transform.get("scale", world_scale(int(pose["id"]))))  # 与第一步共用原归一化规则。
    anchors = meta["anchors"]  # 原PNG上的语义像素坐标。
    center = (anchors["near_heel"][0] + anchors["far_heel"][0]) * 0.5  # 第一阶段使用的脚中点。
    baseline = meta.get("support_baseline", meta["footline"])  # 第一阶段使用的桥面基线。
    transform.setdefault("scale", scale)
    transform.setdefault("offset", [-center * scale, -baseline * scale])
    offset = np.asarray(transform["offset"], float)  # 原像素到本地坐标的平移。
    if scale <= 0.0 or not np.isfinite(scale) or offset.shape != (2,) or not np.isfinite(offset).all():
        raise ValueError("image_to_local必须包含正有限比例和两个有限偏移")
    for key, point in anchors.items():  # 验证变换没有改变已有源锚点位置。
        if key not in pose["anchors"]:
            continue
        expected = np.asarray(point, float) * scale + offset  # 从原标注重建本地锚点。
        error = np.linalg.norm(expected - np.asarray(pose["anchors"][key], float))  # 允许原JSON四位小数量化误差。
        if error > 0.0001:
            raise ValueError(f"姿态{pose['id']}锚点{key}与原scale/offset不一致：{error:.6f}")
    return transform

## assets为资源目录；全部输入先校验，再写权重图和完整JSON。
def bake(assets):
    mesh_path = assets / "pose_meshes.json"  # 第一阶段完整骨架资源。
    data = json.loads(mesh_path.read_text(encoding="utf-8"))  # 保留全部原ID、骨框、锚点及附加字段。
    prepared = []  # 校验完成但尚未写出的权重图。
    report = []  # 可见源ID保持数量和输出大小。
    for pose in data["poses"]:  # 以实际pose ID命名，避免把数组索引当作ID。
        index = int(pose["id"])  # 原始姿态标识。
        source_path = assets / f"rig_regions_{index:02d}.png"  # 只读原骨段图。
        with Image.open(source_path) as image:
            source = np.asarray(image).copy()  # 原uint8 ID，不作颜色转换。
        if list(source.shape[::-1]) != list(pose["size"]):
            raise ValueError(f"姿态{index}画布尺寸与pose_meshes不符")
        filled = fill_background(source)  # 用EDT填充整张画布的背景ID。
        meta = json.loads((assets / f"joe_pose_{index:02d}_anchors.json").read_text(encoding="utf-8"))  # 原脚点和基线。
        pose["image_to_local"] = image_transform(pose, meta)
        output = assets / f"skin_weights_{index:02d}.png"  # 独立GPU骨段权重资源。
        prepared.append((output, filled))
        report.append({"pose": index, "preserved_pixels": int((source > 0).sum()), "filled_pixels": int((source == 0).sum())})
    for output, filled in prepared:  # 输入全部通过后逐张原子替换新权重图。
        temporary = output.with_suffix(".png.tmp")  # 防止读取未写完的PNG。
        Image.fromarray(filled).save(temporary, format="PNG", optimize=True)
        temporary.replace(output)
    temporary_json = mesh_path.with_suffix(".json.tmp")  # 完整JSON最后提交。
    temporary_json.write_text(json.dumps(data, separators=(",", ":")), encoding="utf-8")
    temporary_json.replace(mesh_path)
    return {"poses": report, "json_bytes": mesh_path.stat().st_size, "weight_bytes": {output.name: output.stat().st_size for output, _ in prepared}}

## 默认沿用assets；可用--assets指向另一个已完成第一步的资源目录。
def main():
    parser = argparse.ArgumentParser(description=__doc__)  # 明确展示两步重建顺序。
    parser.add_argument("--assets", type=Path, default=DEFAULT_ASSETS)
    args = parser.parse_args()  # 本次资源目录参数。
    print(json.dumps(bake(args.assets.resolve()), ensure_ascii=False))


if __name__ == "__main__":
    main()
