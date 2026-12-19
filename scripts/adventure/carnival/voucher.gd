## 深夜场验票。先在独立票版上印本局的名字，再沿齿孔把同一张纸撕成两份。
## 覆手、验票、撕票全在字幕后方。不生成背包物品，也不向存档写入观众的选择。
extends Node2D

## 票面印刷、说话者和观众。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 内场执事的手。露出的缝隙都是原画里的指缝。
var _palm := load("res://assets/adventure/carnival/rush/canopy.webp") as Texture2D
## 主持人捏住票角的手腕。
var _pin := load("res://assets/adventure/carnival/rush/pinch.webp") as Texture2D
## 剧院印章，普通场开幕时曾经从屋顶落下来。
var _brand := load("res://assets/adventure/carnival/rush/title.webp") as Texture2D
## 检票员采用缎带与纸浆两色套印。
const RED := Color("a51c32")
## 纸背从齿痕处泛黄。
const STOCK := Color("ffe5ae")
## 主票和副券的总尺寸。
const SIZE := Vector2(1216,448)
## 票根左侧的针孔列。
const JOIN := 933.0
## 沿撕裂方向的纸丝行数。
const ROWS := 32
## 可复用的票版。第一次验票前才开始排字。
var _type: SubViewport
## 手套从两边合拢的距离，零表示完全在画外。
var _cover := 0.0
## 从指缝看出去时，两手相对偏转的角度。
var _gap := 0.0
## 票面中心在影院中的落点。
var _center := Vector2.ZERO
## 纸相对正面的转角，逆时针托起右半边。
var _angle := 0.0
## 票面前倾及纵向屈曲。
var _bend := 0.0
## 票被举到观众面前的比例。
var _scale := 1.0
## 从顶到底的齿孔撕裂比例。大于一时两边脱离。
var _rip := 0.0
## 两侧手臂抽离的进度。
var _exit := 0.0
## 是否打出入场券。
var _paper := false
## 观众在上一句或本句按住过副券。本次换景有效。
var resisted := false
## 胜利场的不退票戳记。换场时随票撤走。
var cancelled := false
## 抢票的瞬间，按演出时钟计算，不受加速和暂停影响。
var _jerk := 0.0
## 副券实际出现在画面中的范围。
var _stub := Rect2()
## 使用本场道具，绘制时不再查找纹理或向脚本常量挂图。
var _scenery := Art.new()

## 换场和跳过都撤走双手，[param clear] 在离开这一小段时重置抢票记录。
func withdraw(clear := true) -> void:
	hide()
	_paper = false
	cancelled = false
	_cover = 0.0
	_stub = Rect2()
	if clear:
		resisted = false
		_jerk = 0.0

## 用低频静态票版烘焙字体和纹章，避免翻折时再次量字。在念免责声明时就送去印刷。
func prepare() -> void:
	if _type!=null:
		return
	_type = SubViewport.new()
	_type.size = Vector2i(SIZE)
	_type.disable_3d = true
	_type.gui_disable_input = true
	_type.transparent_bg = true
	_type.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_type)
	var plate := Node2D.new() # 烫金与印泥留在同一个纹理上。
	_type.add_child(plate)
	plate.draw.connect(_press.bind(plate))

## [param plate] 的绘图回调。四角斜裁，主票持有人使用档案名，预览关卡无档案时出票给特邀嘉宾。
func _press(plate: Node2D) -> void:
	var points := PackedVector2Array() # 直接把两端和齿孔上的缺口裁空。
	for side: int in [1,-1]: # 上边顺行，下边反向。
		var y := 0.0 if side>0 else SIZE.y # 正在裁剪的长边。
		points.append(Vector2(0 if side>0 else SIZE.x,y+side*53.0))
		points.append(Vector2(47 if side>0 else SIZE.x-47,y))
		for cut: int in 9: # 正票与副券各自有一截半圆形缺口。
			points.append(Vector2(JOIN-side*32.0*cos(PI*cut/8),y+side*32.0*sin(PI*cut/8)))
		points.append(Vector2(SIZE.x-47 if side>0 else 47,y))
		points.append(Vector2(SIZE.x if side>0 else 0,y+side*53))
		for i: int in 11: # 两端的扇形切角。
			var a := PI*i/10.0 # 从上端切向底端。
			points.append(Vector2((SIZE.x if side>0 else 0)-side*43*sin(a),224-side*66*cos(a)))
	plate.draw_colored_polygon(points,STOCK)
	for x: int in [89,378,878,977,1152]: # 票号栏、司仪、标题和副券的铜版分隔。
		plate.draw_line(Vector2(x,24),Vector2(x,424),RED,4,true)
	for y: int in [24,424]: # 纵向的双栏。
		for range_x: Vector2 in [Vector2(42,890),Vector2(975,1170)]: # 不能跨过齿孔。
			plate.draw_line(Vector2(range_x.x,y),Vector2(range_x.y,y),RED,8,true)
			var edge := y+signi(200-y)*13 # 细拦线。
			plate.draw_line(Vector2(range_x.x,edge),Vector2(range_x.y,edge),RED,2,true)
	var pos := Vector2(235,223) # 裁入票面的剧院黑影。
	for i: int in 26: # 放射刻线。
		var dir := Vector2.from_angle(TAU*i/26) # 沿椭圆的刻度。
		plate.draw_line(pos+dir*Vector2(83,111),pos+dir*Vector2(138,180),RED,3,true)
	Art.oval(plate,pos,Vector2(123,145),RED)
	Art.oval(plate,pos,Vector2(114,135),STOCK)
	_scenery.guest(plate,2,pos+Vector2(0,116),Vector2(258,248),-0.08,Color("e84b57"))
	for y: int in [58,389]: # 剧团角星。
		Art.gleam(plate,Vector2(234,y),17,RED)
	plate.draw_texture_rect(_brand,Rect2(403,55,453,236),false)
	plate.draw_rect(Rect2(395,298,467,84),RED)
	var copy := "特 邀 嘉 宾" # 没有有效档案时保留承诺的席位。
	if Global.save_service.is_current_profile_loaded() and not AdventureSession.is_stage_preview:
		var owner_name := Global.user_manager.curr_user_name.strip_edges() # 仅使用玩家游戏内的昵称。
		if not owner_name.is_empty():
			copy = owner_name
	Art.print_at(plate,Vector2(628,338),copy,56,STOCK,416)
	plate.draw_set_transform(Vector2(65,224),-PI/2)
	Art.print_at(plate,Vector2.ZERO,"000  000  001",25,RED,262)
	plate.draw_set_transform(Vector2.ZERO)
	plate.draw_rect(Rect2(978,37,174,375),RED)
	Art.print_at(plate,Vector2(1065,143),"尊",144,STOCK)
	Art.print_at(plate,Vector2(1065,296),"严",144,STOCK)
	for i: int in 23: # 只能沿这条线撕下带有尊严的联次。
		plate.draw_rect(Rect2(JOIN-3,45+i*16,6,9),RED)

## [param point] 为电影画幅内的点击。只允许在撕下之前争夺一次，返回是否确实抓住副券。
func catch_stub(point: Vector2) -> bool:
	if not visible or not _paper or resisted or _rip>0.0 or not _stub.has_area() or not _stub.grow(26).has_point(point):
		return false
	resisted = true
	_jerk = 1.0
	return true

## 观众手掌的合拢量为 [param cover]，指缝角度为 [param crack]。撤手后自动消失。
func shield(cover: float, crack: float) -> void:
	_cover = cover
	_gap = crack
	visible = _cover>0.001 or _paper
	queue_redraw()

## [param rise] 为出票， [param flex] 为用力，[param tear] 从顶端向下扩展，
## [param scatter] 表示撕断后向两侧抛出。[param elapsed] 是当前台词的真实时间，秒。
func lift(rise: float, flex: float, tear: float, scatter: float, elapsed: float) -> void:
	if _type==null:
		prepare()
	_paper = true
	_bend = flex
	_rip = tear
	_exit = scatter
	var tremble := _jerk*cos(83.0*elapsed) # 拉扯前，两边骤停又反向。
	_angle = -0.076+0.28*(1.0-rise)+0.023*sin(5.3*elapsed)+0.07*tremble
	_center = Vector2(787+41*tremble,542+665*(1.0-rise)+11*cos(5.2*elapsed)+flex*46)
	_scale = (0.78+0.20*rise)*(1.0+0.144*flex+0.23*_jerk)
	show()
	queue_redraw()

## [param seconds] 是绝对秒差，暂停时为零。扭腕回弹在交接台词时仍能延续。
func settle(seconds: float) -> void:
	_jerk = maxf(0.0,_jerk-seconds*2.9)

## 纸边沿缝线从上端卷起。[param side] 区分正副两片，[param x] 与 [param y] 为票版坐标。
## 返回投影之前的立体坐标。断开之前，缝线两侧逐点共用同一条曲线，避免整张纸横移冒充撕裂。
func _curl(side: int, x: float, y: float) -> Vector3:
	var sx := x/SIZE.x # 横向纸纹。
	var sy := y/SIZE.y # 当前的齿孔行。
	var split := clampf(_rip*1.164-sy,0,1) # 撕口上端先张开，底部仍合拢。
	var inside := 1.0-smoothstep(0.0,155.0,absf(x-JOIN)) # 沿折缝的翘边。
	var fold := sin(PI*sx)*(0.53+0.89*_bend) # 手指越用力，纸张越朝胸前凹下。
	var arc := sin(PI*sy) # 中间更鼓。
	var p := Vector3(x-SIZE.x*0.5,y-SIZE.y*0.5,0.0) # 小孔相机前的纸片。
	p.z = -112.0*fold+86.0*sin(3.6*sx+0.08)*arc*_bend+37.0*cos(sy*PI)
	p.y += 34*fold+0.106*p.x*_bend
	p.z += (74.0*side+82*inside)*split
	p.x += side*(108*split+882*_exit*_exit)
	p.y += side*(split*-93-413*_exit)+(214 if side<0 else -226)*_exit*_exit
	p.z += (493 if side>0 else -107)*_exit
	var pivot := 1066.0 if side>0 else 469.0 # 两片票绕各自中心散开。
	var planar := Vector2(p.x+SIZE.x*0.5-pivot,p.y).rotated(side*_exit*1.29) # 纸片独自翻转。
	var tilt := (planar+Vector2(pivot-SIZE.x*0.5,0)).rotated(_angle) # 仍保有整票在镜前的倾角。
	return Vector3(tilt.x,tilt.y,p.z)

## [param p] 按 1.3 米焦距换算回电影像素。
func _project(p: Vector3) -> Vector2:
	return _center+Vector2(p.x,p.y)*_scale*1270.0/(1270.0-p.z)

## [param side] 为右侧票根或左侧票身。每半张用一批三角形，UV 沿胶印纸纹保持连续。
func _half(side: int) -> void:
	var cols := 5 if side>0 else 16 # 严格沿着齿孔竖切。
	var points := PackedVector2Array() # 对应屏幕上的位移。
	var uv := PackedVector2Array() # 共同采样一个票版。
	var colors := PackedColorArray() # 掠过纸面的灯光。
	var indices := PackedInt32Array() # 行间两两交错。
	var bound := Rect2() # 票根点击只看已经露出的部分。
	for j: int in ROWS+1: # 两条纸边同一行起点严格一致。
		var rough := 3.5*sin(j*16.8)+1.52*cos(j*57.2) # 伪随机短纤维，灭灯也不能漂移。
		for i: int in cols+1: # 由撕裂口向外铺纸。
			var x := lerpf(JOIN+rough,SIZE.x if side>0 else 0.0,i/float(cols)) # 齿孔到外缘。
			var y := SIZE.y*j/ROWS # 纵向票版位置。
			var p := _curl(side,x,y) # 未投影的物理位置。
			var point := _project(p) # 前后距离不同，票根比票身更贴近观众。
			var light := clampf(1.0+p.z*0.0011-0.13*_bend*cos(x*0.013),0.49,1.25) # 折面暗部偏绯色。
			points.append(point)
			uv.append(Vector2(x,y)/SIZE)
			colors.append(Color(0.25+0.75*light,light,light,1.0))
			bound = bound.expand(point) if i+j>0 else Rect2(point,Vector2.ZERO)
			if i>0 and j>0:
				var a := points.size()-1 # 本行的外侧顶点。
				var b := a-cols-1 # 上一行的同一列。
				indices.append_array(PackedInt32Array([b-1,b,a,b-1,a,a-1]))
	if side>0:
		_stub = bound
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),indices,points,colors,uv,PackedInt32Array(),PackedFloat32Array(),_type.get_texture().get_rid())

## [param side] 为持票的手。拇指按纸角相同的三维投影取点，指甲下留一小块投影。
func _thumb(side: int) -> void:
	var p := _curl(side,1134.0 if side>0 else 121.0,333 if side>0 else 312) # 拇指落在票面留白。
	var grow := 0.46*_scale*1270.0/(1270.0-p.z) # 透视缩放。
	draw_set_transform(_project(p),_angle+side*(_exit*1.29-0.026),Vector2(side,1)*grow)
	var bounds := Rect2(Vector2(-184,-127),_pin.get_size()) # 将尖指甲定位在前述按压点。
	draw_texture_rect(_pin,Rect2(bounds.position+Vector2(-14,33),bounds.size),false,Color(0.162,0.035,0.065,0.52))
	draw_texture_rect(_pin,bounds,false)
	draw_set_transform(Vector2.ZERO)

## 两只手先后盖下来，验票时最后收起。与字幕分属不同层，始终不会挡住对白。
func _draw() -> void:
	if not visible:
		return
	if _paper:
		for side: int in [-1,1]: # 主票先散，票根擦着右镜片飞出。
			_half(side)
			if side<0 and cancelled:
				var seal := _project(_curl(-1,634,228)) # 退票被拒时只盖一个大叉，不再重复写一遍台词。
				var stamp := Color("da1022ec") # 湿油印。
				draw_set_transform(seal,_angle-0.226)
				draw_circle(Vector2.ZERO,157,stamp,false,12,true)
				draw_circle(Vector2.ZERO,173,stamp,false,5,true)
				for x: int in [-1,1]: # 两条橡皮印的棱边。
					draw_line(Vector2(92*x,-92),Vector2(-92*x,92),stamp,33,true)
				draw_set_transform(Vector2.ZERO)
			_thumb(side)
	if _cover>0.0:
		for side: int in [-1,1]: # 两侧入镜的时机错开两格。
			var enter := clampf(_cover*(1.0 if side>0 else 1.173),0,1) # 左手先一步抵达。
			var dist := 307+963*(1.0-enter)+_gap*622 # 留出手指相扣的部分。
			var point := Vector2(800+side*dist,406+side*54-48*(1.0-enter)) # 虎口位置。
			draw_set_transform(point,side*(-0.087+0.33*(1.0-enter)-0.143*_gap),Vector2(side*1.21,1.34))
			draw_texture_rect(_palm,Rect2(Vector2(-735,-465),_palm.get_size()),false,Color.WHITE if side>0 else Color("c3738a"))
		draw_set_transform(Vector2.ZERO)
