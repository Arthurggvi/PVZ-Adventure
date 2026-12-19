## 灵魂摆渡。一条轨道同时驱动实镰、残影、连续命中及余晖。
extends Node2D

## 一把镰刀只消耗自己的命中资格；保存编号而不持有战斗实体。
class BladePass:
	## 护甲分流与代伤使用该刀独立的去重记录。
	var scope := CombatHitScope.new()
	## 同一刀锋已切到的目标编号。
	var touched: Dictionary[int, bool] = {}
	## 本时间片的刀锋起点与扫掠位移。
	var from := Transform2D.IDENTITY
	## 刀锋前后两次采样之间的世界位移。
	var movement := Vector2.ZERO
	## 圆形刀锋探针在本段经过的包围盒。
	var bounds := Rect2()

## 刀锋切中时可短暂留下局部的光屑，不在角色脚本上挂表现节点。
class Spark:
	## 真实接触时的世界坐标。
	var position: Vector2
	## 出现时的实秒，按同一飞行时钟回落。
	var born_at: float

## 图集、普通混合与加亮都与横斩共用。
const Art = preload("res://scripts/adventure/skills/unemployed_reaper_field_art.gd")
## 原生伤害与灼烧入口。
const Hit = preload("res://scripts/adventure/skills/unemployed_reaper_hit.gd")
## 回旋的离手、归位与真实刀口短声共用清晰反馈路由。
const Cues = preload("res://scripts/adventure/skills/unemployed_reaper_cues.gd")
## Cut-in 即将退场时露出首个符印。
const REVEAL: float = 0.73
## 第一把镰刀离手的实际秒。
const THROW: float = 1.10
## 一把镰刀用实际秒走完一圈。
const ORBIT: float = 1.90
## 相邻残影间隔足够在各自光尾之间留出暗部。
const STAGGER: float = 0.113
## 扫掠以每秒约三十次采样；低帧时按小弦补齐已飞过的曲线。
const HIT_STEP: float = 1.0 / 30.0
## 单段扫掠最长实秒，防止一次大步用过长的直线代替弧。
const MAX_ARC_STEP: float = 0.068
## 真正切割对承伤者附加的灼烧游戏秒。
const BURN_SECONDS: float = 5.0
## 局部接触光屑的最大并发数，密场不按敌人数量扩张。
const MAX_SPARKS: int = 12
## 极密集的切割声从听觉上合并，每次至多保留十二次可辨的接触。
const MAX_CONTACT_CUES: int = 12
## 同组接触至少相隔这么多实秒，避免同一瞬间叠响。
const CONTACT_CUE_GAP: float = 0.097
## 每道顺着真实路径弯折的流迹点数。
const TRAIL_SAMPLES: int = 8
## 钢镰材质中亮刃的格内锚点，对齐已有碰撞轨迹。
const BLADE_EDGE_PX := Vector2(162.0, 82.0)

## 战斗身份，暂停菜单停表而结算、续战清除。
var _battle: RepeaterShotContext
## 本次投掷的身份和敌方查询来源。
var _context: CharacterSkillContext
## 一整轮从西侧向上绕场经过的中心。
var _center: Vector2
## 横纵半径根据棋盘实际宽高决定。
var _radii: Vector2
## 镰刀纹片的绘制边长，单位是世界像素。
var _blade_size: float
## 只随正面刀口移动的可复用判定形状。
var _probe := CircleShape2D.new()
## 各刀剪影和伤害独立计数，但共用节点和时钟。
var _passes: Array[BladePass] = []
## 最后一把镰刀完成一圈、相对第一把离手的实际秒。
var _motion_end: float
## 本轮每次切割的基础伤害。
var _damage: int
## 本次飞行共用的临时伤害回执。
var _receipt: Dictionary = {}
## 本次显示的有界接触火花。
var _sparks: Array[Spark] = []
## 飞行和收尾共享的图集。
var _atlas: Texture2D
## 已过去的施法实际秒。
var _elapsed: float
## 已补齐伤害扫描的时间，从真正离手起算。
var _checked: float = 0.0
## 下一次允许播放刀口短声的实秒。
var _next_contact_cue: float = 0.0
## 本次施放已经发出的独立短声数。
var _contact_cues: int = 0
## 离手与环绕气流的声音。末刀收回时按真实进度软退。
var _orbit_voice: AudioStreamPlayer
## 环绕开始时的原始分贝，以便结束时从真实电平淡出。
var _orbit_gain: float = 0.0

## 在 [param battle] 和 [param context] 内按 [param bounds] 打开轨道。
## [param echoes] 为残影数，[param damage] 为每把命中的基础伤害。
func _init(battle: RepeaterShotContext, context: CharacterSkillContext, bounds: Rect2,
		echoes: int, damage: int) -> void:
	_battle = battle
	_context = context
	_center = bounds.get_center()
	_radii = bounds.size * Vector2(0.387, 0.320)
	_blade_size = clampf(minf(bounds.size.x * 0.199, bounds.size.y * 0.31), 67.0, 157.0)
	_probe.radius = _blade_size * 0.303
	_damage = damage
	for _index: int in range(echoes + 1): # 第一把是本体，其余各保留一次真实切割资格。
		_passes.append(BladePass.new())
	_motion_end = ORBIT + float(echoes) * STAGGER

## 在一次局部画布上装配全部镰刀和轨迹。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	global_transform = Transform2D.IDENTITY
	_prepare_art()
	TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
	var total: float = THROW + _motion_end + 0.52 # 直到最后一把收回，余光还可平滑落下。
	var timeline: Tween = create_tween().set_ignore_time_scale(true) # 飞行与 Cut-in 使用实际秒，灼烧仍走战斗秒。
	timeline.tween_interval(REVEAL)
	timeline.tween_method(_advance, REVEAL, total, total - REVEAL)
	timeline.parallel().tween_callback(_play_cast).set_delay(THROW - REVEAL - Cues.FERRY_LEAD)
	timeline.parallel().tween_callback(_play_return).set_delay(THROW + _motion_end - REVEAL - Cues.RETURN_LEAD)
	timeline.finished.connect(queue_free)

## 出发前装配当前外观的画材。轨道、节拍和接触记录由同一次投掷维护。
func _prepare_art() -> void:
	_atlas = Art.prepare(self)

## [param elapsed] 同步推进飞行表现与连续命中，短帧不漏掉最后一段。
func _advance(elapsed: float) -> void:
	_retire_if_inactive()
	if is_queued_for_deletion():
		return
	_elapsed = elapsed
	var full_flight: float = elapsed - THROW # 表现音包含末刀归位后的短尾。
	if is_instance_valid(_orbit_voice) and full_flight >= _motion_end - 0.18:
		var fade: float = smoothstep(_motion_end - 0.18, _motion_end + 0.055, full_flight) # 环绕风声收束到末刀归位时的短顿声。
		_orbit_voice.volume_db = lerpf(_orbit_gain, -48.0, fade)
	var flight: float = minf(_motion_end, full_flight) # 扫掠停在最后一把回到起点的时间。
	if flight > _checked and (flight - _checked >= HIT_STEP or flight >= _motion_end):
		_sweep_to(flight)
	queue_redraw()

## 扫掠到 [param flight]，每批共用一份在场候选名单。
func _sweep_to(flight: float) -> void:
	var targets: Array[Character000Base] = _context.hostile_targets() # 扫掠过程中仍逐击复核资格。
	while _checked < flight:
		var finish: float = minf(_checked + MAX_ARC_STEP, flight) # 低帧率下以短弦扫过完整圆弧。
		_prepare_passes(_checked, finish)
		_checked = finish
		for target: Character000Base in targets: # 每个采样片只遍历一次敌人。
			if not _battle.is_active():
				return
			if is_instance_valid(target) and CharacterSkillTargetQuery.is_valid_hostile(_context, target):
				_cut_target(target)

## 为 [param begin] 到 [param end] 的弧段计算每把仍在飞行的刀锋。
func _prepare_passes(begin: float, end: float) -> void:
	for index: int in _passes.size(): # 满级最多七把。
		var blade: BladePass = _passes[index] # 静止的片段不进行任何碰撞查询。
		var delay: float = float(index) * STAGGER # 同一条路从头至尾错峰经过。
		var first: float = maxf(0.0, begin - delay) # 每把实际离手前不扫掠。
		var last: float = minf(ORBIT, end - delay) # 回到起点后结束命中。
		if first >= last:
			blade.bounds = Rect2()
			continue
		var start: Vector2 = _edge_at(first) # 近刀刃而非长柄作为真实伤害位置。
		var finish: Vector2 = _edge_at(last) # 平移圆形探针进行连续碰撞。
		blade.from = Transform2D(0.0, start)
		blade.movement = finish - start
		blade.bounds = Rect2(start, Vector2.ZERO).expand(finish).grow(_probe.radius)

## 在本时间片让 [param target] 接受各把刀的独立切伤，记录真实交点的短光。
func _cut_target(target: Character000Base) -> void:
	var identity: int = target.get_instance_id() # 阵亡、入场复生等使用各自真实身份。
	var first: int = 0 # 以实际出手顺序消费相交的刀锋。
	while first < _passes.size(): # 每次战斗回调可能改变余刀的受击位姿。
		var area: Area2D = target.hurt_box_component.hurt_box_real # 仅检查真实受击层。
		if not is_instance_valid(area):
			return
		var contact: int = _first_contact(area, identity, first) # 未打中时所有刀共用一次形状读取。
		if contact < 0:
			return
		var blade: BladePass = _passes[contact] # 本刀单独维护去重与代伤。
		blade.touched[identity] = true
		if Hit.apply(_battle, target, _damage, BURN_SECONDS, blade.scope, _receipt, 0.5):
			_add_spark(blade.from.origin + blade.movement * 0.5)
		if not is_instance_valid(target) or not CharacterSkillTargetQuery.is_valid_hostile(_context, target):
			return
		first = contact + 1

## 从 [param from_index] 起查询与 [param area] 相交的首把刀。
## [param identity] 排除已命中的刀。各刀共用同一世界受击形状，未命中返回 -1。
func _first_contact(area: Area2D, identity: int, from_index: int) -> int:
	var first: int = from_index # 略过还未飞行或已切过本目标的前部刀锋。
	var best: int = _passes.size() # 尚无接触时为查找区间的右边界。
	while first < best and (not _passes[first].bounds.has_area() or _passes[first].touched.has(identity)):
		first += 1
	if first == best:
		return -1
	for owner_id: int in area.get_shape_owners(): # 尊重物种关闭的受击部位。
		if area.is_shape_owner_disabled(owner_id):
			continue
		var pose: Transform2D = area.global_transform * area.shape_owner_get_transform(owner_id) # 原生受击位姿。
		for shape_index: int in area.shape_owner_get_shape_count(owner_id): # 同一形状只投影一次。
			var shape: Shape2D = area.shape_owner_get_shape(owner_id, shape_index) # 原生物理形状。
			if shape == null:
				continue
			var bounds: Rect2 = pose * shape.get_rect() # 各刀先用统一的世界包围盒粗筛。
			for blade_index: int in range(first, best): # 后续形状只需要找更早的相交刀锋。
				var blade: BladePass = _passes[blade_index] # 每把刀在本时间片的一段短弦。
				if not blade.bounds.has_area() or blade.touched.has(identity) or not blade.bounds.intersects(bounds, true):
					continue
				if _probe.collide_with_motion(blade.from, blade.movement, shape, pose, Vector2.ZERO):
					if blade_index == first:
						return first
					best = blade_index
					break
	return best if best < _passes.size() else -1

## 返回 [param seconds] 时实体镰刀的牵引变换。从靠屋侧朝上出手，在屏幕坐标中顺时针。
func _pose_at(seconds: float) -> Transform2D:
	var angle: float = PI + TAU * clampf(seconds / ORBIT, 0.0, 1.0) # 原坐标 Y 朝下，角度递增即顺时针。
	var radial: Vector2 = Vector2.from_angle(angle) # 按真实棋盘比例投影圆形。
	var tangent := Vector2(-radial.y * _radii.x, radial.x * _radii.y) # 令刀口沿着运动方向蓄势。
	return Transform2D(tangent.angle() + PI * 0.57, _center + radial * _radii)

## 返回 [param seconds] 时美术中刀刃的真实扫掠中心。
func _edge_at(seconds: float) -> Vector2:
	return _pose_at(seconds) * (Vector2(-0.155, -0.215) * _blade_size)

## 在 [param position] 放一次有界的命中火花，超出预算时置换最早的一枚。
func _add_spark(position: Vector2) -> void:
	if _sparks.size() == MAX_SPARKS:
		_sparks.pop_front()
	var spark := Spark.new() # 只保存世界位置和短时年龄。
	spark.position = position
	spark.born_at = _elapsed
	_sparks.append(spark)
	if _elapsed >= _next_contact_cue and _contact_cues < MAX_CONTACT_CUES and _battle.is_active():
		var pitch: float = 1.0 + 0.074 * sin(float(_contact_cues) * 2.40) # 避免连切听起来像重复一键。
		_next_contact_cue = _elapsed + CONTACT_CUE_GAP
		_contact_cues += 1
		Cues.play(self, Cues.Cue.CONTACT, 0.0, pitch)

## 起手甩动与持续风声使用同一个播放器，以便在不同残影数下合时收束。
func _play_cast() -> void:
	if not is_queued_for_deletion() and _context.is_active():
		_orbit_voice = Cues.play(self, Cues.Cue.FERRY)
		_orbit_gain = _orbit_voice.volume_db

## 最后一把刀回到月蚀位置时发收镰声，等级只改变时点。
func _play_return() -> void:
	if not is_queued_for_deletion() and _context.is_active():
		Cues.play(self, Cues.Cue.RETURN)

## 先画局部进出封印，再绘制真实轨迹上的镰刀与接触火花。
func _draw() -> void:
	if _atlas == null or _elapsed < REVEAL:
		return
	var flight: float = _elapsed - THROW # 零位与命中计算使用同一时钟。
	var opening: float = Art.envelope(flight, -0.38, -0.08, 0.24, 0.89) # 初次聚起月蚀旋涡。
	var closing: float = Art.envelope(flight, _motion_end - 0.44, _motion_end - 0.07, _motion_end + 0.07, _motion_end + 0.49) # 末刀归来时封口收紧。
	var gate: Vector2 = _center - Vector2(_radii.x, 0.0) # 从靠屋的一侧离手并回落。
	var reveal: float = maxf(opening, closing) # 只有出入场才压暗这片地面。
	var aperture: float = _blade_size * (1.46 + reveal * 0.66) # 光门不盖整块场地。
	Art.stamp(self, _atlas, Art.Stamp.SMOKE, gate + Vector2(-11.0, 14.0), Vector2(aperture * 1.15, aperture * 0.71),
		-0.18, Color(Art.INK, reveal * 0.71))
	Art.stamp(self, _atlas, Art.Stamp.SEAL, gate, Vector2(aperture, aperture * 0.81),
		flight * 0.96, Color(Art.MOON, reveal * 0.92))
	Art.stamp(self, _atlas, Art.Stamp.WAVE, gate + Vector2(7.0, 18.0), Vector2(aperture * 1.14, aperture * 0.48),
		-0.07 - flight * 0.25, Color(Art.SILVER, closing * 0.82))
	for index: int in range(_passes.size() - 1, -1, -1): # 批绘制后发残影，再露出实体前刃。
		_draw_blade(index, flight - float(index) * STAGGER)
	for spark: Spark in _sparks: # 固定上限，过期光屑不提交绘制。
		var age: float = _elapsed - spark.born_at # 真实切中才出现火星。
		var flash: float = Art.envelope(age, -0.022, 0.027, 0.067, 0.31) # 极短的冷金刀口跳光。
		var separation: float = smoothstep(0.021, 0.28, age) # 碎屑从实际接触点斜穿出去。
		Art.stamp(self, _atlas, Art.Stamp.EMBER, spark.position + Vector2(-31.0 * separation, -43.0 * separation),
			Vector2(72.0, 49.0) * (0.68 + separation * 0.38), 0.19, Color(Art.EMBER, flash * 0.94))

## 绘制 [param index] 号刀的真实轨道时间 [param local]。钢刃像素锚到旧受击点。
func _draw_blade(index: int, local: float) -> void:
	var presence: float = Art.envelope(local, -0.075, 0.041, ORBIT - 0.055, ORBIT + 0.19) # 实体出入封印时连续。
	if presence <= 0.0:
		return
	var pose: Transform2D = _pose_at(local) # 旋转由已有真实轨道给出。
	var edge: Vector2 = _edge_at(local) # 动画渲染和连续扫掠共用的刃心。
	var pivot: Vector2 = (BLADE_EDGE_PX / float(Art.TILE) - Vector2(0.5, 0.5)) * _blade_size # 纹理中真正可见的亮刃。
	var center: Vector2 = edge - pose.basis_xform(pivot) # 调艺术位置以对齐已有判定。
	var presence_scale: float = presence * (1.0 if index == 0 else 0.82 - float(index) * 0.033) # 后发依然具有真实形体。
	var start: float = maxf(0.0, local - (0.155 if index == 0 else 0.117)) # 实体与每一道残影有不同的丝带长度。
	var finish: float = clampf(local, 0.0, ORBIT) # 归位后刀尾也从收刀口退去。
	if finish - start > 0.022:
		var path := PackedVector2Array() # 几个精确短弦描出连续曲线，最多八点。
		path.resize(TRAIL_SAMPLES)
		for sample: int in TRAIL_SAMPLES: # 每一点都取真实刀刃走过的世界位置。
			var time: float = lerpf(start, finish, float(sample) / float(TRAIL_SAMPLES - 1)) # 刀尾随已有角速度弯折。
			path[sample] = _edge_at(time)
		var width: float = minf(_blade_size * (0.46 if index == 0 else 0.36), path[0].distance_to(path[-1]) * 0.87) # 不让过短弧段被宽度压折。
		Art.draw_trail(self, _atlas, path, width, Color(Art.MOON if index == 0 else Art.VIOLET, presence_scale * 0.94))
	if index == 0:
		Art.stamp(self, _atlas, Art.Stamp.SMOKE, center + Vector2(9.0, 14.0), Vector2(1.33, 1.01) * _blade_size,
			pose.get_rotation(), Color(Art.INK, presence_scale * 0.42))
	Art.stamp(self, _atlas, Art.Stamp.SCYTHE, center, Vector2.ONE * _blade_size, pose.get_rotation(),
		Color(Color.WHITE if index == 0 else Art.SILVER.lerp(Art.MOON, 0.35), presence_scale))

## 战斗结束或换阶段撤出整轮镰刀，菜单暂停不改变轨迹进度。
func _retire_if_inactive() -> void:
	if not _battle.is_active():
		hide()
		queue_free()
