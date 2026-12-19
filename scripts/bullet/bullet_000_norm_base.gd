extends Bullet000Base
class_name Bullet000NormBase

## 原生与数据弹共用命中顺序和生命路由，具体弹种保留自己的结算钩子。
const HitTransaction = preload("res://scripts/battle/projectiles/combat/projectile_hit_transaction.gd")
const TorchFlightContact = preload("res://scripts/adventure/research/torchwood_flight_contact.gd")

## 合并豌豆密集命中时，两次普通溅射至少间隔的物理时间，单位为秒。
const PEA_SPLAT_INTERVAL: float = 0.12
## 每个受击角色自己保留的下一次豌豆溅射时刻，角色离场即释放。
const PEA_SPLAT_DEADLINE_KEY: StringName = &"_next_dense_pea_splat_usec"

@onready var area_2d_attack: Area2D = $Area2DAttack
## 原生弹体真实碰撞器由所有火焰扫掠复用。
@onready var torchwood_contact_shape: CollisionShape2D = get_node_or_null(^"Area2DAttack/CollisionShape2D") as CollisionShape2D

## 原有弹种保留实体表现子树；标准豌豆只在确需播放时装配。
@onready var bullet_effect: BulletEffect000Base = get_node_or_null(^"BulletEffect") as BulletEffect000Base
## 标准豌豆的既有命中表现源；不含逐弹运行时状态。
@export var deferred_pea_impact_scene: PackedScene
## 乱流程序外观及双发特殊弹可在离树或就绪后禁止原生碎片。
var _impact_visual_disabled: bool = false
## 子弹基类
@export_group("子弹基础属性")
## 子弹是否旋转
@export var is_rotate := false
## 最大攻击次数(-1表示可以无限攻击)
@export var max_attack_num:=1
## 当前弹体是否正在同步结算另一命中。只有同弹回调重入时才保存临时状态。
var _inside_native_hit: bool = false
## 读取攻击资格时拒绝同弹重入；已接纳命中的同步贯穿不受影响。
var _validating_attack_permission: bool = false
## 正在结算的最外层命中开始前的基础伤害，嵌套命中从同一基础独立计算。
var _native_base_damage: int = 0
## 首次正常退场在发出同步通知前登记，监听器不能重入消费第二次退场或命中。
var _emitting_exit: bool = false
## 本次回调所见命中的序号，跨目标总次数可在同步回调中继续增长。
var _native_hit_ordinal: int = 0
## 当前攻击次数
var curr_attack_num:=0
## 一颗子弹对同一僵王只结算一次，避免多个受击区域或追踪补判重复命中。
var _hit_boss_ids: Dictionary[int, bool] = {}
## 穿透弹各次命中的伤害系数，空数组保持原版单次攻击逻辑。
var promotion_hit_factors: PackedFloat32Array = PackedFloat32Array()
## 穿透喷雾按目标实例只命中一次，不以伤害衰减数组冒充去重开关。
var unique_target_hits: bool = false
## 穿透弹已命中的目标实例，避免同一目标多个受击框反复扣血。
var _promotion_hit_ids: Dictionary[int, bool] = {}
## 可选独立弹道，原版弹体默认不安装。
var flight_binding: BulletFlightBinding
## 敌方弹反弹后的可命中状态由弹种声明；旧弹保持原有地面攻击资格。
@export_flags("Normal", "Jump", "Underwater", "Air", "Underground") var reflection_zombie_states: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm
var umbrella_homing: bool = false
var umbrella_next_aim_frame: int = 0
## 原生直射背击可绕盾；独立模式按显式伤害协议禁用隐式绕盾。
var allow_rear_armor_bypass: bool = true
## 独立模式可统一处理命中状态，原版寒冰/黄油/冰瓜仍默认保留自身效果。
var use_native_payload_status: bool = true
## 由公共生命路由填充的本击回执，普通无订阅弹体不分配字典。
var _resolved_receipt: Variant = null
## 子弹伤害
@export var attack_value := 20
## Immutable attack origin passed across projectile transformations (e.g. Torchwood).
var source_damage_multiplier: float = 1.0
## 可选真实经过增强区域的弹体入口；不要求攻击者仍存活。
var payload_augmentation: Callable
## 独立模式只允许已配置的经过载荷；消费后不再查询冒险火炬。
var external_torchwood_only: bool = false
## 最近经过的原版火炬列，同一株不能把冰豆连续转成火豆。
var last_torchwood_column: int = -1
## 原生换形的新弹继承过火外观；非换形弹在获得强化时应用同一色调。
func show_torchwood_infusion() -> void:
	super()
	if is_instance_valid(body):
		# 火豆保持原有火舌动画，仅为原素材替换共享颜色映射。
		var flame: CanvasItem = body.get_node_or_null("BulletBodyCorrect/FirePea_flames") as CanvasItem
		if flame != null:
			flame.material = torchwood_infusion.PassVisual.palette(torchwood_infusion.tint())
			if _torchwood_heat_applied:
				HeatSurface.apply_item(flame)

## 统一弹体伤害倍率入口；主伤保留原生命中接口，其他载荷读取同一倍率。
func scale_projectile_damage(factor: float) -> void:
	super(factor)
	attack_value = maxi(0, roundi(attack_value * factor))
	var splash: SpatterComponent = get_node_or_null(^"SpatterComponent") as SpatterComponent # 原生溅射使用自己的已解析数值。
	if splash != null:
		splash.apply_damage_multiplier(factor)

## [param parent] 已冻结的母弹标记；子弹自身的伤害应已由调用方初始化为继承后的数值。
func inherit_torchwood(parent: Bullet000NormBase) -> void:
	torchwood_infusion = parent.torchwood_infusion
	torchwood_base_boosted = parent.torchwood_base_boosted
	last_torchwood_column = parent.last_torchwood_column
	torchwood_external_boosted = parent.torchwood_external_boosted

## 延迟落点的特殊弹自行在真实命中后消费强化。
func uses_deferred_torchwood_impact() -> bool:
	return false
## 子弹默认移动速度
@export var speed: float = 300.0
## 子弹默认移动方向
@export var direction: Vector2 = Vector2.RIGHT
## 子弹伤害模式：普通，穿透，真实
@export var bullet_mode : BulletRegistry.AttackMode
## 子弹移动离出生点最大距离，超过自动销毁
@export var max_distance := 2000.0
## 可选的视口射程上限，单位为逻辑像素。零表示仅使用弹体原有射程。
var range_viewport_inset: float = 0.0
## 子弹初始位置
var start_pos: Vector2
## 首次入树就绪时的世界发射原点，射程判定不与局部初始化坐标混用。
var start_world_position: Vector2
## 默认是否激活行属性，激活后只能攻击本行的僵尸
@export var default_is_activate_lane:=true
var is_activate_lane:bool
@export_subgroup("子弹音效相关")
## 是否触发受击音效(火焰豌豆就不触发)
@export var trigger_be_attack_sfx := true
## 子弹本身音效
@export var type_bullet_SFX :SoundManagerClass.TypeBulletSFX =  SoundManagerClass.TypeBulletSFX.Pea


@export_group("子弹攻击相关")
## 可以攻击的敌人状态
@export_flags("1 正常", "2 悬浮", "4 地刺", "8 低矮植物") var can_attack_plant_status:int = 1
@export_flags("1 正常", "2 跳跃", "4 水下", "8 空中", "16 地下") var can_attack_zombie_status:int = 1

@export_group("子弹升级相关")
## 是否可以升级子弹
@export var is_can_up:=false


## 冻结不是攻击失效；保留原生处理模式、位置和命中历史。
var phase_suspended: bool = false
var _phase_process_mode: Node.ProcessMode = Node.PROCESS_MODE_INHERIT

## 暂停本弹体及继承处理模式的子节点，不改变全局时钟。
func set_phase_suspended(value: bool) -> void:
	if phase_suspended == value:
		return
	phase_suspended = value
	if value:
		_phase_process_mode = process_mode
		process_mode = Node.PROCESS_MODE_DISABLED
	else:
		process_mode = _phase_process_mode

func _ready() -> void:
	start_world_position = global_position
	body.rotation = direction.angle()
	if torchwood_infusion != null:
		show_torchwood_infusion()
	elif torchwood_base_boosted and bullet_type != BulletRegistry.BulletType.Bullet006PeaFire:
		body.modulate *= Color(1.2, 0.85, 0.58)
	request_torchwood_heat() # 包含继承的普通点火、转职和独立模式真实收益。
	if finisher_highlight:
		body.modulate *= Color(1.82, 0.96, 0.52, 1.0) # 加强末发可见，属于原生子弹已有画布节点。

	if is_rotate:
		var tween = create_tween()
		tween.set_loops()
		tween.tween_property(body, "rotation", TAU, 1.0).as_relative()
	if flight_binding != null:
		flight_binding.begin(self)
	var game: MainGameManager = Global.main_game # 真实同场弹体才登记。
	if is_instance_valid(game) and game.is_ancestor_of(self) and is_instance_valid(game.battle_phase_policy):
		game.battle_phase_policy.register_projectile(self)

## 终结末发的表现标志，伤害依旧由通用伤害乘数负责。
var finisher_highlight: bool = false
## 密集豌豆齐射可复用同一目标刚播放的原生溅射；单发和升级弹使用自己的表现。
var merge_pea_splats: bool = false
## 学校储弹齐射复用普通豌豆溅射；不随火炬换形传递，不改变伤害或音效。
var school_merge_plain_pea_splats: bool = false
## 敌方弹体发射时冻结的攻击归因；母体可以先于弹体离场。
const FactionRules = preload("res://scripts/battle/combat_relations.gd")

## The release scope is independent of the live source. The existing camp is its physical projection.
func combat_side() -> int:
	if _plant_hit_scope != null and _plant_hit_scope.source_faction != FactionRules.Side.NEUTRAL:
		return _plant_hit_scope.source_faction
	return FactionRules.Side.HOSTILE if bullet_camp == CharacterRegistry.CharacterType.Zombie else FactionRules.Side.FRIENDLY

func _faction_allows_target(target: Character000Base) -> bool:
	if _plant_hit_scope != null and _plant_hit_scope.target_policy != FactionRules.Policy.UNATTRIBUTED:
		return _plant_hit_scope.permits_target(target)
	return FactionRules.allows(combat_side(), target)

## Update only faction bits; preserve other terrain/ladder collision bits.
func set_combat_side(side: int, defer_physics: bool = false) -> void:
	if side == FactionRules.Side.NEUTRAL:
		return
	var friendly: bool = side == FactionRules.Side.FRIENDLY
	bullet_camp = CharacterRegistry.CharacterType.Plant if friendly else CharacterRegistry.CharacterType.Zombie
	var area := get_node_or_null(^"Area2DAttack") as Area2D
	if not is_instance_valid(area):
		return
	var mask: int = (area.collision_mask & ~(256 | 512 | 1024)) | (512 if friendly else (256 | 1024))
	var layer: int = (area.collision_layer & ~(8 | 128)) | (8 if friendly else 128)
	if defer_physics:
		area.set_deferred("collision_mask", mask)
		area.set_deferred("collision_layer", layer)
	else:
		area.collision_mask = mask
		area.collision_layer = layer

var _plant_hit_scope: CombatHitScope

## 子弹初始化参数种类
enum E_InitParasAttr{
	IsActivateLane,		## 是否激活行属性
	BulletLane, 		## 子弹所在行
	Position,			## 子弹起始位置
	Direction,			## 子弹起始方向
	CanAttackPlantState,	## 子弹可以攻击的敌人(植物)状态
	CanAttackZombieState,	## 子弹可以攻击的敌人(僵尸)状态
	DamageMultiplier,	## Frozen adventure card's attack multiplier; default 1.0

	## 抛物线子弹\追踪子弹额外属性
	Enemy,				## 子弹选中的敌人
	EnemyGloPos,		## 敌人位置(发射子弹时敌人若已经消失,抛物线依旧可以攻击)
	AttackContext,		## 可选植物攻击上下文；追加枚举值以保留既有参数序号。
	AttackValidity,		## 可选来源门禁，随火炬等弹体变换传递；追加值不改变旧枚举序号。
	ImpactEffect,		## 可选的直接命中效果，兼容原生弹体升级。
	FinisherHighlight,	## 末发的视觉标志，追加后不改变已有参数序号。
	PlantHitScope,		## 敌方弹体的攻击归因，随原生弹体变换传递。
	NativeStarExit,		## 原生杨桃共享退场画布；可随待发快照保存。
	NativeMaxDistance,	## 原生有限射程快照。
	NativeMergePeaSplats,	## 密集齐射的表现许可。
	RepeaterShot,		## 双发离手时冻结的来源。
	RepeaterKind,		## 双发离手时已经抽取的弹种。
	NativeStarPlan,		## 原版星角同轮冻结计划，仅在相位兑现时使用。
	NativeStarRay,		## 此弹在冻结星角计划中的下标。
	NativeCactusHighMouth,	## 原生高位炮口快照，执行时按真实状态选择。
	AttackSource,        ## 可与发射或过火词条共用一次实时战场核验的明确来源。
	NativeReleaseBudget, ## 集中执行时仍占原生兑现额度的发射，不以门禁回调的类型推断。
	MorphSourceMultiplier, ## 已直接初始化攻值时，仍独立冻结新弹种应继承的离手倍率。

}

## 初始化子弹属性
func init_bullet(bullet_paras:Dictionary):
	## 子弹行
	self.is_activate_lane = bullet_paras.get(E_InitParasAttr.IsActivateLane, default_is_activate_lane)
	self.lane = bullet_paras.get(E_InitParasAttr.BulletLane, -1)
	z_index = self.lane * 50 + 45

	self.start_pos = bullet_paras.get(E_InitParasAttr.Position, Vector2.ZERO)
	position = self.start_pos

	self.direction = bullet_paras.get(E_InitParasAttr.Direction, Vector2.RIGHT)
	self.can_attack_plant_status = bullet_paras.get(E_InitParasAttr.CanAttackPlantState, can_attack_plant_status)
	self.can_attack_zombie_status = bullet_paras.get(E_InitParasAttr.CanAttackZombieState, can_attack_zombie_status)
	attack_context = bullet_paras.get(E_InitParasAttr.AttackContext) as PlantAttackContext
	attack_source = bullet_paras.get(E_InitParasAttr.AttackSource) as RepeaterShotContext
	var validity: Variant = bullet_paras.get(E_InitParasAttr.AttackValidity, attack_validity) # 变换保留同一来源门禁，未传参数保持原配置。
	if validity is Callable:
		attack_validity = validity
	var impact: Variant = bullet_paras.get(E_InitParasAttr.ImpactEffect, Callable()) # 与来源门禁一同传给升级弹。
	_impact_effect = impact if impact is Callable else Callable()
	finisher_highlight = bool(bullet_paras.get(E_InitParasAttr.FinisherHighlight, false))
	_plant_hit_scope = bullet_paras.get(E_InitParasAttr.PlantHitScope) as CombatHitScope
	if _plant_hit_scope != null and _plant_hit_scope.source_faction != FactionRules.Side.NEUTRAL:
		set_combat_side(_plant_hit_scope.source_faction)
	source_damage_multiplier = float(bullet_paras.get(E_InitParasAttr.DamageMultiplier, 1.0))
	morph_source_multiplier = float(bullet_paras.get(E_InitParasAttr.MorphSourceMultiplier, source_damage_multiplier))
	attack_value = maxi(0, roundi(float(attack_value) * source_damage_multiplier))
	max_distance = float(bullet_paras.get(E_InitParasAttr.NativeMaxDistance, max_distance))
	merge_pea_splats = bool(bullet_paras.get(E_InitParasAttr.NativeMergePeaSplats, merge_pea_splats))
	var splash: SpatterComponent = get_node_or_null("SpatterComponent") as SpatterComponent
	if splash != null:
		splash.apply_damage_multiplier(source_damage_multiplier)
	var bomb: BombComponentBase = get_node_or_null(^"BombComponent") as BombComponentBase # 发射倍率同样进入实际爆炸载荷。
	if bomb != null:
		bomb.projectile_damage_multiplier *= source_damage_multiplier


## 获取子弹属性
func get_bullet_paras()->Dictionary[E_InitParasAttr,Variant]:
	return {
		E_InitParasAttr.IsActivateLane : self.is_activate_lane,
		E_InitParasAttr.BulletLane : self.lane,
		E_InitParasAttr.Position : position,
		E_InitParasAttr.Direction : self.direction,
		E_InitParasAttr.CanAttackPlantState : self.can_attack_plant_status,
		E_InitParasAttr.CanAttackZombieState : self.can_attack_zombie_status,
		E_InitParasAttr.DamageMultiplier : self.source_damage_multiplier,
		E_InitParasAttr.MorphSourceMultiplier : morph_source_multiplier,
		E_InitParasAttr.AttackContext : self.attack_context,
		E_InitParasAttr.AttackSource : attack_source,
		E_InitParasAttr.AttackValidity : self.attack_validity,
		E_InitParasAttr.ImpactEffect : _impact_effect,
		E_InitParasAttr.FinisherHighlight : finisher_highlight,
		E_InitParasAttr.PlantHitScope : _plant_hit_scope,
	}

## 伤害上下文与额外战场门禁同时有效才允许命中；未配置时保持原生行为。
func is_attack_active() -> bool:
	if _validating_attack_permission:
		return false
	_validating_attack_permission = true
	var active: bool = _evaluate_attack_permission()
	_validating_attack_permission = false
	return active

## 只读取来源与词条资格，调用方在执行接触前重新验证存续。
func _evaluate_attack_permission() -> bool:
	if attack_source != null:
		var source: RepeaterShotContext = attack_source # 同步回调可撤销或替换弹体字段，局部强引用保留入口身份。
		var context: PlantAttackContext = attack_context # 非基础词条仍按原次序执行一次。
		if attack_validity.is_valid():
			if context != null and not context.is_active():
				return false
			if attack_source != source or attack_context != context or not source.active_before_validity():
				return false
			if attack_validity.is_valid() and not bool(attack_validity.call()):
				return false
			if attack_source != source or attack_context != context:
				return false
			# 回调可能同步换轮或清场；只重复读取内建资格，派生脚本的用户代码仍只执行一次。
			if source.get_script() == RepeaterShotContext and not source.is_active():
				return false
		elif not source.allows_projectile(context) or attack_source != source or attack_context != context:
			return false
		return torchwood_infusion == null or source.same_permissions_as(torchwood_infusion.shot) or torchwood_infusion.shot.is_active()
	return (attack_context == null or attack_context.is_active()) \
		and (not attack_validity.is_valid() or bool(attack_validity.call())) \
		and (torchwood_infusion == null or torchwood_infusion.shot.is_active())

## 在地形沉降时补上 [param displacement] 世界位移，不消耗弹体射程。
func translate_with_board(displacement: Vector2) -> void:
	var host := get_parent() as CanvasItem # 起射坐标保存在弹道容器的局部空间。
	start_pos += host.get_global_transform().affine_inverse().basis_xform(displacement)
	start_world_position += displacement
	global_position += displacement
	if flight_binding != null:
		flight_binding.translate(displacement)

## 沿本物理步从 [param start] 到 [param finish] 的世界线段检查可见射程。
## 从视口内向外抵达上限时，在实际交点结束飞行并返回 true。
func finish_at_viewport_edge(start: Vector2, finish: Vector2) -> bool:
	if range_viewport_inset <= 0.0 or is_queued_for_deletion():
		return false
	var view: Rect2 = get_viewport_rect() # 实际逻辑视口，包含窗口比例变化。
	var inset: float = minf(range_viewport_inset, minf(view.size.x, view.size.y) * 0.25) # 小视口仍保留可飞行区域。
	var canvas: Transform2D = get_canvas_transform() # 用当前镜头将世界弹道映射到视口。
	var screen_start: Vector2 = canvas * start # 本物理步的视口起点。
	var screen_end: Vector2 = canvas * finish # 本物理步的视口终点。
	if not view.has_point(screen_start) or view.grow(-inset).has_point(screen_end):
		return false
	var fraction: float = minf( # 斜向弹先抵达的边缘决定结束位置。
		_viewport_edge_fraction(screen_start.x, screen_end.x, view.position.x, view.end.x, inset),
		_viewport_edge_fraction(screen_start.y, screen_end.y, view.position.y, view.end.y, inset))
	if fraction > 1.0:
		return false
	global_position = start.lerp(finish, fraction)
	_finish_projectile(ExitCause.RANGE)
	return true

## 求 [param start] 至 [param finish] 在单一视口轴上到达边缘的插值比例，无运动时返回 [constant INF]。
## [param lower] 和 [param upper] 为可见范围，[param inset] 为向内保留的逻辑像素。
static func _viewport_edge_fraction(start: float, finish: float, lower: float, upper: float, inset: float) -> float:
	var step: float = finish - start # 沿当前视口轴的实际位移。
	if step == 0.0:
		return INF
	var edge: float = upper if step > 0.0 else lower # 沿位移方向选择对应的视口边缘。
	var readable_edge: float = edge - signf(step) * inset # 在预留空间内保持折返点可见。
	if (readable_edge - start) * step < 0.0:
		# 起点已在预留带内时，前往实际边缘内侧，避免将弹体拉回上一段。
		readable_edge = edge - signf(step)
	return maxf(0.0, (readable_edge - start) / step)

## 是否具备跨目标继续传播的能力；与防具穿透伤害类型无关。
func penetrates_targets() -> bool:
	return max_attack_num < 0 or max_attack_num > 1

## 本场轮廓和实体坡面上的首个交点；无阻挡为 INF。
func first_board_projectile_obstacle(start: Vector2, finish: Vector2) -> Vector2:
	var game: MainGameManager = Global.main_game # 子弹与当前棋盘共用的战斗宿主。
	if not is_instance_valid(game) or game.board == null or not game.is_ancestor_of(self):
		return Vector2.INF
	return AttackPath.first_contact(game, start, finish, lane if is_activate_lane else -1, obstacle_mask())

## [param start] 到 [param finish] 为原生运动的真实世界线段；阻挡或换形终止本步时返回 true。
## 统一调用原退场协议，不制造角色伤害、瞬发命中或第二套碰撞Area。
func stop_at_projectile_source(start: Vector2, finish: Vector2) -> bool:
	if is_queued_for_deletion(): return true
	begin_native_motion()
	var game: MainGameManager = Global.main_game # 旧场景弹体不能撞到新战场的轮廓。
	if not is_instance_valid(game) or game.board == null or not game.is_ancestor_of(self):
		return false
	var contact: Vector2 = first_board_projectile_obstacle(start, finish) # 实际世界轨迹决定是否经过障碍。
	var endpoint: Vector2 = contact if contact.is_finite() else finish
	if TorchFlightContact.consume_ordered_native(self, start, endpoint, contact.is_finite()):
		return true
	if not contact.is_finite(): return false
	finish_at_board_projectile_obstacle(contact)
	return true

## 若 [param contact] 早于可见射程上限，则在该点处理撞击并播放已有表现。
## 环境实体没有角色受击或角色命中回执。
func finish_at_board_projectile_obstacle(contact: Vector2) -> void:
	if is_queued_for_deletion() or finish_at_viewport_edge(global_position, contact):
		return
	global_position = contact
	var game: MainGameManager = Global.main_game # 把原生接触点交给同场屏障受击波，不重算伤害。
	if is_instance_valid(game) and game.board != null and game.is_ancestor_of(self):
		game.board.notify_projectile_obstacle_contact(contact, obstacle_mask())
	if is_attack_active():
		if type_bullet_SFX != SoundManagerClass.TypeBulletSFX.Null:
			SoundManager.play_bullet_attack_SFX(type_bullet_SFX, self, global_position)
		if has_bullet_effect():
			var effect: BulletEffect000Base = _ensure_bullet_effect() # 环境接触同样复用原表现。
			if effect != null:
				effect.activate_terrain_effect()
	_finish_projectile(ExitCause.TERRAIN)

## [param area] 原生直射坡面碰撞；返回是否为坡面，其他受击区继续原有伤害入口。
func handle_linear_terrain_contact(area: Area2D) -> bool:
	var slope: Slope = area.owner as Slope # 坡面的实际世界碰撞区。
	if slope == null:
		return false
	if is_queued_for_deletion() or direction.dot(slope.normal_vector_slope) >= 0.0:
		return true
	if slope.solid_for_projectiles:
		if is_activate_lane and lane >= 0 and slope.all_slope_area_real.find(area) != lane:
			return true
		global_position = Geometry2D.get_closest_point_to_segment(global_position, area.to_global(slope.start_pos_slope), area.to_global(slope.end_pos_slope))
	attack_once(null)
	if slope.solid_for_projectiles and not is_queued_for_deletion():
		_finish_projectile(ExitCause.TERRAIN)
	return true

## 只有发生连续补判的弹体才分配记录；物理信号仍复用原生命中分派。
var _swept_signal_frame: int = -1
var _swept_signal_ids: Variant = null

## 当前候选能否进入连续补判；不把地形和友方区域当作敌人。
func can_sweep_native_area(area: Area2D) -> bool:
	if not is_instance_valid(area) or not _native_contact_open():
		return false
	if _swept_signal_ids != null and _swept_signal_ids.has(area.get_instance_id()):
		return false # 同一运动步的已兑现接触不能从另一条前缀重复进入。
	if area.owner is Ladder:
		return bullet_camp == CharacterRegistry.CharacterType.Plant
	return _can_attack_character(area.owner as Character000Base)

## 新的物理运动步开始时，引擎已同步上一运动步的 Area2D 进入信号。
## 只丢弃未被引擎报告的上一批扫掠接触；不以任意等待帧数推断重复。
func begin_native_motion() -> void:
	if _swept_signal_ids != null and _swept_signal_frame != Engine.get_physics_frames():
		_swept_signal_ids = null

## 结算已经经过的接触，并抑制随后同一物理接触的重复信号。
func dispatch_swept_native_contact(area: Area2D) -> void:
	var before: int = curr_attack_num
	_on_area_2d_attack_area_entered(area)
	if curr_attack_num == before or not is_instance_valid(area):
		return
	var frame: int = Engine.get_physics_frames()
	if _swept_signal_frame != frame:
		_swept_signal_frame = frame
		_swept_signal_ids = {}
	_swept_signal_ids[area.get_instance_id()] = true

## 原生信号入口；独立扫掠执行器不连接此信号。
func _dispatch_native_area_entered(area: Area2D) -> void:
	if _swept_signal_ids != null and _swept_signal_ids.erase(area.get_instance_id()):
		return
	_on_area_2d_attack_area_entered(area)

## 子弹与敌人碰撞
func _on_area_2d_attack_area_entered(area: Area2D) -> void:
	if not _native_contact_open():
		return
	# 梯子分支不调用 attack_once，因此碰撞入口也拒绝已经跨轮的来源。
	if not is_attack_active():
		queue_free()
		return
	if not _native_contact_open() or not is_instance_valid(area):
		return
	if flight_binding != null and not flight_binding.lobbed and handle_linear_terrain_contact(area):
		return
	var ladder_entity: Ladder = area.owner as Ladder
	if is_instance_valid(ladder_entity):
		if bullet_camp == CharacterRegistry.CharacterType.Plant \
				and ladder_entity.max_hp > 0 \
				and not ladder_entity.is_queued_for_deletion() \
				and (not is_activate_lane or lane == ladder_entity.lane) \
				and (max_attack_num < 0 or curr_attack_num < max_attack_num):
			# 先占用额度再通知梯子，避免受击信号重入同一颗弹。
			curr_attack_num += 1
			ladder_entity.take_damage(attack_value)
			if max_attack_num >= 0 and curr_attack_num >= max_attack_num:
				queue_free()
		return
	var enemy := area.owner as Character000Base
	if not _can_attack_character(enemy):
		return
	if max_attack_num != -1 and curr_attack_num >= max_attack_num:
		return
	attack_once(enemy)


## 碰撞和追踪补判共用目标检查；追踪子弹可跳过普通角色行号，僵王始终由空间碰撞决定。
func _can_attack_character(enemy: Character000Base, check_lane: bool = true) -> bool:
	if phase_suspended or not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or enemy.is_death or not enemy.phase_allows_hit():
		return false
	if not _faction_allows_target(enemy):
		return false
	if not is_instance_valid(enemy.hurt_box_component) or not enemy.hurt_box_component.can_be_hit():
		return false
	if enemy is FriendlyBattleBarrier:
		return bullet_camp == CharacterRegistry.CharacterType.Zombie \
			and (can_attack_plant_status & Plant000Base.E_BeAttackStatusPlant.IsNorm) != 0
	if enemy is ZB000Base:
		return bullet_camp == CharacterRegistry.CharacterType.Plant \
			and enemy.character_init_type == Character000Base.E_CharacterInitType.IsNorm \
			and (can_attack_zombie_status & Zombie000Base.E_BeAttackStatusZombie.IsNorm) != 0
	## TODO:攻击植物子弹
	if enemy is Plant000Base:
		## 子弹阵营为植物
		if bullet_camp == CharacterRegistry.CharacterType.Plant or enemy.battle_hidden_from_zombies:
			return false
		if not enemy.curr_be_attack_status & can_attack_plant_status:
			return false
	elif enemy is Zombie000Base:
		## 子弹阵营为植物
		if enemy.retiring_from_battle:
			return false
		## 如果不是可攻击状态敌人
		if not enemy.curr_be_attack_status & can_attack_zombie_status:
			#print("敌人状态：", enemy.curr_be_attack_status, "可以攻击敌人状态：", can_attack_zombie_status)
			return false
	elif enemy is EnemyStructureBase:
		if bullet_camp != CharacterRegistry.CharacterType.Plant \
			or (can_attack_zombie_status & Zombie000Base.E_BeAttackStatusZombie.IsNorm) == 0:
			return false
	else:
		return false
	return not check_lane or not is_activate_lane or lane == enemy.lane \
		or (enemy is Zombie000Base and enemy.covers_attack_lane(lane))


## 寒冰类弹丸的权威分类；显式冰弹变种可覆写，普通弹偶然附加减速不视为冰弹。
func is_cold_projectile() -> bool:
	return bullet_type == BulletRegistry.BulletType.Bullet002PeaSnow or bullet_type == BulletRegistry.BulletType.Bullet015WinterMelon

## [param damage] 已应用弹体穿透档位的主伤；[param _enemy] 当前目标，可为空。
## 子类可纯计算单击成长，默认不变；后续来源上下文仍只修正主伤。
func _modify_impact_damage(damage: int, _enemy: Character000Base) -> int:
	return damage

## [param _enemy] 即将进入生命路由的实际目标；返回同击附伤和放大后上限，-1 不限制。
## 默认无附伤；只在原有伤害分支前读取一次，不使用共享可变字段保存本次参数。
func _impact_bonus(_enemy: Character000Base) -> Vector2i:
	return Vector2i(0, -1)

## 对 [param enemy] 按原有角色类型分派一次命中；各子类的原生附加效果继续沿用此入口。
func _attack_enemy(enemy:Character000Base):
	if enemy is FriendlyBattleBarrier:
		var bonus: Vector2i = _impact_bonus(enemy) # 屏障使用真实碰撞坐标及本击伤害参数。
		enemy.note_contact(global_position.y)
		enemy.be_attacked_bullet(attack_value, bullet_mode, false, false, bonus.x, bonus.y, _impact_receipt(), _plant_hit_scope)
	elif enemy is ZB000Base or enemy is EnemyStructureBase:
		# 僵王直接使用角色伤害入口，不转换成普通僵尸或套用其防具规则。
		var was_alive: bool = not enemy.is_death # 只回报本次实际从存活变为死亡的僵王。
		var bonus: Vector2i = _impact_bonus(enemy) # 局部冻结命中前附伤，Boss 受击窗口仍由角色入口检查。
		enemy.be_attacked_bullet(attack_value, bullet_mode, true, trigger_be_attack_sfx, bonus.x, bonus.y, _impact_receipt(), hit_scope)
		if was_alive and is_instance_valid(enemy) and enemy is ZB000Base and enemy.is_death:
			last_impact_casualty = enemy
	elif enemy is Zombie000Base:
		_attack_zombie(enemy)
	elif enemy is Plant000Base:
		_attack_plant(enemy)

## [param _enemy] 为已经通过去重与碰撞资格的本次目标。
## 返回本次结束后是否继续飞行；默认遵守原设定的命中上限。
func _continues_after_hit(_enemy: Character000Base) -> bool:
	return max_attack_num == -1 or impact_ordinal() < max_attack_num

## 生命路由完成后决定本次穿透资格；[param receipt] 为实际承伤回执，
## [param base_damage] 为尚未叠加本目标修饰的弹体容量。普通弹沿用固定命中次数。
func _resolve_hit_continuation(_target: Character000Base, _receipt: Variant, _base_damage: int, continues: bool) -> bool:
	return continues

## 获取当前命中资格的序号；在命中流程外返回本弹已消耗的接触总数。
func impact_ordinal() -> int:
	return _native_hit_ordinal if _inside_native_hit else curr_attack_num

## 返回本击的可选生命回执；普通弹体默认不分配或记录。
func _impact_receipt() -> Variant:
	if _resolved_receipt == null and (hit_scope != null or combat_hit_resolved.has_connections() or torchwood_infusion != null):
		_resolved_receipt = {}
	return _resolved_receipt

## 附带直击效果的弹体在扣血前取得本次回执。支持子类自持回执与同弹嵌套命中。
func require_impact_receipt() -> Dictionary:
	var receipt: Variant = _impact_receipt() # 保留已有订阅者或弹种提供的同一份回执。
	if receipt is Dictionary:
		return receipt
	_resolved_receipt = {}
	return _resolved_receipt

## 排除 [param identity] 对应的接触目标，供派生弹跳过产生它的母命中。
func exclude_contact(identity: int) -> void:
	if identity > 0:
		unique_target_hits = true
		_promotion_hit_ids[identity] = true

## 仅在真实弹道折返开始时重置本程承伤去重，不重新消费任何主弹事件。
func begin_contact_leg() -> void:
	_promotion_hit_ids.clear()
	_hit_boss_ids.clear()
	if hit_scope!=null:
		hit_scope.reset_claims()

## 子类有独立穿透策略时可保留原命中特效供后续复用。
func _copies_continuing_hit_effect() -> bool:
	return false

## 对 [param zombie] 使用当前模式；直线子类仍可选择背击模式。
func _attack_zombie(zombie: Zombie000Base):
	_hit_zombie(zombie, bullet_mode)

## 将 [param zombie] 与 [param mode] 交给既有生命路由，返回本次实际死亡者。
## 防具倍率仅作为伤害参数传递，保留格挡、转伤、穿透和受击闪白。
func _hit_zombie(zombie: Zombie000Base, mode: BulletRegistry.AttackMode) -> Zombie000Base:
	var armor: float = (attack_context.armor_multiplier if attack_context != null else 1.0) * armor_damage_multiplier # 两种明确防具倍率只在原生装备路由生效。
	var bonus: Vector2i = _impact_bonus(zombie) # 保护者分流前冻结原目标数据，不能二次读取新的承伤者。
	last_impact_casualty = _apply_zombie_impact(zombie, mode, armor, bonus)
	if is_instance_valid(zombie) and is_instance_valid(zombie.body):
		zombie.body.body_light()
	return last_impact_casualty as Zombie000Base


## [param zombie]、[param mode]、[param armor] 与 [param bonus] 是已冻结的本击参数。
## 返回真实死者；子类可提供回执和结算群组。
func _apply_zombie_impact(zombie: Zombie000Base, mode: BulletRegistry.AttackMode,
		armor: float, bonus: Vector2i) -> Zombie000Base:
	return HitTransaction.apply_zombie_damage(zombie, attack_value, mode, _native_target_sfx(),
		armor, bonus, _impact_receipt(), hit_scope if hit_scope != null else _plant_hit_scope)

## 对 [param plant] 所在格的有效目标造成伤害；同帧被移除的目标不再调用受击接口。
func _attack_plant(plant:Plant000Base):
	plant = get_first_be_hit_plant_in_cell(plant)
	if not is_instance_valid(plant) or plant.is_death or plant.is_queued_for_deletion():
		return
	var bonus: Vector2i = _impact_bonus(plant) # 壳内实际受击植物确定后，才采样本次附伤。
	plant.be_attacked_bullet(attack_value, bullet_mode, true, trigger_be_attack_sfx, bonus.x, bonus.y, _impact_receipt(), _plant_hit_scope)


## 直线子弹先对壳类进行攻击
## 抛物线子弹先对Norm进行攻击
func get_first_be_hit_plant_in_cell(plant:Plant000Base)->Plant000Base:
	return plant

## [param enemy] 本次命中目标，可为空表示撞地或落空。[br]
## 先确认僵王命中次数与受击状态，再进入 [method _attack_enemy] 结算伤害及子类附加效果。
## 命中类型在扣血前保存，致死攻击的命中特效同样显示在机甲前方。
## 僵王命中特效保留命中时的位置；普通目标的特效继续对齐受击组件的全局 X。
func attack_once(enemy: Character000Base) -> void:
	if not _reserve_native_contact(enemy):
		return
	HitTransaction.resolve_native(self, enemy)

## 为 [param enemy] 同步登记接触次数及僵王去重，返回是否允许进入命中事务。
func _reserve_native_contact(enemy: Character000Base) -> bool:
	if not _native_contact_open():
		return false
	var has_target: bool = is_instance_valid(enemy) # 空目标为合法撞地；已存在的目标不能在资格回调中消失后当作撞地。
	var active: bool = is_attack_active() # 自定义资格可能同步换轮、撤销弹体或产生其他回调。
	if not active:
		queue_free()
		return false
	if not _native_contact_open() or (has_target and (not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or enemy.is_death)):
		return false
	var id: int = enemy.get_instance_id() if is_instance_valid(enemy) else 0 # 仅在所有资格成立后登记。
	var unique: bool = id != 0 and (unique_target_hits or not promotion_hit_factors.is_empty())
	if unique and _promotion_hit_ids.has(id):
		return false
	if has_target and not _faction_allows_target(enemy):
		return false
	if enemy is ZB000Base and (not _can_attack_character(enemy) or _hit_boss_ids.has(id)):
		return false
	if unique:
		_promotion_hit_ids[id] = true
	if enemy is ZB000Base:
		_hit_boss_ids[id] = true
	curr_attack_num += 1
	return true

## 同步检查弹体存续、暂停和剩余接触额度；任一失败都不得消耗计数。
func _native_contact_open() -> bool:
	return not _validating_attack_permission and not phase_suspended and not _emitting_exit and not is_queued_for_deletion() \
		and (max_attack_num == -1 or curr_attack_num < max_attack_num)

## 仅在同弹同步重入时暂存上一击的伤害、实际死者、生命回执和火炬归因。
## 子类额外持有逐击临时状态时可扩展；贯穿次数和已命中身份仍在整颗弹体上累计。
func _suspend_native_hit() -> Dictionary:
	var outer := { # 普通无重入命中不会分配快照。
		"damage": attack_value, "impact": last_impact_damage, "casualty": last_impact_casualty,
		"receipt": _resolved_receipt, "contacts": _torchwood_contacts, "ordinal": _native_hit_ordinal
	}
	attack_value = _native_base_damage
	_resolved_receipt = null
	_torchwood_contacts = {}
	return outer

## [param outer] 是此弹同步回调进入下一个有效命中前的临时状态。
func _restore_native_hit(outer: Dictionary) -> void:
	attack_value = outer.damage
	last_impact_damage = outer.impact
	last_impact_casualty = outer.casualty if is_instance_valid(outer.casualty) else null
	_native_hit_ordinal = outer.ordinal
	_resolved_receipt = outer.receipt
	_torchwood_contacts = outer.contacts

## 对 [param enemy] 播放本次原生命中声画。[param is_boss_hit]、[param continues] 与 [param ordinal]
## 在伤害前冻结，保证晚到或重入的下一个命中不会移走外层正在复用的表现。
func _present_native_hit(enemy: Character000Base, is_boss_hit: bool, continues: bool, ordinal: int) -> void:
	# 本击音效由弹种提供，不修改共享弹体配置。
	var sfx: SoundManagerClass.TypeBulletSFX = _native_contact_sfx()
	if sfx != SoundManagerClass.TypeBulletSFX.Null:
		SoundManager.play_bullet_attack_SFX(sfx, self, global_position)
	# 如果有子弹特效
	if has_bullet_effect() and _should_show_impact(enemy):
		# 穿透弹会继续飞行；中途命中特效复制后脱离，原始特效留给最后一次命中。
		var effect: BulletEffect000Base = _ensure_bullet_effect()
		if (not promotion_hit_factors.is_empty() and ordinal < max_attack_num) \
				or (continues and (umbrella_reflected or hit_scope != null or _copies_continuing_hit_effect())):
			effect = bullet_effect.duplicate() as BulletEffect000Base
			add_child(effect)
			effect.owner = self
		# 僵王受击框较大，保留命中处的位置；普通目标按受击组件 X 对齐。
		if not is_boss_hit and is_instance_valid(enemy) and enemy is Character000Base:
			effect.global_position.x = enemy.hurt_box_component.global_position.x
		if enemy == null:
			effect.activate_terrain_effect()
		else:
			effect.activate_bullet_effect(is_boss_hit)

## 本击碰撞音效；特定命中可覆写，不污染后续接触。
func _native_contact_sfx() -> SoundManagerClass.TypeBulletSFX:
	return type_bullet_SFX

## 本击是否播放承伤者的原生受击音效。
func _native_target_sfx() -> bool:
	return trigger_be_attack_sfx

## [param _cause] 表示正常弹道的终点。子类可同步提交纯视觉收据，物理对象同一帧回收。
func _finish_projectile(cause: ExitCause) -> void:
	if _emitting_exit:
		return
	_emitting_exit = true
	if not is_queued_for_deletion() and projectile_exited.has_connections() and is_attack_active() and not is_queued_for_deletion():
		projectile_exited.emit(cause, global_position)
	set_physics_process(false) # 退役即停止运动，延迟释放只负责销毁。
	queue_free()

## 是否存在被允许播放的原生表现，不为未命中的弹体创建节点。
func has_bullet_effect() -> bool:
	if _impact_visual_disabled:
		return false
	return bullet_effect.is_bullet_effect if is_instance_valid(bullet_effect) else deferred_pea_impact_scene != null

## 离树或就绪后均可明确禁用原生表现；保留旧弹型已存在的开关。
func disable_bullet_effect() -> void:
	_impact_visual_disabled = true
	var effect: BulletEffect000Base = get_node_or_null(^"BulletEffect") as BulletEffect000Base # 离树时onready尚未赋值。
	if is_instance_valid(effect):
		effect.is_bullet_effect = false

## 仅在真正通过表现门禁后装配；原有重复命中复制及脱离协议不改变。
func _ensure_bullet_effect() -> BulletEffect000Base:
	if is_instance_valid(bullet_effect):
		return bullet_effect
	if deferred_pea_impact_scene == null:
		return null
	bullet_effect = deferred_pea_impact_scene.instantiate() as BulletEffect000Base
	add_child(bullet_effect)
	bullet_effect.owner = self
	return bullet_effect

## 对 [param enemy] 合并密集豌豆的短时间重复表现。末发与致死打击保留明确反馈。
## 此窗口没有计时节点，且不参与伤害、控制或音效结算。
func _should_show_impact(enemy: Character000Base) -> bool:
	var plain_pea: bool = bullet_type == BulletRegistry.BulletType.Bullet001Pea \
		and (bullet_effect is BulletEffect001Norm or deferred_pea_impact_scene != null)
	# 快进只合并普通豌豆的重复碎片，不影响命中、音效、特殊弹种或 Boss 特效。
	var fast_plain: bool = plain_pea and Engine.time_scale > 1.0 and enemy is Zombie000Base
	if not (merge_pea_splats or (school_merge_plain_pea_splats and plain_pea) or fast_plain) or not is_instance_valid(enemy):
		return true
	return claim_dense_pea_feedback(enemy, finisher_highlight)

## 原生和集中执行共享同一个命中表现窗口。
static func claim_dense_pea_feedback(enemy: Character000Base, finisher: bool) -> bool:
	if not is_instance_valid(enemy):
		return false
	var now: int = Time.get_ticks_usec()
	if now < int(enemy.get_meta(PEA_SPLAT_DEADLINE_KEY, 0)) and not finisher and not enemy.is_death:
		return false
	enemy.set_meta(PEA_SPLAT_DEADLINE_KEY, now + roundi(PEA_SPLAT_INTERVAL * 1000000.0))
	return true
