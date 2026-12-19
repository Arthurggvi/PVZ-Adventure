## 预览原始关节驱动的数值逆UV轨；压缩数据只驻留CPU，没有动画帧贴图。
extends Resource
## 动作元信息：帧率、固定采样格、源原画名称和锚点名称。
@export var metadata: Dictionary
## 每帧两个源原画编号，复用同一图时不重复持有纹理。
@export var modes: PackedByteArray
## 每帧真实关节位置，单位为550高度的角色局部坐标。
@export var anchors: PackedFloat32Array
## RGBA半浮点逆UV及R8/RG8交接与轮廓数值；分层只存起手收势，非图像帧。
@export var compressed: PackedByteArray
