## 开幕穿越右侧包厢。沿走台摄影机投影近处栏杆和三幅观众原画，最近一席会发现身后的观众。
extends Node2D

## 深度摄影棚只提供投影，台口帷幕在演员和观众之间。
const Opera := preload("res://scripts/adventure/carnival/opera.gd")
## 舞台侧镜片从同一套玻璃底片映出小小的上场人。
const Star := preload("res://scripts/adventure/carnival/performer.gd")
## 前后排的原画。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 侧过身和拿望远镜回看的两格。
var _turn := load("res://assets/adventure/carnival/rush/onlookers.webp") as Texture2D
## 进入这间包厢的镜头。只在这次曝光里使用。
var room: Opera
## 单次穿行从零到一，切走后不留在战斗画面上。
var _time := 0.0
## 使用本场道具，绘制时不再查找纹理或向脚本常量挂图。
var _scenery := Art.new()
## 望远镜上只反射登场时的第一步。
var _reflection := load(Star.COSTUME[Star.Drawings.POSES[&"stride_a"][0]]) as Texture2D

## 只在台口可见时按 [param progress] 走近观众。[param camera] 决定各桌的视觉相对速度。
func glance(camera: Opera, progress: float) -> void:
	room = camera
	_time = progress
	visible = progress>0.12 and progress<0.82
	if visible:
		modulate.a = smoothstep(0.12,0.244,progress)*(1.0-smoothstep(0.73,0.82,progress))
		queue_redraw()

## [param point] 固定在包厢里。人像以 [param index] 和 [param h] 决定角色、身高。
## 只有 [param turn] 的那位从背影换到正脸。让眼镜和舞台左右两只眼形成一次接力。
func _watch(index: int, point: Vector3, h: float, turn := false) -> void:
	var shoe := room.project(point) # 肩线以下锚在绒椅上。
	var head := room.project(point+Vector3.UP*h) # 近处人头比侧栏跑得更快。
	var length := shoe.distance_to(head) # 按竖面的透视取整张原画尺寸。
	var extent := Vector2(0.96,1.0)*length # 帽檐不压扁。
	var angle := Vector2.UP.angle_to(head-shoe) # 消去滚转前的局部竖线。
	var wash := Color("c65167") # 只吃背光。
	if not turn or _time<0.334:
		_scenery.guest(self,4+index,shoe,extent,angle,wash)
		return
	var face := _time>=0.416 # 眼镜对准相机，掠过后一直留在正面。
	var cell := _turn.get_size()/Vector2(4,2) # 上半排为侧脸。
	var region := Rect2(Vector2(index,1 if face else 0)*cell+Vector2(2,2),cell-Vector2(4,4)) # 避开相邻笔触。
	var hit := 1.0-smoothstep(0.519,0.599,_time) # 舞台反光随眼镜一同转向另一边。
	draw_set_transform(shoe,angle-0.092*hit)
	draw_texture_rect_region(_turn,Rect2(Vector2(-extent.x*0.5,-extent.y),extent),region,Color("b3294d").lerp(Color("ffccd0"),hit))
	if face:
		_glass(extent,hit)
	draw_set_transform(Vector2.ZERO)

## 在镜片的局部系里曝光一次。[param bounds] 为人像尺寸，[param light] 在回头的一刹那最亮。
func _glass(bounds: Vector2, light: float) -> void:
	var pose: Array = Star.Drawings.POSES[&"stride_a"] # 望远镜从观众背后看见登场的那个姿势。
	var cut: Rect2 = pose[1] # 全身镜像的原画边界。
	var width := bounds.y*0.037 # 两片玻璃半径接近。
	var extent := cut.size*(1.66*width/cut.size.y) # 靴底不出镜框。
	for x: float in [0.466,0.615]: # 帽子上的两枚眼珠。
		var p := Vector2(x-0.5,-0.55)*bounds # 反光在镜片内部。
		var phase := 0.499 if x<0.5 else 0.524 # 错开一次闪光。
		var ray := 1.0-smoothstep(0.0,0.052,absf(_time-phase)) # 跟在机械咔哒后面。
		draw_circle(p,width,Color(1,0.043,0.271,0.44*light),true,-1,true)
		draw_texture_rect_region(_reflection,Rect2(p-extent*0.5,extent),cut,Color(0.22,0.029,0.185,0.91*light))
		var glint := p+Vector2(-0.65,-0.71)*width # 镜角映出台灯。
		Art.halo(self,glint,width*(1.33+1.54*ray),Color(1,0.195,0.43,0.67*ray))
		Art.gleam(self,glint,width*(0.14+1.63*ray),Art.IVORY)

## [param h] 给出包厢扶手的上边，[param thickness] 为厚度，[param fill] 为哑光或暖铜色。
func _rail(h: float, thickness: float, fill: Color) -> void:
	var points := PackedVector2Array() # 台侧近处直接投影四角。
	for p: Vector3 in [Vector3(396,h,388),Vector3(676,h,388),Vector3(676,h-thickness,388),Vector3(396,h-thickness,388)]: # 沿横梁近侧一圈。
		points.append(room.project(p))
	draw_colored_polygon(points,fill)

## 相机从帽檐和望远镜之间穿过，暗部短暂盖住下一镜。
func _draw() -> void:
	if not visible:
		return
	_watch(0,Vector3(537,207,415),146)
	_watch(2,Vector3(407,169,421),136)
	_rail(207,236,Color("140916"))
	_rail(207,12,Color("410b22"))
	_rail(207,2.9,Color("d44e47"))
	_rail(195,1.5,Color("a62d3c"))
	_watch(1,Vector3(472,257,519),133,true)
