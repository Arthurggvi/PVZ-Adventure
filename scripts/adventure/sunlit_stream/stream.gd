## 浮光的实景导演。单独运行可观赏，战斗使用同一个镜头和场景。
extends AdventurePhasePresentation

## 镜头回到可种植高度后通知战斗开局。
signal arrived
## 离场完成，奖杯、失败或预览返回由原有战场流程决定。
signal departed
## 镜头已经重新对焦到可操作水面。
signal restored
## 下一帧可写入浮叶上的角色投影和接触点。
signal collecting(delta: float)
## [param delta] 为选卡时流逝的秒数。与战斗采样分开，预览不会制造真实的敌人或伤害。
signal staging(delta: float)
## 近摄转场不再收集战斗角色，主动释放上一帧的水线遮罩。
signal leaving_board

## 入场与退场镜头。
const Cinema := preload("res://scripts/adventure/sunlit_stream/cinema.gd")
## 压低水面的指尖轨迹，单独运行和战斗共用。
const Wake := preload("res://scripts/adventure/sunlit_stream/wake.gd")
## 场内有限容量的触水记录。
var wake := Wake.new()
## 两段原曲与同一条溪流的近远声场。
const Score := preload("res://scripts/adventure/sunlit_stream/score.gd")
## 由河岸几何与活动天光驱动的天气。
const Weather := preload("res://scripts/adventure/sunlit_stream/weather.gd")
## 声音由实际播放时钟驱动。
var score := Score.new()
## 只有本局持有的树冠和云隙。
var weather := Weather.new()
## 蓝调时分交接完成，续战可以开波。
signal crossed
## 随交接单独计时，单位为真实秒。
var passage := -1.
## 按实景生命周期管理的镜头阶段。
enum Shot { WAIT, OPENING, LIVE, CLOSING, HELD, RETURNING }
## 当前镜头阶段。
var shot := Shot.WAIT
## 退场方式和时钟。
var closing_time := 0.
## 出场最后一处水纹的米制坐标。
var last_point := Vector2.ZERO
## 逆光收场或沉入深水。
var bright := true
## 露珠入水已替代原版倒数。
var count_in := false
## 场内的微距摄影物件。
var cinema := Cinema.new()

## 场景独享的水面、倒影和镜头。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 近枝和倒影中的林冠。
const Boughs := preload("res://scripts/adventure/sunlit_stream/boughs.gd")
## 枝梢凝露和靠近水面的柳条。
const Willow := preload("res://scripts/adventure/sunlit_stream/willow.gd")
## 随厚云偶尔经过的一阵短雨。
const Throughfall := preload("res://scripts/adventure/sunlit_stream/throughfall.gd")
## 每次漂流只有一组林下落点。
var shower := Throughfall.new()
## 暮色里掠过水面的萤群。
const Fireflies := preload("res://scripts/adventure/sunlit_stream/fireflies.gd")
## 夜间的发光小虫。
var fireflies := Fireflies.new()
## 有时划过微距焦平面的一只水黾。
const Strider := preload("res://scripts/adventure/sunlit_stream/strider.gd")
## 单独持有步态和足下的局部凹坑。
var strider := Strider.new()
## 悬在树荫下的两绺枝条。
var willow := Willow.new()
## 局部水波、飞溅和接水线。
const Surface := preload("res://scripts/adventure/sunlit_stream/surface_events.gd")
## 当前水面的漂浮物与野生睡莲。
const Drift := preload("res://scripts/adventure/sunlit_stream/drift.gd")
## 水下活动的植物、石块和溪鱼。
const Wildlife := preload("res://scripts/adventure/sunlit_stream/wildlife.gd")
## 在水边停歇的一只蓝尾豆娘。
const Damselfly := preload("res://scripts/adventure/sunlit_stream/damselfly.gd")
## 访客与场景同寿命。
var dragon := Damselfly.new()
## 水下实景。
var wildlife := Wildlife.new()
## 整条溪流只有一个浮物层。
var drift := Drift.new()
## 当前溪流自己的事件池。
var surface := Surface.new()
## 本局枝条实例。
var boughs := Boughs.new()
## 本次漂流的相机组。
var optics := Optics.new()
## 观景时的极近机位，水面视宽约 1.9 米。
const MACRO := 1.174
## 初始观景，浮萍、叶隙和游鱼保留完整的可见范围。
const OVERLOOK := .683
## 独立观景时的贴水程度，0 是战场全景，1 是微距镜头。
var framing := 0.
## 目标焦距，滚轮和按键只在独立观景中调整。
var desired := 0.
## 观察机位的目标点，单位为米。
var looking := Vector2.ZERO
## 当前观察机位实际到达的位置。
var aim := Vector2.ZERO
## 入场起算的环境秒数。
var elapsed := 0.0
## 观景时按编号追踪真实触点，过滤系统合成的重复鼠标点击。
var fingers: Dictionary[int, Vector2] = {}
## 本次单指点按的起始像素。
var press_origin := Vector2.ZERO
## 单指按下时的场景秒数。
var press_time := 0.
## 出现划水或多点手势后，直到所有手指离开都不再种植。
var gesturing := false
## 仅在暂停菜单内进入的贴水观赏。实际暂停始终由战场持有。
var visiting := false
## 观景正向暂停菜单返回。
var returning := false
## 回程时的曝光时间，保证收回昼夜和曲目后才让出画面。
var docking := 0.
## 回到战场时仍需保留的菜单。
var pause_panel: BattlePauseMenu
## 跟随近摄层的退出及换景按钮。
var guide: Control
## 静置后操作条淡去，用实际秒数衡量。
var guide_idle := 0.
## 正在从战斗 HUD 遮到水面的比例。
var veil := 0.
## 直开场景可切换为较小的渲染缓冲。
@export var compact := false

## 从本地显示设置取得辅助视口的分辨率。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	compact = compact or OS.has_feature("mobile") or Global.config_service.optional_rendering_disabled
	optics.install(self,compact)
	boughs.install(optics)
	surface.install(optics)
	score.name = "Riverside"
	add_child(score)
	score.install(optics)
	surface.splashed.connect(score.impact)
	willow.install(optics,surface,boughs.material)
	drift.install(optics,surface,get_parent() is MainGameManager)
	wake.install(surface,drift,score)
	shower.install(optics,drift,surface)
	fireflies.install(optics,drift)
	strider.install(optics,surface,drift)
	surface.disturbed.connect(fireflies.avoid)
	surface.brushed.connect(fireflies.avoid)
	if not get_parent() is MainGameManager:
		framing = OVERLOOK
		desired = framing
	wildlife.install(optics,surface)
	dragon.install(optics,surface,drift)
	cinema.install(optics,surface)
	cinema.opening(0.,framing)
	if not get_parent() is MainGameManager:
		start()

## [param what] 表示场景树或窗口状态改变。暂停菜单只展示上一次曝光，出场与恢复仍可自行推进。
func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what==NOTIFICATION_PAUSED and shot==Shot.LIVE:
		wake.reset()
		fingers.clear()
		optics.pause_drawing(true)
	elif what==NOTIFICATION_UNPAUSED:
		optics.pause_drawing(false)
	elif what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		fingers.clear()
		wake.reset()

## 正式选卡期间只推进镜头里的水面，没有关卡计时、随机信件或天气变化。负值表示尚未亮相。
var bank_time := -1.

## 将近景放在选卡板与展示僵尸之后，不能用开场前景盖住输入。
func prepare_bank() -> void:
	bank_time = 0.
	cinema.front.visible = false

## 只从静候进入第一次取景，不重置已经推进的战斗。
func start() -> void:
	if shot==Shot.WAIT:
		shot = Shot.OPENING
		cinema.front.visible = true
		var game := get_parent() as MainGameManager # 独立观赏没有战斗阶段。
		score.start(AdventureSession.get_active_phase(game.game_para) if game!=null else null)

## [param point] 为最后一次事件的逻辑像素，[param sunny] 为假时进入深水。
## 暂停中的胜负演出可自行推进，相同请求不会重复释放回调。
func finish(point: Vector2, sunny: bool) -> void:
	if shot!=Shot.LIVE:
		return
	fingers.clear()
	wake.reset()
	optics.pause_drawing(false)
	shot = Shot.CLOSING
	closing_time = 0.
	bright = sunny
	last_point = optics.footprint(point)
	cinema.leave(framing)
	leaving_board.emit()
	process_mode = Node.PROCESS_MODE_ALWAYS
	surface.splash(last_point,1.52,2.61,35,.17)
	last_point = last_point.clamp(Vector2(-3.72,-2.37),Vector2(3.72,2.14))
	if sunny:
		drift.blossom(last_point)
	else:
		wildlife.farewell(last_point)

## 入场已经包含触水和抬镜，基类可直接沿用原生开战时机。
func take_count_in() -> bool:
	var taken := count_in # 一次性消费。
	count_in = false
	return taken

## 只有可操作且没有其他镜头持有水面时才接纳 [param phase]。
func prepare_phase(phase: StagePhaseDefinition) -> bool:
	return phase!=null and shot==Shot.LIVE and passage<0.

## [param phase] 由原生续战提交。保持世界、卡组及镜头，第一段琴声松开后才进晚霞。
func play_phase(phase: StagePhaseDefinition) -> void:
	if not prepare_phase(phase):
		return
	passage = 0.
	process_mode = Node.PROCESS_MODE_ALWAYS
	optics.pause_drawing(false)
	score.follow(phase)
	await crossed

## 切换乐段时只在水边落下一滴露珠。[param step] 为真实帧秒数，续战的暂停权始终留在原生控制器。
func _pass(step: float) -> void:
	if passage<0.:
		return
	var contact := Score.BREATH+1.6 # 第二首琴音落在水面上的时刻。
	var release := contact-.57 # 让水珠沿重力轨迹落完最后一段距离。
	if passage<release and passage+step>=release:
		var fall := contact-passage # 本帧尚未积分，按实际剩余时间反推高度。
		var p := optics.footprint(Vector2(611.,341.)) # 留在视野内的偏心落点。
		var height := .28*fall+.5*Surface.GRAVITY*fall*fall # 与叶尖凝露共用初速度和重力。
		surface.detach(Vector3(p.x+.087*fall,height,p.y),.046,-.087)
	passage += step
	if passage>=4.53:
		passage = -1.
		process_mode = Node.PROCESS_MODE_PAUSABLE
		crossed.emit()

## [param panel] 保留菜单暂停权。[param controls] 只在近摄观景时出现，隐藏原战斗画面、停止投影和种植判定。
func visit(panel: BattlePauseMenu, controls: Control) -> void:
	if visiting or not panel.visible or shot!=Shot.LIVE or passage>=0. or not TreePauseManager.is_menu_pause_only():
		return
	visiting = true
	returning = false
	panel.hide()
	pause_panel = panel
	guide = controls
	guide.show()
	guide.modulate.a = 0.
	wake.reset()
	wake.visiting = true
	fingers.clear()
	score.remember()
	desired = OVERLOOK
	guide_idle = .0
	veil = .0
	cinema.front.show()
	cinema.cover.show()
	cinema.cover.modulate.a = .0
	optics.water.set_shader_parameter(&"cast_strength",.0)
	process_mode = Node.PROCESS_MODE_ALWAYS
	optics.pause_drawing(false)

## 从观景回到暂停面板。先恢复原来曲目和镜头，再把输入交回菜单。
func moor() -> void:
	if not visiting or returning:
		return
	returning = true
	docking = 0.
	guide.hide()
	wake.reset()
	fingers.clear()
	desired = 0.
	looking = Vector2.ZERO
	score.recall()

## [param step] 是观景的实际帧时长。升降镜头时只改变遮挡关系，战斗上的角色和进度仍保持原位。
func _glide(step: float) -> void:
	if not visiting:
		return
	guide_idle += step
	if returning:
		docking += step
		if framing<.168 and docking>=.69:
			veil = maxf(.0,veil-step*2.21)
	else:
		veil = minf(1.,veil+step*1.96)
	var f := smoothstep(.0,1.,veil) # 低速揭开水面。
	cinema.cover.modulate.a = f
	guide.modulate.a = f*(1.-.73*smoothstep(3.6,5.,guide_idle))
	if returning and veil<=0. and docking>=1.18:
		framing = 0.
		aim = Vector2.ZERO
		visiting = false
		returning = false
		wake.visiting = false
		cinema.clear()
		if is_instance_valid(pause_panel) and TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.Menu):
			pause_panel.show()
		process_mode = Node.PROCESS_MODE_PAUSABLE

## 带安全区的观景操作条只在 [param p] 落入实际按钮区域时让出输入，滑过按钮不带出尾纹。
func _over_guide(p: Vector2) -> bool:
	return guide.visible and guide.get_global_rect().grow(3.).has_point(p)

## [param delta] 采用真实播放时长，随场景暂停。
func _process(delta: float) -> void:
	var step := delta/maxf(.001,Engine.time_scale) # 随镜头时间前进的水波步长。
	if shot==Shot.WAIT and bank_time>=0.:
		bank_time += step
		optics.expose(bank_time,1.,Vector3(-.241,.686,.178),0.,0.)
		optics.frame()
		boughs.advance(1.,bank_time,.1,.0)
		surface.begin()
		staging.emit(step)
		surface.advance(step)
		optics.reflect_near(1.,true)
		return
	if shot==Shot.WAIT or shot==Shot.HELD:
		return
	elapsed += step
	_pass(step)
	_glide(step)
	weather.advance(elapsed,step,score.phrase(),score.evening,drift.gust,returning)
	optics.sky = weather.sky
	optics.arch = weather.arch
	score.rain = weather.rain
	score.coverage = Vector4(weather.shade,weather.sky.x,weather.sky.y,weather.sky.w)
	var close_up := 0. # 只由取景过程控制景深。
	if shot==Shot.OPENING:
		close_up = cinema.opening(elapsed,framing)
		if elapsed>=Cinema.OPEN_TIME:
			cinema.clear()
			shot = Shot.LIVE
			count_in = true
			arrived.emit()
	elif shot==Shot.CLOSING:
		closing_time += step
		var focus := drift.farewell.p if bright and drift.farewell!=null else last_point # 跟随离场睡莲的真实位置。
		score.farewell = smoothstep(2.57,Cinema.CLOSE_TIME,closing_time)
		score.submerged = 0. if bright else smoothstep(2.26,3.54,closing_time)
		close_up = cinema.closing(elapsed,closing_time,focus,bright)
	elif shot==Shot.RETURNING:
		closing_time += step
		close_up = framing
		cinema.restore(elapsed,closing_time,bright)
		score.farewell = 1.-smoothstep(.0,Cinema.REOPEN_TIME,closing_time)
		score.submerged = score.farewell if not bright else 0.
		if closing_time>=Cinema.REOPEN_TIME:
			cinema.clear()
			shot = Shot.LIVE
			process_mode = Node.PROCESS_MODE_PAUSABLE
			restored.emit()
	else:
		framing = lerpf(framing,desired,1.-exp(-step*3.1))
		aim = aim.lerp(looking,1.-exp(-step*3.9))
		close_up = framing
		var drift_time := maxf(.0,elapsed-Cinema.OPEN_TIME) # 独立观景的轻微机身漂动，战场完全固定。
		var center := aim+Vector2(.118*sin(drift_time*.23),.071*sin(drift_time*.34))*framing # 水平取景。
		optics.expose(elapsed,framing,Vector3(center.x,.0,center.y),0.,0.)
	optics.frame()
	if shot==Shot.LIVE:
		drift.breeze(step)
	var reveal := smoothstep(.31,2.71,closing_time) if shot==Shot.CLOSING and bright else 0. # 推向花心时从柳枝下穿过。
	boughs.advance(close_up,elapsed,drift.gust,reveal)
	willow.advance(step,elapsed,close_up,shot==Shot.LIVE,weather.rain)
	surface.begin()
	wake.advance(step)
	drift.begin()
	if shot==Shot.LIVE and not visiting:
		collecting.emit(.0 if passage>=0. or get_tree().paused else step)
	drift.advance(elapsed,step)
	wildlife.advance(elapsed,step)
	shower.advance(step,weather.rain if shot==Shot.LIVE else .0)
	fireflies.advance(step,weather.rain)
	strider.advance(step,close_up,shot==Shot.LIVE and weather.rain<.17 and weather.blue<.72)
	dragon.advance(step,shot==Shot.LIVE and weather.rain<.23)
	surface.advance(step)
	optics.reflect_near(close_up,strider.age>=.0 or cinema.tip.visible or drift.reflects() or dragon.body.visible_instance_count>0)

	if shot==Shot.CLOSING and closing_time>=Cinema.CLOSE_TIME:
		shot = Shot.HELD
		process_mode = Node.PROCESS_MODE_PAUSABLE
		departed.emit()
		if not get_parent() is MainGameManager:
			resume_view()

## 被动读取 [param event]，鼠标悬移和单指拖动不截断原生战场的输入分发。
func _input(event: InputEvent) -> void:
	if shot!=Shot.LIVE or passage>=0. or returning:
		return
	if not visiting:
		if not get_tree().paused:
			wake.sample(event)
		return
	guide_idle = 0.
	if event.is_action_pressed(&"ui_cancel"):
		moor()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		if _over_guide(event.position):
			wake.reset()
			if event is InputEventScreenTouch and not event.pressed:
				fingers.erase(event.index)
			return
	wake.sample(event)
	_observe(event)

## 单独运行时仅在 [param event] 未由界面消费时观景。战场的原生输入继续由游戏本身接收。
func _unhandled_input(event: InputEvent) -> void:
	if not get_parent() is MainGameManager and shot==Shot.LIVE:
		_observe(event)

## [param event] 为单独运行和暂停观景共用的近摄、栽花与双指操作。
func _observe(event: InputEvent) -> void:
	if event.device==InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		_touch(event)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		_drag(event)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_ENTER and not visiting:
			finish(Optics.FRAME*.5,not event.shift_pressed)
		elif event.keycode==KEY_SPACE:
			desired = 0. if desired>1.09 else MACRO
			looking = Vector2.ZERO
		elif event.keycode==KEY_N:
			score.listen(not score.evening)
		elif event.keycode==KEY_HOME:
			desired = OVERLOOK
			looking = Vector2.ZERO
		if visiting and event.keycode in [KEY_HOME,KEY_N,KEY_SPACE]:
			get_viewport().set_input_as_handled()
	elif event is InputEventMagnifyGesture and fingers.is_empty():
		_zoom(event.position,(event.factor-1.)*.93)
	elif event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_MIDDLE:
		var direction := optics.footprint(event.position-event.relative)-optics.footprint(event.position) # 随手拖曳的实际位移。
		looking = (looking+direction).clamp(Vector2(-3.1,-2.39),Vector2(3.1,2.1))
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		_zoom(event.position,.115 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -.115)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		var point := optics.footprint(event.position) # 当前视角的落水点。
		if event.button_index==MOUSE_BUTTON_RIGHT:
			surface.splash(point,.92,1.4,22)
		else:
			drift.plant(point,not event.shift_pressed)
		get_viewport().set_input_as_handled()

## [param event] 按下时只记录起点，松开时区分栽花和长按浮叶。取消或切到多指后不响应点按。
func _touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		if fingers.is_empty():
			press_origin = event.position
			press_time = elapsed
			gesturing = false
		else:
			gesturing = true
		fingers[event.index] = event.position
	elif fingers.erase(event.index) and fingers.is_empty() and not gesturing and not event.canceled:
		drift.plant(optics.footprint(event.position),elapsed-press_time<.46)

## [param event] 为单指移动时拨水，双指同步移动时平移镜头，改变指距时以两指中点变焦。
func _drag(event: InputEventScreenDrag) -> void:
	if not fingers.has(event.index):
		return
	var previous := fingers[event.index] # 上次收到的真实触点。
	fingers[event.index] = event.position
	if fingers.size()==1:
		if gesturing or event.position.distance_squared_to(press_origin)>81.:
			gesturing = true
	elif fingers.size()==2:
		var ids := fingers.keys() # 双指以外忽略手势。
		var anchor := fingers[ids[1] if ids[0]==event.index else ids[0]] # 对侧指尖的位置。
		var old_span := maxf(21.,anchor.distance_to(previous)) # 两指几乎重叠时抑制抖动。
		var span := maxf(21.,anchor.distance_to(event.position)) # 新指距。
		var midpoint := (event.position+anchor)*.5 # 当前取景锚点。
		var offset := optics.footprint((previous+anchor)*.5)-optics.footprint(midpoint) # 双指中点的平移。
		looking += offset
		_zoom(midpoint,log(span/old_span)*.54)

## 沿 [param cursor] 所指的方向平滑靠近水面。[param increment] 为正时推近，拉远时逐渐回到溪心。
func _zoom(cursor: Vector2, increment: float) -> void:
	var next := clampf(desired+increment,0.,MACRO) # 允许的取景范围。
	if next>desired:
		looking += (optics.footprint(cursor)-aim)*(next-desired)*1.26
	elif next<desired:
		looking *= next/maxf(.001,desired)
	desired = next
	looking = looking.clamp(Vector2(-3.1,-2.39),Vector2(3.1,2.1))

## 独立观景继续，或者切场未被接纳时复位。正常胜负只经历一段离场。
func resume_view() -> void:
	if shot!=Shot.HELD:
		return
	drift.disperse()
	closing_time = 0.
	process_mode = Node.PROCESS_MODE_ALWAYS
	shot = Shot.RETURNING
