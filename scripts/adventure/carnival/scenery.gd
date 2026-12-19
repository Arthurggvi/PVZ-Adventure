## 今夜马戏团的印刷、嵌花和道具。仅用于剧院内的 CanvasItem，不改游戏主题。
extends RefCounted

## 为字幕和节目牌裁出的宋体字集。
const TYPE := preload("res://assets/adventure/carnival/type/Playbill.otf")
## 月亮、礼帽、奖杯、红心、花和麦克风，顺序从左至右。
var _props := load("res://assets/adventure/carnival/house/props.webp") as Texture2D
## 钢琴牙的骷髅奖杯。舞台实物、落区与导播的事故回放共用。
var _idol := load("res://assets/adventure/carnival/rush/idol.webp") as Texture2D
## 用纸箱和冰棍棒糊出来的低价替身。轮到它唱名时也要跟着张嘴。
var _cheap := load("res://assets/adventure/carnival/rush/standin.webp") as Texture2D
## 包厢正面与池座背面，各四名。
var _crowd := load("res://assets/adventure/carnival/house/audience.webp") as Texture2D
## 同一群观众欢呼与起哄的正背面重拍。
var _reactions := load("res://assets/adventure/carnival/house/stalls.webp") as Texture2D
## 剧场灯泡共用的径向衰减表，亮度随距离收束在白炽灯旁。
const BLOOM := preload("res://assets/adventure/carnival/house/bloom.tres")
## 同一盏暖光下的象牙白。
const IVORY := Color("fff0d1")
## 剧院嵌金高光，非发光面使用暗一级的金色。
const GOLD := Color("efb961")
## 同漆黑帷幕拉开一点色差的印刷墨。
const INK := Color("1c0c20")
## 本关的提示灯颜色，与头发末梢呼应。
const RED := Color("ff4269")

## 在 [param target] 的 [param center] 印 [param copy]，按 [param px] 排字，限宽 [param width]。
## [param tint] 只影响文字；[param outline] 指定有无深色描边。
static func print_at(target: CanvasItem, center: Vector2, copy: String, px: int, tint: Color = IVORY,
		width: float = 0.0, outline: int = 0) -> void:
	if copy.is_empty():
		return
	var extent := TYPE.get_string_size(copy,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x # 用真实字宽适配半角、汉字与标点。
	if width > 0.0 and extent > width:
		px = maxi(1, floori(px * width / extent))
		extent = TYPE.get_string_size(copy,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var start := (center + Vector2(-extent * 0.5, (TYPE.get_ascent(px)-TYPE.get_descent(px)) * 0.5)).round() # 字面中心。
	if outline > 0:
		target.draw_string_outline(TYPE, start, copy, HORIZONTAL_ALIGNMENT_LEFT, -1, px, outline, INK)
	target.draw_string(TYPE, start, copy, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)

## [param target] 上以 [param center] 为中心画 [param radii] 半轴的椭圆，使用 [param tint]，调用后还原画笔。
static func oval(target: CanvasItem, center: Vector2, radii: Vector2, tint: Color) -> void:
	target.draw_set_transform(center, 0.0, radii)
	target.draw_circle(Vector2.ZERO, 1, tint)
	target.draw_set_transform(Vector2.ZERO)

## 在 [param target] 的 [param p] 点亮局部炽光。[param radius] 是全暗处的半径，[param tint] 同时控制光色和强度。
static func halo(target: CanvasItem, p: Vector2, radius: float, tint: Color) -> void:
	var edge := Vector2.ONE*radius # 用同一张径向衰减贴图给小灯留亮芯。
	target.draw_texture_rect(BLOOM,Rect2(p-edge,edge*2.0),false,tint)

## 在 [param target] 的 [param p] 作长短角相间的四芒星，使用 [param radius] 和 [param tint]。
static func gleam(target: CanvasItem, p: Vector2, radius: float, tint: Color = IVORY) -> void:
	if radius<1.2 or tint.a<=0.005:
		return # 亚像素内折在画面远端会退化成无法剖分的共线点。
	var r := radius # 短边按长边的六分之一折入。
	var k := radius * 0.17 # 四角之间的内折。
	target.draw_colored_polygon(PackedVector2Array([
		p+Vector2(0,-r),p+Vector2(k,-k),p+Vector2(r*0.8,0),p+Vector2(k,k),
		p+Vector2(0,r),p+Vector2(-k,k),p+Vector2(-r*0.8,0),p+Vector2(-k,-k)]),tint)

## 在 [param target] 以 [param p] 为心绘制 [param index] 道具，边长 [param size]，朝向 [param angle]。
## [param tint] 可用于影子或逆光，[param flip] 用于反装吊具。绘制后恢复画笔。
func prop(target: CanvasItem, index: int, p: Vector2, size: float, angle := 0.0, tint := Color.WHITE, flip := false) -> void:
	target.draw_set_transform(p, angle, Vector2(-1 if flip else 1,1))
	target.draw_texture_rect_region(_props,Rect2(-size*0.5,-size*0.5,size,size),
			Rect2(index%3*512,floori(index/3.0)*512,512,512),tint)
	target.draw_set_transform(Vector2.ZERO)

## 在 [param target] 上以腰部 [param base] 为固定点画一名 [param index] 观众。
## [param size] 表示肩宽和身高，[param angle] 用于探身、倒彩，[param tint] 是座位所在层的受光。
## [param act] 为零时看戏、一时鼓掌、二时嘘台。视角和服装按座位保持。
func guest(target: CanvasItem, index: int, base: Vector2, size: Vector2, angle: float, tint: Color, act := 0) -> void:
	var image: Texture2D = _crowd if act==0 else _reactions # 看戏和举手时使用同一排的腰线。
	var cell := image.get_size()/Vector2(4,2 if act==0 else 4) # 每套上排正面，下排背对摄影机。
	var row := floori(index/4.0)+(2 if act==2 else 0) # 起哄绘制在附加图集下半部。
	target.draw_set_transform(base,angle,Vector2.ONE)
	target.draw_texture_rect_region(image,Rect2(Vector2(-size.x*0.5,-size.y),size),
			Rect2(Vector2(index%4,row)*cell,cell),tint)
	target.draw_set_transform(Vector2.ZERO)

## 让 [param surface] 使用 [param shader] 覆盖 [param area]，无鼠标焦点，返回可独立调参的材质。
static func gel(surface: ColorRect, shader: Shader, area: Rect2) -> ShaderMaterial:
	var film := ShaderMaterial.new() # 每块灯片有独立时钟，暂停跟随导播。
	film.shader = shader
	surface.material = film
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.position = area.position
	surface.size = area.size
	return film

## 在 [param target] 放置金杯，围绕 [param foot] 的底座旋转 [param angle] 弧度。
## [param height] 取原画总高，[param light] 使镜面高光在换手时从牙齿切到红宝石。
func trophy(target: CanvasItem, foot: Vector2, height: float, angle: float, light: float) -> void:
	target.draw_set_transform(foot,angle,Vector2.ONE*height)
	target.draw_texture_rect(_idol,Rect2(-1.0/3.0,-0.986,2.0/3.0,1.0),false)
	target.draw_set_transform(Vector2.ZERO)
	for side: int in [-1,1]: # 左边眼眶，右边桂冠。
		var spark := foot+Vector2(0.156*side,-0.814-0.064*side).rotated(angle)*height # 杯面上的反射点。
		var radius := height*maxf(0.0,(light*side+0.24)*0.123) # 断续闪点，避免长驻在杯面。
		if radius>1.2:
			halo(target,spark,radius*2.72,Color("ffbd5680"))
			gleam(target,spark,radius)

## [param target] 的木棒尾端在 [param foot]，缩放到 [param height]，随手腕转过 [param angle] 弧度。
## [param mouth] 与真人共用音节，开口靠瓦楞纸上下两层分开，发圆唇时开口变窄。
func paper(target: CanvasItem, foot: Vector2, height: float, angle: float, mouth: int) -> void:
	var scale_up := height/1536.0 # 替身的纸板原稿没有额外裁切。
	target.draw_set_transform(foot,angle,Vector2.ONE*scale_up)
	target.draw_texture(_cheap,Vector2(-482,-1533))
	if mouth>0:
		var gap: float = [0,101,36,113,67,43,16][mouth] # 瓦楞纸切缝张开。
		var radius := 55.0 if mouth in [3,5] else 112.0 # 褪色的蜡笔唇缝。
		var at := Vector2(18,-890) # 笑弧最深处。
		var rim := PackedVector2Array() # 沿着纸板上画好的嘴角描。
		for i: int in range(-6,7): # 两端横切。
			var f := i/6.0 # 从杠杆左端到右端。
			rim.append(at+Vector2(radius*f,-4.0-0.0032*radius*radius*f*f-5.8*f))
		for i: int in range(5,-6,-1): # 下颌离开上颌，又在嘴角交接。
			var f := i/6.0 # 用相同横向取样。
			rim.append(at+Vector2(radius*f,gap-(gap+0.0032*radius*radius)*f*f-5.8*f))
		target.draw_colored_polygon(rim,Color("2e1021"))
		if gap>31:
			target.draw_line(at+Vector2(-0.36*radius,gap*0.73),at+Vector2(0.3*radius,gap*0.67),Color("f13a6c"),0.24*gap,true)
	target.draw_set_transform(Vector2.ZERO)
