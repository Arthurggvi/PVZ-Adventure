## 中毒、灼烧与缠怨共用的持续伤害节拍；状态独立，重复施加只续时或保留永久标记。
extends Node
class_name AdventurePeriodicDamageEffect

## 每次基础伤害之间的战斗秒数，不受目标动作速度影响。
const TICK_SECONDS: float = 0.5
## 每跳按本体最大生命计算的基础比例，装备防具不进入分母。
const MAX_HEALTH_FRACTION: float = 0.02
## 通用灼烧、中毒的每跳基础伤害上限；其他独立周期状态不继承此上限。
const STANDARD_DOT_TICK_CAP: int = 40
## 保证整秒到期仍结算最后一跳的浮点容差。
const TIME_EPSILON: float = 0.00001
## 当前承受状态的角色，死亡、魅惑与真正离树时清除。
var _target: Character000Base
## 状态所属战场，不能跨场景沿用。
var _game: MainGameManager
## 状态所属轮次，跨轮时不结算旧伤害。
var _round: int = -1
## 冒险普通与噩梦可复用轮次，需额外冻结阶段身份。
var _phase: StagePhaseDefinition
## 施加时的魅惑身份。允许双阵营的来源也不跨阵营变化沿用旧状态。
var _was_hypno: bool = false
## 限时状态的剩余战斗秒数；零且没有永久标记时表示休眠节点。
var _remaining: float = 0.0
## 永久状态显式登记，不用无限大秒数冒充；死亡、魅惑、跨战局仍会结束。
var _permanent: bool = false
## 距下一跳的战斗秒数，活跃状态刷新时保留其相位。
var _until_tick: float = TICK_SECONDS
## 最新来源的真实击杀回调，不绑定即将销毁的弹体或母株。
var _on_kill: Callable = Callable()
## 当前来源对原生整数跳伤的最终倍率。
var _final_multiplier: float = 1.0
## 可选来源的逐跳动态末乘，参数为当前实际目标。
var _tick_multiplier: Callable
## 低优先级的弱化来源有自己的有效时限，和原生状态共用唯一跳伤相位及视觉。
var _fallback_remaining: float = 0.0
## 弱化来源的末乘倍率；不能覆盖或延长原生满伤时限。
var _fallback_multiplier: float = 1.0
## 当前正在结算的这一跳是否由后备来源承担；不改变子类原有 _deal_tick 接口。
var _tick_uses_fallback: bool = false
## 在伤害路由确认实际承伤者时捕获死亡位置。
var _before_death: Callable
## 某些来源需要比公共灼烧更细的战局边界；空值使用原有判断。
var _source_active: Callable

## 为 [param target] 授予 [param duration] 秒状态；[param on_kill] 接收真实死亡者。
## [param effect_name] 区分独立状态；[param effect_script] 是本类的具体子类。
## [param permanent] 为 true 时持续到目标或本战局结束，duration 可为零，重施不会增加跳伤。
## [param source] 可设置末乘、逐跳动态末乘（tick_multiplier）、致死观察与战局门禁。add_duration 只延长已有原生时限，不覆盖来源。
## fallback_only 为只提供独立限时、低优先级跳伤的来源，不能取得原生击杀或永久状态资格。
## [param allow_hypno] 仅供可伤害双方的来源，默认拒绝魅惑友军。
## 同种状态复用节点，跨阶段首次重施先清旧状态；失效目标或战斗返回false。
static func grant(target: Character000Base, duration: float, on_kill: Callable,
		effect_name: StringName, effect_script: GDScript, permanent: bool = false, source: Dictionary = {},
		allow_hypno: bool = false) -> bool:
	if not is_instance_valid(target) or not target.can_receive_negative_effects() \
			or target.is_death or (target.is_hypno and not allow_hypno) \
			or target.is_queued_for_deletion() or not target.is_inside_tree() \
			or target.character_init_type != Character000Base.E_CharacterInitType.IsNorm \
			or not is_finite(duration) or duration < 0.0 or (not permanent and duration <= 0.0) \
			or not is_instance_valid(target.hp_component) or target.hp_component.max_hp <= 0:
		return false
	var game: MainGameManager = Global.main_game # 来源只能落在当前正式战斗的真实角色上。
	if not is_instance_valid(game) or not game.is_inside_tree() or game.is_queued_for_deletion() \
			or game.get_tree().current_scene != game or not game.is_ancestor_of(target) \
			or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME \
			or TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver, false) \
			or TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.AdventureContinue, false):
		return false
	var effect: AdventurePeriodicDamageEffect = target.get_node_or_null(NodePath(effect_name)) as AdventurePeriodicDamageEffect # 同一状态独享一个节拍。
	if effect == null:
		effect = effect_script.new() as AdventurePeriodicDamageEffect
		effect.name = effect_name
		effect._target = target
		target.add_child(effect)
	elif effect._game != game or effect._round != game.curr_game_round \
			or effect._phase != AdventureSession.get_active_phase(game.game_para):
		effect.clear()
	effect._game = game
	effect._round = game.curr_game_round
	effect._phase = AdventureSession.get_active_phase(game.game_para)
	effect._was_hypno = target.is_hypno
	if bool(source.get("fallback_only", false)):
		effect._refresh_fallback(duration, float(source.get("final_multiplier", 1.0)))
		return true
	if bool(source.get("add_duration", false)) and effect._remaining > 0.0 and not permanent:
		effect._remaining += duration
		return true
	effect._final_multiplier = source.get("final_multiplier", 1.0)
	effect._tick_multiplier = source.get("tick_multiplier", Callable())
	effect._before_death = source.get("before_death", Callable())
	effect._source_active = source.get("source_active", Callable())
	effect.refresh(duration, on_kill, permanent)
	return true

## 节拍继承场景暂停；死亡和魅惑同步结束，子类只补充视觉钩子。
func _ready() -> void:
	set_physics_process(false)
	_target.signal_character_death.connect(clear)
	_target.signal_character_be_hypno.connect(clear)

## [param duration] 与剩余时长取较大值；[param on_kill] 接管未来跳伤归属。
## [param permanent] 只升级永久标记；不叠加伤害、不推迟下一跳，休眠后才重新起始节拍。
func refresh(duration: float, on_kill: Callable, permanent: bool = false) -> void:
	var was_inactive: bool = not is_physics_processing() # 末跳回调中剩余时间可为零，此时旧节拍和表现尚未清除。
	if was_inactive:
		_until_tick = _tick_seconds()
	_permanent = _permanent or permanent
	_remaining = maxf(_remaining, duration)
	_on_kill = on_kill
	set_physics_process(true)
	if was_inactive:
		_on_effect_started()

## 后备来源只续自己的时限；不叠伤、不重启活跃节拍、不接管原生回调。
func _refresh_fallback(duration: float, multiplier: float) -> void:
	var was_inactive: bool = not is_effect_active() # 首次激活才启动原生状态表现与节拍。
	if was_inactive:
		_until_tick = _tick_seconds()
	_fallback_remaining = maxf(_fallback_remaining, duration)
	_fallback_multiplier = multiplier
	set_physics_process(true)
	if was_inactive:
		_on_effect_started()

## [param delta] 为随场景暂停的战斗秒数；到期帧只消费真实活跃时间。
func _physics_process(delta: float) -> void:
	if not _battle_active():
		clear()
		return
	if not _target.phase_allows_hit():
		return # 迷雾阶段保留既有状态及跳伤节拍，而非消费或累积欠债。
	# 原生独占时沿用原来的精确推进路径（玉米毒等子类仍拥有原节拍钩子）。
	if _fallback_remaining <= 0.0:
		var active_delta: float = delta if _permanent else minf(_remaining, delta) # 限时状态不消费到期后的余量。
		if not _permanent:
			_remaining -= active_delta
		_until_tick -= active_delta
		while _until_tick <= TIME_EPSILON and _battle_active():
			_until_tick += _tick_seconds()
			_deal_tick()
		if not _permanent and _remaining <= TIME_EPSILON:
			clear()
		return
	_advance_with_fallback(delta)

## 同一个时间轴推进两种来源，在每个精确跳伤时刻选择仍有效的原生来源或后备来源。
func _advance_with_fallback(delta: float) -> void:
	if not _source_active.is_null() and (not _source_active.is_valid() or not _source_active.call()):
		_remaining = 0.0
		_permanent = false
		_source_active = Callable()
	var native_time: float = INF if _permanent else maxf(0.0, _remaining) # 跳伤前的原生有效区间。
	var weak_time: float = _fallback_remaining # 跳伤前的后备有效区间。
	var active_delta: float = minf(maxf(native_time, weak_time), delta) # 两来源只消费共同有效时间轴。
	if not _permanent:
		_remaining = maxf(0.0, _remaining - active_delta)
	_fallback_remaining = maxf(0.0, _fallback_remaining - active_delta)
	_until_tick -= active_delta
	while _until_tick <= TIME_EPSILON and _battle_context_active():
		var tick_at: float = active_delta + _until_tick # 在本次物理步内精确定位到期点。
		_tick_uses_fallback = native_time <= 0.0 or tick_at > native_time + TIME_EPSILON
		if _tick_uses_fallback and tick_at > weak_time + TIME_EPSILON:
			break
		_until_tick += _tick_seconds()
		if not _battle_active():
			break
		_deal_tick()
		_tick_uses_fallback = false
	_tick_uses_fallback = false
	if not _permanent and _remaining <= TIME_EPSILON and _fallback_remaining <= TIME_EPSILON:
		clear()

## 当前目标、场景、轮次和冒险阶段都必须保持；结束或续战界面不结算迟到伤害。
func _battle_active() -> bool:
	return is_instance_valid(_target) and not _target.is_death and _target.is_hypno == _was_hypno \
		and not _target.is_queued_for_deletion() and _target.is_inside_tree() \
		and _target.character_init_type == Character000Base.E_CharacterInitType.IsNorm \
		and _battle_context_active() \
		and (_fallback_remaining > 0.0 or _tick_uses_fallback or _source_active.is_null()
			or (_source_active.is_valid() and _source_active.call()))

## 死亡回调可能同步切换阶段；此门禁不要求死者存活，供真实击杀归属最终复核。
func _battle_context_active() -> bool:
	return is_instance_valid(_target) and _target.is_inside_tree() \
		and is_instance_valid(_game) and _game.is_inside_tree() and not _game.is_queued_for_deletion() \
		and _game == Global.main_game and _game.get_tree().current_scene == _game \
		and _game.is_ancestor_of(_target) and _game.curr_game_round == _round \
		and AdventureSession.get_active_phase(_game.game_para) == _phase \
		and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME \
		and not TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver, false) \
		and not TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.AdventureContinue, false)

## 伤害沿既有格挡、减伤、防具和保护者转移路径。
func _deal_tick() -> void:
	if _target.negative_effects_suppressed():
		return # 仍消耗原状态时长与节拍，不结算负面跳伤或积攒欠债。
	var hurt_box: HurtBoxComponent = _target.hurt_box_component # 屏外跳伤不扣血，也不累积本跳的伤害余量。
	if is_instance_valid(hurt_box) and not hurt_box.is_in_battle_view():
		return
	var hp: HpComponent = _target.hp_component # 分母只取本体最大生命。
	if not is_instance_valid(hp) or hp.is_death:
		return
	var multiplier: float = _fallback_multiplier if _tick_uses_fallback else _final_multiplier # 同一状态只选择一种来源。
	if not _tick_uses_fallback and _tick_multiplier.is_valid():
		multiplier *= maxf(0.0, float(_tick_multiplier.call(_target)))
	var damage: int = roundi(float(_base_tick_damage(hp.max_hp)) * multiplier) # 整数基础跳伤结算完毕后才乘来源倍率。
	if damage <= 0:
		return
	var callback: Callable = Callable() if _tick_uses_fallback else _on_kill # 扣血可同步清除状态，先保存本次来源。
	var tracks_boundary: bool = not _tick_uses_fallback and not _source_active.is_null() # 明确接管边界的来源自行核对最后一击。
	var casualty: Character000Base = null # 实际死者可能是保护者而非直接受击目标。
	var cause: CombatHitScope.DeathCause = _damage_cause() # 由具体持续状态声明，不从视觉或节点名猜测。
	var tags: int = _tick_hit_tags() # 命中类型独立于死亡表现。
	var allow_transfer: bool = _tick_allows_zombie_transfer() # 已附着的毒可只由中毒者自己消耗。
	var direct_loss: bool = _tick_direct_health_loss() # 只有明确本体流失的新增状态绕过防具。
	var observer: Callable = Callable() if _tick_uses_fallback else _before_death # 后备跳伤不继承原生击杀观察者。
	var scope: CombatHitScope = null # 只有死因、致死观察或代伤规则需要单独的命中群组。
	if cause != CombatHitScope.DeathCause.NORMAL or tags != 0 or observer.is_valid() or not allow_transfer or direct_loss:
		scope = CombatHitScope.for_cause(cause)
		scope.hit_tags = tags
		scope.before_death = observer
		scope.allow_zombie_transfer = allow_transfer
		scope.direct_health_loss = direct_loss
	if _target is Zombie000Base and hp is HpComponentZombie:
		casualty = (hp as HpComponentZombie).apply_hit(damage, _tick_attack_mode(), true, false, true, 1.0, 0, -1, null, scope)
	else:
		if observer.is_valid():
			observer.call(_target)
		_target.be_attacked_bullet(damage, _tick_attack_mode(), true, false, 0, -1, null, scope)
		if is_instance_valid(_target) and _target.is_death:
			casualty = _target
	if is_instance_valid(casualty) and callback.is_valid() and (tracks_boundary or _battle_context_active()):
		callback.call(casualty)

## 结束状态并释放延迟来源；保留休眠节点供该角色后续复用。
func clear() -> void:
	_remaining = 0.0
	_permanent = false
	_until_tick = _tick_seconds()
	_on_kill = Callable()
	_before_death = Callable()
	_source_active = Callable()
	_final_multiplier = 1.0
	_tick_multiplier = Callable()
	_fallback_remaining = 0.0
	_fallback_multiplier = 1.0
	_tick_uses_fallback = false
	set_physics_process(false)
	_on_effect_cleared()

## 子类仅补充开始表现，不改变统一伤害周期。
func _on_effect_started() -> void:
	pass

## 子类对称回收表现，不更改其他负面状态。
func _on_effect_cleared() -> void:
	pass

## 大蒜换行的短暂离树保留时限和下一跳相位；真正离场才清除状态。
func _exit_tree() -> void:
	if is_instance_valid(_target) and _target is Zombie000Base \
			and (_target as Zombie000Base).is_changing_lane:
		return
	if is_instance_valid(_target) and _target is Plant000Base and _target.is_being_relocated:
		return # 原株重挂不是离场，保留剩余时长及下一跳相位。
	clear()

## 返回是否仍有时限或永久标记，供纯视觉子类判断自身生命周期。
func is_effect_active() -> bool:
	return _permanent or _remaining > 0.0 or _fallback_remaining > 0.0

## 只净化限时跳伤及其弱化后备来源。蒜毒、缠怨等永久标记随原实例保留。
func clear_if_temporary() -> void:
	if not _permanent and is_effect_active():
		clear()

## 返回原生可传播的限时剩余秒数；后备弱化来源不借传播变成满伤，永久状态不自动转换。
func remaining_seconds() -> float:
	return _remaining if is_effect_active() and not _permanent else 0.0

## 只记录本体的周期与强度。脚本资源可共享，旧战场的击杀回调和攻击者实例不得跟随复生。
func rewind_state() -> Dictionary:
	return {"type": get_script(), "name": name, "left": _remaining, "permanent": _permanent,
		"tick": _until_tick, "factor": _final_multiplier,
		"fallback": _fallback_remaining, "fallback_factor": _fallback_multiplier}

## 在 [param plant] 重建 [param state] 的原生状态和表现，并接回未满一拍的剩余时间。
static func restore_on_plant(plant: Plant000Base, state: Dictionary) -> void:
	if not grant(plant, maxf(0.001, state.left), Callable(), state.name, state.type, state.permanent,
			{"final_multiplier": state.factor}):
		return
	var effect := plant.get_node(NodePath(state.name)) as AdventurePeriodicDamageEffect # 授予入口负责绑定当前战局。
	effect._remaining = state.left
	effect._until_tick = state.tick
	effect._fallback_remaining = state.fallback
	effect._fallback_multiplier = state.fallback_factor

## 子类可替换伤害间隔；默认严格保留中毒、灼烧的半秒节拍。
func _tick_seconds() -> float:
	return TICK_SECONDS

## 子类可替换最大生命比例；默认两种旧状态均为每跳 2%。
func _max_health_fraction() -> float:
	return MAX_HEALTH_FRACTION

## 由本体生命上限 [param max_hp] 得出整数基础跳伤；定额状态可覆盖计算方式。
func _base_tick_damage(max_hp: int) -> int:
	return roundi(float(max_hp) * _max_health_fraction())

## 默认使用原中毒的普通伤害路径，独立状态可指定本体伤害。
func _tick_attack_mode() -> BulletRegistry.AttackMode:
	return BulletRegistry.AttackMode.Norm

## 默认保持普通持续伤害的原有增减伤及防具分流；独立本体流失状态覆盖此入口。
func _tick_direct_health_loss() -> bool:
	return false

## 基础持续伤害沿用护卫代伤；已经锁定实际承伤者的状态可覆盖。
func _tick_allows_zombie_transfer() -> bool:
	return true

## 中毒和缠怨保持普通死因；具体火焰状态覆盖此来源，不影响其已有结算节拍。
func _damage_cause() -> CombatHitScope.DeathCause:
	return CombatHitScope.DeathCause.NORMAL

## 基础周期伤害没有附加语义，由具体状态声明每跳的伤害类型。
func _tick_hit_tags() -> int:
	return 0
