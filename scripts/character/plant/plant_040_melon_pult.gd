## 转职西瓜沿用原生抛物线投手和离手帧；多发计划冻结在真实攻击中。
extends Plant000Base
class_name Plant040MelonPult

## 原生地面定位与敌对目标资格。
const Ground = preload("res://scripts/adventure/research/cabbage_landing.gd")
## 幻影蓄力只使用现有画布。
const Phantom = preload("res://scripts/adventure/research/melon_phantom_visual.gd")
## 实战、卡面及图鉴共用瓜脸服饰。
const MelonPultArt = preload("res://scripts/adventure/plant_art/adventure_melon_pult_promotion_art.gd")
## 共享投掷规划与相位任务。
const Volley=preload("res://scripts/adventure/research/melon_volley.gd")
const Deferred=preload("res://scripts/battle/phase_deferred_call.gd")
const Power=Volley.Power
## 克拉托斯的固定蓄力时长，单位游戏秒。
const CHARGE_SECONDS: float = 1.0
## 同一次齐射的相邻西瓜离手间隔，单位游戏秒。
const MELON_SPACING: float = Volley.MELON_SPACING
## 列阵的两轮完整齐射错峰，单位游戏秒。
const SALVO_SPACING: float = Volley.SALVO_SPACING
## 邻行索敌沿用本行原生射线的前向长度。
const SIGHT_DISTANCE: float = 1000.0
## 仅此株投掷动画结束时解除本轮的 OneShot 占用。
const THROW_ANIMATION: StringName = &"MelonPult_shooting"
## 全战场每物理步允许实例化的转职瓜数；超出顺延，不丢已登记的瓜。
const SPAWN_LIMIT: int = 12
## 弹体容器独占的帧号和当前帧已占用的发射配额。
const SPAWN_BUDGET: StringName = &"_melon_promotion_spawn_budget"

## 原生动画、索敌和攻击计时入口。
@onready var attack_component: AttackComponentBulletMelon = $AttackComponent
## 真实的篮中西瓜，在动画离手帧给出发射起点。
@onready var _held_melon: Sprite2D = $Body/BodyCorrect/Melonpult_mellon
## 仅来自入树前冻结的冒险卡。
var _powers: int = 0
## 正在蓄力的游戏秒数；负值表示没有活跃蓄力。
var _charge_elapsed: float = -1.0
## 活跃原生甩篮动作，在下一次计时到期前禁止重入。
var _swing_active: bool = false
## 从蓄力或甩篮开始持有的轮次门禁，禁止旧动画跨场补发。
var _windup_shot: RepeaterShotContext
## 此次原生离手捕获的战场归因和真实数值。
var _shot: RepeaterShotContext
## 每轮齐射的独立瞄准表，仅复制索引与时间，不复制落点数据。
var _pattern: Array[Volley.Toss] = []
## 含列阵附加轮次的总瓜数；只在实际发射后递增游标。
var _toss_count: int = 0
## 下一枚瓜在本轮的序号。
var _toss_index: int = 0
## 重磅同次齐射次弹伤害预算，冻结在弹体引用中，不跨轮共享。
var _heavy_budget: Dictionary = {}
## 已排定的投掷离手时间，以首次离手为零秒。
var _salvo_elapsed: float = 0.0
## 后续弹沿用首个真实离手位置相对母株的坐标，平台移动会一同跟随。
var _release_socket: Vector2

## [param events] 为研究卡冻结入场时解析的词条，一阶只会有一个选项。
func configure_promotions(events: Array[Dictionary]) -> void:
	for event: Dictionary in events: # 每本书独立启用词条。
		match String(event.kind):
			"melon_scatter": _powers |= Power.SCATTER
			"melon_heavy": _powers |= Power.HEAVY
			"melon_shatter": _powers |= Power.SHATTER
			"melon_knockback": _powers |= Power.KNOCKBACK
			"melon_burst": _powers |= Power.BURST
			"melon_stun": _powers |= Power.STUN
			"melon_kratos": _powers |= Power.KRATOS
			"melon_formation": _powers |= Power.FORMATION

## 按本株入场前冻结的转数给瓜脸装配服饰。
func _ready() -> void:
	if plant_spawn_profile != null:
		MelonPultArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()

## 正常出战保留投手组件；仅转职植株安装蓄力及多发逻辑。
func ready_norm_signal_connect() -> void:
	super()
	signal_update_speed.connect(attack_component.owner_update_speed)
	set_physics_process(false)
	if _powers == 0:
		return
	attack_component.prepare_volley = _prepare_attack
	attack_component.install_shoot_override(_release_volley,AttackComponentBulletBase.PayloadTargetRequirement.UNBOUND)
	attack_component.animation_tree.animation_finished.connect(_finish_swing)
	if _powers & Power.KRATOS:
		body.draw.connect(_draw_charge)
	if _powers & Power.SCATTER:
		attack_component.detect_component.configure_active_scope(DetectComponent.ActiveQuery.Scope.NEIGHBOR_FORWARD)

## 原生时钟到期后选择目标。高攻速时不截断已经承诺的齐射、蓄力与甩篮。
func _prepare_attack() -> void:
	if is_death or is_cold_frozen() or not attack_component.is_attack_res or _swing_active \
			or _charge_elapsed >= 0.0 or _toss_index < _toss_count:
		return
	var blind: bool=attack_component.phase_charges_unbound()
	var target: Character000Base=null if blind else attack_component._choose_pult_target()
	if not blind and not Ground.can_hit(target,attack_component.can_attack_zombie_status):
		return
	_windup_shot = RepeaterShotContext.from_plant(self)
	if _windup_shot == null:
		return
	if _powers & Power.KRATOS:
		_charge_elapsed = 0.0
		body.queue_redraw()
		set_physics_process(true)
	else:
		_start_swing(target)

## [param target] 已通过当前战场和命中状态检查，只有原生动画方法轨会离手。
func _start_swing(target: Character000Base) -> void:
	_swing_active = true
	attack_component.play_melon_windup(target)

## [param animation_name] 只消费原生投掷动画的收尾。
func _finish_swing(animation_name: StringName) -> void:
	if animation_name == THROW_ANIMATION:
		_swing_active = false
		_windup_shot = null

## [param delta] 推进游戏秒；冰冻时停在当前蓄力进度及投掷间隔。
func _physics_process(delta: float) -> void:
	if not phase_allows_attack():
		return # 尚未离手的蓄力在胶片暂停。
	var frozen: bool = is_cold_frozen() # 零速只暂停有效排程，过期轮次仍在下方回收。
	if _charge_elapsed >= 0.0:
		if is_death or _windup_shot == null or not _windup_shot.is_active() or not attack_component.is_attack_res:
			_charge_elapsed = -1.0
			_windup_shot = null
		elif not frozen:
			_charge_elapsed += delta
			if _charge_elapsed + 0.000001 >= CHARGE_SECONDS:
				_charge_elapsed = -1.0
				var blind: bool=attack_component.phase_charges_unbound()
				var target: Character000Base=null if blind else attack_component._choose_pult_target()
				if blind or Ground.can_hit(target,attack_component.can_attack_zombie_status):
					_start_swing(target)
				else:
					_windup_shot = null
		body.queue_redraw()
	if _toss_index < _toss_count and (not frozen or is_death or _shot == null or not _shot.is_active()):
		_salvo_elapsed += delta
		_send_due()
	var charged_glow: bool = _retains_charge_glow() # 蓄满到真正离手前保留亮弧并跟随篮子。
	if charged_glow or ((_powers & Power.KRATOS) != 0 and _swing_active):
		body.queue_redraw()
	set_physics_process(_charge_elapsed >= 0.0 or _toss_index < _toss_count or charged_glow)

## 蓄满后的甩篮仍显示完整光弧，真正离手或换轮时清除。
func _retains_charge_glow() -> bool:
	return (_powers & Power.KRATOS) != 0 and _swing_active and not is_death \
		and _windup_shot != null and _windup_shot.is_active()

## 在篮中瓜的画面中心叠一层逐渐收拢的幻影蓄力，不修改原动作贴图。
func _draw_charge() -> void:
	if _charge_elapsed >= 0.0 or _retains_charge_glow():
		var progress: float = _charge_elapsed / CHARGE_SECONDS if _charge_elapsed >= 0.0 else 1.0 # 未离手的满蓄力显示最高亮度。
		Phantom.draw_charge(body, body.to_local(_melon_socket()), progress)

## 返回真实投篮里瓜的中心；动画隐藏篮中瓜后，仍保留该释放帧的几何位置。
func _melon_socket() -> Vector2:
	return _held_melon.to_global(_held_melon.get_rect().get_center())

## 只在真正离手时抽取一次重磅、计数列阵，并冻结整轮伤害与锁定信息。
func _release_volley() -> void:
	if is_death or is_cold_frozen() or _toss_index < _toss_count or attack_component._aimed_lane < 0:
		return
	if ((_powers & Power.KRATOS) != 0 and not _swing_active) \
			or (_swing_active and (_windup_shot == null or not _windup_shot.is_active())):
		return
	_shot = RepeaterShotContext.from_plant(self)
	if _shot == null:
		return
	_windup_shot = null
	if _powers & Power.KRATOS:
		body.queue_redraw()
	var primary: Character000Base = attack_component.last_target_enemy if is_instance_valid(attack_component.last_target_enemy) else null # 对象退场后使用锁定快照。
	var aim: Vector2 = attack_component.last_target_enemy_global_pos # 保留普通锁定失效时的落点。
	var target_row: int = attack_component._aimed_lane # 无行的僵王使用植物的出射行。
	if Ground.can_hit(primary, attack_component.can_attack_zombie_status):
		aim = primary.hurt_box_component.global_position
		target_row = primary.lane if primary.lane >= 0 else target_row
	else:
		primary = null
	var repeats: int=_volley_count() # 列阵贡献在离手时冻结。
	if attack_component.phase_charges_unbound():
		var origin: Vector2=_melon_socket()
		var task: PhaseCombatTask=Deferred.capture(Volley.execute_deferred.bind(_shot,_powers,attack_component.can_attack_zombie_status,global_position.x,origin,repeats,attack_component.attack_sfx))
		battle_phase_policy.store_committed_attack(task)
		attack_component.signal_shoot_bullet.emit()
		_shot=null
		set_physics_process(false)
		return
	_heavy_budget={}
	_pattern=Volley.build(_shot,_powers,attack_component.can_attack_zombie_status,global_position.x,primary,aim,target_row)
	_toss_count=_pattern.size()*repeats
	_toss_index = 0
	_salvo_elapsed = 0.0
	_release_socket = to_local(_melon_socket())
	attack_component.signal_shoot_bullet.emit()
	_send_due()
	set_physics_process(_toss_index < _toss_count)

## 使用植物的逻辑列计数；本列所有存活西瓜投手（含自身）各贡献一次额外齐射。
func _volley_count() -> int:
	if (_powers & Power.FORMATION) == 0 or not is_instance_valid(plant_cell):
		return 1
	var count: int = 1 # 自身提供基础齐射。
	for row: int in range(_shot.board.extent.x): # 一次离手最多查询同列的有效地址。
		var cell: PlantCell = _shot.board.cell_at(Vector2i(row, plant_cell.row_col.y)) # 稀疏棋盘不会填充空格。
		if cell == null:
			continue
		for plant: Plant000Base in cell.living_plants(): # 已铲除或正在退场者不贡献次数。
			if plant is Plant040MelonPult:
				count += 1
	return count

## 发出当前已到期的瓜。全战场共用实例化预算，未发部分顺延；一组齐射只响一次发射声。
func _send_due() -> void:
	if _shot == null or not _shot.is_active() or is_death or _pattern.is_empty():
		_toss_index = _toss_count
	else:
		var host: Node2D = _shot.game.bullets # 配额随着战场弹体容器一起释放。
		var frame: int = Engine.get_physics_frames() # 每物理步只更新一次发射上限。
		var quota: Vector2i = host.get_meta(SPAWN_BUDGET, Vector2i(-1, 0)) # 元数据不持有任何弹体。
		if quota.x != frame:
			quota = Vector2i(frame, 0)
		while _toss_index < _toss_count and quota.y < SPAWN_LIMIT:
			var within: int = _toss_index % _pattern.size() # 同一轮中从中心或本行开始。
			@warning_ignore("integer_division")
			var repeat: int = _toss_index / _pattern.size() # 第几轮列阵齐射，整数分组。
			if _salvo_elapsed + 0.000001 < repeat * SALVO_SPACING + within * MELON_SPACING:
				break
			quota.y += 1
			host.set_meta(SPAWN_BUDGET, quota)
			_toss_index += 1
			_throw(_pattern[within], within == 0, repeat)
			if not _shot.is_active() or is_death:
				_toss_index = _toss_count
				break
	if _toss_index >= _toss_count:
		_shot = null
		_pattern.clear()

## 发射原生西瓜。[param toss] 可跟随活敌或实际移动格，[param first] 决定是否播放本轮甩篮声。
func _throw(toss: Volley.Toss,first: bool,repeat: int) -> void:
	var origin: Vector2=to_global(_release_socket)
	var repeats: int=roundi(float(_toss_count)/_pattern.size())
	if Volley.fire(_shot,_powers,attack_component.can_attack_zombie_status,toss,first,repeat,_pattern.size(),repeats,_heavy_budget,origin,attack_component.signal_bullet_instantiated.emit) and first:
		attack_component.play_throw_sfx(origin)
