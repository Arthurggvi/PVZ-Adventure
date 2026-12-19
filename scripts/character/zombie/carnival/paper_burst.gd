## 纸炮炸开时的四张动画，瞬时白芯缩在格心，红黄卷纸向外飞，尾帧镂空露出受击区。
extends RefCounted

## 每格 320 像素，左至右依次闪芯、破裂、碎边、残屑。
var _ribbon := load("res://assets/adventure/carnival/rush/popstar.webp") as Texture2D

## 供 [param host] 在绘制中调用。[param at] 是其局部中心，[param age] 为爆发后秒数，
## [param radius] 控制最终半径像素，[param angle] 是飞散方向的初始偏转弧度。绘制后还原局部变换。
func paint(host: CanvasItem, at: Vector2, age: float, radius: float, angle := 0.0) -> void:
	if age < 0.0 or age >= 0.42:
		return
	var i := 0 if age < 0.055 else (1 if age < 0.13 else (2 if age < 0.23 else 3)) # 亮斑只持续一两帧。
	var u := age / 0.42 # 最后一张随纸片下落虚化。
	var half := radius * (0.72 + 0.50 * u) # 越过冲击帧后继续扩散。
	host.draw_set_transform(at + Vector2(0,10*u*u),angle + u*.23)
	host.draw_texture_rect_region(_ribbon,Rect2(-half,-half,2*half,2*half),Rect2(i*320,0,320,320),Color(Color.WHITE,clampf(2.3-2.3*u,0.0,1.0)))
	host.draw_set_transform(Vector2.ZERO)
