## 单张既有原画及低分辨率轮廓距离场；颜色纹理沿用显存压缩导入。
extends Resource
## 唯一原始美术输入，不包含技能特效。
@export var texture: Texture2D
## 距离场尺寸，归一到角色550高度。
@export var dimensions: Vector2i
## 轮廓距离的压缩R8数值；0.5为边缘，范围为正负32局部像素。
@export var compressed: PackedByteArray
