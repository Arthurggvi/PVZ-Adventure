## 舞台专属的透视摄影棚。机柜、楼梯和硬景在同一个深度缓冲里，原画演员落在空间台心。
extends Node2D

## 雕花、台板、圆台与侧帷。
const Scenery := preload("res://scripts/adventure/carnival/balustrade.gd")
## 背景感光面与中心标记。
const Plan := preload("res://scripts/adventure/carnival/stage_plan.gd")
## 手绘六眼的双侧实体纸扇。
const Plumage := preload("res://scripts/adventure/carnival/iris.gd")
## 共用的手涂网格。
const Wood := preload("res://scripts/adventure/carnival/joinery.gd")
## 光锥由十二边形灯头前端发出。
const FIXTURES := [Vector3(-128,304,-86),Vector3(128,304,-86)]
## 灯筒和投影共用拍点。
const Rhythm := preload("res://scripts/adventure/carnival/rhythm.gd")

## 发片的同一面。离开场景时和本院一起释放。
var box := SubViewport.new()
## 间接照明在夜场才显影。
var _fans := SubViewport.new()
## 两扇羽面在天幕和人像之间。
var _props: MeshInstance3D
## 视场内景片。一次小节只更新灯色，不做几何重建。
var rig := Scenery.new()
## 两个真实灯筒，可分别选择瞄准点。
var _spots: Array[Node3D] = []
## 灯筒前端透镜的面光。
var _glow := Wood.paint()
## 可移动的摄影机。
var _lens := Camera3D.new()
## 原生实景画幅。以透视摄影机的偏心视锥跟随二维字幕机，避免大特写糊成低清画面。
var _output := Sprite2D.new()
## 记录投影前的纵向靴跟高度，用于纵深走台。
var _sole := Plan.MARK.y
## 序幕移机和铜管对答时的水平角、低机位仰角与焦距变化。平时全零。
var orbit := Vector3.ZERO
## 实景摄影机绕光轴的横滚角（弧度）；不影响棋盘摄影机和拾取。
var roll := 0.0
## 镜头变焦倍率。以脚点为中心，和推轨改变透视分别控制。
var zoom := 1.0
## 台前追光装置引出的两束光源位置。
var projector := Vector4(682,26,918,26)

## 预设外部相机只拍这间小剧场。关卡以外不会添加 World3D。
func _ready() -> void:
	box.size = Vector2i(1600,900)
	box.own_world_3d = true
	box.gui_disable_input = true
	box.msaa_3d = Viewport.MSAA_2X
	box.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(box)
	box.add_child(_lens)
	_lens.current = true
	var dark := Environment.new() # 从翼幕后拍进门洞时的暗场。
	dark.background_mode = Environment.BG_COLOR
	dark.background_color = Color("100716")
	_lens.environment = dark
	rig.build(box)
	_fixture()
	_output.centered = false
	_output.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_output.texture = box.get_texture()
	add_child(_output)
	look(Vector3(800,450,1600),Plan.MARK.y)

## [param eyes] 送到第二道拱门前的一对纸扇，六个眼睑与机箱保持正确遮挡。
func feathers(eyes: Plumage) -> void:
	var bounds := Rect2(504,-40,592,368) # 开闭全过程均位于这块弧形舞台以内。
	_fans.size = Vector2i(bounds.size*2)
	_fans.disable_3d = true
	_fans.gui_disable_input = true
	_fans.transparent_bg = true
	_fans.render_target_update_mode = SubViewport.UPDATE_DISABLED
	box.add_child(_fans)
	_fans.canvas_transform = Transform2D(0,Vector2(2,2),0,-2*bounds.position)
	_fans.add_child(eyes)
	var front := QuadMesh.new() # 保留两个物件相交处的真实深度。
	var sheet := Wood.paint() # 比例由投影位置反算。
	sheet.albedo_texture = _fans.get_texture()
	sheet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	sheet.alpha_scissor_threshold = 0.36
	var zoom := Plan.FOCAL/(Plan.FOCAL+489.0) # 藏在屏后，低于冠顶。
	front.size = bounds.size/zoom
	_props = Wood.fit(box,front,sheet)
	_props.position = Plan.lift(bounds.get_center(),zoom)
	change(false)

## [param late] 表示舞台由常态变成深夜场。日场的羽扇停机。
func change(late: bool) -> void:
	_props.visible = late
	_fans.render_target_update_mode = SubViewport.UPDATE_ONCE if late else SubViewport.UPDATE_DISABLED
	rig.turn(late)

## [param view] 的前两项为世界画幅中心，第三项为横向视野。以 [param y] 处的演员脚点定轴，后景和外侧机箱绕轴穿行。
func look(view: Vector3, y: float) -> void:
	var focus := Plan.step_at(y) # 固定该帧的靴跟，不能让拉焦把中线移走。
	_sole = y
	var center := Vector2(view.x,view.y) # 原生摄像机当前的可见范围。
	var w := clampf(view.z,135.0,1792.0) # 特写也曝光整张片面。
	var size := Vector2(w,w*0.5625) # 16 比 9 的原生画幅。
	var travel := clampf(1.0+orbit.z,0.56,1.54) # 推轨时同步改变焦距，透视随之改变。
	var basis := Basis(Vector3.UP,orbit.x)*Basis(Vector3.RIGHT,orbit.y)*Basis(Vector3.BACK,roll) # 先转光轴，再随摇臂俯仰。
	_lens.transform = Transform3D(basis,focus+basis*(Plan.EYE-focus)*travel)
	var pin := Plan.PRINCIPAL+Vector2(0,(y-Plan.PRINCIPAL.y)*(1.0-travel*zoom)) # 推轨和变焦都把靴跟固定在台口。
	var offset := (center-pin)*Vector2(1,-1) # 片窗偏心量。
	var ratio := 8.0/(travel*zoom*Plan.FOCAL) # 近裁面到舞台轴线的比例。
	_lens.set_frustum(size.y*ratio,offset*ratio,8.0,6560.0)
	_output.position = center-0.5*size
	_output.scale = Vector2.ONE*(w/1600.0)
	var left := project(FIXTURES[0]) # 两个追光灯的真实镜片位置。
	var right := project(FIXTURES[1]) # 横摇后仍贴紧灯筒。
	projector = Vector4(left.x,left.y,right.x,right.y)
	box.render_target_update_mode = SubViewport.UPDATE_ONCE

## 将 [param point] 的空间位置投到当前实景像素。可在画幅之外，仍与杆件连接。
func project(point: Vector3) -> Vector2:
	return _output.position+_lens.unproject_position(point)*_output.scale

## [param point] 位于原始台板上的某一靴底，给出横移和纵深合成后的实景像素位置。
func actor(point: Vector2) -> Vector2:
	if orbit==Vector3.ZERO or point.x==Plan.MARK.x:
		return point
	return project(Plan.lift(point,Plan.depth(_sole)))

## [param music] 提供两只灯的瞄准和打击信息，[param color] 取自同场的两块滤色片。
func expose(music: Rhythm, color: Color) -> void:
	if _props.visible:
		_fans.render_target_update_mode = SubViewport.UPDATE_ONCE
	rig.light(color,music.flashers,music.washes,music.lift)
	for i: int in _spots.size(): # 以十二边形灯筒的局部负 Z 对准反光板。
		_spots[i].look_at(Plan.lift(Vector2(music.aim[i],338),1.0),Vector3.BACK)
	_glow.albedo_color = Color(color.lerp(Color("fff2dd"),0.24+0.43*music.meters.w)*(0.32+music.breadth),1.0)

## 追光筒有轴向的四道截面、两侧遮扉和一个朝下的透光镜。光锥本身在空气层投影。
func _fixture() -> void:
	var black := Wood.new() # 灯体和压边。
	var lens := Wood.new() # 镜片。
	var cap := PackedVector3Array() # 依次生成截面。
	var dims := [Vector2(11,41),Vector2(16,34),Vector2(16,14),Vector2(19,8),Vector2(18,0)] # 从尾部到出光口。
	var shades := [Color("100918"),Color("a5483d"),Color("220e20"),Color("74172d"),Color("1a0b1c")] # 独立胶片色板。
	for i: int in dims.size(): # 十二边形反光碗的接缝。
		var next := PackedVector3Array() # 当前截面。
		var size: Vector2 = dims[i] # 半径与轴向位置。
		for j: int in 12: # 六组受光面和六组暗面。
			next.append(Vector3(sin(TAU*j/12.0)*size.x,cos(TAU*j/12.0)*size.x,size.y))
		if cap.is_empty():
			black.cap(next,shades[0])
		else:
			black.skin(cap,next,PackedColorArray([shades[i],shades[i],shades[i].lightened(0.089),shades[i]]))
		cap = next
	lens.cap(cap,Color("fffce8"))
	for side: int in [-1,1]: # 实际遮扉在光口外，有一段暗影。
		black.face(Vector3(14*side,-10,1),Vector3(14*side,10,1),Vector3(22*side,13,-16),Vector3(22*side,-13,-16),Color("100b17"),Color("411425"))
	var drum := black.bake() # 一左一右共用暗面网格。
	var glass := lens.bake() # 出光口网格。
	for p: Vector3 in FIXTURES: # 两台独立朝向，光口为局部原点。
		var head := Node3D.new() # 转轴与镜片重合。
		box.add_child(head)
		head.position = p
		Wood.fit(head,drum,Wood.paint())
		Wood.fit(head,glass,_glow)
		_spots.append(head)
