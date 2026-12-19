## 乔的五节点连锁放电：掌心过载、旅行电球、独立前导/回击、两秒节点余电和桥面压力波。
## 只产生表现几何，不施加眩晕、伤害或任何战斗数值。
extends Node2D

## 现有加法三角形批，避免逐粒子节点与额外视口。
const Geometry = preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
## 银白电芯与青蓝电晕的确定性几何生成器。
const Bolt = preload("res://scripts/character/zombie_boss/joe/voltage_bolt.gd")
## 只压熔炉背景的短曝光层，不读取屏幕或改变角色明度。
const Exposure = preload("res://scripts/character/zombie_boss/joe/voltage_exposure.gd")
## 初次加四次折射的目标到达时刻，单位秒。
const ARRIVALS: Array[float] = [1.25, 1.58, 1.87, 2.14, 2.40]
## 指尖开始释放旅行电球的时刻，单位秒。
const RELEASE: float = 0.96
## 节点到达后独立落雷的延迟，单位秒。
const THUNDER_DELAY: float = 0.045
## 外部银蓝电晕与余电色。
const BLUE: Color = Color(0.30, 0.64, 1.0, 1.0)
## 回击瞬间的高反差白芯。
const WHITE: Color = Color(0.91, 0.98, 1.0, 1.0)
## 总控逐帧更新的真实世界锚点，只读其中的内容。
var _context: Dictionary = {}
## 当前帧所有放电、火花与压力环的合批缓冲。
var _geometry: Geometry = Geometry.new()
## 本次动作独占的电弧形状、连续条带和高精度柔光缓存。
var _bolt: Bolt = Bolt.new()
## 保留当前最强的最多四个银蓝环境光源，同一节点主闪和余电合并。
var _sources: Array[Vector4] = []
## 随本次动作创建、停止时立即隐藏并释放的无纹理背景遮色层。
var _exposure: Exposure
## 动作生命周期开关，停止后忽略采样。
var _active: bool = false

## 从 [param ctx] 读取共享世界锚点；重复调用会撤回上一动作的残光。
func configure(ctx: Dictionary) -> void:
	stop()
	_context = ctx
	_active = true
	visible = true
	var blend: CanvasItemMaterial = CanvasItemMaterial.new() # 整批电光采用加法混合。
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = blend
	_exposure = Exposure.new()
	add_child(_exposure)
	sample(0.0)

## 在 [param t] 秒精确重建当前阶段；五段链路不会同时作为常亮电线保留。
func sample(t: float) -> void:
	if not _active:
		return
	_geometry.clear()
	_sources.clear()
	var targets: PackedVector2Array = _context.get("targets", PackedVector2Array()) # 五个真实植物中部目标。
	var unit: float = float(_context.get("fx_height", 290.0)) / 290.0 # 特效固定290世界尺度，不随270本体缩小。
	_exposure.sample(t, RELEASE, ARRIVALS, THUNDER_DELAY, mini(targets.size(), 5))
	_charge(t, unit, targets)
	for index: int in range(mini(targets.size(), 5)): # 每次折射独立拥有前导、回击与余电寿命。
		var origin: Vector2 = _context.get("right_hand", Vector2.ZERO) if index == 0 else targets[index - 1] # 第一次从当前指尖发射，其后从上一目标发射。
		var start: float = RELEASE if index == 0 else ARRIVALS[index - 1] + 0.018 # 折射之间留极短的节点充能间隔。
		_chain(origin, targets[index], start, ARRIVALS[index], t, index, unit)
		_strike(targets[index], t - ARRIVALS[index] - THUNDER_DELAY, t, index, unit)
		_residue(targets[index], t - ARRIVALS[index] - THUNDER_DELAY, t, index, unit)
	queue_redraw()

## [param t] 为招式时间，[param unit] 为尺寸倍率；掌心放电沿 [param targets] 首个落点喷出金属火星。
func _charge(t: float, unit: float, targets: PackedVector2Array) -> void:
	if t < 0.24 or t >= RELEASE + 0.23:
		return
	var hand: Vector2 = _context.get("right_hand", Vector2.ZERO) # 跟随原画右上方的指向手，不镜像人物。
	var chest: Vector2 = _context.get("chest", hand) # 胸核是沿身体注入电流的起点。
	var age: float = t - RELEASE # 过零前蓄力，过零后只保留局部白热放电和余辉。
	if age < 0.0:
		var load: float = smoothstep(0.24, 0.80, t) # 能量在收住的前臂末端逐步聚焦。
		var break_in: float = smoothstep(0.58, 0.84, t) # 临近击穿才露出胸核到掌心的细电弧。
		var tremor: float = 0.76 + 0.24 * sin(t * 63.0) # 高频局部颤动保留连续光底。
		_bolt.halo(_geometry, chest, Vector2(83.0, 105.0) * unit, BLUE, load * 0.26)
		_bolt.halo(_geometry, hand, Vector2(87.0, 76.0) * unit, BLUE, load * 0.48)
		_bolt.halo(_geometry, hand, Vector2(23.0, 19.0) * unit, WHITE, load * tremor * 0.92)
		_bolt.stroke(_geometry, chest, hand, break_in * tremor * 0.40, 7.0, t, unit * 0.44, 0.0, false)
		_offer_light(Vector4(hand.x, hand.y, 156.0 * unit, load * 0.74))
		return
	var afterglow: float = 1.0 - smoothstep(0.025, 0.23, age) # 空气辉光慢于掌心白芯消退。
	var flash: float = 1.0 - smoothstep(0.02, 0.10, age) # 亮度集中在出手的一拍，保留角色剪影。
	_bolt.halo(_geometry, hand, Vector2(160.0, 115.0) * unit, BLUE, afterglow * 0.87)
	_bolt.halo(_geometry, hand, Vector2(51.0, 46.0) * unit, WHITE, flash * 1.65)
	var direction: Vector2 = hand.direction_to(targets[0]) if not targets.is_empty() else Vector2.LEFT # 有首个落点时沿实际出射方向喷溅。
	for spark: int in range(9): # 固定九点，共用电弧批次且不产生粒子节点。
		var seed: float = fposmod(float(spark) * 0.618, 1.0) # 交错分配每条火星的速度与细度。
		var ray: Vector2 = direction.rotated((float(spark) - 4.0) * 0.20 + (seed - 0.5) * 0.15) # 火星向出射轴两侧散开。
		var tip: Vector2 = hand + (ray * (22.0 + age * lerpf(265.0, 690.0, seed)) + Vector2.DOWN * age * age * 160.0) * unit # 带重力弧度和错开的推进距离。
		_geometry.ribbon(tip - ray * lerpf(6.0, 21.0, seed) * unit, tip, 0.3 * unit, unit, Color(WHITE, afterglow * (0.40 + 0.55 * seed)))
	_offer_light(Vector4(hand.x, hand.y, 225.0 * unit, afterglow * 0.6 + flash * 1.3))

## 从 [param origin] 向 [param target] 移动电球，[param start]/[param arrival] 限定该段寿命。
## [param t] 为动作时间，[param index] 决定分枝，[param unit] 为世界倍率。
func _chain(origin: Vector2, target: Vector2, start: float, arrival: float, t: float, index: int, unit: float) -> void:
	if t < start or t > arrival + 0.15:
		return
	var progress: float = clampf((t - start) / maxf(0.01, arrival - start), 0.0, 1.0) # 连锁电球沿当前实际锚点前进。
	var head: Vector2 = origin.lerp(target, smoothstep(0.0, 1.0, progress)) # 主电球不会越过或跳过目标。
	var age: float = maxf(0.0, t - arrival) # 命中后只允许短促的断裂尾迹。
	var fade: float = 1.0 - smoothstep(0.025, 0.15, age) # 前一段不保留到后续全链命中。
	_bolt.stroke(_geometry, origin, head, (0.58 + 0.35 * sin(progress * PI)) * fade, float(index) * 2.9, t, unit * 1.224, smoothstep(0.02, 0.15, age))
	_bolt.halo(_geometry, head, Vector2(98.0, 78.0) * unit, BLUE, fade * 0.80)
	_bolt.halo(_geometry, head, Vector2(31.0, 26.0) * unit, WHITE, fade * 1.65)
	_offer_light(Vector4(head.x, head.y, 145.0 * unit, fade * 0.62))

## 对 [param point] 施放独立落雷；[param age] 为回击时刻偏移，前导70毫秒、回击36毫秒。
## [param t] 固定抖动，[param index] 区分节点，[param unit] 缩放雷柱与闪光。
func _strike(point: Vector2, age: float, t: float, index: int, unit: float) -> void:
	if age < -0.07 or age > 0.21:
		return
	var bounds: Rect2 = _context.get("bounds", Rect2()) # 雷柱从当前视野天空进入。
	var top: Vector2 = Vector2(point.x + sin(index * 2.3) * 58.0 * unit, minf(bounds.position.y - 50.0, point.y - 430.0 * unit)) # 每次独立的云端入口。
	var leader: bool = age < 0.0 # 微弱前导与强回击使用不同宽度，保留反差。
	var power: float = lerpf(0.10, 0.42, (age + 0.07) / 0.07) if leader else (1.9 if age <= 0.036 else 1.0 - smoothstep(0.036, 0.21, age)) # 白芯只在回击窗口达到峰值。
	var width: float = unit * (0.38 if leader else 2.108) # 保留已增强的1.7倍主宽参数，前导维持纤细以留出反差。
	_bolt.stroke(_geometry, top, point, power, float(index) + 20.0, t, width, 0.0 if age < 0.036 else smoothstep(0.036, 0.21, age))
	if not leader:
		var flash: float = exp(-maxf(0.0, age - 0.036) * 34.0) # 白光闪后迅速退去，防止连续曝光掩盖角色。
		for section: int in range(1, 4): # 沿真实云端至目标形成连续空气散射，不再是硬边宽套管。
			var center: Vector2 = top.lerp(point, float(section) / 4.0) # 原回击路径周围的宽雾中心。
			_bolt.halo(_geometry, center, Vector2(76.0 * unit, top.distance_to(point) * 0.23), BLUE, flash * 0.28)
		_bolt.impact(_geometry, point, flash, age, unit)
		_offer_light(Vector4(point.x, point.y, 340.0 * unit, flash * 2.45))

## 为 [param point] 保留落雷后恰好两秒视觉余电；[param age] 为回击后时间，不改变目标状态。
## [param t] 决定抖动，[param index] 为节点种子，[param unit] 为尺寸倍率。
func _residue(point: Vector2, age: float, t: float, index: int, unit: float) -> void:
	if age < 0.0 or age >= 2.0:
		return
	var fade: float = 1.0 - smoothstep(1.25, 2.0, age) # 两秒结束时完全撤去余电。
	_geometry.glow(point, Vector2(37.0, 53.0) * unit, BLUE, fade * 0.15)
	for spoke: int in range(3): # 目标周围仅保留三条短跳弧，不连接其他节点。
		var angle: float = t * 2.6 + spoke * TAU / 3.0 + index # 短跳弧围绕目标的相位。
		var a: Vector2 = point + Vector2(cos(angle), sin(angle) * 1.3) * 30.0 * unit # 局部电弧入口。
		var b: Vector2 = point + Vector2(cos(angle + 0.9), sin(angle + 0.9) * 1.3) * 31.0 * unit # 局部电弧出口。
		_bolt.stroke(_geometry, a, b, fade * (0.23 + 0.13 * sin(t * 39.0 + spoke)), float(index * 7 + spoke), t, unit * 0.27)
	_offer_light(Vector4(point.x, point.y, 125.0 * unit, fade * 0.28))
	if age < 0.72:
		_ground(point, age, index, unit)

## 将 [param point] 的冲击贴到最近真实桥面，按 [param age] 生成有纵深的压力环和短火花。
## [param index] 固定火花发射方向，[param unit] 为世界尺寸倍率。
func _ground(point: Vector2, age: float, index: int, unit: float) -> void:
	var rows: PackedFloat32Array = _context.get("rows", PackedFloat32Array()) # 四路钢铁桥面实际世界高度。
	var floor_y: float = point.y + 46.0 * unit # 无行坐标时的保守视觉降级位置。
	var closest: float = INF # 已找到的最小脚点垂直差。
	for row: float in rows: # 只选最近的真实桥面，不使用固定屏幕Y。
		if absf(row - point.y) < closest:
			closest = absf(row - point.y)
			floor_y = row
	_bolt.ground(_geometry, Vector2(point.x, floor_y), age, index, unit)

## [param source]与真实目标同坐标；主峰和本节点余电合并，不互相挤占四源预算。
func _offer_light(source: Vector4) -> void:
	for index: int in _sources.size(): # 有界四项，优先合并同一真实节点的强弱来源。
		if Vector2(_sources[index].x - source.x, _sources[index].y - source.y).length_squared() < 1.0:
			if source.w > _sources[index].w: _sources[index] = source
			return
	if _sources.size() < 4: _sources.append(source); return
	var weakest: int = 0 # 当前四源中最弱的一项，不按添加顺序删主峰。
	for index: int in range(1, 4):
		if _sources[index].w < _sources[weakest].w: weakest = index
	if source.w > _sources[weakest].w: _sources[weakest] = source

## 返回最多四个银蓝环境光源；不向调用方暴露任何跨战斗节点。
func lights() -> Array[Vector4]:
	return _sources

## 撤回全部几何、光源和共享引用；不修改调用方字典。
func stop() -> void:
	_active = false
	visible = false
	_geometry.clear()
	_sources.clear()
	_bolt.clear()
	if is_instance_valid(_exposure):
		_exposure.stop()
		_exposure.queue_free()
	_exposure = null
	_context = {}
	material = null
	queue_redraw()

## 一次提交所有可见的雷击、余电和地面冲击几何。
func _draw() -> void:
	_geometry.flush(self)

## 直接删角色时仍清空几何与光源，不依赖外部调用顺序。
func _exit_tree() -> void:
	stop()
