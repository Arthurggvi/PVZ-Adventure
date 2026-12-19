## 巨锚的茶壶分镜。继承完整的落点、冲击信号、下沉时钟与回收时刻，只重绘茶壶和液面。
extends MingLanternAnchor

## 与倒茶姿势同款的船锚瓷壶。
const Art := preload("res://scripts/adventure/skills/bubble_cafe/service.gd")
## 以落点的世界高度裁剪壶身。
const CHINA := preload("res://shaders/adventure/bubble_cafe/china.gdshader")
## 壶座在局部原画中的位置；受力、回摆和沉没都绕壶座中心。
const BASE := Vector2(214,325)
## 壶身在战场中的最终宽度，随格距变化。
var _width: float
## 壶身像素向世界单位的等比换算。
var _ratio: float

## 只创建瓷壶、落点拉花和前景溅射层。父类在触地的同一帧发出原技能信号。
func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_width = clampf(extent.x*1.19,172.0,259.0)
	_ratio = _width / Art.POT.size.x
	_surge_material = Art.rosette(self,extent)
	_surge_material.set_shader_parameter(&"reservoir", true)
	_body = Sprite2D.new()
	_body.texture = Art.ITEMS
	_body.region_enabled = true
	_body.region_rect = Art.POT
	_body.region_filter_clip_enabled = true
	_body.centered = false
	_body.offset = -BASE
	_body.scale = Vector2.ONE * _ratio
	_body_material = ShaderMaterial.new()
	_body_material.shader = CHINA
	_body_material.set_shader_parameter(&"surface_y", global_position.y)
	_body.material = _body_material
	add_child(_body)
	_spray = Node2D.new()
	_spray.draw.connect(_draw_spray)
	add_child(_spray)
	_update_pose()

## 触地前按原巨锚的加速轨迹运动，触地后回摆、压入，最终消失在起伏的茶面下。
func _update_pose() -> void:
	var t := _age-IMPACT_TIME # 负值为飞行，零点为唯一命中帧。
	_body_material.set_shader_parameter(&"contact_time",t)
	if t < 0.0:
		_body.position = _fall_tip(_age)
		_body.rotation = lerpf(-0.41,0.035,smoothstep(FALL_START,IMPACT_TIME,_age))
		return
	var sink := smoothstep(SINK_DELAY+0.14,SINK_END,t) # 给壶身留出完整的定格和受力反馈。
	var settle := sin(t*19.0)*exp(-t*6.9) # 触地的一次回摆。
	_body.position = Vector2(-7.0*sink,12.0*(1.0-exp(-34.0*t)) + 12.0*settle + (_ratio*BASE.y+26.0)*sink)
	_body.rotation = 0.035-0.17*settle+0.25*sink
	_surge_material.set_shader_parameter(&"age",t)

## 壶身落下以前以金边托盘倒数，壶身背后的茶丝向上拉开。
func _draw() -> void:
	if _age >= IMPACT_TIME:
		return
	var t := smoothstep(0.0,IMPACT_TIME,_age) # 托盘由实际技能边界缓收至壶座。
	var radius := extent.x*(0.94-0.46*t) # 预兆外圈半长轴。
	var alpha := smoothstep(0.0,0.18,_age) # 进入战场的短淡入。
	MingLanternArt.glow(self,Vector2.ZERO,Vector2(radius*2.94,radius*1.5),Color("512019",alpha*0.62))
	draw_set_transform(Vector2.ZERO,0.0,Vector2(1.0,0.43))
	draw_arc(Vector2.ZERO,radius,0.0,TAU,80,Color(Art.HONEY,alpha*0.91),2.6,true)
	draw_arc(Vector2.ZERO,radius*0.91,0.0,TAU,80,Color(Art.CREAM,alpha*0.84),1.6,true)
	for index: int in 12: # 同一枚托碟上的贝壳状短弧。
		var start := float(index)*PI/6.0 + t*0.67 # 内圈慢转。
		draw_arc(Vector2.ZERO,radius*0.82,start,start+0.29,7,Color(Art.GLASS,alpha*0.79),3.0,true)
	draw_set_transform(Vector2.ZERO)
	for index: int in 6: # 用相对地面不变形的四芒点亮托盘外缘。
		var pos := Vector2.from_angle(index*PI/3.0-t*0.6)*Vector2(radius,radius*0.43) # 椭圆位置。
		Art.glint(self,pos,8.0+5.0*t,Art.HONEY,alpha)
	if _age < FALL_START:
		return
	for index: int in 11: # 由当前壶身向历史姿态采样，避免低帧率时断开。
		var u := index * 0.1 # 壶座上方各股尾迹的横向位置。
		var points := PackedVector2Array() # 每股尾迹独立弯曲。
		var colors := PackedColorArray() # 离壶越远越淡。
		for step: int in 9: # 追溯最近的飞行曲线。
			var back := step*0.125 # 尾迹归一化寿命。
			var offset := Vector2((u-0.5)*_width*(0.64+0.22*back),-_width*0.37) # 壶腹附近起笔。
			offset.x += 8.0*sin(u*7.0+back*5.4+t*13.0)
			points.append(_fall_tip(_age-back*TRAIL_TIME)+offset)
			colors.append(Color(Art.GLASS if index%3==0 else Art.HONEY,(1.0-back)*0.82))
		draw_polyline_colors(points,colors,2.0+float(index%3)*1.13,true)

## 冲击先打亮壶盖，再从壶座向两边喷出茶花，退潮后留下水汽。
func _draw_spray() -> void:
	var t := _age-IMPACT_TIME # 以命中帧为零点。
	if t < 0.0:
		return
	var lid := _body.transform * (Vector2(215,34)-BASE) # 宝石位置跟随壶身旋转。
	Art.glint(_spray,lid,14.0,Art.GLASS,1.0-smoothstep(0.11,0.51,t))
	Art.crown(_spray,t,extent.x*2.12,extent.y*1.25)
	Art.drops(_spray,Vector2.ZERO,extent*Vector2(1.15,1.48),t,34)
	var fade := smoothstep(0.08,0.36,t)*(1.0-smoothstep(0.71,SINK_END,t)) # 烟雾随壶沉入而变淡。
	for side: int in [-1,1]: # 茶面两股蒸汽分别绕开壶身。
		Art.steam(_spray,Vector2(side*_width*0.36,0.0),t+side*0.28,_width*0.47,fade)
	var rim := PackedVector2Array() # 与壶身着色器共用世界坐标，沿壶底水线堆起一层薄薄的奶沫。
	var cream := PackedColorArray() # 中间亮，两端淡入涟漪。
	for index: int in 57: # 采样两种波长，随下沉收束。
		var u := float(index) / 28.0 - 1.0 # 从壶嘴至壶柄覆盖的水面。
		var dx := u * _width * (0.52 - 0.19 * smoothstep(0.67, SINK_END, t)) # 随壶身没入而缩小。
		var x := dx + global_position.x # 世界空间的相位和壶体保持同步。
		var y := 4.0 * sin(x * 0.08 + t * 9.0) + 2.2 * sin(x * 0.18 - t * 7.0) # 两道交错水纹。
		rim.append(Vector2(dx, y))
		cream.append(Color(Art.HONEY.lerp(Art.CREAM, 0.54 + 0.46 * cos(x * 0.17 - t * 6.1)), fade * (1.0 - pow(u, 4))))
	_spray.draw_polyline_colors(rim, cream, 3.1, true)

## [param lighting] 沿茶壶与拉花传播金色反光，沿用共用的低分辨率光场。
func draw_scene_light(lighting: MingLanternLighting) -> void:
	var t := _age - IMPACT_TIME # 冲击前只投小范围移动光。
	if t < 0.0:
		lighting.cast(self,_body.position,Vector2(_width,_width),Art.HONEY,0.26)
		return
	lighting.cast(self,Vector2.ZERO,extent*1.4,Art.CREAM,0.34*(1.0-smoothstep(0.03,0.47,t)))
	lighting.cast(self,Vector2.ZERO,extent*((1.0-exp(-t*7.7))/0.72),Art.HONEY,0.24*(1.0-smoothstep(0.1,1.04,t)),true)
