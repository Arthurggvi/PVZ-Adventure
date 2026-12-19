## 愈灵净化与不凋花的丝缎花园。所有局部花印仅在真实净化、治疗或保护回执上出现。
extends Node2D

## 同一花园节点共用丝缎刻面及柔光纹理。
const Silk = preload("res://scripts/adventure/skills/tiramisu_silk_art.gd")
## 只播放已有的拦截及自然结束音。
const Cue = preload("res://scripts/adventure/skills/character_skill_world_cue.gd")
## 保留两次满级净化所需的有限标记。
const MAX_MENDS: int = 24
## 同株短时间连续拦截合并，一帧最多绘制的接触数量。
const MAX_CONTACTS: int = 12
## 净化和治疗的视觉尾光，单位为战斗秒。
const MEND_TIME: float = 1.89
## 一次已确认拦截的视觉尾光，单位为战斗秒。
const CONTACT_TIME: float = 0.68
## 保护结束后的落花余光，单位为战斗秒。
const FLOOR_TAIL: float = 0.79
## 活株增删和移动由低频原局扫描跟进。
const SCAN_INTERVAL: float = 0.12
## 花瓣的主要亮面。
const IVORY := Color("fff2d7")
## 保命花冠的暖金纹路。
const GOLD := Color("ffce82")
## 净化才用的芍药粉。
const ROSE := Color("ff9ac6")
## 净化花瓣的深玫瑰折痕。
const CARMINE := Color("ad3e76")
## 纯治疗使用的嫩芽绿。
const MINT := Color("a5f7ca")
## 治疗叶子的玉色折面。
const JADE := Color("287c71")
## 给明亮背景提供饱和的暗葡萄色对比。
const INK := Color("452346")

## 一个真实净化、治疗或拦截回执。
class Mark:
	## 真实活株的实例 ID。
	var id: int
	## 原生事件确认时的世界位置。
	var point: Vector2
	## 动画出生时的战斗秒。
	var born: float
	## 实际移除了负面状态时才显示粉色的净化。
	var cleansed: bool = false
	## 小幅变化的确定性种子，避免成排的花瓣同步。
	var phase: float = 0.0

## 画面只属于该棋盘轮次。
var _source: RepeaterShotContext
## 原生运行时提供净化、保护和接触回执。
var _runtime: CharacterSkillRuntime
## 节点所在战局的实际包围矩形。
var _board: Rect2
## 根据真实板宽高归一的画面比例。
var _fit: float
## 保留原事件的有限近场记录。
var _mends: Array[Mark] = []
## 保留本次真实保命接触。
var _contacts: Array[Mark] = []
## 当前实际受保护的原株坐标。结束时冻结一次，供落花使用。
var _guarded: PackedVector2Array = []
## 最新一次实际净化或治疗目标的包围矩形，决定整体丝带的构图。
var _mend_bounds: Rect2
## 最新一次真实净化或治疗事件发生的战斗秒。
var _last_mend: float = -1.0
## 当前这次技能确有净化目标时才加入玫瑰飘带。
var _has_cleanse: bool = false
## 当前这次技能确有纯治疗目标时才加入玉色飘带。
var _has_heal: bool = false
## 此节点演出的局部战斗秒，普通暂停时不推进。
var _age: float = 0.0
## 实际保护开始时刻，负数表示保护未生效。
var _floor_started: float = -1.0
## 运行时发出保护结束事件的时刻，负数表示还未结束。
var _floor_ended: float = -1.0
## 下一次读回实际受保护活株的局部战斗秒。
var _next_scan: float = 0.0
## 限制高频实际接触的短音。
var _next_sound: float = 0.0

## 绑定 [param source] 的原棋盘并监听 [param runtime] 的正式结果。
func _init(source: RepeaterShotContext, runtime: CharacterSkillRuntime) -> void:
	_source = source
	_runtime = runtime
	_board = BoardQueries.bounds(source.board.cells())
	_fit = clampf(minf(_board.size.x / 745.0, _board.size.y / 440.0), 0.60, 1.40)
	process_mode = Node.PROCESS_MODE_PAUSABLE

## 仅当 [param source] 是同一仍生效的战局时，复用花园节点。
func matches(source: RepeaterShotContext) -> bool:
	return not is_queued_for_deletion() and _source.is_active() and _source.board == source.board \
		and _source.phase == source.phase and _source.round_index == source.round_index

## 连接正式回执。演出使用世界坐标并放在植物轮廓的上层。
func _ready() -> void:
	TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
	global_transform = Transform2D.IDENTITY
	z_as_relative = false
	z_index = 388
	_runtime.plant_purified.connect(_mend)
	_runtime.plant_floor_changed.connect(_floor_changed)
	_runtime.plant_floor_intercepted.connect(_intercept)

## [param targets] 是实际治疗或净化的活株，[param cleansed] 是实际移除状态的子集。
func _mend(targets: PackedInt64Array, cleansed: PackedInt64Array) -> void:
	if not _source.is_active():
		return
	_mend_bounds = Rect2()
	_has_cleanse = false
	_has_heal = false
	for index: int in targets.size(): # 按已确认目标读取世界坐标，不按当前生命或状态重新选株。
		var target_id: int = targets[index] # 保留原回执身份。
		var plant: Plant000Base = instance_from_id(target_id) as Plant000Base # 表现使用原株在事件帧的位置。
		if not is_instance_valid(plant):
			continue
		var mark := Mark.new() # 每个真实结果只保留一个短期局部表现。
		mark.id = target_id
		mark.point = plant.global_position
		mark.cleansed = cleansed.has(target_id)
		mark.born = _age
		mark.phase = float(index) * 2.39996
		_mend_bounds = _mend_bounds.expand(mark.point) if _mend_bounds.has_area() else Rect2(mark.point, Vector2.ONE)
		_has_cleanse = _has_cleanse or mark.cleansed
		_has_heal = _has_heal or not mark.cleansed
		if _mends.size() >= MAX_MENDS:
			_mends.pop_front()
		_mends.append(mark)
	if _mend_bounds.has_area():
		_last_mend = _age

## 由正式信号读取当前 [param minimum] 和 [param duration]。进入、结束只由原窗口决定。
func _floor_changed(minimum: int, duration: float) -> void:
	if minimum > 0 and duration > 0.0:
		_floor_started = _age
		_floor_ended = -1.0
		_scan_ground()
	elif _floor_started >= 0.0:
		_floor_started = -1.0
		_floor_ended = _age
		if _source.is_active():
			Cue.play(self, "tiramisu_release", -7.0)

## [param plant] 真正触发生命下限时才点亮一朵近身接触花。
func _intercept(plant: Plant000Base) -> void:
	if _floor_started < 0.0 or not _source.is_active():
		return
	var id: int = plant.get_instance_id() # 多次啃咬时允许同株保留最近且节奏有界的实际反馈。
	for index: int in _contacts.size(): # 同株不会在同一帧堆多张近场透明纹片。
		var old: Mark = _contacts[index] # 旧印可能还处于第一次压开阶段。
		if old.id != id:
			continue
		if _age - old.born < 0.23:
			return
		_contacts.remove_at(index)
		break
	if _contacts.size() >= MAX_CONTACTS:
		_contacts.pop_front()
	var mark := Mark.new() # 实际接触只存位置和一枚短时印记。
	mark.id = id
	mark.point = plant.global_position
	mark.born = _age
	mark.phase = fposmod(mark.point.x * 0.017 + mark.point.y * 0.023, TAU)
	_contacts.append(mark)
	if _age >= _next_sound:
		Cue.play(self, "tiramisu_intercept", -6.0)
		_next_sound = _age + 0.17

## 普通暂停冻结画面。进结算或换棋盘时同步隐藏并返回 true。
func _retire_if_inactive() -> bool:
	if _source.is_active():
		return false
	hide()
	queue_free()
	return true

## [param delta] 推进纯表现时轴；保护的实际持续时间只由原运行时控制。
func _process(delta: float) -> void:
	if _retire_if_inactive():
		return
	_age += delta
	while not _mends.is_empty() and _age - _mends[0].born >= MEND_TIME:
		_mends.pop_front()
	while not _contacts.is_empty() and _age - _contacts[0].born >= CONTACT_TIME:
		_contacts.pop_front()
	if _floor_started >= 0.0 and _age >= _next_scan:
		_scan_ground()
	if _floor_started < 0.0 and (_floor_ended < 0.0 or _age - _floor_ended >= FLOOR_TAIL) and _mends.is_empty() and _contacts.is_empty():
		queue_free()
		return
	queue_redraw()

## 从原棋盘批量读取确实具有生命下限的植株，重叠的同格只保留一个地面花印。
func _scan_ground() -> void:
	_guarded.clear()
	for cell: PlantCell in _source.board.cells(): # 稀疏棋盘只查实际存在的格。
		for plant: Plant000Base in cell.living_plants(): # 用原下限判定排除展示、敌方和失效植株。
			if plant.plant_cell != cell or CharacterSkillRuntime.plant_health_floor_for(plant) <= 0:
				continue
			_guarded.append(plant.global_position + Vector2(0, 14.0) * _fit)
			break
	_next_scan = _age + SCAN_INTERVAL

## 先画不凋花的薄纱与地面花冠，再画局部实际结果和前景接触。
func _draw() -> void:
	if _floor_started >= 0.0:
		var since: float = _age - _floor_started # 活跃花冠从真实开启帧算起。
		var grow: float = smoothstep(0.02, 1.18, since) # 戏剧性的抬升越过 Cut-in 揭幕。
		var weight: float = grow * (0.49 + 0.51 * (1.0 - smoothstep(1.36, 2.23, since))) # 场上活跃期留下更轻的象牙冠。
		_draw_canopy(grow, 0.0, weight)
		for pad: Vector2 in _guarded: # 新种下的植物在同一个低频扫描中接上花冠。
			_draw_coronet(pad, grow, since)
	elif _floor_ended >= 0.0 and _age - _floor_ended < FLOOR_TAIL:
		var fall: float = clampf((_age - _floor_ended) / FLOOR_TAIL, 0.0, 1.0) # 真实撤销以后花冠自然塌落。
		_draw_canopy(1.0, fall, 1.0 - smoothstep(0.0, 1.0, fall))
		for pad: Vector2 in _guarded: # 释放飞瓣仅从结束前实际保护的位置离开。
			_draw_farewell(pad, fall)
	if _last_mend >= 0.0 and _age - _last_mend < MEND_TIME:
		_draw_mend_veil(_age - _last_mend)
	for mark: Mark in _mends: # 两种原生结果有不同的颜色、走势与瓣形。
		var t: float = _age - mark.born - fposmod(mark.phase * 0.093, 0.115) # 极小时间差便于镜头区分各株的形变。
		var strength: float = smoothstep(0.10, 0.68, t) * (1.0 - smoothstep(1.36, MEND_TIME - 0.11, t)) # 主亮峰停在 Cut-in 之后。
		if strength <= 0.02:
			continue
		if mark.cleansed:
			_draw_cleanse(mark, t, strength)
		else:
			_draw_heal(mark, t, strength)
	for mark: Mark in _contacts: # 接触花是独立于全场保护周期的近身事件。
		_draw_contact(mark)

## 以 [param t] 推进整体净化薄纱，颜色与本次真实结果一致。
func _draw_mend_veil(t: float) -> void:
	var open: float = smoothstep(0.28, 1.19, t) # 接在人物切入之后打开主要丝幅。
	var alpha: float = smoothstep(0.25, 0.82, t) * (1.0 - smoothstep(1.38, 1.84, t)) # 宽纱先淡再让位给局部花瓣。
	if alpha <= 0.01:
		return
	var middle: Vector2 = _mend_bounds.get_center() # 画面围绕实际目标团簇展开。
	var y: float = clampf(middle.y - 29.0 * _fit, _board.position.y + 59.0 * _fit, _board.end.y - 41.0 * _fit) # 留开卡栏与底部战斗读数。
	var spread: float = lerpf(74.0 * _fit, _mend_bounds.size.x * 0.5 + 123.0 * _fit, open) # 大批次自然铺开，单株也有短袖。
	var left := Vector2(maxf(_board.position.x - 21.0 * _fit, middle.x - spread), y) # 薄纱最左挂点靠近实际目标。
	var right := Vector2(minf(_board.end.x + 29.0 * _fit, middle.x + spread), y + 8.0 * _fit) # 最右端与场地比例相容。
	var span: float = minf(104.0, 54.0 + _mend_bounds.size.y * 0.12) * _fit # 幅下弓高随目标团簇拓宽。
	if _has_cleanse:
		Silk.veil(self, left + Vector2(0, 16) * _fit, right + Vector2(0, -26) * _fit,
			-span * open, 26.0 * _fit, t * 4.8, Color(ROSE, alpha * 0.66), Color(CARMINE, alpha))
	if _has_heal:
		Silk.veil(self, left + Vector2(0, -19) * _fit, right + Vector2(0, 32) * _fit,
			span * 0.68 * open, 24.0 * _fit, -t * 4.1, Color(MINT, alpha * 0.63), Color(JADE, alpha))
	Silk.veil(self, left + Vector2(0, 19) * _fit, right + Vector2(0, 5) * _fit,
		-span * 0.41, 14.0 * _fit, t * 2.2, Color(IVORY, alpha * 0.58), Color(INK, alpha * 0.82))

## [param mark] 有真实净化结果。[param t] 推进粉瓣从近处散开，[param alpha] 是此株的亮度。
func _draw_cleanse(mark: Mark, t: float, alpha: float) -> void:
	var lift: float = smoothstep(0.52, 1.59, t) # 粉瓣向外展开并把杂质抬离。
	var root: Vector2 = mark.point + Vector2(0, 6) * _fit # 实际净化植物的脚部。
	var flower: Vector2 = root + Vector2(sin(mark.phase) * 12.0, -39.0 - 54.0 * lift) * _fit # 玫瑰莲逐渐抬高，露出植物正面。
	Silk.mist(self, flower, Vector2(103 + 43 * lift, 111) * _fit, Color(CARMINE, alpha * 0.61))
	Silk.veil(self, root + Vector2(-31, 0) * _fit, flower + Vector2(30, -15.0) * _fit,
		-29.0 * _fit, 14.0 * _fit, t * 5.0 + mark.phase, Color(IVORY, alpha * 0.77), Color(CARMINE, alpha))
	Silk.veil(self, root + Vector2(31, 9) * _fit, flower - Vector2(34, 5) * _fit,
		24.0 * _fit, 13.0 * _fit, -t * 4.2 + mark.phase, Color(ROSE, alpha * 0.84), Color(INK, alpha))
	Silk.blossom(self, flower, (13.0 + 15.0 * lift) * _fit, mark.phase + t * 0.93, ROSE, CARMINE, alpha * 0.93)
	for index: int in 6: # 粉瓣卷走后带出少量深色露滴，方向朝外。
		var angle: float = float(index) * TAU / 6.0 + mark.phase + lift * 1.52 # 相邻植物的花瓣错开。
		var ray: Vector2 = Vector2.from_angle(angle) # 控制每片花瓣独立旋开。
		var distance: float = 13.0 + 52.0 * lift # 净化的粒子从中心向外抽离。
		var petal_root: Vector2 = flower + ray * Vector2(distance, distance * 0.53) * _fit # 花瓣升起后在体外较宽处漂流。
		Silk.petal(self, petal_root, angle + 1.3 + t * 1.8, Vector2(9.5, 15.5) * _fit,
			ROSE.lerp(IVORY, float(index % 3) * 0.25), CARMINE, alpha * 0.92)
		if index % 2 == 0:
			draw_circle(petal_root + ray * 6 * _fit, 2.0 * _fit, Color(INK, alpha * 0.81 * (1.0 - lift * 0.47)), true, -1.0, true)

## [param mark] 只有真实治疗结果。[param t] 将玉色叶光收进植株，[param alpha] 为短时亮度。
func _draw_heal(mark: Mark, t: float, alpha: float) -> void:
	var take: float = smoothstep(0.56, 1.51, t) # 玉露沿内卷路线落回活株。
	var core: Vector2 = mark.point + Vector2(0.0, -40.0) * _fit # 清楚地指向该株身体，不置于邻格。
	Silk.mist(self, core, Vector2(113, 102) * _fit, Color(JADE, alpha * 0.55))
	for side: float in [-1.0, 1.0]: # 两片绿叶沿两侧包拢，把高光送往中线。
		var leaf: Vector2 = core + Vector2(side * lerpf(48.0, 14.0, take), -32.0 + 35.0 * take) * _fit # 与粉瓣的外扬轨迹相反。
		var tip: Vector2 = core + Vector2(side * 26.0, 39.0) * _fit # 两条玉色下缘同时指向目标脚部。
		Silk.veil(self, tip, leaf, 16.0 * side * _fit, 9.0 * _fit, take * TAU + mark.phase,
			Color(MINT, alpha * 0.88), Color(JADE, alpha))
		Silk.petal(self, leaf, side * 2.40 + sin(mark.phase + t * 5.1) * 0.22,
			Vector2(15, 31) * (1.0 - take * 0.30) * _fit, MINT, JADE, alpha * 0.92)
	for index: int in 5: # 五枚琥珀与白色玉露沿收拢轨道分批沉入。
		var angle: float = float(index) * TAU / 5.0 + mark.phase - take * 1.5 # 宽距离角随向心旋转变化。
		var ray: Vector2 = Vector2.from_angle(angle) # 由绘制末端向实际恢复点包围。
		var radius: float = lerpf(57.0, 9.0, take) # 这是纯治疗的向内轨迹。
		var droplet: Vector2 = core + ray * Vector2(radius, radius * 0.71) * _fit # 露滴保留椭圆透视。
		draw_circle(droplet, (2.1 + float(index % 2)) * _fit, Color(IVORY, alpha * 0.91), true, -1.0, true)
	var pulse: float = smoothstep(0.38, 0.92, take) * alpha # 治疗反馈的短发光十字不随粉瓣飘散。
	for axis: Vector2 in [Vector2.RIGHT, Vector2.UP]: # 十字只属于实际的纯治疗回执。
		draw_line(core - axis * 12.0 * _fit, core + axis * 12.0 * _fit, Color(JADE, pulse), 6.0 * _fit, true)
		draw_line(core - axis * 11.0 * _fit, core + axis * 11.0 * _fit, Color(IVORY, pulse), 2.8 * _fit, true)

## [param grow] 撑开棋盘上方的象牙花冠；[param release] 是真实退场后的塌落比例，[param alpha] 控制当前光量。
func _draw_canopy(grow: float, release: float, alpha: float) -> void:
	if alpha <= 0.02:
		return
	var span: float = _board.size.x * lerpf(0.58, 0.91, grow) # 花冠覆盖棋盘上方的主要跨度。
	var center: Vector2 = _board.position + _board.size * Vector2(0.5, 0.38) # 采取实地布局的上半扇面。
	var sag: float = (51.0 * (1.0 - grow) + 92.0 * release * release) * _fit # 出场托起，结束松垂。
	var left: Vector2 = center + Vector2(-span * 0.5, 39.0 * _fit + sag) # 左侧纱帐挂点。
	var right: Vector2 = center + Vector2(span * 0.5, 30.0 * _fit + sag) # 右侧与左侧略错位以形成层次。
	Silk.mist(self, center + Vector2(0, sag * 0.43), Vector2(span, 253.0 * _fit), Color(CARMINE, alpha * 0.21))
	Silk.veil(self, left, right, (-84.0 + 176.0 * release) * _fit, 26.0 * _fit, _age * 2.7,
		Color(IVORY, alpha * 0.88), Color(CARMINE, alpha))
	Silk.veil(self, left + Vector2(0, 29) * _fit, right + Vector2(0, 18) * _fit,
		(-127.0 + 193.0 * release) * _fit, 19.0 * _fit, -_age * 2.2, Color(ROSE, alpha * 0.83), Color(INK, alpha))
	Silk.veil(self, left + Vector2(0, 45) * _fit, right + Vector2(0, 45) * _fit,
		(27.0 + 55.0 * release) * _fit, 14.0 * _fit, _age * 2.9, Color(GOLD, alpha * 0.66), Color(CARMINE, alpha))
	for index: int in 5: # 五朵象牙花衔住薄纱。收花时离轴散开。
		var ratio: float = 0.12 + float(index) * 0.19 # 两端留作丝幔翻卷。
		var curve: float = sin(ratio * PI) # 花冠高度与主纱篷呼应。
		var root: Vector2 = left.lerp(right, ratio) + Vector2((ratio - 0.5) * release * 70.0, (-79.0 * curve + 26.0 * sin(_age * 2 + ratio * TAU) + 96.0 * release) * _fit) # 画面挂点沿主帐起伏。
		var flower_size: float = ((32.0 if index == 2 else 21.0) + curve * 8.0) * (0.59 + grow * 0.41) * (1.0 - release * 0.43) * _fit # 中央花最大。
		Silk.blossom(self, root, flower_size, _age * (0.24 if index % 2 == 0 else -0.24) + ratio,
			IVORY, CARMINE, alpha * 0.93)
		if release > 0.0:
			Silk.petal(self, root + Vector2(sin(ratio * TAU) * release * 67, release * 69) * _fit,
				_age * 3.0 + ratio, Vector2(15, 28) * _fit, IVORY, CARMINE, alpha * 0.83)

## [param pad] 是正在实际保护的占位底部。[param grow] 和 [param since] 仅控制花瓣起伏。
func _draw_coronet(pad: Vector2, grow: float, since: float) -> void:
	var breath: float = 0.82 + sin(_age * 3.1 + pad.x * 0.021 + pad.y * 0.017) * 0.15 # 每格冠纹错开轻微呼吸。
	var appear: float = smoothstep(0.0, 0.18, since) * breath # 新植株用同一画面亮度接入。
	# 扁花冠的锯齿褶边展开在脚部。
	var crown := PackedVector2Array([Vector2(-39, 2), Vector2(-29, 8), Vector2(-22, 2), Vector2(-9, 13),
		Vector2(0, 4), Vector2(9, 13), Vector2(22, 2), Vector2(29, 8), Vector2(39, 2)])
	draw_set_transform(pad, 0.0, Vector2.ONE * _fit * (0.71 + 0.29 * grow))
	Silk.mist(self, Vector2(0, 7), Vector2(94, 32), Color(CARMINE, appear * 0.50))
	draw_polyline(crown, Color(INK, appear), 5.0, true)
	draw_polyline(crown, Color(IVORY, appear), 2.7, true)
	draw_arc(Vector2(0, -13), 24.0, 0.1, 3.04, 17, Color(GOLD, appear), 2.05, true)
	draw_circle(Vector2(0, 7), 3.5, Color(CARMINE, appear), true, -1.0, true)
	draw_circle(Vector2(0, 7), 1.8, Color(IVORY, appear), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)

## [param pad] 是保护真正结束前的原位置。[param fall] 只绘制离散落瓣，主动花冠立即消失。
func _draw_farewell(pad: Vector2, fall: float) -> void:
	var alpha: float = (1.0 - smoothstep(0.0, 1.0, fall)) * 0.95 # 花瓣落地时消隐。
	for side: float in [-1.0, 1.0]: # 左右两片形状与坠落方向区分主动与退场。
		var point: Vector2 = pad + Vector2(side * (10.0 + 41.0 * fall), -21.0 * sin(fall * PI) + 21.0 * fall) * _fit # 飞开后落回实际护株的地面附近。
		Silk.petal(self, point, side * (0.60 + fall * 2.70), Vector2(10, 21) * _fit, IVORY, CARMINE, alpha)

## [param mark] 是生命下限已经实际拦截的活株，接触花在该株上张开并反卷。
func _draw_contact(mark: Mark) -> void:
	var t: float = _age - mark.born # 从实际承伤尝试算起的短爆发。
	var spread: float = smoothstep(0.0, 0.42, t) # 花冠受到冲击时开瓣。
	var alpha: float = 1.0 - smoothstep(0.12, CONTACT_TIME, t) # 接触先强后弱，不替代被动保护的常驻冠。
	var center: Vector2 = mark.point + Vector2(0, -27.0) * _fit # 亮点在真实目标的身体，而不是整排。
	Silk.mist(self, center, Vector2(132, 124) * _fit * (0.72 + spread * 0.51), Color(CARMINE, alpha * 0.80))
	Silk.mist(self, center, Vector2(102, 96) * _fit, Color(GOLD, alpha * 0.57))
	Silk.blossom(self, center, lerpf(25.0, 65.0, spread) * _fit, mark.phase + spread * 1.28,
		IVORY.lerp(GOLD, spread * 0.45), CARMINE, alpha * 0.89)
	for index: int in 6: # 象牙碎瓣弹开，和净化粉瓣的缓慢上扬区分。
		var angle: float = float(index) * TAU / 6.0 + mark.phase + 0.24 # 向撞击点四周散出。
		var ray: Vector2 = Vector2.from_angle(angle) # 侧向飞散保留受击的瞬态。
		var at: Vector2 = center + ray * Vector2(25 + spread * 62, 10 + spread * 53) * _fit # 碎片与常驻地花的形状分开。
		Silk.petal(self, at, angle + spread * 4.1, Vector2(7, 13) * _fit, IVORY, CARMINE, alpha)
