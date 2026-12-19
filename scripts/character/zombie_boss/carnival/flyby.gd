## 摄影师眼里的近身扑镜。只持续一次下摆的末端，不遮住下一次着地的警告，也不切走玩家输入。
extends Node2D

## 单幅大透视原画和镜片只在这几帧上屏。
var _still := load("res://assets/adventure/carnival/rush/snatch.webp") as Texture2D
## 玫红与亮黄速度线所在的前景。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 摄影机距掌心最近的位置。
const GRIP := Vector2(0.7,0.51)
## 精确按接触拍驱动鱼眼成像。
var lens := ShaderMaterial.new()
## 抓屏用的特殊透视。不复用远景秋千上缩放的脸。
var swipe := Sprite2D.new()
## 当前扑镜进度，0 和 1 之间。
var rush := 0.0

## 在战场前景里预留近镜。原画不参与碰撞。
func _ready() -> void:
	lens.shader = preload("res://scripts/character/zombie_boss/carnival/lens_bite.gdshader")
	swipe.material = lens
	swipe.texture = _still
	add_child(swipe)
	hide()

## [param u] 为一次扑镜时间，超出范围自动撤掉。返回前景掌心，以便把真被窃植物送到观众面前。
func grab(u: float) -> Vector2:
	visible = u>0.0 and u<1.0
	if not visible:
		return Vector2.INF
	rush = u
	var jump := 1.0-pow(1.0-clampf(u/0.39,0.0,1.0),3.0) # 进画突然刹停。
	var leave := smoothstep(0.71,1,u) # 蹭着镜头左沿荡走。
	var pulse := maxf(0.0,1.0-absf(u-0.36)*5.6) # 只有触镜才跳色。
	var width := 1170.0+419.0*jump+108.0*pulse # 脸与手来自截然不同的透视层。
	swipe.scale = Vector2.ONE*(width/_still.get_width())
	swipe.position = Vector2(800.0+1580*(1.0-jump)-1630*leave,269-193*leave+76*(1.0-jump))
	swipe.rotation = -0.075+0.13*jump-0.41*leave
	lens.set_shader_parameter(&"touch",jump-leave)
	lens.set_shader_parameter(&"shock",pulse)
	queue_redraw()
	return swipe.to_global((GRIP-Vector2.ONE*0.5)*_still.get_size())

## 镜筒外的反光只出现在画幅边缘。
func _draw() -> void:
	var strength := sin(rush*PI) # 开合瞬间退光。
	draw_rect(Rect2(0,0,1600,900),Color(0.15,0.004,0.054,0.46*strength))
	var center := Vector2(1055,315) # 视线从画边指回掌心。
	for j: int in 32: # 长短间隔，给高光留出整块暗面。
		var side := Vector2.RIGHT.rotated((j+0.22*rush)*TAU/32) # 手边向外的射线。
		var far := side*Vector2(1140,705) # 足够到达宽画幅四角。
		var near := 0.78-0.32*strength*float(j%3+1)/3.0 # 画面中心无碎线。
		draw_colored_polygon(PackedVector2Array([center+far*near,center+far+side.orthogonal()*26,
			center+far-side.orthogonal()*26]),Color(1.0,0.28,0.28,0.29*strength))
