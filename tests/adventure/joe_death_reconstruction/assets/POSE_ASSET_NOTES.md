# 乔：本地姿态资产使用说明

本批文件由现有原画与既有六格生成板确定性裁取、人工轮廓抠图和人工语义标点得到。没有继续生成图像，也没有上传或写入远程项目。

## 文件与尺寸

| 姿态 | 文件 | 画布 | 原图裁取原点 | 支撑底缘 y |
|---|---|---:|---:|---:|
| 00 原始站姿 | joe_pose_00.png | 640×960 | (0, 0) | 958 |
| 01 失衡 | joe_pose_01.png | 512×480 | (0, 56) | 430 |
| 02 断路 | joe_pose_02.png | 512×480 | (514, 56) | 431 |
| 03 反噬 | joe_pose_03.png | 512×480 | (1028, 56) | 433 |
| 04 失撑 | joe_pose_04.png | 512×480 | (0, 504) | 425 |

所有 PNG 均为 RGBA。00 原始像素及透明度未更改；01–04 没有缩放或拉伸，裁出的人物仍处于对应面板的局部坐标。透明边缘采用人工多边形的四倍采样抗锯齿。RGB 是非预乘数据，透明背景的 RGB 不应当作人物有效颜色。

`joe_pose_anchors.json` 是总表，`poses` 包含字符串键 `0` 至 `4`。各姿态另有 `joe_pose_XX_anchors.json`。每张均使用 54 个一致同名语义点。`source_origin` 将局部坐标映射回现有素材板；原画 00 的坐标直接使用原图尺寸。`near` 和 `far` 沿用图中近、远两侧的肢体标记，不是屏幕左右坐标。

`near_heel`、`far_heel`、`near_forefoot`、`far_forefoot` 是鞋形配准点；锁脚应优先看新增的 `near_sole_contact`、`far_sole_contact` 和 `support_baseline`。04 的远侧脚尖抬起，不能将整只鞋强行旋成水平。抗锯齿边缘中极低 alpha 的像素可能使 `silhouette_bbox` 比肉眼有效轮廓多出约 2–3 像素。

## 分区 ID

`joe_pose_XX_regions.png` 是与对应 RGBA 同尺寸的 L 模式整数 ID 图，不是显示用灰度。`joe_pose_XX_regions_color.png` 是查看分区的彩色版本。

| ID | 键 | 区域 |
|---:|---|---|
| 0 | background | 透明区 |
| 1 | head_neck | 头颈与头发 |
| 2 | chest | 胸廓、领口和肩部主体 |
| 3 | pelvis_legs | 骨盆、双腿和鞋 |
| 4 | near_upperarm | 近侧上臂 |
| 5 | near_forearm | 近侧前臂与手 |
| 6 | far_upperarm | 远侧上臂 |
| 7 | far_forearm | 远侧前臂与手 |
| 8 | coat | 衣摆与剩余外套区 |
| 9 | spine | 可见外置脊柱 |

分区是针对可见表面的人工形状区分，不能恢复被遮挡的人体部件。00 的远侧前臂完全被遮挡，因此 ID 7 没有可见像素。分区仅用于约束网格/形变归属，单一区域不等于可直接绕关节旋转的完整分层贴图。

## 质量边界

- 01–04 的平台、标题、标签和背景已去除，暗色衣摆按轮廓保留，外置脊柱环内和明确的手臂缝隙单独挖空。
- 03 的人物外电弧已去除。胸口和手表面原本烘焙在人物 RGB 里的青色电光仍存在；若由运行时重新做闪光，应只压淡这些局部，避免清除真实胸核心。
- 00 的 `far_shoulder`、`far_elbow`、`far_wrist`、`far_palm`、`near_wrist`、`near_palm` 在原画中被遮挡。这些点在 `visibility` 中设为 `visible=false`、`confidence=0.15`，只用作拓扑占位，不能当作可见像素的真值。
- 四个生成姿态相对原画存在发色偏紫、面部和手指形态、胸核心及局部服装细节漂移。它们是可用的过渡参照和局部纹理，不是与原画一一对应的准确重投影。
- 04 的 `coat_lower_left` 位于可见左侧短衣片末端；原长衣摆在这个姿态中大幅移向画面右侧。不要对该点施加与前三格一样的硬性距离约束。`coat_inner_left/right` 和 `coat_mid_left/right` 提供额外可见轮廓点，衣摆仍应允许独立变形。
- 第 05 格包含大面积烘焙爆光，未作为整个人物姿态交付。第 06 格残骸也未混入本批活体姿态。

## 复现和检查

`../assets_work/pose_geometry.py` 保存 01–04 的原始手工轮廓、透明洞、分区和原始 29 点；`extra_landmarks.py` 保存统一补充的 25 点。`idle_pose_geometry.py` 保存原画标点和可见分区。

依次运行 `../assets_work/extract_idle.py` 和 `../assets_work/extract_poses.py` 可复现当前资产。每个脚本均少于 200 行，并附有中文用途说明。需要 Pillow、NumPy；没有使用图像生成接口。

人工查看文件：`../assets_work/pose_00_check.png`、`../assets_work/pose_contact_sheet.png`。每一张透明预览和整张分区联系表已实际查看。程序检查确认 5 张图的关节点键完全一致、54 点全部在画布内、RGBA 和区域 mask 尺寸一致、alpha 小于 128 的像素全部映射为背景 ID 0。
