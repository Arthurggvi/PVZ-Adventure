## 柜台的可拉出旧木抽屉、深绒内衬和右侧收款盘。位于共享三维物件之下。
extends Control

## 从原柜台的桌面与旧布取纹，抽屉材料与本房底景统一。
var stock: Texture2D
## 当前阶段是否露出抽屉；选货位时直接露出原柜台。
var drawer_visible: bool=true
## 收款铜盘仅用于回收。
var sale: bool=true

## [param world] 三维舞台；装饰画布插在底景之上、实物之下。
func mount(world: RiftPhysicalStage) -> void:
	stock=load("res://assets/rift/ui/commerce/shop_room.webp") as Texture2D
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	size=Vector2(1440,810)
	world.get_parent().add_child(self)
	world.get_parent().move_child(self,world.get_index())
	var slide:=create_tween() # 抽屉面从柜台前沿滑入，不拖动命中区。
	position.y=27
	modulate.a=0.0
	slide.tween_property(self,"position:y",0.0,.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	slide.parallel().tween_property(self,"modulate:a",1.0,.14)

## [param rect] 柜板尺寸，[param fill] 木色，[param edge] 铜边，[param radius] 圆角。
func _plate(rect: Rect2,fill: Color,edge: Color,radius: int) -> void:
	var skin:=RiftUiStyle.style(fill,edge,radius) # 该静态装饰仅在换阶段时重绘。
	draw_style_box(skin,rect)

## [param rect] 木料在抽屉上的尺寸，[param source] 原画中干净的桌板区域，[param tint] 染色，[param cut] 四角削去的像素数。
func _wood(rect: Rect2,source: Rect2,tint: Color,cut: float=2.0) -> void:
	var left: float=rect.position.x # 四角构成削边木料，不用通用面板样式。
	var top: float=rect.position.y # 木板顶边。
	var right: float=rect.end.x # 木板右沿。
	var bottom: float=rect.end.y # 木板前沿。
	var points:=PackedVector2Array([Vector2(left+cut,top),Vector2(right-cut,top),Vector2(right,top+cut),Vector2(right,bottom-cut),Vector2(right-cut,bottom),Vector2(left+cut,bottom),Vector2(left,bottom-cut),Vector2(left,top+cut)]) # 与抽屉木料一致的八边轮廓。
	var uvs:=PackedVector2Array() # 在原台面上按矩形取一段连续木纹。
	for point: Vector2 in points: # 每个削角和板面使用同一纹理映射。
		uvs.append((source.position+(point-rect.position)/rect.size*source.size)/stock.get_size())
	draw_polygon(points,PackedColorArray([tint]),uvs,stock)

## [param index] 货格序号。共用木条作隔断，凹格只在上沿及左侧保留深影。
func _pocket(index: int) -> void:
	var column: int=index%3 # 原货架三列中心的真实排列。
	var row: int=floori(index/3.0) # 两排格分别承托前三件和后三件。
	var rect:=Rect2(76+column*190,197+row*192,183,184) # 顶角与实物头部之间留有手指空隙。
	var felt:=rect.grow(-5.0) # 深绒面坐在木框下方。
	draw_rect(rect,Color("#28271c"))
	var swatch:=Rect2(255+column*16,250+row*43,156,138) # 从房间实际旧布的平整部分取细纹和颜色差。
	draw_texture_rect_region(stock,felt,swatch,Color(.53,.68,.62))
	draw_rect(felt,Color(.07,.19,.14,.34))
	draw_rect(Rect2(felt.position,Vector2(felt.size.x,4)),Color(0,0,0,.24))
	draw_rect(Rect2(felt.position+Vector2(0,4),Vector2(3,felt.size.y-4)),Color(0,0,0,.18))
	var lip:=Rect2(rect.position.x,rect.end.y-5,rect.size.x,9) # 实际木质前挡条遮住凹格下边。
	_wood(lip,Rect2(837+column*14,342+row*11,227,11),Color("#c9b494"),1)
	draw_line(lip.position+Vector2(3,1),Vector2(lip.end.x-3,lip.position.y+1),Color("#a78960"),1,true)

## 从手绘旧木、原布凹格、铜角和拉手画出柜台抽屉。
func _draw() -> void:
	if drawer_visible and stock!=null:
		_plate(Rect2(50,123,624,565),Color("#251d16da"),Color("#332719"),11)
		_wood(Rect2(47,118,622,560),Rect2(767,229,610,158),Color("#d0b594"),9)
		_wood(Rect2(60,133,596,58),Rect2(784,285,582,57),Color("#bdac90"),3)
		draw_line(Vector2(57,124),Vector2(659,124),Color("#b19a70"),1.3,true)
		for index: int in 6: # 物品热区及标签保持原有坐标。
			_pocket(index)
		_wood(Rect2(59,599,598,68),Rect2(774,245,594,64),Color("#bb9d7d"),4)
		draw_line(Vector2(63,602),Vector2(653,602),Color("#aa8b63"),1.5,true)
		for point: Vector2 in [Vector2(61,130),Vector2(653,130),Vector2(61,661),Vector2(653,661)]: # 四颗老铜螺钉均压入外框木料。
			draw_circle(point,5,Color("#382b1b"))
			draw_circle(point-Vector2(.5,1),3.5,Color("#b79962"))
			draw_line(point-Vector2(1.5,0),point+Vector2(1.5,0),Color("#6a5333"),1.0)
		for i: int in 2: # 黄铜拉手横跨抽屉底沿。
			var x: float=292+i*127 # 左右拉钉位置。
			draw_circle(Vector2(x,668),7,Color("#6a5132"))
			draw_circle(Vector2(x,667),4,Color("#c5a371"))
		var handle:=PackedVector2Array([Vector2(292,667),Vector2(297,677),Vector2(414,677),Vector2(419,667)]) # 握把留出真实可抓的内侧暗缝。
		draw_polyline(handle,Color("#503e29"),6,true)
		draw_polyline(handle,Color("#be975d"),3,true)
	if sale:
		_plate(Rect2(1240,252,138,28),Color("#ad8957"),Color("#4a341e"),7)
		_plate(Rect2(1247,257,124,15),Color("#211b16"),Color("#634c34"),3)
		draw_line(Vector2(1250,274),Vector2(1371,274),Color("#d1af75"),2.0,true)
		draw_set_transform(Vector2(1202,648),0,Vector2(1,.34))
		draw_circle(Vector2.ZERO,49,Color("#513b26"))
		draw_circle(Vector2(0,-4),49,Color("#bfa16b"))
		draw_circle(Vector2(0,-5),43,Color("#785c39"))
		draw_arc(Vector2(0,-5),39,.1,3.0,25,Color("#a88b59"),2.0,true)
		draw_set_transform(Vector2.ZERO)
