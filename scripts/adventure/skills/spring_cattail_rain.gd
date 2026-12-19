## 火树银花：真实敌人无放回锁定，先升空再落下多段火雨，后续伤害按实际格结算。
extends Node2D

## 与原有技能收幕同步的真实秒。
const CUT_IN_LEAD: float = 1.13
## 左下角到目标的主烟花飞行时长。
const ASCENT: float = 1.12
## 目标之间的错峰飞行节奏。
const LAUNCH_GAP: float = 0.075
## 每个瞄准区域的落火段间隔（战斗秒）。
const PULSE_GAP: float = 0.28
## 独立的火树银花世界演出。
const Willow = preload("res://scripts/adventure/skills/spring_cattail_willow_visual.gd")
## 读取爆区投影时沿用爆竹与伤害共享的实格入口。
const Footprint = preload("res://scripts/adventure/skills/spring_cattail_firework_visual.gd")
## 真实喷射声只为一次齐射响起。
const LIFT: AudioStream = preload("res://assets/adventure/audio/skills/cattail_lift_recorded.ogg")
## 花火的独立远响跟随真正结算段。
const FALL: AudioStream = preload("res://assets/adventure/audio/skills/cattail_shell_recorded.ogg")
## 共用原有伤害与灼烧结算。
const Hit = preload("res://scripts/adventure/skills/spring_cattail_firework_hit.gd")

## 每个锁定敌人独立维护目标身份及伤害时间。
class Shower:
	## 弱引用式实例标识；死亡后保留最后合法落点。
	var target_id: int
	## 真实落点格，命中后固定格身份而非屏幕像素。
	var cell: PlantCell
	## 当前真实格的可见落点，首发前跟随原锁定目标。
	var landing: Vector2
	## 第一段发射及命中时间。
	var launch: float
	var impact: float
	## 已提交的伤害段数。
	var hits: int = 0
	## 最后一次真实落火所覆盖的格子投影。
	var footprint: Array[Rect2] = []
	## 独立装饰随机种子。
	var seed_value: int

## 当前正式战局的两种快照。
var _context: CharacterSkillContext
var _battle: RepeaterShotContext
## 整招冻结的伤害次数、每段数值与灼烧时长。
var _hit_count: int
var _damage: int
var _burn: float
## 只在本次施放存在的目标记录。
var _showers: Array[Shower] = []
## 开场棋盘范围，用于冻结画内演出构图。
var _bounds: Rect2
## 实录出膛音沿用原共同左下世界位置。
var _origin: Vector2
## 固定容量垂柳绘制批次。
var _visual: Willow
## 当前战斗时刻。
var _age: float = 0.0
## 幕布真实秒延迟完成后开始累加战斗时钟。
var _started: bool = false

## 从 [param context] 获取位于实格且可受击的普通敌方僵尸。
static func candidates(context: CharacterSkillContext) -> Array[Character000Base]:
	var result: Array[Character000Base] = [] # 不借用随机空格冒充敌人。
	for target: Character000Base in context.hostile_targets(false):
		if CharacterSkillTargetQuery.grid_target_cell(context.board, target) != null:
			result.append(target)
	return result

## 冻结 [param targets] 及 [param hit_count]、[param damage]、[param burn] 的等级参数。
func _init(context: CharacterSkillContext, battle: RepeaterShotContext,
		targets: Array[Character000Base], hit_count: int, damage: int, burn: float) -> void:
	_context = context
	_battle = battle
	_hit_count = hit_count
	_damage = damage
	_burn = burn
	_bounds = BoardQueries.bounds(context.board.cells())
	_origin = Vector2(_bounds.position.x - 75.0, _bounds.end.y + 38.0)
	for target: Character000Base in targets:
		var cell: PlantCell = CharacterSkillTargetQuery.grid_target_cell(context.board, target) # 选择时保证有合法落点。
		if cell == null:
			continue
		var shower := Shower.new() # 每个被选中的敌人都有独立落火节拍。
		shower.target_id = target.get_instance_id()
		shower.cell = cell
		shower.landing = _landing(cell)
		shower.seed_value = _showers.size() * 37 + 17
		shower.launch = 0.10 + _showers.size() * LAUNCH_GAP
		shower.impact = shower.launch + ASCENT
		_showers.append(shower)

## 挂接正式世界爆炸层，沿原幕布时间启动。
func _ready() -> void:
	TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
	process_mode = PROCESS_MODE_PAUSABLE
	z_as_relative = false
	z_index = 381
	global_transform = Transform2D.IDENTITY
	_visual = Willow.new()
	var view: Rect2 = get_canvas_transform().affine_inverse() * get_viewport_rect() # 冻结本次施放的世界取景，镜头轻震不改变成形轨迹。
	_visual.configure(_bounds, view, ASCENT)
	add_child(_visual)
	var lead: Tween = create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_STOP) # 真实秒仅用于起手同步。
	lead.tween_interval(CUT_IN_LEAD)
	lead.finished.connect(func(): _started = true)

## [param cell] 的视觉中心与逻辑爆区共用真实地块。
func _landing(cell: PlantCell) -> Vector2:
	return cell.get_global_rect().get_center() - Vector2(0.0, 12.0)

## 追踪 [param shower] 的原锁定目标，第一段命中后不再跟着僵尸移动。
func _refresh_landing(shower: Shower) -> void:
	if shower.hits == 0:
		var target: Character000Base = instance_from_id(shower.target_id) as Character000Base # 死亡或移除后继续命中最后合法落点。
		if CharacterSkillTargetQuery.is_valid_hostile(_context, target):
			var cell: PlantCell = CharacterSkillTargetQuery.grid_target_cell(_context.board, target)
			if cell != null:
				shower.cell = cell
	if CharacterSkillTargetQuery.is_live_grid_cell(_context.board, shower.cell):
		shower.landing = _landing(shower.cell)

## 阶段进入结算时同步退出，即使战斗树此时已暂停；菜单暂停只冻结当前帧。
func _retire_if_inactive() -> bool:
	if _battle.is_active():
		return false
	hide()
	queue_free()
	return true

## [param delta] 按战斗时钟提交伤害段，渲染不会重复触发或跳过命中。
func _physics_process(delta: float) -> void:
	if _retire_if_inactive():
		return
	if not _started:
		return
	_age += delta
	var finished: bool = true # 最后一段的余火消散后统一释放。
	var sound_this_step: bool = false # 同帧多个落点限制为一次原爆炸声，避免增益叠爆。
	for shower: Shower in _showers:
		_refresh_landing(shower)
		if _age - delta < shower.launch and _age >= shower.launch and shower == _showers.front():
			SoundManager.play_world_sfx(LIFT, self, _origin, -3.0, 0.92, &"cattail_lift", false, 2)
		while shower.hits < _hit_count and _age >= shower.impact + shower.hits * PULSE_GAP:
			shower.hits += 1
			if not sound_this_step:
				SoundManager.play_world_sfx(FALL, self, shower.landing, -4.0 if shower.hits == 1 else -12.0,
						1.0, &"cattail_shell", false, 2 if shower.hits == 1 else 0)
				sound_this_step = true
			shower.footprint = Footprint.footprint(_context.board, shower.cell) # 记录本次结算时实格的位置，供地表碎光使用。
			Hit.strike(_context, _battle, shower.cell, _damage, _burn)
			if not _battle.is_active():
				return
		if _age < shower.impact + (_hit_count - 1) * PULSE_GAP + Willow.SHELL_TAIL:
			finished = false
	if finished:
		queue_free()

## 用战斗时钟绘制共同树冠与各段落火，只在实际结算后显示触地闪光。
func _process(_delta: float) -> void:
	if not _started or _showers.is_empty() or not is_instance_valid(_visual):
		return
	_visual.begin_frame(_age - _showers[0].launch)
	for shower: Shower in _showers: # 每个独立锁定目标共用一株垂柳。
		_visual.launch_embers(_age - shower.launch, shower.seed_value)
		if shower.hits < _hit_count:
			var remaining: float = shower.impact + shower.hits * PULSE_GAP - _age # 下一次真实命中前的战斗秒。
			_visual.fall(shower.landing, remaining, shower.seed_value, shower.hits)
		for pulse: int in range(shower.hits): # 只绘制本目标已提交的真实伤害事件。
			var elapsed: float = _age - (shower.impact + pulse * PULSE_GAP) # 余烬寿命按本段结算计时。
			_visual.impact(shower.landing, elapsed, shower.seed_value, pulse)
			if pulse == shower.hits - 1:
				_visual.remember_ground(shower.footprint, elapsed)
	_visual.end_frame()
