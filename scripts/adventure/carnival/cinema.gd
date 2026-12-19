## 现场摄影和字幕底片。过场由真实战斗相机取景，台下可操作时严格回到格界机位。
extends Node2D

## 木盖里面有人回敲。和门外使用相同的两下节奏。
signal still_here
## 屏幕印刷。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 合幕之后的场次印记，与开场片名沿用同一幅丝绒底。
const MIDNIGHT := "深夜场"
## 印刷的节目徽记。在过场只露出两次，常规游戏不再悬挂任何报幕副标题。
var _sign := load("res://assets/adventure/carnival/rush/title.webp") as Texture2D
## 夜场的眼与獠牙，三个大字从牙缝间压进来。
var _eclipse := load("res://assets/adventure/carnival/rush/curfew.webp") as Texture2D
## 揭幕和最后关门的其实是同一双手。
var _glove := load("res://assets/adventure/carnival/rush/grip.webp") as Texture2D
## 各景别的光心和水平视野，单位为舞台像素。近景不拉伸单张角色图。
const LENSES := {
	&"title": Vector3(800,181,906),
	&"wide": Vector3(800,192,1346), &"house": Vector3(800,192,1268),
	&"duet": Vector3(564,216,841), &"pedestal": Vector3(800,223,657),
	&"punch": Vector3(800,166,432), &"monitor": Vector3(384,225,391),
	&"portrait": Vector3(384,225,286), &"moon": Vector3(1157,210,725),
	&"floor": Vector3(727,492,1388), &"run": Vector3(905,219,891),
	&"entry": Vector3(800,185,681),
	&"right": Vector3(1042,221,847), &"credit": Vector3(1194,195,492),
}
## 当前中心、视野，用于后景的视差。退出过场时对应完整的舞台。
var view := Vector3(800,450,1600)
## 追拍逃场时由脚下位置给出横移，其他镜头不读。
var runner := 800.0
## 游戏内唯一宿主，保存进入镜头前的可见性。
var game: MainGameManager
## 戏中戏的黑边和相机放大是否生效。
var active := false
## 当前字幕文本，空串不显示说话层。
var caption := ""
## 压轴交战时底部是血条，字幕改在上台与棋盘之间的台唇。
var footnote := false
## 保留上一个镜头的铅字作退场表演，不延长台词或占住口型。
var _loose := ""
## 顺风时是飞散进度，断讯时是干音停止后的秒数。
var _tail := 0.0
## 故障关机的字要整版回扫，顺风时单独卷走。
var _pinch := false
## 屏幕外的竖条遮光量，0 为全亮。
var black := 0.0
## 过场片头显现量，跟随真实手绞幕的开度。
var title := 0.0
## 序幕与深夜场的标题内容。
var chapter := ""
## 给关键帧、签名和拍板使用的单独镜头计时。
var age := 0.0
## 当前摄影机预置。
var lens: StringName
## 玩家有权跳过开场、转场和谢幕。
var skippable := false
## 入镜前可见的战斗层。片尾、跳过和结算抢占时一并交还，不改拾取物的寿命或归属。
var _hidden: Array[CanvasLayer] = []
## 压轴特写不拍突然定格的豌豆、爆炸和阳光。只收掉父级的颜色，不碰子弹、碰撞或拾取的可见状态。
var _filtered: Dictionary[Node2D, Color] = {}
## 齐射时保留每颗电球的原色，子节点的点火色与电弧仍归弹体自己管理。
var _globes: Dictionary[Node2D, Color] = {}
## 电球群专用的减光量。只有持续齐射才压低白芯，单发和稀疏的弹道保持原样。
var _shade := 0.0
## 进入前的官方相机锚点与缩放。
var _original_position: Vector2
## 原始缩放，不假设其他投影的取值。
var _original_zoom: Vector2
## 临时放宽上沿到遮幅后，结束时还原。
var _original_top: int
## 首尾摇镜的起点和终点。
var _start: Vector3
## 正在推进的镜头目标。
var _end: Vector3
## 机位切换持续的真实秒数，零表示硬切。
var _travel := 0.0
## 镜头回落时同步退出黑边。
var _returning := false
## 上下遮幅的当前高度，以 1600 宽为准。
var _bars := 115.0
## 转到主观视角时用的独立片门。永远夹在三维透视的剧台与字幕之间。
var plate := preload("res://scripts/adventure/carnival/shutter.gd").new()
## 进屋演员与替人开门的主持人交接的双人镜头。
var door := preload("res://scripts/adventure/carnival/peephole.gd").new()
## 木盖已合，原生失败回图仍在等尾音。此时不应再闪回刚才的战场。
var sealed := false
## 盖内的最后一对眼睛，负数表示跳过谢幕，直接留黑场。
var _blink := 0.0
## 常规镜头看不见的内侧舞台，只在玻璃琴独演时放进片窗。
var keys := preload("res://scripts/adventure/carnival/keybed.gd").new()
## 只在深夜验票时挡在观众面前的双手。
var ticket := preload("res://scripts/adventure/carnival/voucher.gd").new()
## 给导演直接对准台上某一点的瞬时相机轨迹。零宽保留正在走的轨道。
var aim := Vector3.ZERO
## 有意击穿上下黑边时用的临时画幅。
var gap := 115.0
## 现场风镜只在演出时使用，战斗中不请求全屏拷贝。
var _scope := ColorRect.new()
## 场内后期棱镜，从游戏刚刚画完的舞台取样。
var _lens: ShaderMaterial
## 标题从两边机关弹出后转正的相位。
var name_time := 0.0

## [param battle] 的真实视口是输出画幅的唯一来源。
func setup(battle: MainGameManager) -> void:
	game = battle
	game.bullets.child_entered_tree.connect(_light_in)
	game.bullets.child_exiting_tree.connect(_light_out)
	_lens = Art.gel(_scope,preload("res://scripts/adventure/carnival/objective.gdshader"),Rect2(-2,-2,1604,904))
	_scope.show_behind_parent = true
	_scope.hide()
	add_child(_scope)
	plate.show_behind_parent = true
	add_child(plate)
	door.show_behind_parent = true
	add_child(door)
	keys.show_behind_parent = true
	add_child(keys)
	ticket.show_behind_parent = true
	ticket.withdraw()
	add_child(ticket)
	get_viewport().size_changed.connect(_fit)
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(queue_redraw)
	_fit()

## 只换算画布，游戏坐标保持不变。
func _fit() -> void:
	scale = get_viewport_rect().size/Vector2(1600,900)
	queue_redraw()

## [param nameplate] 为片头标题；空标题可直接进对话近景。
func enter(nameplate: String = "") -> void:
	var camera := game.camera_2d # 仅在暂停或开始种植之前拍片。
	active = true
	skippable = true
	chapter = nameplate
	title = float(not nameplate.is_empty())
	black = 0.0
	_bars = 115.0
	_original_zoom = camera.zoom
	_original_position = camera.position
	_original_top = camera.limit_top
	camera.limit_top = -175
	# 首通钱雨、手持物和全屏植物闪光可能在续场暂停时留在镜头前。只收层，切回棋盘时拾取物仍在原处。
	for path: String in ["CanvasLayerCardSlot","CanvasLayerCardSlotFront","CanvasLayerUI",
			"CanvasLayerDropItem","CanvasLayerTemp","CanvasLayerEffect"]: # 使用本实例的原生画布。
		var panel := game.get_node(path) as CanvasLayer # 不改子控件的输入与冷却。
		if panel.visible:
			_hidden.append(panel)
			panel.hide()
	for field: Node2D in [game.bullets,game.bombs,game.suns]: # 此时已暂停，保留飞行中的精确位置。
		if not _filtered.has(field):
			_filtered[field] = field.modulate
			field.modulate.a = 0.0
	cut(&"title" if not nameplate.is_empty() else &"wide")

## 以 [param preset] 切镜，[param seconds] 为移动时间；不传时保持关键帧式硬切。
func cut(preset: StringName, seconds: float = 0.0) -> void:
	if not active or preset==&"":
		return
	age = 0
	lens = preset
	_travel = seconds
	_returning = preset==&"return"
	var width := get_viewport_rect().size.x/game.camera_2d.zoom.x # 用当前实景接上下一镜，防止闪帧。
	var p := game.camera_2d.position+Vector2(width*0.5,width*0.28125) # 镜头当前中心。
	_start = Vector3(p.x,p.y,width)
	_end = Vector3(800,450,1600) if _returning else LENSES[preset]
	advance(0.0)

## 把上一曝光格的临时改动撤掉。演出暂停时不调用，保留停在台上的最后一帧。
func clean_gate() -> void:
	plate.clear()
	door.clear()
	_scope.hide()
	aim = Vector3.ZERO
	gap = 115.0

## [param degrees] 控制翻滚，[param lens_power] 控制桶形弯曲，[param pitch] 从上下缘改变透视。
## [param drum] 是冲击量，[param at] 为归一光轴。只在过场跟拍，不接受战斗机位滤镜。
func dutch(degrees: float, lens_power: float, pitch: float, drum := 0.0, at := Vector2(0.5,0.5)) -> void:
	if not active:
		return
	var roll := deg_to_rad(degrees) # 真实战斗相机不旋转，四角由棱镜收住。
	var crop := 1.0+0.25*lens_power+0.47*absf(sin(roll))+0.21*absf(pitch) # 切除画布外的三角区域。
	var recoil := Vector2(sin(age*123),cos(age*145))*drum # 越靠镜边拖影越明显。
	_lens.set_shader_parameter(&"axis",at)
	_lens.set_shader_parameter(&"keyhole",door.lens() if door.visible else Vector3.ZERO)
	_lens.set_shader_parameter(&"focal",Vector4(roll,lens_power,pitch,crop))
	_lens.set_shader_parameter(&"shake",Vector3(0.009*recoil.x,0.019*recoil.y,drum))
	_lens.set_shader_parameter(&"flare",0.13*drum*drum)
	_scope.show()

## [param node] 进场立刻接续当前曝光，避免每次分裂的小球先刺亮一帧。
func _light_in(node: Node) -> void:
	if node is ElectricPeaProjectile:
		var globe := node as Node2D # 对应剧院里的一颗独立电球。
		_globes[globe] = globe.modulate
		globe.modulate *= _gel()

## [param node] 离场时取回原色。其余弹道、落点预警和敌方攻击均不走这片滤镜。
func _light_out(node: Node) -> void:
	if _globes.has(node):
		var globe := node as Node2D # 转移或回收前只恢复自己记录过的颜色。
		globe.modulate = _globes[globe]
		_globes.erase(globe)

## 保留冷紫电光，降低白色在木台上的亮度和遮挡；不缩放分裂半径。
func _gel() -> Color:
	return Color.WHITE.lerp(Color(0.80,0.77,1.0,0.245),_shade)

## [param dt] 是表演秒。从亮到暗约 0.08 秒，松开约 0.61 秒，避免穿透球成排离场引起明暗跳变。
func _expose_floor(dt: float) -> void:
	var level := smoothstep(5.0,32.0,_globes.size()) # 只数实际飞行的母球与子球。
	if is_equal_approx(_shade,level):
		return
	_shade = move_toward(_shade,level,dt*(13.0 if level>_shade else 1.65))
	var gel := _gel() # 同一层共用曝光。
	for globe: Node2D in _globes: # 不改物理、伤害与朝向。
		globe.modulate = _globes[globe]*gel

## [param dt] 是表演秒。机位只作摄影机推拉，表演本身仍是离散的角色原画。
func advance(dt: float) -> void:
	age += dt
	if sealed:
		if _blink>=0 and _blink<1.72:
			if _blink<0.415 and _blink+dt>=0.415:
				still_here.emit()
			_blink += dt
			queue_redraw()
		return
	if not active:
		_expose_floor(dt)
		return
	var k := clampf(age/_travel,0.0,1.0) if _travel>0 else 1.0 # 轨道进度。
	var focus := _start.lerp(_end,smoothstep(0.0,1.0,k)) # 一镜内的推拉只影响摄影机。
	if _returning:
		_bars = lerpf(115,0,smoothstep(0.0,1.0,k))
	else:
		focus.z *= 1.0-0.024*sin(minf(1.0,age/4.7)*PI*0.5)
	if lens==&"run":
		focus.x = clampf(runner+105.0,905.0,1600.0-focus.z*0.5)
	if aim.z>0 and not _returning:
		focus = aim
	if not _returning:
		_bars = gap
	view = focus
	var width := focus.z # 依据虚拟视口反算真实缩放。
	var origin := Vector2(focus.x-width*0.5,focus.y-width*0.28125) # 左上锚点，与关卡自带相机一致。
	game.camera_2d.zoom = Vector2.ONE*(get_viewport_rect().size.x/width)
	game.camera_2d.position = origin
	game.camera_2d.force_update_scroll()
	queue_redraw()

## 退出镜头，立即恢复原生战斗空间。[param lid] 只在已经判负时扣住界面到交接。
## [param blink] 允许自然演完后眨一次眼，跳过不会补播。失效的相机不再操作。
func leave(lid := false, blink := false) -> void:
	sealed = lid
	_blink = 0.0 if blink else -1.0
	keys.close()
	ticket.withdraw()
	door.restore()
	clean_gate()
	active = false
	view = Vector3(800,450,1600)
	skippable = false
	caption = ""
	title = 0
	black = 0
	if is_instance_valid(game.camera_2d):
		game.camera_2d.zoom = _original_zoom
		game.camera_2d.position = _original_position
		game.camera_2d.limit_top = _original_top
		game.camera_2d.force_update_scroll()
	if not sealed:
		reopen()
	for field: Node2D in _filtered: # 交回控制或跳过的第一帧就应重新看到原来的弹道。
		if is_instance_valid(field):
			field.modulate = _filtered[field]
	_filtered.clear()
	queue_redraw()

## 归还入场时确实可见的层。若地图加载失败，重试前必须揭开盖板。
func reopen() -> void:
	sealed = false
	for panel: CanvasLayer in _hidden: # 只还原入拍前开着的层。
		if is_instance_valid(panel):
			panel.show()
	_hidden.clear()
	queue_redraw()

## 闭幕黑场里眼珠子还会转。两只眼先确认对方还在，再一同看向最后一次敲门的方向。
func _inside() -> void:
	draw_rect(Rect2(-5,-5,1610,910),Color("050307"))
	if _blink<0.161:
		return
	var opening := smoothstep(0.161,0.227,_blink)*(1.0-smoothstep(0.738,0.804,_blink)+smoothstep(0.839,0.893,_blink)) # 摸黑眨一次。
	var glance := smoothstep(0.448,0.496,_blink) # 越过鼻梁以后不再对眼。
	var light := 1.0-smoothstep(1.246,1.464,_blink) # 等原生遮幕前先缩回黑暗。
	if light*opening<0.01:
		return
	for side: int in [-1,1]: # 每只眼一高一低，第二次睁开时向左上瞟。
		var p := Vector2(800+side*31,450+side*2.5) # 小野兽的眼白。
		var pupil := p+Vector2(lerpf(-8.0*side,-12.0,glance),-4.0*glance*opening) # 两次转眼各两格。
		Art.oval(self,p,Vector2(25,33*opening),Color(1.0,0.941,0.866,light))
		Art.oval(self,pupil,Vector2(12,19*opening),Color("050307"))
		Art.oval(self,pupil+Vector2(-4,-7*opening),Vector2(3,4*opening),Color(1.0,0.73,0.74,light))

## 用 [param copy] 重排上个镜头的字。[param pinch] 选择电视关机，此时 [param phase] 为断讯后的秒数。
## 否则按飞散进度把字依次吹走。空串收回两种效果。
func afterimage(copy := "", phase := 0.0, pinch := false) -> void:
	if _loose==copy and _tail==phase and _pinch==pinch:
		return
	_loose = copy
	_pinch = pinch
	_tail = phase
	queue_redraw()

## 战斗区下沿的同一块字幕牌，故障关机时和铅字一起收束。
func _band() -> void:
	draw_rect(Rect2(370,831,860,68),Color("140a17e5"))
	draw_line(Vector2(414,832),Vector2(1186,832),Color("c9975a87"),1.0)
	for side: int in [-1,1]: # 与观众席两端相接。
		Art.gleam(self,Vector2(800+side*394,865),8,Art.GOLD)

## 啸叫切断发音，显像管多留约四分之一秒的尾字。等靴跟落地，再将字幕压成一根细线。
func _shut_off() -> void:
	var pinch := smoothstep(0.231,0.367,_tail) # 垂直消磁，直到破折号与整行重合。
	var out := smoothstep(0.381,0.522,_tail) # 水平回扫，留下荧光粉残像。
	var center := Vector2(800,862) # 不越过观众席的字幕基线。
	if pinch<1.0:
		var snap := smoothstep(0.201,0.231,_tail)*0.11 # 啸叫结束前的最后一次过冲。
		var scale_xy := Vector2(1.0+0.063*pinch,1.0+snap-1.097*pinch) # 保留非零厚度。
		draw_set_transform(center-center*scale_xy,0.0,scale_xy)
		_band()
		Art.print_at(self,center,_loose,32,Color("fff3e0"),747,4)
		draw_set_transform(Vector2.ZERO)
	if pinch>0.62:
		var half := Vector2(388*(1.0-out)+1.0,0) # 水平扫描束外沿。
		var glow := smoothstep(0.62,1.0,pinch)*(1.0-smoothstep(0.482,0.594,_tail)) # 水平束熄灭。
		draw_line(center-half,center+half,Color(1,0.16,0.33,0.31*glow),8)
		draw_line(center-half,center+half,Color(1,0.96,0.83,glow),2.0)
		Art.gleam(self,center,glow*10.0,Color(1,0.91,0.84,glow))

## 铅字从提示板边缘依次掀翻，只沿观众席滚动，不飞进战斗区。
func _blow_out() -> void:
	var step := 32.0 # 全角正文与标点等宽。
	var start := 800.0-step*(_loose.length()-1)*0.5 # 未起飞的铅字与普通字幕对齐。
	for i: int in _loose.length(): # 东风把句号最先掀起来。
		var fly := clampf((_tail-0.069*(_loose.length()-1-i))*1.44,0.0,1.0) # 字间相位差。
		var at := Vector2(start+i*step-1070*fly*fly,862+sin(1.5*PI*fly)*16*sin(18*fly+i)) # 贴近台唇。
		draw_set_transform(at,-9.5*fly*fly-0.22*sin(21*fly))
		Art.print_at(self,Vector2.ZERO,_loose[i],32,Color("fff3e0"),0,4)
	draw_set_transform(Vector2.ZERO)

## 只在 [param words] 切行时更新普通战斗字幕。
func subtitle(words: String) -> void:
	if words != caption:
		caption = words
		queue_redraw()

## 将右边或下边被系统遮挡的距离换算为舞台像素。字幕和跳过按钮使用同一条底线。
func _occlusion() -> Vector2:
	if not Global.mobile.enabled:
		return Vector2.ZERO
	return (get_viewport_rect().size - Global.mobile.safe_rect().end) / scale

## 返回过场的有效触区，跟随底部系统栏和摄像头的方向移动。
func _skip_area() -> Rect2:
	return Rect2(Vector2(1336,780) - _occlusion(), Vector2(264,120))

## [param event] 只在过场接受空格、回车、Esc 或右下跳过区域的按下。正常战斗不消费事件。
func skips(event: InputEvent) -> bool:
	if not active or not skippable:
		return false
	if event is InputEventKey:
		return event.pressed and not event.echo and event.keycode in [KEY_ESCAPE,KEY_SPACE,KEY_ENTER]
	var hit := _skip_area() # 触屏和鼠标共用绘制位置。
	if event is InputEventMouseButton:
		return event.pressed and event.button_index==MOUSE_BUTTON_LEFT and hit.has_point(event.position/scale)
	if event is InputEventScreenTouch:
		return event.pressed and hit.has_point(event.position/scale)
	return false

## [param left] 为左绳，另一只手慢半拍。[param t] 是揭幕的实际秒。
## [param alpha] 控制手臂离场，落影打在同一幅幕上。
func _reel_in(left: bool, t: float, alpha: float) -> void:
	var sign_x := -1 if left else 1 # 留出中间商标的空间。
	var clock := t-(0.087 if left else 0.0) # 左右手故意没同时抓稳。
	var fall := 1.0-pow(1.0-clampf(clock*3.3,0.0,1.0),2.6) # 把横幅按下来的高度。
	var tug := smoothstep(0.69,1.13,clock) # 抓住幕沿后向两翼拉。
	var place := Vector2(800+sign_x*(514+510*tug),-636+493*fall+11*sin(clock*14)) # 手腕从片门上沿伸进来。
	var angle := sign_x*(0.05+0.15*fall-0.72*tug) # 指尖在绒幕上划弧。
	draw_set_transform(place,angle,Vector2(sign_x,1))
	draw_texture_rect(_glove,Rect2(-200,44,460,510),false,Color(0.09,0.004,0.064,alpha*0.54))
	draw_texture_rect(_glove,Rect2(-226,31,460,510),false,Color(1,1,1,alpha))
	draw_set_transform(Vector2.ZERO)

## 一枚被两只手摁上来的大笑脸。第二幕把标题换成同位置的蚀月。
func _first_bill() -> void:
	draw_rect(Rect2(0,_bars,1600,900-_bars*2),Color(0.051,0.004,0.036,0.41*title))
	var t := minf(name_time,1.2) # 跳一个整数曝光格，再反弹落稳。
	var key := mini(8,floori(t*24)) # 夸张的起落。
	var squeeze: float = [0.54,0.62,0.92,1.16,1.16,0.97,0.97,1.014,1.0][key] # 撞镜头后回收。
	var span := Vector2(1036,583)*squeeze # 完整的帽尖和垂坠。
	var pitch := [-0.125,-0.063,0.033,0.043,0.043,-0.015,-0.015,0.002,0.0][key] as float # 入场的倾角。
	var point := Vector2(800,447+cos(t*14.0)*3.8) # 观众眼平上方。
	_reel_in(true,t,title)
	_reel_in(false,t,title)
	draw_set_transform(point,pitch)
	draw_texture_rect(_sign,Rect2(-span*0.5+Vector2(8,16),span),false,Color(0.036,0,0.056,title*0.76))
	draw_texture_rect(_sign,Rect2(-span*0.5,span),false,Color(1,1,1,title))
	draw_set_transform(Vector2.ZERO)
	for i: int in 19: # 镀金牌匾落下时飞出几颗冷焰。
		var ray := Vector2.from_angle(0.4+float(i)*2.4) # 金屑从两侧和上方飞散。
		var k := clampf((t-0.14)*1.45-float(i%5)*0.045,0.0,1.0) # 最后几个比横幅略晚。
		var loc := point+ray*Vector2(778,418)*(0.34+0.77*k) # 碎屑的投射位置。
		if absf(loc.y-450)<431-_bars:
			Art.gleam(self,loc,sin(PI*k)*(8+i%4*8),Color(1,0.89,0.47,title))
	Art.gleam(self,point+Vector2(-2,-173)*squeeze,maxf(0.0,43.0-absf(t-0.59)*244.0),Color(1,0.9,0.63,title))

## 蚀月只在夜场切换时出现。文字的亮度取自过场。
func _midnight() -> void:
	var t := name_time # 负数为两扇幕合成眼睑的预备拍。
	var pop := 1.0-smoothstep(0.03,0.283,t) # 一拍拉伸，随后贴底。
	var punch := cos(t*PI*2.0)*0.021 # 喇叭起伏时轻扣牙齿。
	var point := Vector2(800,440+16*pop) # 日场的大标题曾经盖在同一位置。
	var size := Vector2(984,554)*Vector2(1.0+0.47*pop+punch,1.0-0.92*pop+punch) # 从扁到张眼。
	draw_rect(Rect2(-1,0,1602,900),Color(0.034,0.002,0.043,0.83*title))
	Art.halo(self,point,566,Color(0.86,0.008,0.11,0.56*title))
	draw_set_transform(point,-0.014+0.033*pop)
	draw_texture_rect(_eclipse,Rect2(-size*0.5,size),false,Color(1,1,1,title))
	draw_set_transform(Vector2.ZERO)
	var glint := smoothstep(0.0,0.146,t-0.284)*(1.0-smoothstep(0.45,0.9,t)) # 一点同样的钻石瞳光。
	Art.gleam(self,point-Vector2(5,size.y*0.296),61*glint,Color(1.0,0.9,0.72,title))

## 片头直接印在对开幕中央。字幕使用黑场或台口乐池下的净空，避开前排植物。
func _draw() -> void:
	if sealed:
		_inside()
		return
	if active:
		if title>0 and not chapter.is_empty():
			if chapter==MIDNIGHT:
				_midnight()
			else:
				_first_bill()
		draw_rect(Rect2(-4,-2,1608,_bars+2),Color("08070c"))
		draw_rect(Rect2(-4,900-_bars,1608,_bars+3),Color("08070c"))
		if _bars<89 and not caption.is_empty():
			# 特写会冲开上下黑边，胶片下缘单独压暗，奶白色脸颊上也能看到字幕。
			var clear := Color(0.031,0.027,0.047,0.0) # 暗角上缘保持原片亮度。
			var shade := Color(0.031,0.027,0.047,0.84*(1.0-smoothstep(65.0,89.0,_bars))) # 黑边接过衬底。
			draw_polygon(PackedVector2Array([Vector2(-4,749),Vector2(1604,749),Vector2(1604,854),Vector2(-4,854)]),
					PackedColorArray([clear,clear,shade,shade]))
			draw_rect(Rect2(-4,854,1608,46),shade)
		if black>0:
			draw_rect(Rect2(-4,-2,1608,908),Color(0.02,0.012,0.028,black))
		if skippable and black<0.8:
			if Global.mobile.enabled:
				var center := _skip_area().get_center() # 金线和两枚灯星沿用舞台的报幕装饰。
				draw_line(center+Vector2(-82,32),center+Vector2(82,32),Art.GOLD,1.5)
				Art.gleam(self,center+Vector2(-82,32),6,Art.GOLD)
				Art.gleam(self,center+Vector2(82,32),6,Art.GOLD)
				Art.print_at(self,center,"跳过  »",Global.mobile.font_size(20,29,36),Art.IVORY,158,4)
			else:
				Art.print_at(self,Vector2(1486,847),"跳过  »",20,Color("d9c4b6"),120,3)
	if not _loose.is_empty() and not active and caption.is_empty():
		if _pinch:
			_shut_off()
		else:
			_blow_out()
	if not caption.is_empty() and black<0.85:
		if not active and footnote:
			var stripe := Rect2(418,335,764,55) # 在台口下缘留出固定字高，避开原生血条和顶排地块。
			draw_rect(stripe,Color("150713bc"))
			Art.print_at(self,Vector2(800,361),caption,31,Color("fff3e0"),739,5)
			return
		draw_set_transform(Vector2(0,-_occlusion().y))
		if not active:
			_band()
		var width := 1060.0 if active else 747.0 # 右侧挖孔使跳过键内移时，给按钮与字幕之间留下间距。
		if active and skippable and Global.mobile.enabled:
			width = minf(width, maxf(400.0, 2.0*(_skip_area().get_center().x - 900.0)))
		Art.print_at(self,Vector2(800,856 if active else 862),caption,
				38 if active else 32,Color("fff3e0"),width,6 if active else 4)
		draw_set_transform(Vector2.ZERO)
