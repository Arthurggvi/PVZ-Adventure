## 按需加载的静态房间插画；尺寸受设计高度约束，缺图使用程序纹章。
extends Control
class_name RiftRoomEmblem

## 房间类型和强调色。
var _kind: String
var _color: Color
var _art: Texture2D

## [param kind] 房间身份，[param accent] 主题色。
func setup(kind: String,accent: Color,height: float=84.0) -> void:
	_kind=kind
	_color=accent
	_art=RiftUiArt.texture(kind)
	custom_minimum_size.y=height
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

## 等比绘制；避免父容器扩展导致低分辨率插画过度放大。
func _draw() -> void:
	if _art!=null:
		var scale_factor: float=minf(size.x/_art.get_width(),minf(size.y,custom_minimum_size.y)/_art.get_height())
		var extent: Vector2=_art.get_size()*scale_factor
		draw_texture_rect(_art,Rect2((size-extent)*0.5,extent),false)
		return
	var center: Vector2=size*0.5 # 纹章统一中心。
	draw_circle(center,34,Color(0.14,0.10,0.08,0.7))
	draw_arc(center,36,0,TAU,48,_color,2.0,true)
	match _kind:
		"combat","elite":
			for direction: int in [-1,1]: # 交叉兵刃。
				var axis: Vector2=Vector2(direction,-1).normalized()
				draw_line(center-axis*19,center+axis*25,_color,6,true)
				draw_line(center-axis*19+Vector2(-7,-direction*7),center-axis*19+Vector2(7,direction*7),_color.darkened(0.3),5,true)
		"shop":
			for index: int in 3: # 堆叠硬币。
				var point: Vector2=center+Vector2(0,12-index*9)
				draw_rect(Rect2(point-Vector2(20,5),Vector2(40,10)),_color.darkened(0.4))
				draw_arc(point,20,0,PI,24,_color,2.0,true)
		"blacksmith":
			draw_colored_polygon(PackedVector2Array([center+Vector2(-25,-13),center+Vector2(23,-13),center+Vector2(13,0),center+Vector2(3,4),center+Vector2(3,12),center+Vector2(15,18),center+Vector2(-15,18),center+Vector2(-3,12),center+Vector2(-3,4)]),_color)
		"event":
			draw_string(ThemeDB.fallback_font,center+Vector2(-11,16),"?",HORIZONTAL_ALIGNMENT_LEFT,-1,42,_color)
		_:
			draw_colored_polygon(PackedVector2Array([center+Vector2(0,-25),center+Vector2(18,0),center+Vector2(0,25),center+Vector2(-18,0)]),_color)
