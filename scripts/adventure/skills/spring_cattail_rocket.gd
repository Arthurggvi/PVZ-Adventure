## 新春爆竹：逐行连续扫掠，首次真实碰撞提交爆区，演出与命中共享轨迹。
extends Node2D

## 复用实际技能 Cut-in 收幕时序。
const CUT_IN_LEAD: float = 1.13
## 飞行与收势使用有效战斗秒。
const SPEED: float = 720.0
## 逐行发射错峰，避免同时堆叠声效。
const SPACING: float = 0.13
## 同一次施放的全部火花共用一个有限批次。
const Visual = preload("res://scripts/adventure/skills/spring_cattail_firework_visual.gd")
## 原始实录的喷射起音在炮口实际点燃时触发。
const LIFT: AudioStream = preload("res://assets/adventure/audio/skills/cattail_lift_recorded.ogg")
## 爆竹和连续裂响从授权实录剪接，主爆点精确对齐碰撞。
const CONTACT: AudioStream = preload("res://assets/adventure/audio/skills/cattail_cracker_recorded.ogg")
## 与落火技能共用3×3真实结算。
const Hit = preload("res://scripts/adventure/skills/spring_cattail_firework_hit.gd")

## 一行对应一枚真实火箭。
class Rocket:
	## 真实攻击行。
	var lane: int
	## 逻辑路径的世界起点。
	var start: Vector2
	## 最远飞行位置。
	var finish: Vector2
	## 发射时刻（战斗秒）。
	var launch: float
	## 前一物理步和当前弹心，供渲染插值。
	var previous: Vector2
	var point: Vector2
	## 命中后的爆心与时刻；未撞击为负数。
	var impact: float = -1.0
	## 实际爆炸覆盖的格子投影，渲染只读取其中的有效格。
	var footprint: Array[Rect2] = []
	## 本枚弹已离开棋盘或完成撞击。
	var done: bool = false

## 本局结算上下文和跨阶段身份。
var _context: CharacterSkillContext
var _battle: RepeaterShotContext
## 冻结后的伤害。
var _damage: int
## 有限行弹数据。
var _rockets: Array[Rocket] = []
## 实际受击形状扫掠，与现有高速电球共用查询。
var _query := ElectricPeaFlightQuery.new(0.35)
## 本次施放的局部绘制批次。
var _visual: Visual
## 游戏时钟；Cut-in 完成前不推进。
var _age: float = 0.0
var _started: bool = false
## 最近一次爆竹响起的战斗秒，用于给密集同响留出起音余量。
var _last_contact_sound: float = -10.0

## 返回 [param board] 当前存在实际可用格的攻击行。
static func active_lanes(board: BoardRuntime) -> Array[int]:
	var lanes: Array[int] = [] # 以真实行登记去重。
	for row: int in range(board.extent.x):
		for cell: PlantCell in board.row_cells(row):
			if CharacterSkillTargetQuery.is_live_grid_cell(board, cell):
				lanes.append(row)
				break
	return lanes

## 保存 [param context]、[param battle]、[param lanes] 和本次等级的 [param damage]。
func _init(context: CharacterSkillContext, battle: RepeaterShotContext, lanes: Array[int], damage: int) -> void:
	_context = context
	_battle = battle
	_damage = damage
	for lane: int in lanes: # 每枚火箭使用该行实际几何而非固定屏幕格距。
		var rect := Rect2() # 逻辑行的世界覆盖。
		for cell: PlantCell in context.board.row_cells(lane):
			if CharacterSkillTargetQuery.is_live_grid_cell(context.board, cell):
				rect = rect.merge(cell.get_global_rect()) if rect.has_area() else cell.get_global_rect()
		if not rect.has_area():
			continue
		var rocket := Rocket.new() # 每个实体只保存数值和独立生命周期。
		rocket.lane = lane
		rocket.start = Vector2(rect.position.x - 32.0, rect.get_center().y - 12.0)
		rocket.finish = Vector2(rect.end.x + 90.0, rocket.start.y)
		rocket.launch = 0.12 + _rockets.size() * SPACING
		rocket.previous = rocket.start
		rocket.point = rocket.start
		_rockets.append(rocket)

## 挂到原生爆炸层，等待原生技能幕布收回。
func _ready() -> void:
	TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
	process_mode = PROCESS_MODE_PAUSABLE
	z_as_relative = false
	z_index = 380
	global_transform = Transform2D.IDENTITY
	_visual = Visual.new()
	add_child(_visual)
	var lead: Tween = create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_STOP) # 与角色演出共用真实秒起手。
	lead.tween_interval(CUT_IN_LEAD)
	lead.finished.connect(func(): _started = true)

## 阶段进入结算时同步退出，即使战斗树此时已暂停；菜单暂停只冻结当前帧。
func _retire_if_inactive() -> bool:
	if _battle.is_active():
		return false
	hide()
	queue_free()
	return true

## [param delta] 推进实际弹头。每物理步共享一次候选名单。
func _physics_process(delta: float) -> void:
	if _retire_if_inactive():
		return
	if not _started:
		return
	_age += delta
	var targets: Array[Character000Base] = ElectricPeaFlightQuery.all_targets(_battle.game) # 现有敌对受击检测。
	var finished: bool = true # 等最后一枚爆点余烬收完后统一回收。
	for rocket: Rocket in _rockets:
		if rocket.done:
			if rocket.impact >= 0.0 and _age < rocket.impact + Visual.CRACKER_TAIL:
				finished = false
			continue
		finished = false
		if _age < rocket.launch:
			continue
		if _age - delta < rocket.launch:
			SoundManager.play_world_sfx(LIFT, self, rocket.start, -3.5, 1.0, &"cattail_lift", false, 1)
		rocket.previous = rocket.point
		var next: Vector2 = rocket.start.move_toward(rocket.finish, SPEED * (_age - rocket.launch)) # 轨迹由绝对时刻求值。
		var closest: float = INF # 本步首个有效碰撞。
		var victim: Character000Base = null # 尚无实际碰撞目标。
		for target: Character000Base in targets:
			if not ElectricPeaFlightQuery.can_hit(target) or not CharacterSkillTargetQuery.is_valid_hostile(_context, target):
				continue
			if target is Zombie000Base and target.lane != rocket.lane:
				continue
			if CharacterSkillTargetQuery.grid_target_cell(_context.board, target) == null:
				continue
			var fraction: float = _query.contact_fraction(target.hurt_box_component.hurt_box_real, rocket.point, next)
			if fraction < closest:
				closest = fraction
				victim = target
		if victim != null:
			rocket.point = rocket.previous.lerp(next, clampf(closest, 0.0, 1.0))
			rocket.impact = _age
			rocket.done = true
			var cell: PlantCell = CharacterSkillTargetQuery.grid_target_cell(_context.board, victim) # 爆心取真实命中者所在格。
			rocket.footprint = Visual.footprint(_context.board, cell)
			var gain: float = -7.5 if _age - _last_contact_sound < 0.24 else -2.0 # 跟响仍可听到近场起音。
			SoundManager.play_world_sfx(CONTACT, self, rocket.point, gain, 1.0, &"cattail_contact", false, 3)
			_last_contact_sound = _age
			Hit.strike(_context, _battle, cell, _damage, 0.0)
			if not _battle.is_active():
				return
		else:
			rocket.point = next
			if next.is_equal_approx(rocket.finish):
				rocket.done = true
	if finished:
		queue_free()

## 使用实际碰撞点及飞行时间绘制弹头、喷射尾焰与爆炸碎光。
func _process(_delta: float) -> void:
	if not _started or not is_instance_valid(_visual):
		return
	_visual.begin_frame()
	for rocket: Rocket in _rockets:
		if _age < rocket.launch:
			_visual.ignite(rocket.start, clampf(1.0 - (rocket.launch - _age) / 0.12, 0.0, 1.0))
			continue
		if not rocket.done:
			var point: Vector2 = rocket.previous.lerp(rocket.point, Engine.get_physics_interpolation_fraction()) # 渲染插值不修改命中。
			_visual.rocket(point, Vector2.RIGHT, _age - rocket.launch)
			if _age - rocket.launch < 0.18:
				_visual.shell(rocket.start, _age - rocket.launch, rocket.lane, 0.48, false)
		elif rocket.impact >= 0.0:
			_visual.cracker(rocket.point, _age - rocket.impact, rocket.lane * 19 + 5)
			_visual.ground_sparks(rocket.footprint, rocket.point, _age - rocket.impact, 1.0)
	_visual.end_frame()
