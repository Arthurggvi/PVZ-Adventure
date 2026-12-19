## 离线把告示栏与投影画片合进三种海滨底图。保留工作图 Alpha 中的独立溢光场。
extends RefCounted

## 三条地表选择路径共用原画坐标，切换时态和调参时保持一致。
const ALBEDO_KEYS := ["master_original.png", "working_base.png", "ground_finished.png"]

## 按 [param origin] 将透明画片 [param layer] 合入 [param image] 的颜色通道，保留原底图 Alpha。
static func paint(image: Image, layer: Image, origin: Vector2i) -> void:
	var size := layer.get_size() # 画片覆盖的原画整数像素尺寸。
	assert(Rect2i(Vector2i.ZERO, image.get_size()).encloses(Rect2i(origin, size)))
	for y: int in range(size.y): # 画片局部行。
		for x: int in range(size.x): # 画片局部列。
			var ink := layer.get_pixel(x, y) # 画片 Alpha 控制覆盖量。
			if ink.a == 0.0:
				continue
			var pixel := origin + Vector2i(x, y) # 对应母图的实际像素。
			var base := image.get_pixelv(pixel) # Alpha 可能保存灯光控制数据。
			var combined := base.lerp(ink, ink.a) # 画片叠在母图上，保留露出的地表纹理。
			combined.a = base.a
			image.set_pixelv(pixel, combined)
