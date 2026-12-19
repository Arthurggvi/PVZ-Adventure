## 约翰的紧凑数值运动轨。只保存源网格和定点空间差分，不保存图像帧。
extends Resource

## 运动采样帧数、每秒采样数及网格宽高。
@export var frame_count: int
@export var fps: int
@export var columns: int
@export var rows: int
## 源网格顶点，单位为 550 高度的角色局部坐标。
@export var base_vertices: PackedByteArray
## DEFLATE 压缩的 1/32 像素双向空间差分。
@export var compressed: PackedByteArray
@export var raw_size: int
