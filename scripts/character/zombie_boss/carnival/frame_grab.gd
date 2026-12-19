## 玩家也在她的电视里。整台游戏使用视口本身的变换，卡槽、格子、落点和触控共用一个逆变换。
## 屏幕外的眼神、抓在边框上的手与玻璃都随本局拆掉，禁止把歪掉的视口交给菜单。
extends CanvasLayer

## 舞台的原生取景框。
const SIZE := Vector2(1600,900)
## 一幅气得咬牙的近景，向下看正好能从机壳上方瞪到玩家。
var _anger := load("res://assets/adventure/carnival/rush/out_of_frame.webp") as Texture2D
## 手指只有一套，左右手轮流改变腕角和伸出距离。
var _grip := load("res://assets/adventure/carnival/rush/grip.webp") as Texture2D
## 电视外壳与前景原画，手掌画在边框之后。
var _case := Node2D.new()
## 撞到镜头时按实际游戏画面套色，先取景再画裂痕。
var _glass := ColorRect.new()
## 只在需要变色或裂镜的帧保留一份屏幕拷贝。
var _copy := BackBufferCopy.new()
## 玻璃的显影旋钮。
var _coat: ShaderMaterial
## 视口直到节点离树之前有效，保存暂停前的真实画幅。
var _screen: Viewport
## 场外已有的窗口透视。
var _base := Transform2D.IDENTITY
## 上次交给视口的变换，其他系统接管时不抢回控制。
var _own := Transform2D.IDENTITY
## 接管期间才在暂停和离场时恢复。
var _held := false
## 把整个游戏攥起来的进度，零表示只露极窄的镶边。
var _grab := 0.0
## 右手撕电视前拉偏手腕。
var _pull := 0.0
## 脚点传来的瞬时力道。
var _kick := 0.0
## 出拳反应的侧向。
var _side := 1.0
## 整个场面的重心，偏离被砸的那一侧。
var _spring := Vector2.ZERO
## 手指抠边的时间和下一个落点；用于跨帧只响一次。
var _snare := -1.0
## 前一次冲击落在玻璃上的映射中心，舞台像素。
var _epicenter := Vector2.ZERO
## 判断是否该按落点收束裂纹。
var _smash := -1.0
## 银幕被砸开或者最后一锤打穿玻璃。
var _broken := false
## 二阶段原画用的时间，不走引擎全局着色器时钟。
var _beat := 0.0

## 窗框在交互层上方，不放置任何接管焦点的控件。
func _ready() -> void:
	layer = 51
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	_screen = get_viewport()
	_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(_copy)
	_coat = preload("res://scripts/adventure/carnival/scenery.gd").gel(_glass,preload("res://scripts/character/zombie_boss/carnival/broken_glass.gdshader"),Rect2(0,0,1600,900))
	_coat.set_shader_parameter(&"eyes",load("res://assets/adventure/carnival/rush/maskoff.webp"))
	_coat.set_shader_parameter(&"shock",load("res://assets/adventure/carnival/rush/grimace.webp"))
	_coat.set_shader_parameter(&"trick",load("res://assets/adventure/carnival/rush/cheese.webp"))
	add_child(_glass)
	_case.draw.connect(_draw_case)
	add_child(_case)
	hide()

## 来自 [param at] 的冲击，[param force] 指力度。[param ban] 表示电视着地，[param final] 留一道能往外看的口子。
func hit(at: Vector2, force: float, ban: bool, final: bool) -> void:
	_side = -1.0 if at.x>800 else 1.0
	_kick = force
	_spring = Vector2(_side*18.0,14.0 if at.y<555 else -14.0)
	if ban or final:
		_smash = 0.0
		_broken = final
		_epicenter = Vector2(1185,190) if final else at

## 暂停时交给原生菜单。[param _delta] 不推进第二套时钟。
func _process(_delta: float) -> void:
	release()

## 视口不能被剧情、失败或切图永久占用。
func release() -> void:
	if _held and is_instance_valid(_screen) and _screen.global_canvas_transform.is_equal_approx(_own):
		_screen.global_canvas_transform = _base
	_held = false
	hide()

## 离场时即使没有机会走正常关幕也要归还原镜头。
func _exit_tree() -> void:
	release()

## 根据 [param stage] 活动中的技能和 [param show] 的节拍安排甩镜。[param dt] 使用实秒。
func shoot(stage: Node, show: Node, dt: float) -> void:
	var t: float = stage.acts.number.beat if stage.acts.title==&"ban" else -1.0 # 右屏撕裂前先把玩家那一面掰下来。
	_beat = stage.house.music.beat
	_kick = maxf(0.0,_kick-4.67*dt)
	if _smash>=0.0:
		_smash += dt
	if t>=5.88 and _snare<5.88:
		stage.band.fx(&"unsnap",-11.3,0.77)
	if t>=6.27 and _snare<6.27:
		stage.band.fx(&"guywire",-11.7,0.67)
	_snare = t
	var close := smoothstep(5.52,6.41,t) # 指尖卡住壳子，正好跟「关掉」落在一起。
	var yank := smoothstep(8.66,9.92,t) # 先抬右肩。
	var loose := smoothstep(10.03,10.71,t) # 脱手后，镜头弹回棋盘。
	_grab = close*(1.0-loose)
	_pull = yank*(1.0-loose)
	var strength: float = show.dance*(1.0-_grab) # 能操作时只按乐句进出，不使格子不停颠簸。
	var thud: float = show.attack*(1.0-_grab) # 跟唱片走的鼓点。
	var spin := cos(_beat*PI*0.25) # 交替倾倒的方向。
	var pivot := Vector2(800,450) # 整个窗口的光轴。
	var rock := pow(_kick,1.7) # 物理撞击比常态的舞步短促。
	var flare := 0.0 # 杆头冲向观众的最近一格。
	if show.hammer>=4.0 and show.hammer<22.75:
		var hammer: RefCounted = stage.acts.number # 直接取杆头的透视与挥拍。
		flare = hammer.blur*clampf((hammer.swell-1.4)*0.69,0.0,1.0)
	var lurch: float = maxf(0.0,stage.house.music.bloom-0.12)*strength # 乐句第一步向后闪身。
	var tilt := strength*(0.011*spin+0.009*thud*spin)+0.052*rock*_side+0.028*flare*spin # 按实际攻击方向躲。
	var lens := 1.0-strength*0.015+0.012*thud-0.047*lurch-0.053*rock-0.049*flare # 让画幅的外沿露出来。
	var shift: Vector2 = Vector2(4.0*spin*strength,-2.8*thud)+rock*_spring # 站着的几拍不晃。
	tilt += -0.035*_grab+0.093*_pull
	lens -= 0.278*_grab+0.037*_pull
	shift += Vector2(-9.0+21.0*yank,72.0+5.0*cos(t*PI))*_grab
	var shear := 0.041*_grab-0.091*_pull+0.041*rock*_side # 上沿被双手扯住，棋盘还在向下坠。
	var hand := Transform2D(tilt,Vector2(lens,lens+0.008*thud),shear,Vector2.ZERO) # 偏斜仍为仿射，画布自身可做精确拾取。
	var safe := Rect2(13.0,3.0,1574.0,884.0) # 最外面的菜单、左上角时钟、底部血条和卡槽。
	var area := hand*safe # 在旋转和斜切之后测量四个角。
	var fit := minf(1.0,minf(SIZE.x/area.size.x,SIZE.y/area.size.y)) # 反冲过大时先退半步。
	hand = hand.scaled(Vector2.ONE*fit)
	hand.origin = pivot+shift-hand*pivot
	area = hand*safe
	hand.origin += (-area.position).max(Vector2.ZERO)-(area.end-SIZE).max(Vector2.ZERO)
	if not _held:
		_base = _screen.global_canvas_transform
		_held = true
		visible = true
	transform = Transform2D.IDENTITY.scaled(_screen.get_visible_rect().size/SIZE)
	_own = _base*transform*hand*transform.affine_inverse()
	_screen.global_canvas_transform = _own
	_expose(stage,show,flare,rock)
	_case.queue_redraw()

## [param stage] 决定曝光颜色，[param show] 决定裂口何时闭合。[param flare] 取自话筒向镜头的压近量。
## [param rock] 只保留第一下反冲，避免每拍整屏闪白。
func _expose(stage: Node, show: Node, flare: float, rock: float) -> void:
	var impact := 0.0 # 玻璃放射和棱镜折射的共同权重。
	var hole := 0.0 # 从银幕后面朝外看的口子。
	var blink := 0.0 # 弹簧开花时眼睛换片。
	if _smash>=0.0:
		impact = 1.0-smoothstep(0.18,0.92,_smash)
		if _broken and show.hammer>=22.75:
			hole = smoothstep(22.75,23.44,show.hammer)*(1.0-smoothstep(28.6,29.39,show.hammer))
			blink = smoothstep(26.61,26.8,show.hammer)
		if impact==0.0 and hole==0.0:
			_smash = -1.0
	var splash := maxf(0.0,rock-0.26)*0.45+0.38*flare # 受击瞬间的极短留墨。
	var ink := maxf(splash,impact*0.91*(1.0-smoothstep(0.057,0.13,_smash))) # 玻璃落地的两三张底片。
	var blade := 0.0 # 第七把贴着机位划过，从开口能看到真正的表情。
	if stage.acts.title==&"knives":
		var act: RefCounted = stage.acts.number # 只在确实投出第七把时切片。
		var pass_by: float = act.beat+act.cut-act.HITS[-1] # 比格内命中提前三分之一拍。
		blade = smoothstep(-0.34,0.04,pass_by)*(1.0-smoothstep(0.66,1.26,pass_by))
	_glass.visible = maxf(ink,maxf(hole,maxf(impact,blade)))>0.004
	_copy.visible = _glass.visible
	if not _glass.visible:
		return
	var eye: Vector2 = stage.house.get_local_mouse_position() # 玻璃后的目光偏向玩家真正指向的那一格。
	var glance := ((eye-Vector2(800,493))/Vector2(820,452)).limit_length(1.0) # 视线只移动眼宽的一成。
	_coat.set_shader_parameter(&"tear",Vector4(_epicenter.x,_epicenter.y,impact,hole))
	_coat.set_shader_parameter(&"pressure",Vector4(ink,maxf(0.0,_smash),blink,_side))
	_coat.set_shader_parameter(&"sight",glance)
	_coat.set_shader_parameter(&"blade",blade)

## [param rect] 是画框外的一条边。四块底片采样同一张脸，故意把眼睛卡在显示器上沿。
func _outside(rect: Rect2) -> void:
	_case.draw_rect(rect,Color("100613"))
	if _grab<=0.018:
		return
	var wide := 2520.0+169.0*_pull # 她抬起显示器时还把脸往前凑。
	var size := Vector2(wide,wide/_anger.get_size().aspect()) # 保留原生镜头比例。
	var left := Vector2(799.0-17.0*_pull,-144.0-18.0*(_grab-_pull))-size*Vector2(0.511,0.355) # 怒眼按画幅定位。
	var page := rect.intersection(Rect2(left,size)) # 镶边与原画的交集。
	if page.has_area():
		var src := Rect2((page.position-left)/size*_anger.get_size(),page.size/size*_anger.get_size()) # 只画外沿，画框内是真实可玩的游戏。
		_case.draw_texture_rect_region(_anger,page,src,Color(1.0,0.94,0.97,minf(1.0,_grab*2.2)))

## 边框随画面一同离开，出框以外的摄像层不会挡住卡片。
func _draw_case() -> void:
	_outside(Rect2(-640,-621,2880,621))
	_outside(Rect2(-640,900,2880,423))
	_outside(Rect2(-640,0,640,900))
	_outside(Rect2(1600,0,640,900))
	if _grab<0.01:
		return
	_bezel()
	for side: int in [-1,1]: # 从两侧伸来的袖口与机壳外的肩膀相接，指尖停在侧帷。
		var clasp := smoothstep(0.06,0.93,_grab) # 腕先碰壳，指关节才扣下去。
		var width := 475.0+38*_pull*side # 抬右手时一近一远。
		var tall := width/_grip.get_size().aspect() # 反光粉甲需要保留。
		var hook := 124.0-225.0*(1.0-clasp) # 撕屏前把手探到底，避开第一列和最右一列。
		var p := Vector2(800+side*(800+tall-hook),483.0+55*side-73.0*_pull*side) # 手臂在窗口外侧，连到袖子。
		var angle := side*(1.75-0.19*clasp)+0.071*_pull # 先向下摸一把才把电视举起来。
		var pose := Vector2(side,1.0) # 两只手的大拇指都在上侧。
		_case.draw_set_transform(p,angle,pose)
		var cut := Rect2(-width*0.5,0,width,tall) # 最长的指尖只盖住外框和天鹅绒。
		_case.draw_texture_rect(_grip,Rect2(cut.position+Vector2(-18,6),cut.size),false,Color(0.077,0.0,0.04,0.64))
		_case.draw_texture_rect(_grip,cut,false)
	_case.draw_set_transform(Vector2.ZERO)

## 带青铜包角和暗红胶木的机壳。剖面向外长，显像管以内的真实操作空间完整保留。
func _bezel() -> void:
	var border := Rect2(Vector2.ZERO,SIZE) # 有效片面。
	for i: int in 5: # 背面贴在脸上的宽软投影。
		_case.draw_rect(border.grow(46+3*i),Color(0.055,0.015,0.067,0.109),false,16+6*i)
	_case.draw_rect(border.grow(26),Color("140718"),false,53)
	_case.draw_rect(border.grow(44),Color("c65848"),false,5)
	_case.draw_rect(border.grow(32),Color("53132c"),false,17)
	_case.draw_rect(border.grow(23),Color("9a3839"),false,11)
	_case.draw_rect(border.grow(16),Color("ffad6b"),false,4)
	_case.draw_rect(border.grow(9),Color("41152b"),false,9)
	_case.draw_rect(border.grow(4),Color("0b0616"),false,6)
	_case.draw_line(Vector2(-43,-45),Vector2(1643,-45),Color("ffe4a3"),3.5,true)
	_case.draw_line(Vector2(-41,943),Vector2(1641,943),Color("381027"),6.0,true)
	for x: int in [-1,1]: # 四颗铆钉借两侧的金边定出电视的厚度。
		for y: int in [-1,1]: # 翻转角铁，反光保持在左上。
			var corner := Vector2(800+800*x,450+450*y) # 旧式胶木的保护角。
			_case.draw_set_transform(corner,0.0,Vector2(x,y))
			var guard := PackedVector2Array([Vector2(-81,16),Vector2(14,16),Vector2(16,-81),Vector2(48,-62),Vector2(48,26),Vector2(26,48),Vector2(-62,48)]) # 铜皮外形。
			_case.draw_colored_polygon(guard,Color("bf724b"))
			guard.append(guard[0])
			_case.draw_polyline(guard,Color("331029"),4.0,true)
			_case.draw_set_transform(Vector2.ZERO)
			for delta: Vector2 in [Vector2(-53,32),Vector2(32,-53),Vector2(26,26)]: # 两颗固定端和一颗折角钉。
				var nut := corner+delta*Vector2(x,y) # 黄铜圆头。
				_case.draw_circle(nut,7.5,Color("31132b"),true,-1,true)
				_case.draw_circle(nut-Vector2(0,1),5.1,Color("fdc779"),true,-1,true)
				_case.draw_line(nut-Vector2(3,3),nut+Vector2(3,3),Color("662435"),2,true)
