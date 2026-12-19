extends Node2D
class_name Character000Base

#region 子节点
## 角色身体表现节点，负责染色、受击闪光和压扁等视觉效果。
@onready var body: BodyCharacter = %Body
## 角色必备组件(受击盒子组件、血量组件)
## 角色受击组件，统一控制检测区域与实际命中区域的可用性。
@onready var hurt_box_component:HurtBoxComponent = %HurtBoxComponent

## 角色生命组件，负责扣血、死亡判定及血条显示。
@onready var hp_component: HpComponent = %HpComponent
## 角色动画组件接口，接收速度变化并转发到具体动画播放器。
@onready var anim_component: AnimComponentBase = %AnimComponent

## 角色脚下阴影精灵，供子类调整位置、方向和可见性。
@onready var shadow: Sprite2D = %Shadow

## 计时器种类
enum E_TimerType{
	IceDecelerate,	## 冰冻减速
	IceFreeze,		## 冰冻停滞
	Butter,			## 黄油
	Stun,			## 眩晕
}
## 减速相关计时器(第一次使用时创建)
var all_timer:Dictionary[E_TimerType, Timer] = {
	E_TimerType.IceDecelerate:null,
	E_TimerType.IceFreeze:null,
	E_TimerType.Butter:null,
	E_TimerType.Stun:null,
}
#endregion

#region 基础属性

## 角色实际方向改变时,body方向为角色实际方向基础的body方向
@export_group("角色方向")
## 角色实际方向(1为默认方向,-1为反方向)被魅惑时改变方向
@export var direction_x_root := 1
## 不改变方向的节点(睡眠组件\血条显示),当角色实际方向改变时,将该组件方向修改回来
@export var node_no_change_direction:Array[Node2D]
## body方向(1为默认方向,-1为反方向)[舞王\花园使用]
@export var direction_x_body := 1
## 跟随body方向的节点(body\影子\灰烬)
@export var node_follow_body_direction:Array[Node2D]
## 是否为我是僵尸模式
var is_zombie_mode:=false

@export_group("角色速度")
## 初始速度倍率的随机范围；x 为下限、y 为上限，1 表示正常速度。
@export var random_speed_range :Vector2 = Vector2(0.9, 1.1)
## 角色所在行的索引；-1 表示尚未分配行号。
var lane:int = -1
## 各影响因素的速度倍率字典；最终速度取乘积，1 不改变速度、0 使动作停滞。
var influence_speed_factors :Dictionary[E_Influence_Speed_Factor, float]= {
}
enum E_Influence_Speed_Factor{
	InitRandomSpeed,	## 角色初始化时选定的随机速度倍率。
	IceDecelerateSpeed,	## 冰冻减速倍率，解除减速后恢复为 1。
	IceFreezeSpeed,	## 完全冰冻倍率，冻结时为 0，解除后恢复为 1。
	HammerZombieSpeed,	## 锤僵尸模式修改速度
	ZamboniHp,		## 冰车僵尸血量变化时
	Butter,			## 黄油
	EatGarlic,		## 保留旧速度枚举的序号，大蒜停顿现在使用独立来源的限时停止。
	OutBattlefield,	## 宽屏战场外僵尸移动加速
	AdventureTierBoost,	## 冒险专属等阶的临时加速，独立于其他速度因子
	AdventureTierStance, ## Permanent pole carrying / exhausted movement factor
	AdventurePromotionAttackRate, ## 冒险转职攻速倍率，动画与发射计时共用。
	Stun, ## 眩晕的独立速度因子，停止行动时为 0。
	ForcedAirborne, ## 被抛起时暂停动作，落地后恢复此通道。
	DeepColdSlow, ## 独立于原生冰的抗火减速；与原生寒冷减速取较强值。
	DeepColdFreeze, ## 独立于原生冰的抗火冻结；两个来源均解除才真正解冻。
	Dynasty, ## 皇朝攻速，同一种增益的所有施放共享一个乘数。
	PumpkinDeathAttackRate, ## 南瓜亡语攻速，只改变攻击而不加速生产。
	BloverTailwind, ## 三叶草过境独立攻速，不影响阳光或金币生产。
	StallSlow, ## 独立非寒冷的限时行动减速；与寒冷取较强者。
	UrbanRush, ## Species-local rush, independent of tier stance and external control.
}
## 是否被魅惑
const Relations = preload("res://scripts/battle/combat_relations.gd")
var _hypnotized: bool = false
## Compatibility projection of the authoritative allegiance.
var is_hypno: bool:
	get:
		return _hypnotized
var _faction_revision: int = 0
var faction_revision: int:
	get:
		return _faction_revision
var _faction_transitioning: bool = false
var _initial_friendly_pending: bool = false
var _faction_participants: Array[Node] = []

func combat_faction() -> int:
	if self is Plant000Base or self is FriendlyBattleBarrier or _hypnotized:
		return Relations.Side.FRIENDLY
	if self is Zombie000Base or self is ZB000Base or self is EnemyStructureBase:
		return Relations.Side.HOSTILE
	return Relations.Side.NEUTRAL

func combat_is_boss() -> bool:
	return self is ZB000Base

## Lifecycle is shared by native detectors, cached attacks and damage contexts.
func combat_target_active() -> bool:
	return not is_death and not is_queued_for_deletion() and phase_allows_hit()

## Register participants at ready, never scan the scene tree per frame.
func register_faction_participant(participant: Node) -> void:
	if is_instance_valid(participant) and not _faction_participants.has(participant):
		_faction_participants.append(participant)

func unregister_faction_participant(participant: Node) -> void:
	_faction_participants.erase(participant)

## 冻结生效时已计入场景倍率和固定加时的冻后减速秒数；解冻和回拨只消费这份结果。
var time_ice_end_decelerate: float = 0.0
## 冰冻特效
var ice_effect:IceEffect

## 是否可以触发亡语(爆炸\大嘴花\铲子不可以触发)
var is_can_death_language:=true

## 按来源实例 ID 保存独立的行动减速倍率，保留寒冷、眩晕和其他控制的来源。
var _action_slowdowns: Dictionary[int, float] = {}
## 独立行动完全停止时，每个来源只持有自己的到期时钟，提前解除不写其他减速倍率。
var _action_stops: Dictionary[int, Timer] = {}
## 攻击等原生动作期间的独立加速来源，和控制减速同时生效。
var _action_speedups: Dictionary[int, float] = {}
## 独立行动倍率的乘积，未受独立加减速影响时为 1。
var _action_rate := 1.0
## 只跟随独立行动倍率的补间。新建和变速时移除已完成的引用。
var _action_tweens: Array[Tween] = []

## 原生时钟、限时行动封锁和外部抛飞共享同一个目标侧结算入口。
const ControlSettlement = preload("res://scripts/battle/control_settlement.gd")
## 敌对战斗僵尸按出生等阶配置韧性；未指定等阶时使用基础档。
const ControlResilience = preload("res://scripts/adventure/adventure_control_resilience.gd")
## 单个角色的独立控制账本；未配置时为null。
var control_resilience: ControlResilience
## 原始独立行动减速乘积，不包含加速和已结算的韧性。
var _raw_action_slow: float = 1.0

## [param profile] 为等阶目录中的权威配置，[param giant] 只改变位移耐受。
func configure_control_resilience(profile: Dictionary, giant: bool) -> void:
	if control_resilience != null:
		return
	control_resilience = ControlResilience.new()
	control_resilience.name = &"ControlResilience"
	control_resilience.configure(profile, giant, is_hard_controlled, has_control_resilience)
	add_child(control_resilience)

## 仅敌对的存活战斗单位生效，魅惑克隆还原的时钟不二次衰减。
func has_control_resilience() -> bool:
	return control_resilience != null and not is_hypno and not is_death and not is_queued_for_deletion()

## 读取会停止自主步幅的硬控。持续状态可通过 [param except_source] 排除自己持有的停止时钟。
## 恐惧保留反向步幅，水平击退只改变位置，二者都不在这里封锁行走。
func is_movement_locked(except_source: int = 0) -> bool:
	if negative_effects_suppressed():
		return false
	if not _action_stops.is_empty() and (except_source == 0 or _action_stops.size() > 1 or not _action_stops.has(except_source)):
		return true
	return has_stored_freeze() or influence_speed_factors.get(E_Influence_Speed_Factor.Stun, 1.0) <= 0.0 \
		or influence_speed_factors.get(E_Influence_Speed_Factor.Butter, 1.0) <= 0.0 \
		or influence_speed_factors.get(E_Influence_Speed_Factor.ForcedAirborne, 1.0) <= 0.0

## 攻击资格和共享韧性都按真实硬控并集判断。[param except_source] 允许停止动作的来源推进自身反应。
func is_hard_controlled(except_source: int = 0) -> bool:
	return is_movement_locked(except_source) or (self is Zombie000Base and is_instance_valid(self.move_component) \
		and self.move_component.is_fleeing() and not negative_effects_suppressed())

## 原生寒冷和抗火寒冷同类取最强值，避免重复相乘。
func raw_cold_rate() -> float:
	return minf(influence_speed_factors.get(E_Influence_Speed_Factor.IceDecelerateSpeed, 1.0),
		influence_speed_factors.get(E_Influence_Speed_Factor.DeepColdSlow, 1.0))

## 普通寒冷、抗火寒冷、非寒冷迟缓共享同一标准减速类别；只取最强，不改变各自状态身份。
func raw_standard_slow_rate() -> float:
	return minf(raw_cold_rate(), influence_speed_factors.get(E_Influence_Speed_Factor.StallSlow, 1.0))

## 标准减速与独立行动减速的原始合成值，供移动专属控制继续组合。
func raw_control_action_rate() -> float:
	return raw_standard_slow_rate() * _raw_action_slow

## 速度改变信号 speed_factor_product: 速度系数乘积
signal signal_update_speed(speed_factor_product:float)
## 自行推进动作的组件可用该信号同步独立行动倍率。
signal signal_action_rate_changed(rate: float)
## 普通和抗火冻结全部解除时发出，火焰提前解除仅处理普通冻结。
signal signal_ice_freeze_ended()

@export_group("动画状态")
## 角色逻辑死亡标记；进入死亡流程时置为 true，供行为和受击逻辑拒绝后续操作。
@export var is_death:=false
## 是否处于待机姿态；由角色或状态机更新，供动画与行为逻辑读取。
@export var is_idle := true
## 是否为展示\花园状态
@export var is_show := false

## 角色死亡信号
signal signal_character_death()
## 角色被魅惑信号
signal signal_character_be_hypno()
## 角色方向更新信号，被魅惑时发出，血条、睡觉显示方向修改
signal signal_direction_x_root_update(direction_x:int)
## body方向更新信号
signal signal_direction_x_body_update(direction_x:int)
#region 更新角色方向
## 更新角色本体方向
## [param direction_x] 目标横向方向，1 为默认方向，-1 为反方向。
func update_direction_x_root(direction_x:int):
	direction_x_root = direction_x
	scale.x = abs(scale.x) * sign(direction_x)
	signal_direction_x_root_update.emit(direction_x_root)

## 更新角色body方向
## [param direction_x] 目标横向方向，1 为默认方向，-1 为反方向。
func update_direction_x_body(direction_x:int):
	direction_x_body = direction_x
	signal_direction_x_body_update.emit(direction_x_body)
#endregion

#region 展示show角色相关
@export_group("初始化类型相关")
enum E_CharacterInitType{
	IsNorm,		## 普通出战
	IsShow,		## 展示状态（关卡前展示、图鉴）
}

## 角色初始化类型
@export var character_init_type :E_CharacterInitType = E_CharacterInitType.IsNorm
@export_group("斜面(屋顶)相关")
## 斜面移动的检测层面的组件(受击框,检测组件或非检测组件下的检测框)
@export var node2d_detect_in_slope:Array[Node2D]
#endregion

#endregion
## 正式同场角色使用的相位协议；展示角色为空。
var battle_phase_policy: BattlePhasePolicy
## 只记录本相位主动暂停的原生状态计时器，避免解锁其他来源的暂停。
var _phase_paused_status_timers: Array[WeakRef] = []

## 当前是否允许生产或提交攻击。
func phase_allows_attack() -> bool:
	return not _faction_transitioning and not _initial_friendly_pending \
		and (not is_instance_valid(battle_phase_policy) or battle_phase_policy.allows_actor_attack(self))

## 主动索敌与无目标攻击生产严格分离。
func phase_allows_aim() -> bool:
	return not _faction_transitioning and not _initial_friendly_pending \
		and (not is_instance_valid(battle_phase_policy) or battle_phase_policy.allows_actor_aim(self))

## 已接入相位的特殊动作在切换时自行同步原生时钟。
func refresh_phase_behavior() -> void:
	_sync_phase_status_clocks()
	# 既有控制的相位抑制发生变化时，通过原速度信号同时更新动画、移动与动作计时。
	# 不直接写动画倍率，避免 Speed 模式继续持有相位前的 curr_speed。
	_refresh_action_rate()

## 状态保持原对象和剩余时长；不会清除控制效果或重设韧性。
func _sync_phase_status_clocks() -> void:
	if not phase_allows_hit():
		for timer: Timer in all_timer.values() + _action_stops.values(): # 相位冻结限时控制与来源独立的停行动作。
			if is_instance_valid(timer) and not timer.paused and not timer.is_stopped():
				timer.paused = true
				_phase_paused_status_timers.append(weakref(timer))
		return
	for reference: WeakRef in _phase_paused_status_timers:
		var timer := reference.get_ref() as Timer
		if is_instance_valid(timer):
			timer.paused = false
	_phase_paused_status_timers.clear()

## 仅需要冻结完整引信/攻击动画的物种覆盖；普通待机、生产不受影响。
func phase_holds_animation() -> bool:
	return false

## 当前是否允许被索敌、受击。
func phase_allows_hit() -> bool:
	return not is_instance_valid(battle_phase_policy) or battle_phase_policy.allows_actor_hit(self)

## 强制退场和尸体清理必须保留原死亡路由；存活迷雾不能被战斗处决绕过。
func phase_allows_forced_loss() -> bool:
	return phase_allows_hit() or is_death or (self is Zombie000Base and self.retiring_from_battle)

func _ready() -> void:
	match character_init_type:
		E_CharacterInitType.IsNorm:
			var game: MainGameManager = Global.main_game # 只接受真实战场宿主。
			if is_instance_valid(game) and game.is_ancestor_of(self):
				battle_phase_policy = game.battle_phase_policy
			ready_norm()
			if is_instance_valid(battle_phase_policy):
				battle_phase_policy.register_actor(self)
		E_CharacterInitType.IsShow:
			ready_show()

## 初始化正常出战角色信号连接
func ready_norm_signal_connect():
	## 角色根改变方向（修改为同样的值,方向不变）
	# 当前需要随方向信号调整横向缩放的节点；闭包只修改这一节点。
	for node2d:Node2D in node_no_change_direction:
		# dir_x 是根节点方向信号给出的目标符号，用于抵消父级翻转。
		signal_direction_x_root_update.connect(func(dir_x:int): node2d.scale.x = abs(node2d.scale.x) * sign(dir_x))

	## 角色body改变方向（修改为同样的值,保持和body方向一致）
	# 当前需要随方向信号调整横向缩放的节点；闭包只修改这一节点。
	for node2d:Node2D in node_follow_body_direction:
		# dir_x 是身体方向信号给出的目标符号，使该节点与身体朝向一致。
		signal_direction_x_body_update.connect(func(dir_x:int): node2d.scale.x = abs(node2d.scale.x) * sign(dir_x))

	## 速度修改信号连接动画速度
	signal_update_speed.connect(anim_component.owner_update_speed)

	## 血量组件发射死亡信号
	hp_component.signal_hp_component_death.connect(character_death)

	## 被魅惑
	signal_character_be_hypno.connect(body.owner_be_hypno)
	signal_character_be_hypno.connect(clear_action_stops)

## 初始化正常出战角色
func ready_norm():
	ready_norm_signal_connect()
	var game: MainGameManager = Global.main_game # 只对当前战场的僵尸和僵王启用入屏规则。
	if (self is Zombie000Base or self is ZB000Base) and is_instance_valid(game) and game.is_ancestor_of(self):
		hurt_box_component.limit_to_battle_view()
	is_show = false
	is_idle = false
	## 我是僵尸模式，随机速度变量为1
	if is_zombie_mode:
		random_speed_range = Vector2(1,1)
	## 舞王重写该方法，要在帧末尾调用，不然会报错
	call_deferred("init_random_speed")

## 初始化展示角色
func ready_show():
	is_show = true
	is_idle = true
	hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.InitType)
	## 禁用生产阳光组件
	# 展示角色可能具有的阳光生产组件；不存在时为 null，不执行禁用操作。
	var create_sun_component: CreateSunComponent = get_node_or_null("CreateSunComponent")
	if is_instance_valid(create_sun_component):
		create_sun_component.disable_component(ComponentNormBase.E_IsEnableFactor.InitType)
	## 禁用攻击组件
	# 展示角色可能具有的攻击组件；存在时按初始化类型关闭攻击。
	var attack_component: AttackComponentBase = get_node_or_null("AttackComponent")
	if is_instance_valid(attack_component):
		attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.InitType)


## 随机初始化角色速度
func init_random_speed():
	# 已通过出生状态恢复的随机倍率具有权威性，不允许延迟初始化再次抽取。
	if influence_speed_factors.has(E_Influence_Speed_Factor.InitRandomSpeed):
		return
	## 初始化角色速度
	update_speed_factor(randf_range(random_speed_range.x, random_speed_range.y), E_Influence_Speed_Factor.InitRandomSpeed)

## 修改速度，发射信号
## [param value] 当前影响因素的新速度倍率；1 不改变速度，0 使动作停滞。
## [param influent_speed_factor] 本次更新的速度影响因素，最终速度由所有因素相乘得到。
func update_speed_factor(value: float, influent_speed_factor:E_Influence_Speed_Factor) -> void:
	influence_speed_factors[influent_speed_factor] = value
	signal_update_speed.emit(speed_factor_product())

## 非敌对控制的原生倍率。自身停顿与强制位移的动画门禁不属于敌对行动减速。
func _intrinsic_without_external_control(include_motion_stops: bool = true) -> float:
	var effective: float = 1.0
	for factor: E_Influence_Speed_Factor in influence_speed_factors:
		if factor in [E_Influence_Speed_Factor.IceDecelerateSpeed, E_Influence_Speed_Factor.IceFreezeSpeed,
				E_Influence_Speed_Factor.DeepColdSlow, E_Influence_Speed_Factor.DeepColdFreeze,
				E_Influence_Speed_Factor.StallSlow, E_Influence_Speed_Factor.Stun, E_Influence_Speed_Factor.Butter]:
			continue
		if not include_motion_stops and factor == E_Influence_Speed_Factor.ForcedAirborne:
			continue
		effective *= influence_speed_factors[factor]
	return effective

## 自由直行保留正向加速、随机速度和等阶，不消费已经挂起的控制。
func uncontrolled_locomotion_product() -> float:
	return _intrinsic_without_external_control(false) * GlobalUtils.get_dic_product(_action_speedups)

## 标准减速同类取最强值；寒冷、迟缓均只消费一次，独立控制及正向倍率保持原有乘区。
func intrinsic_speed_product() -> float:
	if negative_effects_suppressed():
		return _intrinsic_without_external_control()
	var slow: float = raw_standard_slow_rate()
	var product: float = 1.0
	for factor: E_Influence_Speed_Factor in influence_speed_factors:
		if factor == E_Influence_Speed_Factor.IceDecelerateSpeed or factor == E_Influence_Speed_Factor.DeepColdSlow or factor == E_Influence_Speed_Factor.StallSlow:
			continue
		product *= influence_speed_factors[factor]
	if not has_control_resilience() or slow >= 1.0:
		return product * slow
	# 独立行动时钟已消费自身的韧性；标准减速只补合成后的差额。
	return product * control_resilience.slow_rate(slow * _raw_action_slow) / control_resilience.slow_rate(_raw_action_slow)

## 返回包含独立行动减速的角色合成速度。
func speed_factor_product() -> float:
	return intrinsic_speed_product() * _action_rate

## 当前独立行动倍率，用于原本按固定速度驱动的动作；已消费 [signal signal_update_speed] 的路径不再乘一次。
func action_rate() -> float:
	return _action_rate

## [param source_id] 独立持有 [param seconds] 秒的行动停止。只对新时长折算韧性，返回实际写入的秒数或零。
func apply_action_stop(source_id: int, seconds: float) -> float:
	var timer: Timer = _action_stops.get(source_id) # 同来源重施只延长，其他来源由硬控并集计费。
	var applied: float = ControlSettlement.hard(self, seconds, timer.time_left if timer != null else 0.0) # 公共硬控时钟。
	if applied <= 0.0:
		return 0.0
	if timer == null:
		timer = GlobalUtils.create_new_timer_once(self, release_action_stop.bind(source_id))
		timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
		_action_stops[source_id] = timer
	timer.start(applied)
	if _action_stops.size() == 1 and _action_rate > 0.0:
		_refresh_action_rate()
	return applied

## 到期或提前撤销 [param source_id] 的行动停止，最后一个来源退出时恢复原有倍率。
func release_action_stop(source_id: int) -> void:
	var timer: Timer = _action_stops.get(source_id) # 已被其他生命周期事件撤销时不再发出信号。
	if timer == null:
		return
	_action_stops.erase(source_id)
	timer.stop()
	timer.queue_free()
	if _action_stops.is_empty():
		_refresh_action_rate()

## 净化或死亡只清除尚存的限时封锁，不返还已实际消耗的韧性。
func clear_action_stops() -> void:
	for source_id: int in _action_stops.keys(): # 快照允许释放时删除同一来源。
		release_action_stop(source_id)

## [param source_id] 是效果实例身份。[param rate] 在 (0, 1] 间，1 仅撤销该来源。
## [param allow_stop] 允许无韧性角色的层数状态达到零速。战斗僵尸的完全停止须使用 [method apply_action_stop]。
func set_action_slowdown(source_id: int, rate: float, allow_stop: bool = false) -> void:
	if rate == 1.0 or can_receive_control_effects():
		_set_action_slowdown(source_id, rate, allow_stop and not has_control_resilience())

## [param source_id] 标识一次钟表匠施放。[param rate] 为正行动倍率，1 撤销这次施放的倍率。
## TMC-112 使用自己的目标资格，并与其他独立行动倍率相乘。
func set_clockmaker_slowdown(source_id: int, rate: float) -> void:
	if rate == 1.0 or can_receive_clockmaker_slowdown():
		_set_action_slowdown(source_id, rate, false)

## [param source_id] 标识已通过资格检查的来源。[param rate] 为来源倍率，1 撤销来源。
## [param allow_stop] 允许零速。拒绝给已死亡或待释放的角色登记倍率。
func _set_action_slowdown(source_id: int, rate: float, allow_stop: bool) -> void:
	if rate == 1.0:
		if not _action_slowdowns.erase(source_id):
			return
	elif is_death or is_queued_for_deletion() or not is_finite(rate) or rate < 0.0 or rate > 1.0 \
			or (rate == 0.0 and not allow_stop):
		return
	else:
		_action_slowdowns[source_id] = rate
	_refresh_action_rate()

## [param source_id] 标识加速来源；[param rate] 大于1时加速，等于1时撤销。
func set_action_speedup(source_id: int, rate: float) -> void:
	if not is_finite(rate) or rate < 1.0 or (is_death and rate > 1.0):
		return
	if is_equal_approx(_action_speedups.get(source_id, 1.0), rate):
		return
	if rate == 1.0:
		_action_speedups.erase(source_id)
	else:
		_action_speedups[source_id] = rate
	_refresh_action_rate()

## 创建受独立行动倍率驱动的补间，随 [param host] 暂停和离树。既可在变速前创建也可在变速后创建。
func create_action_tween(host: Node) -> Tween:
	_sync_action_tweens()
	var tween: Tween = host.create_tween().set_speed_scale(_action_rate) # 补间时长始终按正常动作秒编写。
	_action_tweens.append(tween)
	return tween

## 传播新的合成倍率且保留所有计时器、动画和补间的既有进度。
func _refresh_action_rate() -> void:
	_raw_action_slow = GlobalUtils.get_dic_product(_action_slowdowns)
	var slow: float = control_resilience.slow_rate(_raw_action_slow) if has_control_resilience() else _raw_action_slow # 所有敌对减速乘积只受同一强度上限约束。
	if not _action_stops.is_empty():
		slow = 0.0
	_action_rate = (1.0 if negative_effects_suppressed() else slow) * GlobalUtils.get_dic_product(_action_speedups)
	if not is_inside_tree() or is_queued_for_deletion():
		return
	_sync_action_tweens()
	signal_action_rate_changed.emit(_action_rate)
	_publish_action_speed()

## 发布最终速度。舞团等共享速度的角色可先同步所属编组。
func _publish_action_speed() -> void:
	signal_update_speed.emit(speed_factor_product())

## 同步仍活动的动作补间并释放已结束的引用。
func _sync_action_tweens() -> void:
	for index: int in range(_action_tweens.size() - 1, -1, -1): # 倒序回收以保留其他索引。
		var tween: Tween = _action_tweens[index] # 只调整有效补间的推进倍率。
		if tween.is_valid():
			tween.set_speed_scale(_action_rate)
		else:
			_action_tweens.remove_at(index)

## 从 [param speed_product] 移除皇朝攻速，保留生产与成长原有的速度来源。
func production_speed_product(speed_product: float) -> float:
	return speed_product / influence_speed_factors.get(E_Influence_Speed_Factor.Dynasty, 1.0) / influence_speed_factors.get(E_Influence_Speed_Factor.PumpkinDeathAttackRate, 1.0) / influence_speed_factors.get(E_Influence_Speed_Factor.BloverTailwind, 1.0)

#region 死亡、受击相关
## 亡语
func death_language():
	pass

## 角色死亡,子类继承重写
func character_death():
	is_death = true
	if not _action_stops.is_empty():
		clear_action_stops()
	if not _action_slowdowns.is_empty() or not _action_speedups.is_empty():
		_action_slowdowns.clear()
		_action_speedups.clear()
		_refresh_action_rate()
	signal_character_death.emit()
	#call_deferred("emit_signal", "signal_character_death")
	if is_can_death_language:
		death_language()

## 被攻击至死亡(大保龄球)
## [param trigger_be_attack_SFX] 是否播放本次受击音效，false 时只处理扣血及相关信号。
func be_attack_to_death(trigger_be_attack_SFX:=true):
	hp_component.apply_unblocked_loss(hp_component.get_all_hp(), BulletRegistry.AttackMode.Norm, true, trigger_be_attack_SFX)

## 死亡不消失(海草\被碾压)
func character_death_not_disappear():
	pass

## 死亡直接消失
func character_death_disappear():
	hp_component.Hp_loss_death(false)
	queue_free()

## 返回同一击的实际承伤身份；通常是自身，附属受击代理可返回其所属角色。
## 双阵营范围伤害先按此身份去重，避免同时击中代理和本体时重复消耗同一血池。
## 此查询不改变阵营、索敌或普通子弹的伤害路由；已经失去所属角色的代理可返回 null。
func combat_hit_owner() -> Character000Base:
	return self

## 被子弹攻击
## [param attack_value] 本次攻击扣除的生命值，具体伤害规则由生命组件处理。
## [param bullet_mode] 传给生命组件的攻击类型，用于区分普通、穿透等攻击规则。
## [param is_drop] 是否允许本次伤害触发掉落表现。
## [param trigger_be_attack_SFX] 是否播放本次受击音效，false 时只处理扣血及相关信号。
## [param bonus_damage] 同次命中的附伤；[param bonus_cap] 为劣化放大后的附伤上限，-1 不限制。
## [param receipt] 可选实际伤害回执，省略时沿用原有受击路径。
## [param hit_scope] 可选结算群组，由生命组件在实际承伤位置消费。
func be_attacked_bullet(attack_value:int, bullet_mode:BulletRegistry.AttackMode=BulletRegistry.AttackMode.Norm,
		is_drop:bool=true, trigger_be_attack_SFX:=true, bonus_damage: int = 0, bonus_cap: int = -1,
		receipt: Variant = null, hit_scope: CombatHitScope = null):
	if not phase_allows_hit():
		HpComponent.reset_hit_receipt(receipt, null)
		return
	if receipt is Dictionary:
		HpComponent.reset_hit_receipt(receipt, self)
	hp_component.Hp_loss(attack_value, bullet_mode, is_drop, trigger_be_attack_SFX, true, bonus_damage, bonus_cap, receipt, hit_scope)
	body.body_light()

## 被锤子攻击(伤害值不生效)
## [param attack_value] 本次攻击扣除的生命值，具体伤害规则由生命组件处理。
func be_attacked_hammer(attack_value:int):
	hp_component.Hp_loss(attack_value,BulletRegistry.AttackMode.Hammer, true, true)
	body.body_light()
	return is_death


## 被僵尸啃食
## attack_value:伤害
## attack_zombie:攻击的僵尸
## [param attack_value] 本次攻击扣除的生命值，具体伤害规则由生命组件处理。
## [param _attack_zombie] 发起啃食的僵尸引用；当前基类只处理通用受击，不读取攻击者信息。
func be_zombie_eat(attack_value:int, attack_zombie:Zombie000Base, receipt: Variant = null):
	HpComponent.reset_hit_receipt(receipt, self)
	if is_instance_valid(attack_zombie) and not Relations.can_target(attack_zombie, self):
		return
	hp_component.Hp_loss(attack_value,BulletRegistry.AttackMode.Penetration,true,false,true,0,-1,receipt,CombatHitScope.for_plant_attack(attack_zombie))

## 被僵尸啃食一次发光
## [param _attack_zombie] 发起啃食的僵尸引用；当前基类只处理通用受击，不读取攻击者信息。
func be_zombie_eat_once(_attack_zombie:Zombie000Base):
	body.body_light()

## 被魅惑
func be_hypno() -> void:
	try_hypnotize()

## Species immunity is separate from generic control immunity.
func can_receive_hypnosis() -> bool:
	return self is Zombie000Base and character_init_type == E_CharacterInitType.IsNorm \
		and is_node_ready() and is_inside_tree() and not is_death and not is_queued_for_deletion() \
		and not _hypnotized and not _faction_transitioning and can_receive_control_effects()

## Synchronous transaction; physics layers may publish later, logical side never does.
func try_hypnotize() -> bool:
	if not can_receive_hypnosis():
		return false
	_faction_transitioning = true
	_hypnotized = true
	_initial_friendly_pending = false
	_faction_revision += 1
	var zombie := self as Zombie000Base
	var game: MainGameManager = Global.main_game
	var manager: ZombieManager = game.zombie_manager if is_instance_valid(game) and game.is_ancestor_of(self) else null
	var registered: bool = is_instance_valid(manager) and manager.commit_zombie_hypno(zombie)
	update_direction_x_root(-1)
	for participant: Node in _faction_participants.duplicate():
		if is_instance_valid(participant) and participant.owner == self:
			participant.apply_owner_faction()
	_on_hypnotized()
	_faction_transitioning = false
	for participant: Node in _faction_participants:
		if is_instance_valid(participant) and participant is AttackComponentBase:
			participant.refresh_phase_permissions()
	if registered and is_instance_valid(manager):
		manager.finish_zombie_hypno(zombie)
	signal_character_be_hypno.emit()
	if registered and is_instance_valid(manager) and is_instance_valid(zombie):
		manager.signal_zombie_faction_changed.emit(zombie)
		manager.finish_hypno_wave(zombie.global_position)
	return true

## Species action handoff only, never another faction write.
func _on_hypnotized() -> void:
	pass

## 被压扁
## [character:Character000Base] 发动攻击的角色
## [param _character] 发起压扁攻击的角色引用；当前通用压扁逻辑不区分攻击者。
func be_flattened_from_enemy(_character:Character000Base):
	be_flattened()

## 植物被压扁，无敌人(罐子压扁)
func be_flattened():
	body.be_flattened_body()
	## 角色死亡消失
	character_death_disappear()

#endregion


#region 速度修改相关
## 返回负面状态是否暂时不参与战斗结算；与是否能够登记新状态是独立概念。
func negative_effects_suppressed() -> bool:
	return not phase_allows_hit()

## 返回角色是否接受战斗负面状态。僵王与敌方设施等免疫角色覆盖为 false。
func can_receive_negative_effects() -> bool:
	return phase_allows_hit()

## 返回是否接受外部行动控制；物种可单独免控，持续伤害、劣化和脆弱仍沿用负面状态资格。
func can_receive_control_effects() -> bool:
	return can_receive_negative_effects()

## 返回钟表匠 TMC-112 的受效资格。普通角色沿用自身免控规则。
func can_receive_clockmaker_slowdown() -> bool:
	return can_receive_control_effects()

## 返回物种是否接受寒冷；默认遵守免控能力，原生寒冷免疫和冻结值共同读取此资格。
func can_receive_cold() -> bool:
	return can_receive_control_effects()

## 返回物种当前能否完全冻结；有条件抵抗的僵尸继续只受减速。
func can_cold_freeze() -> bool:
	return can_receive_cold()

## 返回命中前是否已处在任一种寒冷减速、完全冻结或冻结值减速中。
func is_cold_slowed() -> bool:
	return not negative_effects_suppressed() and has_stored_cold()

## 真实保存的寒冷状态，不受净化光环屏蔽；供到期、破壳和主动清除使用。
func has_stored_cold() -> bool:
	return has_stored_freeze() or influence_speed_factors.get(E_Influence_Speed_Factor.IceDecelerateSpeed, 1.0) < 1.0 \
		or influence_speed_factors.get(E_Influence_Speed_Factor.DeepColdSlow, 1.0) < 1.0 \
		or AdventureFreezeChargeEffect.has_points(self)

## 返回是否仍有任一寒冷冻结来源。
func is_cold_frozen() -> bool:
	return not negative_effects_suppressed() and has_stored_freeze()

## 冻结来源的原始登记；暂时无效不代表计时、层数或冰壳被清除。
func has_stored_freeze() -> bool:
	return influence_speed_factors.get(E_Influence_Speed_Factor.IceFreezeSpeed, 1.0) <= 0.0 \
		or influence_speed_factors.get(E_Influence_Speed_Factor.DeepColdFreeze, 1.0) <= 0.0

## 场景可选的限时寒冷倍率；持久冰壳不使用此值。
var cold_duration_factor: float=1.0

## 请求 [param time] 秒普通减速，返回实际写入的剩余秒数；无效、未延长或免疫时返回零。
func be_ice_decelerate(time: float) -> float:
	if not is_finite(time) or time <= 0.0:
		return 0.0
	return _apply_timed_ice_slow(time * cold_duration_factor + CharacterSkillRuntime.cold_duration_for(self))

## [param seconds] 为已结算秒数。普通减速只取较晚期限，强度由速度合成统一计算。
func _apply_timed_ice_slow(seconds: float) -> float:
	if not can_receive_cold():
		return 0.0
	var timer: Timer = all_timer[E_TimerType.IceDecelerate] # 解冻后的减速与直接减速共用时钟。
	seconds = ControlSettlement.soft(self, seconds, timer.time_left if is_instance_valid(timer) else 0.0)
	if seconds <= 0.0:
		return 0.0
	if not is_instance_valid(timer):
		timer = GlobalUtils.create_new_timer_once(self, _on_ice_decelerate_timer_timeout)
		timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
		all_timer[E_TimerType.IceDecelerate] = timer
	timer.start(seconds)
	on_cold_control()
	update_speed_factor(0.5, E_Influence_Speed_Factor.IceDecelerateSpeed)
	_refresh_ice_color()
	return seconds

## 返回已登记的冻后减速实际秒数，供解冻及继承现有寒冷的友军快照使用。
func ice_followup_duration() -> float:
	return time_ice_end_decelerate

## 冰冻减速计时器结束
func _on_ice_decelerate_timer_timeout() -> void:
	update_speed_factor(1.0, E_Influence_Speed_Factor.IceDecelerateSpeed)
	_refresh_ice_color()

## 普通冻结与普通减速共用染色；其中一个到期时，另一个仍生效便保留寒冷颜色。
func _refresh_ice_color() -> void:
	if not is_instance_valid(body):
		return
	var ordinary_cold: bool = influence_speed_factors.get(E_Influence_Speed_Factor.IceFreezeSpeed, 1.0) <= 0.0 \
		or influence_speed_factors.get(E_Influence_Speed_Factor.IceDecelerateSpeed, 1.0) < 1.0 # 深寒使用自身独立颜色通道。
	body.set_other_color(BodyCharacter.E_ChangeColors.IceColor, Color(0.5, 1, 1) if ordinary_cold and not negative_effects_suppressed() else Color.WHITE)

## 原生冻伤独立于冻结时长。部分姿态只接受减速，负面被压制时也不触发附伤。
func accepts_freeze_damage() -> bool:
	return not negative_effects_suppressed()

## [param time] 为冻结秒数，[param new_time_ice_end_decelerate] 为冻后减速秒数。
## [param hit_scope] 观察独立结算的原生冻伤。返回实际写入的冻结期限，仅减速或未延长时返回零。
func be_ice_freeze(time: float, new_time_ice_end_decelerate: float, hit_scope: CombatHitScope = null) -> float:
	if not ControlSettlement.eligible(self) or not can_receive_cold() or not is_finite(time) \
			or time <= 0.0 or not is_finite(new_time_ice_end_decelerate):
		return 0.0
	if accepts_freeze_damage():
		hp_component.Hp_loss(20, BulletRegistry.AttackMode.Real, true, false, true, 0, -1, null, hit_scope)
	return apply_ice_freeze_control(time, new_time_ice_end_decelerate)

## 施加 [param time] 秒无附伤冻结，并安排 [param followup] 秒后续减速。返回实际写入的冻结期限或零。
func apply_ice_freeze_control(time: float, followup: float) -> float:
	return _apply_timed_ice_freeze(time, followup, ControlSettlement.Stack.REFRESH)

## [param freeze] 为冻结秒数，[param chill] 为同时开始的减速秒数。返回本次写入的冻结期限或零。
func apply_ice_shroom_cold(freeze: float, chill: float) -> float:
	be_ice_decelerate(chill)
	if freeze <= 0.0:
		return 0.0
	var old: Timer = all_timer[E_TimerType.IceFreeze] # 覆盖旧冻结前保留其未兑现的后续减速。
	if is_instance_valid(old) and not old.is_stopped() and time_ice_end_decelerate > 0.0:
		_apply_timed_ice_slow(old.time_left + ice_followup_duration())
	return _apply_timed_ice_freeze(freeze, 0.0, ControlSettlement.Stack.REPLACE)

## [param time] 与 [param followup] 分别为冻结及冻后减速秒数。[param stack] 决定刷新或替换。
## 返回新期限或零。只有写入成功才更新对应的解冻行为、速度和表现。
func _apply_timed_ice_freeze(time: float, followup: float, stack: ControlSettlement.Stack) -> float:
	if not is_finite(time) or time <= 0.0 or not is_finite(followup) \
			or not ControlSettlement.eligible(self) or not can_receive_cold():
		return 0.0
	followup = maxf(0.0, followup)
	if not can_cold_freeze():
		if stack == ControlSettlement.Stack.RESTORE:
			_apply_timed_ice_slow(time + followup)
		else:
			be_ice_decelerate(time + followup)
		return 0.0
	if stack != ControlSettlement.Stack.RESTORE:
		var extension: float = CharacterSkillRuntime.cold_duration_for(self) # 仅新命中的两段正时长各延长一次。
		time = time * cold_duration_factor + extension
		followup = followup * cold_duration_factor + extension if followup > 0.0 else 0.0
	var applied: float = ControlSettlement.timed(self, E_TimerType.IceFreeze,
		time, _on_ice_freeze_timer_timeout, stack) # 旧期限不再经过倍率。
	if applied <= 0.0:
		return 0.0
	on_cold_control()
	time_ice_end_decelerate = followup
	_begin_ice_freeze_control()
	ice_effect.start_ice_effect(applied)
	return applied

## [param slow]、[param freeze] 和 [param followup] 为快照的减速、冻结及冻后减速剩余秒数。
## 还原时拒绝重复加时和附伤；不具备完全冻结资格时只保留可接收的减速。
func restore_cold_clocks(slow: float, freeze: float, followup: float) -> void:
	_apply_timed_ice_slow(slow)
	if freeze > 0.0:
		_apply_timed_ice_freeze(freeze, followup, ControlSettlement.Stack.RESTORE)

## 已通过资格检查的冻结共用原生零速、染色与冰块；此入口本身不安排任何到期。
## 定时冻结由调用方启动融化，猎人冰壳保留未启动计时的同一特效实例。
func _begin_ice_freeze_control() -> void:
	update_speed_factor(0.0, E_Influence_Speed_Factor.IceFreezeSpeed)
	_refresh_ice_color()
	if is_instance_valid(ice_effect):
		ice_effect.queue_free()
	ice_effect = _create_ice_effect()
	add_child(ice_effect)
	ice_effect.global_position = shadow.global_position
	ice_effect.visible = not negative_effects_suppressed() # 抑制时保留冰效实例及自然到期。

## 创建尚未入树的冰效；子类只替换美术，计时、破壳和清寒仍由本类统一持有。
func _create_ice_effect() -> IceEffect:
	return SceneRegistry.ICE_EFFECT.instantiate() as IceEffect

## 原生到期与提前解冻共用结束口，最后一个冻结来源退出时才广播解冻。
func _on_ice_freeze_timer_timeout() -> void:
	var was_frozen: bool = influence_speed_factors.get(E_Influence_Speed_Factor.IceFreezeSpeed, 1.0) <= 0.0 # 避免重复发出原生解冻信号。
	update_speed_factor(1.0, E_Influence_Speed_Factor.IceFreezeSpeed)
	_refresh_ice_color()
	if is_death or is_queued_for_deletion():
		return
	if time_ice_end_decelerate > 0.0:
		_apply_timed_ice_slow(ice_followup_duration())
	if was_frozen:
		notify_cold_thaw()

## 提前结束普通冻结并停止原计时，保留仍有效的旧减速及其他独立控制。
## [param play_break_effect] 仅用于尚未启动融化计时的持久冰块，启动一次既有碎冰粒子。
## 不安排冻后减速；死亡或退场时使用不广播解冻的 [method clear_cold]。
func end_ice_freeze_control(play_break_effect: bool = false) -> void:
	var freeze_timer: Timer = all_timer.get(E_TimerType.IceFreeze) as Timer # 持久冻结没有对应计时器也能解除。
	if is_instance_valid(freeze_timer):
		freeze_timer.stop()
	var thaw_effect: IceEffect = ice_effect # 先转移旧特效引用，新冰封不会误删尚在播放的碎冰粒子。
	ice_effect = null
	if is_instance_valid(thaw_effect):
		if play_break_effect:
			thaw_effect.start_ice_effect(0.0)
		else:
			thaw_effect.queue_free()
	time_ice_end_decelerate = 0.0
	_on_ice_freeze_timer_timeout()

## 任一冰冻来源退出时检查是否真正解冻；阶段清理不调用此入口。
func notify_cold_thaw() -> void:
	if is_death or is_queued_for_deletion() or is_cold_frozen():
		return
	signal_ice_freeze_ended.emit()

## 寒冷控制实际施加时的物种行为；普通角色没有额外反应。
func on_cold_control() -> void:
	pass

## 火焰清除普通冻结与减速；持久冰壳没有计时器时同样沿用原生解冻通知。
func cancel_ice() -> void:
	if influence_speed_factors.get(E_Influence_Speed_Factor.IceFreezeSpeed, 1.0) <= 0.0:
		end_ice_freeze_control()
	var slow_timer: Timer = all_timer.get(E_TimerType.IceDecelerate) as Timer # 只清普通减速，不覆盖深寒等独立来源。
	if is_instance_valid(slow_timer):
		slow_timer.stop()
	if influence_speed_factors.get(E_Influence_Speed_Factor.IceDecelerateSpeed, 1.0) < 1.0:
		_on_ice_decelerate_timer_timeout()
	else:
		_refresh_ice_color()

## 净化原生冻结和减速，不安排冻后减速。
func clear_cold() -> void:
	if not has_stored_cold():
		return
	for kind: E_TimerType in [E_TimerType.IceFreeze, E_TimerType.IceDecelerate]: # 只终止寒冷控制计时。
		var timer: Timer = all_timer.get(kind) # 从未受过对应状态时没有计时器。
		if is_instance_valid(timer):
			timer.stop()
	if is_instance_valid(ice_effect):
		ice_effect.queue_free()
	ice_effect = null
	time_ice_end_decelerate = 0.0
	if has_stored_freeze():
		update_speed_factor(1.0, E_Influence_Speed_Factor.IceFreezeSpeed)
	_on_ice_decelerate_timer_timeout()

#endregion
