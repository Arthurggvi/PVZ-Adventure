"""各姿态独立骨轴包围框；保留原归一化，不使用RBF或跨姿态像素形变。"""
import numpy as np
from scipy.ndimage import distance_transform_edt

## 区域骨轴端点；腿拆成四段，鞋归对应小腿。
BONES = {
    1: ("neck", "eye"), 2: ("pelvis", "neck"), 3: ("pelvis", "neck"),
    4: ("near_shoulder", "near_elbow"), 5: ("near_elbow", "near_wrist"),
    6: ("far_shoulder", "far_elbow"), 7: ("far_elbow", "far_wrist"),
    8: ("pelvis", "neck"), 9: ("spine_root", "spine_top"),
    10: ("near_hip", "near_knee"), 11: ("near_knee", "near_ankle"),
    12: ("far_hip", "far_knee"), 13: ("far_knee", "far_ankle"),
}

## pose_index区分原00与校正姿态，沿用已有角色尺度。
def world_scale(pose_index):
    return 270.0 / (950.0 if pose_index == 0 else 416.0)

## points是源像素，meta是原标注；保持脚中点和基线定义。
def normalized(points, meta, pose_index):
    anchors = meta["anchors"]  # 原语义锚点。
    center = (anchors["near_heel"][0] + anchors["far_heel"][0]) * 0.5  # 原脚中点。
    baseline = meta.get("support_baseline", meta["footline"])  # 原支撑参考线。
    return (np.asarray(points, float) - [center, baseline]) * world_scale(pose_index)

## meta提供端点，region指定骨段；返回像素起点、正交基、角度。
def bone_axes(meta, region):
    start, end = BONES[region]  # 骨轴端点名称。
    origin = np.asarray(meta["anchors"][start], float)  # 源图骨轴起点。
    delta = np.asarray(meta["anchors"][end], float) - origin  # 骨轴向量。
    length = np.linalg.norm(delta)  # 用于安全归一化。
    axis = delta / length if length > 1e-8 else np.array([1.0, 0.0])  # 纵向单位轴。
    basis = np.column_stack((axis, [-axis[1], axis[0]]))  # 纵向u、横向v的正交基。
    return origin, basis, float(np.arctan2(axis[1], axis[0]))

## points为像素，a/b为骨端点；返回到有限骨段的平方距离。
def segment_distance(points, a, b):
    delta = b - a  # 骨段向量。
    fraction = np.clip((points - a) @ delta / max(float(delta @ delta), 1e-8), 0.0, 1.0)  # 最近点参数。
    offset = points - (a + fraction[:, None] * delta)  # 到最近点的偏移。
    return np.einsum("ij,ij->i", offset, offset)

## mask与alpha均只读；新mask覆盖全部可见像素并拆分腿部。
def rig_regions(mask, alpha, meta):
    result = np.asarray(mask, np.uint8).copy()  # 新分区，不覆盖原mask。
    visible = alpha > 0  # 包含抗锯齿边缘的可见像素。
    seeds = (result > 0) & visible  # 作者明确归属的区域像素。
    missing = visible & ~seeds  # 原mask中的可见小缺口。
    if np.any(missing):
        assert np.any(seeds), "可见图像没有区域种子"
        nearest = distance_transform_edt(~seeds, return_distances=False, return_indices=True)  # 最近有效区域。
        result[missing] = result[tuple(nearest[:, missing])]
    result[~visible] = 0
    rows, columns = np.where(result == 3)  # 原骨盆和双腿区域。
    if not len(rows):
        return result
    points = np.column_stack((columns, rows)).astype(float)  # 待分类源像素。
    anchors = meta["anchors"]  # 原髋膝踝位置。
    hip_center = (np.asarray(anchors["near_hip"]) + np.asarray(anchors["far_hip"])) * 0.5  # 髋线中心。
    _, torso_basis, _ = bone_axes(meta, 3)  # 髋上方向沿骨盆到颈部。
    pelvis = (points - hip_center) @ torso_basis[:, 0] >= 0.0  # 髋线以上归骨盆。
    distances = []  # 四条腿骨段的距离列。
    for region in (10, 11, 12, 13):  # 稳定顺序解决等距像素。
        start, end = BONES[region]  # 当前腿骨端点。
        distances.append(segment_distance(points, np.asarray(anchors[start], float), np.asarray(anchors[end], float)))
    labels = np.array([10, 11, 12, 13], np.uint8)[np.argmin(np.column_stack(distances), axis=1)]  # 每像素唯一归属。
    labels[pelvis] = 3
    result[rows, columns] = labels
    assert np.array_equal(result > 0, visible), "分区必须恰好覆盖全部可见像素"
    return result

## padding是源像素余量；返回本图全部区域像素的骨轴世界单位框。
def oriented_bounds(mask, meta, pose_index, region, padding=2.0):
    rows, columns = np.where(mask == region)  # 实际区域的全部像素。
    if not len(rows):
        return None
    origin, basis, _ = bone_axes(meta, region)  # 本姿态独立的真实骨轴。
    local = (np.column_stack((columns, rows)) - origin) @ basis  # 源像素转骨轴坐标。
    return np.r_[local.min(axis=0) - padding, local.max(axis=0) + padding] * world_scale(pose_index)

## units是0..1格点，frame是本姿态世界骨框；只用纯旋转生成端点位置。
def frame_positions(units, frame):
    bounds = np.asarray(frame["bounds"], float)  # 世界单位局部框。
    local = bounds[:2] + np.asarray(units) * (bounds[2:] - bounds[:2])  # 统一格点对应局部位置。
    angle = frame["angle"]  # 实际骨轴角度。
    basis = np.array([[np.cos(angle), -np.sin(angle)], [np.sin(angle), np.cos(angle)]])  # 无剪切旋转。
    return np.asarray(frame["origin"]) + local @ basis.T
