## 回响之灯的茶匙演出。继承原生灯条飞行、着地、引信和事件，不增加计时器或碰撞体。
extends MingLanternRod

## 与瓷壶和切入共用的茶具。
const Art := preload("res://scripts/adventure/skills/bubble_cafe/service.gd")
## 原生落点正上方的杯内液面，单位为局部像素。
const RIM := CONTACT + Vector2(-2.0, -28.0)
## 茶杯、碟沿和前景遮挡采用相同范围。
const PORCELAIN := Rect2(RIM + Vector2(-28.0,-10.0), Vector2(61.0,45.4))

## 使用缩小滤镜保留小图中的金边和杯纹。
func _ready() -> void:
	super()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

## 让匙头落进杯心，着地时只露出柄。摆动与下压由原灯尖的姿态决定。
func _draw() -> void:
	var time := _age - FALL_TIME # 落地后计入引信的战斗秒。
	var pulse := _intensity() # 保持原生引信加速闪动的节奏。
	var reveal := smoothstep(0.0,0.22,_age) # 先上杯，再落匙。
	var bounce := 4.0 * sin(maxf(0.0,time) * 34.0) * exp(-maxf(0.0,time) * 12.0) # 碰杯时小幅回弹。
	var cup := PORCELAIN # 按同样位移裁取前后两半。
	cup.position.y += (1.0 - reveal) * 22.0 + bounce
	MingLanternArt.glow(self, CONTACT + Vector2(0,4), Vector2(91,30), Color("341503",reveal*0.84))
	draw_texture_rect_region(Art.ITEMS, cup, Art.CUP, Color(Color.WHITE,reveal))
	var angle := _angle() # 由匙头指向匙柄，保持从天而降的真实倾角。
	var axis := Vector2.from_angle(angle) # 相对杯心的抬升方向。
	var tip := RIM + _tip() - CONTACT # 原灯尖触地时恰好指向杯面。
	var sink := maxf(0.0,tip.y-RIM.y) # 只埋入茶水以下的部分。
	var length := 95.0 # 露在杯外的装饰端和拦截轮廓相符。
	if time < 0.0:
		_draw_ribbon(tip + axis * 73.0,axis)
	Art.steam(self, RIM + Vector2(0,bounce), _age, 49.0, reveal * 0.92)
	draw_set_transform(tip,angle + PI)
	draw_texture_rect_region(Art.ITEMS, Rect2(-length,-11.4,length,22.8), Art.SPOON)
	draw_set_transform(Vector2.ZERO)
	if sink > 0.0:
		# 从杯中液面起遮住匙头，上沿仍可看到茶水和后杯壁。
		var cut := 0.24 # 茶面在杯图中的高度。
		var front := Rect2(cup.position + Vector2(0,cup.size.y*cut), cup.size*Vector2(1,1-cut)) # 杯前壁。
		var source := Rect2(Art.CUP.position + Vector2(0,Art.CUP.size.y*cut), Art.CUP.size*Vector2(1,1-cut)) # 图集对应区域。
		draw_texture_rect_region(Art.ITEMS,front,source)
	if is_planted:
		_draw_fuse(time,pulse)
		if time < 0.96:
			draw_set_transform(RIM)
			Art.crown(self,time,77.0,39.0)
			draw_set_transform(Vector2.ZERO)
			Art.drops(self,RIM,Vector2(53,47),time,11)
	Art.glint(self,tip + axis*75.0,2.8 + 3.6*pulse,Art.GLASS,0.4 + pulse*0.57)

## [param tip] 向 [param axis] 拉出两道缠绕糖丝，越远越淡。接地时不再绘制。
func _draw_ribbon(tip: Vector2, axis: Vector2) -> void:
	var normal := axis.orthogonal() # 沿飞行法线弯曲。
	for strand: int in 2: # 双股分别为茶金与海蓝。
		var points := PackedVector2Array() # 每股十五段。
		var colors := PackedColorArray() # 尾端透明。
		for i: int in 16: # 由当前匙柄向上按时间采样。
			var u := float(i)/15.0 # 距离尾部的位置。
			points.append(tip + axis * (243.0 * u) + normal * (sin(u*10.0 - _age*22.0 + strand*PI) * 10.0))
			colors.append(Color(Art.HONEY if strand == 0 else Art.GLASS, 0.94 * (1.0-u)))
		draw_polyline_colors(points,colors,3.8,true)

## 杯底计时环显示 [param time] 后剩余引信，末段按 [param pulse] 由金变红。
func _draw_fuse(time: float, pulse: float) -> void:
	var remaining := clampf(1.0-time/fuse_seconds,0.0,1.0) # 可用生命由宿主结算，计时环只指示自然引爆。
	var danger := 1.0-smoothstep(0.0,0.29,remaining) # 最后三成逐渐变为焦糖红。
	var tint := Art.HONEY.lerp(Color("ff4c24"),danger) # 存在时间越短，色温越暖。
	draw_set_transform(CONTACT + Vector2(0,1),0.0,Vector2(1,0.31))
	draw_arc(Vector2.ZERO,35.0,0.0,TAU,48,Color("53220cd1"),3.8,true)
	draw_arc(Vector2.ZERO,35.0,PI*0.5,PI*0.5 + TAU*remaining,48,Color(tint,0.60+pulse*0.4),2.8,true)
	draw_set_transform(Vector2.ZERO)
	var end := Vector2.from_angle(PI*0.5+TAU*remaining)*Vector2(35.0,10.85) # 沿着倒数弧滑动的亮点。
	Art.glint(self,CONTACT + end,4.5+danger*3.0,tint,pulse)
	if danger > 0.0:
		MingLanternArt.glow(self,RIM,Vector2(72,83),Color(tint,pulse*danger*0.53))

## [param canvas] 为原灯条的加色层，只给宝石和杯口少量反光，保留白瓷明暗。
func _draw_light(canvas: Node2D) -> void:
	var pulse := _intensity() # 原生引信的瞬时强度。
	var point := RIM + _tip() - CONTACT + Vector2.from_angle(_angle())*75.0 # 海蓝宝石。
	MingLanternArt.glow(canvas,point,Vector2.ONE*53.0,Color("50ffe6",pulse*0.27))
	if is_planted:
		MingLanternArt.glow(canvas,RIM,Vector2(104,49),Color("ffab42",pulse*0.16))

## 由 [param lighting] 将杯口与匙身高光合成到场上的实际攻击行。
func draw_scene_light(lighting: MingLanternLighting) -> void:
	var point := RIM + _tip() - CONTACT + Vector2.from_angle(_angle())*56.0 # 随原始时间轴移动。
	lighting.cast(self,point,Vector2(84,105),Art.GLASS,0.24*_intensity())
	if is_planted:
		lighting.cast(self,RIM,Vector2(123,78),Art.HONEY,0.35*_intensity())
