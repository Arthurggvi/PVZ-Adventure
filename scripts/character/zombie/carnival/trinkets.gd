## 让弹簧盒与独轮被磁力菇取走时仍是演员手里的同一件道具。
extends RefCounted

## 礼盒、独轮、烟花笑脸和金星，均为 176 像素的独立方格。
const ATLAS_PATH := "res://assets/adventure/carnival/rush/trinkets.webp"

## 按 [param index] 号道具与 [param size] 场内尺寸生成单张。原生吸附流程复制实体节点时仍能绘制。
static func prop(index: int, size: float) -> Sprite2D:
	var item := Sprite2D.new() # 复用同一张图，避免每次吸取解码。
	item.texture = load(ATLAS_PATH) as Texture2D
	item.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	item.hframes = 4
	item.frame = index
	item.scale = Vector2.ONE * (size / 176.0)
	return item

## 在 [param iron] 原位置安装 [param index] 号图案，显示边长 [param size] 像素。原生唯一领取权保持不变。
static func dress(iron: IronNode, index: int, size: float) -> void:
	for part: Node in iron.get_children(): # 老道具留在原位供动画与存档复位。
		if part is CanvasItem:
			(part as CanvasItem).hide()
	iron.add_child(prop(index,size))
