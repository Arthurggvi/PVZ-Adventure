## 读取鼠标和单指在水面划过的轨迹，只做被动反馈。完全不接管按钮、种植、拾取和多指技能。
extends RefCounted

## 用当前相机将屏幕运动投回水面。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 环波和方向波写入同一个局部斜率场。
const Surface := preload("res://scripts/adventure/sunlit_stream/surface_events.gd")
## 每次划水只通知近旁的漂浮物。
const Drift := preload("res://scripts/adventure/sunlit_stream/drift.gd")
## 实际音效输出由场景混音器控制。
const Score := preload("res://scripts/adventure/sunlit_stream/score.gd")
## 毛细波在水面的可见寿命，秒。
const LIFE := 1.24
## 相邻路径积分点之间的最大步长，单位米。
const PITCH := .067

## 一小段带方向的折线，按水流挪动并向两侧扩散。
class Segment:
	## 在世界 XZ 平面上的中心，单位米。
	var center: Vector2
	## 轨迹切线，沿划动方向。
	var tangent: Vector2
	## 此段指尖掠过水面的时间，单位秒。
	var age: float
	## 以米为单位的积分权重。
	var energy: float
	## 指腹附近的实际波长。
	var spacing: float

## 真实场景当前的相机。
var rig: Optics
## 交互域。
var surface: Surface
## 程序化枝叶和湿信。
var drift: Drift
## 水声。
var score: Score
## 在操控战斗 UI 时停止制造水纹。
var game: MainGameManager
## 暂停中的观景隐藏了战场控件，整个镜面均可拨水。
var visiting := false
## 预分配的短线段池。
var segments: Array[Segment] = []
## 同一视口的一次局部绘制。
var batch: MultiMesh
## 循环队列的下一次写入点。
var cursor := 0
## 循环队列里尚未消散的数量。
var active := 0
## 当前帧真实鼠标或指尖坐标，多个移动事件只留下最新一次。
var pending := Vector2.INF
## 上一个可见采样的逻辑像素位置，离开时清空。
var previous := Vector2.INF
## 自上一次实际划水起的秒数。
var quiet := 0.
## 单次划过的总行程，米。
var stroke := 0.
## 滤过输入抖动的指尖速度，米/秒。
var speed := 0.
## 累计足够距离才向生物发送一次扰动。
var warning := 0.
## 手指身份。双触时不消耗输入，全部离开后才能开始新手势。
var fingers: Dictionary[int, Vector2] = {}
## 屏蔽已经出现多指的整段移动。
var spread := false

## [param pool] 提供共享波场，[param leaves] 提供漂浮物，[param listener] 负责空间定位，仅在入场时分配一次。
func install(pool: Surface, leaves: Drift, listener: Score) -> void:
	surface = pool
	rig = pool.rig
	drift = leaves
	score = listener
	game = rig.scene.get_parent() as MainGameManager
	batch = surface.make_wake()
	for i: int in batch.instance_count: # 有界，快速划满一圈也不创建额外节点。
		segments.append(Segment.new())

## 切换镜头、失焦、暂停或拿起植物时丢掉旧轨迹，已经形成的波独立散去。
func reset() -> void:
	fingers.clear()
	spread = false
	_break_line()

## 截断折线，让跨控件和重新进入窗口的指针不连成一条长浪。
func _break_line() -> void:
	previous = Vector2.INF
	pending = Vector2.INF
	stroke = 0.
	speed = 0.
	warning = 0.
	quiet = 0.

## 采集 [param event] 的物理设备位置，忽略触控合成鼠标及鼠标合成的触摸。只记位置，不标记事件已处理。
func sample(event: InputEvent) -> void:
	if event.device==InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseMotion:
		if not fingers.is_empty() or event.button_mask&MOUSE_BUTTON_MASK_MIDDLE:
			_break_line()
		elif event.relative.length_squared()>.0001:
			pending = event.position
	elif event is InputEventScreenTouch:
		if event.pressed:
			fingers[event.index] = event.position
			spread = spread or fingers.size()>1
			_break_line()
		elif fingers.erase(event.index) and fingers.is_empty():
			spread = false
	elif event is InputEventScreenDrag and fingers.has(event.index) and not spread:
		if event.position.distance_squared_to(fingers[event.index])>81.:
			pending = event.position

## 检查 [param p] 处是否是空手能接触的溪面。原生 PlantCell 及其子按钮本身是水面的一部分。
func _open(p: Vector2) -> bool:
	if not Rect2(Vector2(1.,1.),Optics.FRAME-Vector2(2.,2.)).has_point(p):
		return false
	if visiting or not is_instance_valid(game):
		return true
	if game.main_game_progress!=MainGameManager.E_MainGameProgress.MAIN_GAME or not is_instance_valid(game.hand_manager):
		return false
	if game.hand_manager.curr_hm_status!=HandManager.E_HandManagerStatus.Null:
		return false
	if p.y<81. or (p.x<173. and p.y<110.) or (p.x>929. and p.y<96.):
		return false
	var control := game.get_viewport().gui_get_hovered_control() # 避开工具、提示按钮及模态。
	if is_instance_valid(control):
		var node: Node = control # 种植格自身的层级不挡水，拾取物也不篡改。
		var blocked := false # 按钮可能是种植格内部的透明拾取区，必须沿整条祖先链确认。
		while is_instance_valid(node) and node!=game:
			if node is PlantCell:
				return true
			if node is BaseButton or node is Slider or node is ScrollContainer:
				blocked = true
			node = node.get_parent()
		return not blocked
	return true

## 以 [param delta] 环境秒数推进水唇。单帧最多处理一条轨迹，不按鼠标报告频率重复造波。
func advance(delta: float) -> void:
	quiet += delta
	if pending.is_finite():
		_trace(pending)
		pending = Vector2.INF
	elif quiet>.136 and previous.is_finite():
		if stroke>.19 and _open(previous):
			surface.ripple(rig.footprint(previous),.148+.143*smoothstep(.0,5.,speed),.643,.046)
		_break_line()
	var count := 0 # 紧凑提交仍有能量的波包，最长一帧可自然淘汰整个队列。
	for i: int in active: # 从最新到最早，后加入的触点不能被旧水花抢占。
		var piece := segments[posmod(cursor-1-i,segments.size())] # 环内仍活跃的实例。
		var t := piece.age # 时间在提交之后增加，第一帧紧贴指尖。
		if t>=LIFE:
			break
		var along := .123+t*.186 # 沿运动方向的平滑核半宽。
		var across := .159+t*(.792-.15*t) # 两道波到达的横向区域半宽。
		var side := piece.tangent.orthogonal() # 转回世界坐标时与实例局部 Y 轴相同。
		var gain := piece.energy*(1.-smoothstep(.27,LIFE,t))/(along*(1.+.87*t)) # 有限波源的扩散和阻尼。
		var p := piece.center+Vector2(.078*t,.0) # 停手后浪纹仍向下游漂。
		var pose := Transform2D(2.*along*piece.tangent*rig.impact_scale,2.*across*side*rig.impact_scale,(p+Surface.ORIGIN)*rig.impact_scale) # 实际影响区域。
		batch.set_instance_transform_2d(count,pose)
		batch.set_instance_custom_data(count,Color(side.x*gain,side.y*gain,t,piece.spacing))
		piece.age += delta
		count += 1
	active = count
	batch.visible_instance_count = count

## [param spot] 是本帧最后一个真实接触点。以同一机位投影首尾，镜头漂动不会给静止指针添加速度。
func _trace(spot: Vector2) -> void:
	if not _open(spot):
		_break_line()
		return
	if not previous.is_finite() or quiet>.162 or spot.distance_squared_to(previous)>37636.:
		_break_line()
		previous = spot
		return
	var a := rig.footprint(previous) # 这次划过的起点。
	var b := rig.footprint(spot) # 落在真实水面上的终点。
	var span := a.distance_to(b) # 实际行程，米。
	if span<.017:
		return
	if span>1.84 or absf(b.x)>7.08 or absf(b.y) > 5.64:
		_break_line()
		return
	var duration := maxf(.004,quiet) # 第一帧不允许除零。
	var velocity := minf(14.,span/duration) # 超高速移动的视觉反馈封顶。
	speed = lerpf(speed,velocity,1.-exp(-duration*27.))
	var power := smoothstep(.116,5.67,.7*speed+.3*velocity) # 既能轻拨也能用指尖掀开水面。
	var ice := surface.frost # 寒冰覆盖处只有原强度的一小部分。
	var fluid := 1.-ice.w*smoothstep(.0,.66,ice.z-b.distance_to(Vector2(ice.x,ice.y))) # 结冰边缘逐渐放开。
	var tangent := (b-a)/span # 指针滑动方向。
	var steps := clampi(ceili(span/PITCH),1,24) # 在低帧率下积分同一条有限线源。
	for i: int in steps: # 每个采样点处的波都有自己的出生时间。
		var piece := segments[cursor] # 覆盖最早的已散波。
		var f := (i+.5)/steps # 中点积分。
		piece.center = a.lerp(b,f)
		piece.tangent = tangent
		piece.energy = lerpf(.126,.289,power)*span/steps*(.105+.895*fluid)
		piece.spacing = lerpf(.136,.216,power)
		piece.age = duration*(1.-f)
		cursor = (cursor+1)%segments.size()
		active = mini(active+1,segments.size())
	if fluid>.13:
		drift.comb(a,b,(.46+.54*power)*fluid)
		score.stroke(spot,(.172+.774*power)*fluid)
		warning += span
		if warning>.207 and power>.185:
			warning = 0.
			surface.brushed.emit(b,(.196+.265*power)*fluid,.17+.28*power)
		if stroke==0. and power>.34:
			surface.ripple(a,.066+.094*power,.377,.025)
	stroke += span
	previous = spot
	quiet = 0.
