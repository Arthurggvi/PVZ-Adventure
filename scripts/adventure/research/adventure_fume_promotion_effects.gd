## 大喷菇单株攻击接入；原生射击与海神脉冲共用检测、伤害上下文和命中词条。
extends Node
class_name AdventureFumePromotionEffects
## 全行几何的兜底更新周期，射击或脉冲前还会即时更新。
const RANGE_REFRESH_SECONDS: float = 0.2
## 普通持续喷射和胶片兑现共用命中实现。
const Pulse = preload("res://scripts/adventure/research/fume_pulse.gd")
const Deferred = preload("res://scripts/battle/phase_deferred_call.gd")
## 入树前配置的真实大喷菇。
var _plant: Plant011FumeShroom
## 当前实际战场，续战保留实体时每次攻击重新捕获阶段。
var _game: MainGameManager
## 原生攻击组件持有唯一伤害时钟。
var _attack: AttackComponentBulletBase
## 本株已选的冻结转职事件。
var _rules: Dictionary = {}
## 仅全行路线拥有范围辅助，不改其他实例的共享资源。
var _range: AdventureFumeRange
## 本轮原生发射的快照，所有弹口沿用一次抽签结果。
var _shot: AdventureFumeHitEffects
## 原生弹体定义中的基础伤害，读取一次而不另设大喷菇攻值。
var _base_damage: int = 0
## 全行几何下一次兜底更新前的剩余战斗秒。
var _range_left: float = RANGE_REFRESH_SECONDS
## 合并同帧重挂通知，真正离场才归还原生接口。
var _cleanup_pending: bool = false
## 涌潮当前累计的有效攻击次数，丢失全部目标时清零。
var _surge_stacks: int = 0
## 保存 [param plant] 和已验证的 [param events]，实际组件绑定等待父节点ready。
func configure(plant: Plant011FumeShroom, events: Array[Dictionary]) -> void:
	_plant = plant
	for event: Dictionary in events: # 只冻结本物种事件，不读取运行时可变背包。
		var kind: String = str(event.get("kind", "")) # 目录中的稳定事件标识。
		if kind.begins_with("fume_"):
			_rules[kind] = event.duplicate(true)

## 源被无效化后本监控仍可关闭喷雾，攻击时钟仍继承植物禁用与战场暂停。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if not is_instance_valid(_plant):
		queue_free()
	elif _plant.is_node_ready():
		_bind()
	else:
		_plant.ready.connect(_bind, CONNECT_ONE_SHOT)

## 绑定唯一原生发射入口，海神只切换攻击组件的执行方式，不再创建另一套计时器。
func _bind() -> void:
	_game = Global.main_game
	_attack = _plant.attack_component
	if not is_instance_valid(_game) or not is_instance_valid(_attack):
		return
	_attack.signal_shoot_bullet.connect(_on_native_shot)
	_attack.signal_bullet_instantiated.connect(_on_bullet_created)
	_plant.signal_character_death.connect(_stop_visuals, CONNECT_ONE_SHOT)
	if _rules.has("fume_full_row"):
		_range = _plant.fume_range
		_range.set_full_row(true)
		_attack.detect_component.signal_not_can_attack.connect(_reset_surge)
	_refresh_attack_rate()
	if _rules.has("fume_poseidon"):
		var sample: Bullet000NormBase = Global.bullet_registry.get_bullet_scenes(_attack.attack_bullet_type).instantiate() as Bullet000NormBase # 只读取原生资源攻值，不将样本入树或发射。
		if sample == null:
			push_error("海神需要原生大喷菇弹体定义")
			return
		_base_damage = sample.attack_value
		sample.free()
		_plant.set_continuous_fume(true)
		_attack.configure_continuous_attack(float(_rules["fume_poseidon"].get("pulse_seconds", 0.85)), _pulse, AttackComponentBulletBase.PayloadTargetRequirement.UNBOUND)
	set_process(_range != null or _rules.has("fume_poseidon"))

## [param delta] 是受战场暂停控制的秒数；每帧只同步视觉，伤害由攻击时钟触发。
func _process(delta: float) -> void:
	if _rules.has("fume_poseidon") and is_instance_valid(_plant):
		_plant.set_continuous_fume(true, _can_act())
	if _range != null:
		_range_left -= delta
		if _range_left <= 0.0:
			_range_left = RANGE_REFRESH_SECONDS
			if MushroomPlantQuery.is_active(_plant, _game):
				_range.refresh()

## 只允许真实在场、未禁用且非零速的大喷菇在当前正式战斗发起新攻击。
func _can_act() -> bool:
	return is_inside_tree() and not is_queued_for_deletion() \
		and MushroomPlantQuery.is_active(_plant, _game) and is_instance_valid(_attack) \
		and _attack.is_enabling and _attack.is_attack_res \
		and GlobalUtils.get_dic_product(_plant.influence_speed_factors) > 0.0 \
		and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME and not _game.get_tree().paused \
		and not TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver, false) \
		and not TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.AdventureContinue, false)

## 一次原生射击只捕获一次规则，犹格的随机结果由同一快照共享到本次全部目标。
func _on_native_shot() -> void:
	if _range != null:
		_range.refresh()
	_shot = AdventureFumeHitEffects.capture(_plant, _rules) if _can_act() else null
	if _shot != null:
		_advance_surge()

## 每轮真正的喷射或脉冲至多叠一层；对多目标的命中数不影响层数。
func _advance_surge() -> void:
	var surge: Dictionary = _rules.get("fume_full_row", {}) # 没选涌潮时上限为零。
	if _surge_stacks < int(surge.get("max_stacks", 0)):
		_surge_stacks += 1
		_refresh_attack_rate()

## 原生索敌确认范围内已无可攻击目标时撤销涌潮层数，保留固定来源攻速。
func _reset_surge() -> void:
	if _rules.has("fume_poseidon") and is_instance_valid(_plant) and is_instance_valid(_plant.battle_phase_policy):
		return # 迷雾检测信号不代表真实丢失目标；由实际执行回执结算。
	if is_inside_tree() and _surge_stacks > 0:
		_surge_stacks = 0
		_refresh_attack_rate()

## 腐能利用和涌潮按基础攻速相加，交给唯一攻击时钟保持当前计时进度。
func _refresh_attack_rate() -> void:
	var decay: Dictionary = _rules.get("fume_attack_rate", {}) # 一转固定攻速加成。
	var surge: Dictionary = _rules.get("fume_full_row", {}) # 二转每层攻速加成。
	var bonus: float = float(decay.get("bonus", 0.0)) + _surge_stacks * float(surge.get("attack_rate_per_stack", 0.0)) # 本株两条书目的总加成。
	_attack.set_attack_rate_source(get_instance_id(), bonus)

## [param created] 是尚未初始化的原生弹体；只添加范围、单目标去重和冻结命中回调。
func _on_bullet_created(created: Bullet000Base) -> void:
	var bullet: Bullet000NormBase = created as Bullet000NormBase # 保留注册表的原生大喷菇穿透弹。
	if bullet == null:
		return
	bullet.unique_target_hits = true
	bullet.attack_validity = _shot.is_active if _shot != null else AdventureFumePromotionEffects._reject_attack
	if _shot != null:
		bullet.combat_hit_resolved.connect(_shot.apply_receipt)
	if _range != null and not _attack.markers_2d_bullet.is_empty():
		bullet.max_distance = _range.projectile_reach(
			_attack.markers_2d_bullet[0].global_position, bullet.max_distance)

## 无效来源的迟到动画仍可能进入原生发射；对应弹体在主伤害前直接被统一门禁拒绝。
static func _reject_attack() -> bool:
	return false
## 海神按当前攻速结算伤害；目标清空后由原攻击门禁停止时钟和喷雾。
func _pulse() -> void:
	if not _can_act():
		return
	if _range != null:
		_range.refresh()
	var effects: AdventureFumeHitEffects = AdventureFumeHitEffects.capture(_plant, _rules) # 每次脉冲独立去重，上一脉冲不阻止后续命中。
	if effects == null or not effects.is_active():
		return
	var context: PlantAttackContext = _plant.capture_attack_context() # 同次脉冲的共享近伤、防具倍率等来源快照。
	var damage: int = _plant.battle_damage(_base_damage) # 原生基础攻值仅应用一次出战与来源伤害修饰。
	if _attack.phase_charges_unbound():
		var shot: RepeaterShotContext = RepeaterShotContext.from_plant(_plant) # 已生产的脉冲脱离源株继续兑现。
		if shot == null:
			return
		var detector: DetectComponent = _attack.detect_component # 冻结实际有限射程及炮口外缘。
		var mouth: Vector2 = _attack.markers_2d_bullet[0].global_position # 冻结真实世界炮口。
		var facing: float = signf(detector.ray_area_direction[0].x) # 传播方向。
		var radius: float = detector.active_linear_radius # 原生受击半径。
		var reach: float = _plant.fume_range.projectile_reach(mouth, detector.active_reach) # 冻结本次有限射程。
		var task: PhaseCombatTask = Deferred.capture(Pulse.execute.bind(shot, effects, context, damage,
			_attack.can_attack_zombie_status, mouth, facing, reach, radius, weakref(self)))
		_plant.battle_phase_policy.store_committed_attack(task)
		return
	_resolve_pulse(effects, context, damage)

## 每次到期立即读取统一索敌候选；无需等待旧碰撞矩形进入物理缓存。
func _resolve_pulse(effects: AdventureFumeHitEffects, context: PlantAttackContext, damage: int) -> void:
	if not _can_act() or not effects.is_active():
		return
	var targets: Array[Character000Base] = _plant.fume_range.targets(_attack.can_attack_zombie_status) # 与冻结脉冲共用传播裁切。
	if Pulse.resolve(effects, context, damage, _attack.can_attack_zombie_status, targets) and _can_act():
		_advance_surge()

## 胶片中只根据已兑现的合法脉冲反馈涌潮，不依赖禁止生产的组件门禁。
func accept_pulse_result(hit: bool) -> void:
	if hit:
		_advance_surge()
	elif _surge_stacks > 0:
		_surge_stacks = 0
		_refresh_attack_rate()

## 死亡时立即停止产生新喷雾，已发射的快照仍由弹体自己持有。
func _stop_visuals() -> void:
	if is_instance_valid(_plant) and _rules.has("fume_poseidon"):
		_plant.set_continuous_fume(true, false)

## 真正释放后也可用弱引用归还组件接口；同帧正常回树时保持持续攻击模式。
func _exit_tree() -> void:
	if _cleanup_pending or not is_instance_valid(_attack):
		return
	_cleanup_pending = true
	AdventureFumePromotionEffects._finish_exit.call_deferred(
		weakref(self), weakref(_plant), weakref(_attack), _range, _pulse, get_instance_id())

## 恢复监控不重新配置攻击时钟，避免重置当前脉冲周期。
func _resume() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(_attack):
		return
	_attack.update_is_attack_factors(_attack.is_enabling, AttackComponentBase.E_IsAttackFactors.Enbale)
	if _range != null:
		_range.refresh()
## [param reference] 是控制器弱引用；[param plant_ref] 与 [param attack_ref] 指向原生节点。
## [param range_effect] 保存私有范围基线；[param pulse] 标识原回调，不能清除后来新装的攻击模式。
## [param source_id] 只撤销本控制器登记的攻速加成。
static func _finish_exit(reference: WeakRef, plant_ref: WeakRef, attack_ref: WeakRef,
		range_effect: AdventureFumeRange, pulse: Callable, source_id: int) -> void:
	var controller: AdventureFumePromotionEffects = reference.get_ref() as AdventureFumePromotionEffects # 控制器可能已随母株销毁。
	if is_instance_valid(controller):
		controller._cleanup_pending = false
		if controller.is_inside_tree() and not controller.is_queued_for_deletion():
			controller._resume()
			return
	var attack: AttackComponentBulletBase = attack_ref.get_ref() as AttackComponentBulletBase # 原生组件可先于回收任务被销毁。
	if is_instance_valid(attack):
		attack.set_attack_rate_source(source_id, 0.0)
		attack.clear_continuous_attack(pulse)
	var plant: Plant011FumeShroom = plant_ref.get_ref() as Plant011FumeShroom # 仅还原仍存在的原生喷雾。
	if is_instance_valid(plant):
		plant.set_continuous_fume(false)
	if range_effect != null:
		range_effect.set_full_row(false)
