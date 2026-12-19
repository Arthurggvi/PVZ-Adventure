"""主皮肤骨权重烘焙；仅依赖NumPy和Pillow。用法：python rig/bake_body_weights.py [--assets 路径]。"""
import argparse
import json
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

## 默认与运行时同源的资源目录；本脚本不修改输入mask、纹理或JSON。
DEFAULT_ASSETS = Path(__file__).resolve().parents[1] / "assets"
## GPU使用13个骨ID，按顺序装入四张RGBA数据纹理。
BONE_COUNT = 13
## 固定世界像素模糊半径，避免00与其他姿态的软连接宽度改变。
BLUR_WORLD_RADIUS = 3.2
## 臂和腿均由刚性部件呈现；主皮肤的这些零基通道必须完全为0。
RIGID_CHANNELS = np.array([3, 4, 5, 6, 9, 10, 11, 12], dtype=np.intp)

## source为已填满ID图，pose提供既有坐标变换；主皮肤只保留头胸盆衣摆脊柱。
def body_ids(source, pose):
    result = source.copy()  # 主皮肤自己的区域归属。
    transform = pose["image_to_local"]  # 沿用原始比例和原点，不修改它们。
    scale = float(transform["scale"])  # 每源像素对应的世界长度。
    offset = np.asarray(transform["offset"], float)  # 源图到本地世界的偏移。
    if not np.isfinite(scale) or scale <= 0.0 or offset.shape != (2,) or not np.isfinite(offset).all():
        raise ValueError("image_to_local必须包含正有限比例与有限二维偏移")
    changes = {}  # 从主皮肤移交给刚性部件的像素数量。
    arm = np.isin(result, [4, 5, 6, 7])  # 独立机械臂由另四个网格呈现。
    changes["arms_to_chest"] = int(arm.sum())
    result[arm] = 2
    leg = np.isin(result, [10, 11, 12, 13])  # 四个完整腿骨段全部退出主皮肤。
    changes["legs_to_pelvis"] = int(leg.sum())
    result[leg] = 3
    if not np.isin(result, [1, 2, 3, 8, 9]).all():
        raise AssertionError("主皮肤只允许头、胸、盆、衣摆、脊柱ID")
    return result, scale, changes

## ids为重映射后的完整归属图；13张one-hot独立高斯模糊后逐像素归一化。
def smooth_weights(ids, scale):
    weights = np.empty((*ids.shape, BONE_COUNT), dtype=np.float32)  # 每像素13个骨权重。
    radius = BLUR_WORLD_RADIUS / scale  # 换算为当前源图的像素半径。
    for channel in range(BONE_COUNT):  # ID1对应通道0，按原ID顺序保持GPU合同。
        one_hot = (ids == channel + 1).astype(np.uint8) * 255  # 单个骨段的独立二值图。
        blurred = Image.fromarray(one_hot).filter(ImageFilter.GaussianBlur(radius=radius))  # Pillow实现，无SciPy依赖。
        weights[:, :, channel] = np.asarray(blurred, dtype=np.float32)
    total = weights.sum(axis=2, keepdims=True)  # 模糊取整后仍显式重新归一化。
    if np.any(total <= 0.0):
        raise AssertionError("模糊后出现零权重像素")
    weights /= total
    return weights

## weights为浮点归一化权重；最大余数分配使量化后每像素严格合计255。
def quantize_weights(weights):
    scaled = weights * 255.0  # 目标整数权重。
    floor = np.floor(scaled).astype(np.uint8)  # 先取每通道整数下界。
    remainder = 255 - floor.astype(np.int16).sum(axis=2)  # 需要分配的剩余计数。
    if remainder.min() < 0 or remainder.max() >= BONE_COUNT:
        raise AssertionError("归一化权重的量化余数异常")
    order = np.argsort(-(scaled - floor), axis=2, kind="stable")  # 按小数部分从大到小分配，平局按ID稳定排序。
    increments = np.zeros_like(floor)  # 每通道最多补一个计数。
    awards = (np.arange(BONE_COUNT)[None, None, :] < remainder[:, :, None]).astype(np.uint8)  # 当前像素应获补偿的排名。
    np.put_along_axis(increments, order, awards, axis=2)
    result = floor + increments
    if not np.all(result.astype(np.int16).sum(axis=2) == 255):
        raise AssertionError("量化后通道和必须严格为255")
    return result

## assets为既有GPU资源目录；仅输出skin_pack文件，不修改输入mask、JSON或运行时。
def bake(assets):
    data = json.loads((assets / "pose_meshes.json").read_text(encoding="utf-8"))  # 当前完整姿态库。
    report = []  # 每张姿态的修正数量、权重误差和文件大小。
    for pose in data["poses"]:  # 保留实际pose ID，不假定数组顺序。
        index = int(pose["id"])  # 源姿态标识。
        with Image.open(assets / f"skin_weights_{index:02d}.png") as image:
            source = np.asarray(image).copy()  # 只读、全图非0的已有骨ID。
        with Image.open(assets / f"rig_regions_{index:02d}.png") as image:
            regions = np.asarray(image).copy()  # 原分区仅验证与统计；刚性肢体alpha由运行时删除。
        if source.ndim != 2 or source.dtype != np.uint8 or not np.isin(source, np.arange(1, 14)).all():
            raise ValueError(f"姿态{index}的skin_weights必须为完整uint8 ID1..13")
        if source.shape != regions.shape or list(source.shape[::-1]) != list(pose["size"]):
            raise ValueError(f"姿态{index}输入画布尺寸不一致")
        ids, scale, changes = body_ids(source, pose)  # 只改变本地副本。
        weights = smooth_weights(ids, scale)  # 固定世界半径的连续骨权重。
        quantized = quantize_weights(weights)  # 严格守恒的uint8权重。
        channel_error = float(np.max(np.abs(quantized.astype(np.float32) / 255.0 - weights)))  # 每通道最大量化误差。
        if channel_error > 3.0 / 255.0 or np.any(quantized[:, :, RIGID_CHANNELS]):
            raise AssertionError("量化误差过大，或臂腿刚性骨段仍参与主皮肤")
        decoded_sum = np.zeros(source.shape, dtype=np.int16)  # 从实际输出PNG回读验证总权重。
        sizes = {}  # 四张RGBA权重数据纹理的文件大小。
        for pack_index in range(4):  # ID1..4、5..8、9..12、13及三个0通道。
            pack = np.zeros((*source.shape, 4), dtype=np.uint8)  # 填充的三个尾通道必须为0。
            start = pack_index * 4  # 当前包的首个骨通道。
            count = min(4, BONE_COUNT - start)  # 最后一个包只包含骨ID13。
            pack[:, :, :count] = quantized[:, :, start:start + count]
            output = assets / f"skin_pack_{index:02d}_{pack_index}.png"  # 保留原RGBA数值的数据PNG。
            temporary = output.with_suffix(".png.tmp")  # 写完后原子替换，避免读取半份权重图。
            Image.fromarray(pack).save(temporary, format="PNG", optimize=True)
            temporary.replace(output)
            with Image.open(output) as image:
                decoded = np.asarray(image)  # 检查alpha为0时RGB仍逐字节保存。
                if not np.array_equal(decoded, pack):
                    raise AssertionError("PNG存储改变了RGBA权重数据")
                decoded_sum += decoded.astype(np.int16).sum(axis=2)
            sizes[output.name] = output.stat().st_size
        sum_error = int(np.max(np.abs(decoded_sum - 255)))  # 输出文件的最大总和误差，单位为1/255。
        if sum_error > 3:
            raise AssertionError("实际PNG通道总和误差超过3/255")
        report.append({"pose": index, "blur_source_radius": BLUR_WORLD_RADIUS / scale, "changes": changes, "source_rigid_pixels": int(np.isin(regions, [4, 5, 6, 7, 10, 11, 12, 13]).sum()), "zero_rigid_ids": (RIGID_CHANNELS + 1).tolist(), "sum_error_counts": sum_error, "channel_error": channel_error, "bytes": sizes})
    return {"poses": report, "total_bytes": sum(sum(pose["bytes"].values()) for pose in report)}

## 默认读取assets，可用--assets在远程项目路径直接复现，无需SciPy。
def main():
    parser = argparse.ArgumentParser(description=__doc__)  # 展示依赖和用法。
    parser.add_argument("--assets", type=Path, default=DEFAULT_ASSETS)
    args = parser.parse_args()  # 当前输入目录。
    print(json.dumps(bake(args.assets.resolve()), ensure_ascii=False))


if __name__ == "__main__":
    main()
