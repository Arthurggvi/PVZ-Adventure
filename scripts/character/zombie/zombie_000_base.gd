extends Character000Base
class_name Zombie000Base


@onready var attack_component: AttackComponentBase = %AttackComponent
@onready var hp_stage_change_component: HpStageChangeComponent = %HpStageChangeComponent
@onready var charred_component: CharredComponent = %CharredComponent
@onready var move_component: MoveComponent = %MoveComponent
@onready var swim_box_component: SwimBoxComponent = %SwimBoxComponent
@onready var drop_item_component: DropItemComponent = %DropItemComponent

#region 僵尸类基础属性
@export var zombie_type:CharacterRegistry.ZombieType
## Variant metadata is independent of tier and spawn source. Scene inheritance
## supplies the original body; the multiplier is applied before tier binding.
@export var variant_base_type: CharacterRegistry.ZombieType = CharacterRegistry.ZombieType.Null
@export var variant_health_factor: float = 1.0
var _variant_birth_prepared := false
var variant_appearance_prepared := false

func prepare_variant_birth() -> void:
	if _variant_birth_prepared or variant_base_type == CharacterRegistry.ZombieType.Null:
		return
	_variant_birth_prepared = true
	var health := get_node("HpComponent") as HpComponentZombie
	var stages := get_node("HpStageChangeComponent") as HpStageChangeComponent
	stages.set_spawn_max_health(maxi(1, roundi(health.max_hp * variant_health_factor)))

func _enter_tree() -> void:
	# Direct almanac/showcase scene instances also receive base variant health.
	prepare_variant_birth()
	if variant_base_type != CharacterRegistry.ZombieType.Null and not variant_appearance_prepared:
		var textures: Dictionary = AdventureZombieTierArtCatalog.textures_for(int(zombie_type), &"base")
		if not textures.is_empty():
			AdventureZombieTierArt._apply_tree(self, textures)
			variant_appearance_prepared = true

## 僵尸基础属性参数，_ready初始化
@export_group("僵尸基础属性")
## 是否忽略梯子,即可以攻击梯子下的植物
@export var is_ignore_ladder:=false
## 是否为小僵尸大麻烦的小僵尸(速度翻倍,大小,血量减半)
var is_mini_zombie:= false
## 是否为罐子创建的僵尸
var is_pot_zombie:=false
## 是否正在从地下出现
var is_body_up_from_ground := false

@export_subgroup("僵尸铁器")
## 铁器种类
enum IronType{
	Null,		## 没有铁器
	IronArmor1,	## 一类铁器防具
	IronArmor2,	## 二类铁器防具
	IronItem,	## 铁器道具
}

## 僵尸铁器类型
@export var iron_type:IronType = IronType.Null

## 受弹命中产生的水平击退，方向固定背离正常植物阵地。
## [param distance] 为世界像素，返回是否发生后移。眩晕和硬控保护期不影响此请求。
func apply_projectile_knockback(distance: float) -> bool:
	return distance > 0.0 and is_instance_valid(move_component) \
		and move_component.apply_forced_displacement(Vector2(distance, 0.0))


## 僵尸铁器节点
@export var iron_node:IronNode
@export_subgroup("僵尸初始化状态")
## 僵尸初始化状态（从1[is_norm] 开始，被攻击时是否能被攻击到的属性）
@export var init_be_attack_status :E_BeAttackStatusZombie = E_BeAttackStatusZombie.IsNorm
## 僵尸出生波次
var curr_wave:=-1
## 本局冒险自然波次分配的独立等阶标识；原版/技能僵尸为空。
var adventure_tier_id: StringName = &""
## 沉默按来源独立计数，任一来源存在时等阶技能暂停。
var _tier_suppressors: Dictionary[int, bool] = {}
## 死亡过程开始后冻结等阶资格，清理负面状态不能重新激活亡语。
var _tier_death_state_set := false
## 死亡瞬间的等阶技能资格，和基础生命/攻击成长无关。
var _tier_active_at_death := true
## 原生行为期望的根朝向；0 表示尚未捕获场景的初始朝向。
var _native_direction_x_root: int = 0
## 持续能力据此撤销或恢复自己的输出，禁止重建初始化奖励。
signal signal_tier_skills_changed(active: bool)
## [param visual] 是已独立于脚点的真死亡残余；[param velocity] 保留原有世界抛速。
signal signal_zombie_death_residue(visual: Node2D, velocity: Vector2)

## 设置 [param source_id] 的沉默 [param suppressed]，死亡期间只清理登记而不改变冻结资格。
func set_tier_suppressed(source_id: int, suppressed: bool) -> void:
	if suppressed and not can_receive_control_effects():
		return
	var before: bool = are_tier_skills_active() # 只在总资格改变时广播。
	if suppressed:
		_tier_suppressors[source_id] = true
	else:
		_tier_suppressors.erase(source_id)
	if not _tier_death_state_set and before != are_tier_skills_active():
		signal_tier_skills_changed.emit(are_tier_skills_active())

## 返回等阶能力资格；基础星级生命与伤害倍率始终保留。
func are_tier_skills_active() -> bool:
	if is_instance_valid(hp_component) and not hp_component.death_effects_allowed():
		return false
	return _tier_active_at_death if _tier_death_state_set else _tier_suppressors.is_empty()

## 在任何死亡信号前记录沉默，避免负面节点的死亡清理顺序改变亡语结果。
func _capture_tier_death_state() -> void:
	if not _tier_death_state_set:
		_tier_active_at_death = _tier_suppressors.is_empty() and (not is_instance_valid(hp_component) or hp_component.death_effects_allowed())
		_tier_death_state_set = true

## 返回是否仍为载具整体；散架后的单个雪橇僵尸属于普通僵尸。
func is_vehicle() -> bool:
	return zombie_type in [CharacterRegistry.ZombieType.Z013Zamboni,
		CharacterRegistry.ZombieType.Z014Bobsled, CharacterRegistry.ZombieType.Z023Catapult,
		CharacterRegistry.ZombieType.Z034Fighter, CharacterRegistry.ZombieType.Z038ArbiterX]

## [param row] 供攻击者按实际行筛选多行受击机体；普通角色只接受自身行。
func covers_attack_lane(row: int) -> bool:
	return row == lane


## [param direction_x] 是原生行为期望的朝向，恐惧只在最终方向上额外取反。
func update_direction_x_root(direction_x: int) -> void:
	_native_direction_x_root = direction_x
	refresh_flee_direction()

## 重新合成原生朝向与恐惧，不恢复旧快照；恐惧期间魅惑、矿工转身仍可改变原生朝向。
func refresh_flee_direction() -> void:
	if _native_direction_x_root == 0:
		_native_direction_x_root = direction_x_root
	var reversed: bool = is_instance_valid(move_component) and move_component.is_fleeing() # 恐惧不写 is_hypno。
	super.update_direction_x_root(_native_direction_x_root * (-1 if reversed else 1))
	if is_instance_valid(move_component):
		move_component.update_previous_ground_global_x()

## 向右击退越过清场边界后，允许仍在向战场移动的僵尸走回来。
var nonlethal_displacement_exile := false
## 正式从右侧入场的完成坐标，单位为世界像素；正无穷表示无未完成的入场。
var _right_entry_end_x: float = INF
## 逃跑、撤退和清场沿用死亡信号清理登记；该同步退场期间不记玩家击杀。
var retiring_from_battle := false
## A death replacement has reserved its next entity; ordinary ash presentation must not duplicate it.
var fungal_rebirth_queued: bool = false
## Original combat spawn modifier; used to derive explicit child-spawn policy.
var combat_spawn_modifier: ZombieSpawnModifier = null

func inherited_child_modifier() -> ZombieSpawnModifier:
	return combat_spawn_modifier.for_child() if combat_spawn_modifier != null else null

## 在场外出生后登记入场，[param end_x] 是首次向左到达即完成入场的世界 X。
func begin_right_entry(end_x: float) -> void:
	if is_finite(end_x) and global_position.x > end_x:
		_right_entry_end_x = end_x
		set_notify_transform(true)

## 只有仍在右侧等待入场的敌人有资格绕过波次越界清理。
func is_right_entry_pending() -> bool:
	return not is_hypno and is_finite(_right_entry_end_x) and global_position.x > _right_entry_end_x

## 越过入场终点后销掉本次登记；之后的吹退由独立位移规则处理。
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_finite(_right_entry_end_x) \
			and global_position.x <= _right_entry_end_x:
		_right_entry_end_x = INF
		set_notify_transform(false)

## 返回尚未独立入场的后续形态生命，单位为生命点；只供波次预算读取。
## 默认没有封存形态；派生类可覆盖，但不得把该值混入当前受击组件的血量。
func contained_zombie_wave_health() -> int:
	return 0

## 是否参与自然出怪的提前刷新数量统计；博士召唤及其衍生僵尸为 false，全场计数不受影响。
var participates_natural_refresh: bool = true
## 本个体能否产出战利品；出生时确定，复生个体及其后代继承禁掉落规则。
var allows_loot_drops: bool = true
## 战场内换行会短暂离树；管理器在这次重挂期间保留原有登记。
var is_changing_lane := false
## 临时离场的施放实例，零表示仍可参与战斗。保留原波次、血池及派生身份。
var _absence_source: int = 0
## 暂停整棵角色子树前的处理模式，避免回场覆盖关卡选择的暂停策略。
var _presence_mode: Node.ProcessMode = Node.PROCESS_MODE_INHERIT

## [param source_id] 独占本次离场。仅锁定可移动的活体，不抢占抓取、换行或飞行的落地回调。
func begin_temporary_absence(source_id: int) -> bool:
	if source_id == 0 or _absence_source != 0 or not can_process() or not phase_allows_hit() \
			or is_death or is_hypno or retiring_from_battle or is_changing_lane or is_body_up_from_ground \
			or not is_instance_valid(attack_component) or not is_instance_valid(hurt_box_component) \
			or not is_instance_valid(move_component) or not move_component.can_receive_forced_displacement() \
			or move_component.has_lane_shift() or move_component.is_forced_airborne():
		return false
	_presence_mode = process_mode
	# 光环和战场监听器不一定在角色子树内，单独撤销本体提供的等阶输出。
	set_tier_suppressed(source_id, true)
	_absence_source = source_id
	move_component.cancel_forced_displacement()
	attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.TemporaryAbsence)
	hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.TemporaryAbsence)
	process_mode = Node.PROCESS_MODE_DISABLED
	return true

## [param source_id] 必须是持有该活体的施放实例，旧场清理不得影响后续传送。
func is_absent_for(source_id: int) -> bool:
	return source_id != 0 and _absence_source == source_id

## 归还 [param source_id] 暂停的原生行为。退场中的实例仍保留自己的死亡门禁。
func end_temporary_absence(source_id: int) -> void:
	if not is_absent_for(source_id):
		return
	_absence_source = 0
	process_mode = _presence_mode
	if not is_inside_tree() or is_queued_for_deletion() or is_death:
		return
	set_tier_suppressed(source_id, false)
	# 回场期间的净化可能触发速度重算。现在重新合成仍有效的行动倍率与相位计时器。
	refresh_phase_behavior()
	move_component.update_previous_ground_global_x()
	hurt_box_component.enable_component(ComponentNormBase.E_IsEnableFactor.TemporaryAbsence)
	attack_component.enable_component(ComponentNormBase.E_IsEnableFactor.TemporaryAbsence)

## 角色外部的延迟攻击也必须复核当前是否在场。
func phase_allows_attack() -> bool:
	return _absence_source == 0 and super()

## 不让独立索敌器在离场期间建立新锁定。
func phase_allows_aim() -> bool:
	return _absence_source == 0 and super()

## 在碰撞变更提交前立即拒绝追踪弹、周期伤害和新控制，保留原生强制清场路径。
func phase_allows_hit() -> bool:
	return _absence_source == 0 and super()

## 僵尸当前受击状态。抓取是终态，上浮、下潜等动画回调不能解除锁定。
var curr_be_attack_status:E_BeAttackStatusZombie=E_BeAttackStatusZombie.IsNorm:
	set(value):
		if curr_be_attack_status == E_BeAttackStatusZombie.IsDraggedUnder:
			return
		curr_be_attack_status = value
		signal_status_update.emit()

## 当前僵尸所在行，陆地、水池
var curr_zombie_row_type:CharacterRegistry.ZombieRowType=CharacterRegistry.ZombieRowType.Land
## 水路两栖僵尸当前行为水路时body变化
@export var body_change_on_pool:ResourceBodyChange

## 是否可以触发倭瓜位置判定，默认都为否，可以跳跃的僵尸跳跃组件跳跃后修改为否
@export var is_trigger_squash_pos_judge := false
## 是否可以高建国强行停止跳跃判定，默认都为否，可以跳跃的僵尸跳跃组件跳跃后修改为否
@export var is_trigger_tall_nut_stop_jump := false

## 状态更新信号
signal signal_status_update
## 行更新信号
signal signal_lane_update
#func _update_lane(new_lane):
	#lane = new_lane
	#signal_lane_update.emit()

## 僵尸掉血信号（只有僵尸使用）,参数为损失的血量值
signal signal_zombie_hp_loss(all_loss_hp:int, wave:int)

#endregion

#region 角色枚举
## 检测攻击时，根据状态判断是否可以攻击
enum E_BeAttackStatusZombie{
	IsNorm = 1,		## 正常
	IsJump = 2,		## 跳跃
	IsDownPool = 4,		## 水下
	IsSky = 8,			## 空中
	IsDownGround = 16,	## 地下
	IsJumpInPool = 32,	## 跳入泳池,该状态无法被高建国拦截
	IsDraggedUnder = 64,	## 已被缠绕水草抓住，仅由拖拽动画结算。
}

#endregion

#region 僵尸动画状态参数
@export_group("动画状态")
## 默认为移动状态,is_walk由多种状态控制
@export var is_walk := true
@export var is_attack := false:
	set(value):
		is_attack = value
		_judge_is_walk()
@export var is_swimming := false
##是否为珊瑚僵尸
var is_seaweed:=false
## 父类通用
#var is_death := false

## 被炸死
var is_bomb_death := false:
	set(value):
		is_bomb_death = value
		_judge_is_walk()

## is_walk由is_attack 和 is_bomb_death控制
func _judge_is_walk():
	is_walk = not is_attack and not is_bomb_death

#endregion

@export_group("入场音效")
@export var sfx_enter_name:StringName
## 入场音效
var sfx_enter:AudioStreamPlayer
var is_sfxing:=false
## 停止入场音效(死亡\失去小丑盒子)
func _stop_sfx_enter():
	if is_sfxing:
		sfx_enter.stop()

@export_group("其他")
@export_subgroup("黄油")
## 头的可能的节点路径,黄油糊脸使用,若路径都不对,新增一个对应的路径
var head1_path_candidate:Array[NodePath] = [
	"Body/BodyCorrect/Anim_head/Anim_head1",
	"Body/BodyCorrect/Anim_head1",
	"Body/BodyCorrect/Zombie_head",
	"Body/BodyCorrect/Head/Anim_head1",
	"Body/BodyCorrect/Zombie_catapult_driver_head",
]
## 头的节点
var head_node:Node2D
## 黄油节点,
var butter_splat:Node2D

## 僵尸初始化属性
enum E_ZInitAttr{
	CharacterInitType,	## 角色初始化类型（正常、展示）
	Lane,				## 僵尸行
	CurrZombieRowType,	## 僵尸所在行属性（水、陆地）
	CurrWave,			## 僵尸波次
	IsMiniZombie,		## 是否为小僵尸大麻烦的小僵尸
	IsPotZombie,		## 是否为罐子生成的僵尸，小丑瞬爆
	IsZombieMode,		## 是否为我是僵尸模式的僵尸，气球落地,撑杆食脑
	## 是否参与自然出怪提前刷新，子僵尸继承来源；默认 true 保留原有生成方式的行为。
	ParticipatesNaturalRefresh,
	## 生成管理器在角色就绪后、登记前完成魅惑，使子代直接加入友军。
	StartsHypnotized,
	## 独立于波次、等阶和阵营的掉落资格，省略时沿用普通掉落。
	AllowsLootDrops,
}

## 修改初始化状态，在添加到场景树之前调用
func init_zombie(zombie_init_para:Dictionary):
	prepare_variant_birth()
	self.character_init_type = zombie_init_para.get(E_ZInitAttr.CharacterInitType, E_CharacterInitType.IsNorm)
	self.is_mini_zombie = zombie_init_para.get(E_ZInitAttr.IsMiniZombie, false)
	# 入树前注入来源，供 ready 中的衍生生成和主场景登记使用。
	self.participates_natural_refresh = zombie_init_para.get(E_ZInitAttr.ParticipatesNaturalRefresh, true)
	allows_loot_drops = zombie_init_para.get(E_ZInitAttr.AllowsLootDrops, true)
	_initial_friendly_pending = bool(zombie_init_para.get(E_ZInitAttr.StartsHypnotized, false))
	match self.character_init_type:
		E_CharacterInitType.IsNorm:
			self.is_pot_zombie = zombie_init_para.get(E_ZInitAttr.IsPotZombie, false)
			self.is_zombie_mode = zombie_init_para.get(E_ZInitAttr.IsZombieMode, false)
			self.lane = zombie_init_para.get(E_ZInitAttr.Lane, -1)
			if zombie_init_para.has(E_ZInitAttr.CurrZombieRowType):
				self.curr_zombie_row_type = zombie_init_para[E_ZInitAttr.CurrZombieRowType]
			else:
				self.curr_zombie_row_type = Global.main_game.zombie_manager.all_zombie_rows[lane].zombie_row_type
			self.curr_wave = zombie_init_para.get(E_ZInitAttr.CurrWave, -1)


func _ready() -> void:
	if is_mini_zombie:
		update_mini_zombie()
	if character_init_type == E_CharacterInitType.IsNorm:
		# 等阶修饰在入树前完成。没有等阶的召唤和旧关卡只复用基础韧性，不改血量和技能。
		var tiers: Dictionary = AdventureZombieTierCatalog.DEFINITIONS # 所有战斗僵尸只有一个韧性初始化入口。
		configure_control_resilience(tiers.get(adventure_tier_id, tiers[&"base"]),
			zombie_type == CharacterRegistry.ZombieType.Z024Gargantuar)
	super()
	if character_init_type == E_CharacterInitType.IsNorm and not _initial_friendly_pending and records_enemy_discovery():
		Global.record_almanac_encounter("zombie", int(zombie_type))
	##INFO: 检测是否有头节点
	var is_have_head:=false
	for head1_path:NodePath in head1_path_candidate:
		if has_node(head1_path):
			head_node = get_node(head1_path)
			is_have_head = true
			break
	if not is_have_head:
		printerr(name, "没有获取头节点")

## 原生友方召唤物不是敌方图鉴发现；普通僵尸默认保留原来的记录。
func records_enemy_discovery() -> bool:
	return true

## 初始化正常出战角色
func ready_norm():
	super()
	var is_have_head:=false
	for head1_path:NodePath in head1_path_candidate:
		if has_node(head1_path):
			head_node = get_node(head1_path)
			is_have_head = true
			break
	if not is_have_head:
		printerr(name, "没有获取头节点")
	curr_be_attack_status = init_be_attack_status
	## 若生成位置在斜面中,生成时修正斜面位置
	if is_instance_valid(Global.main_game.main_game_slope):
		## 获取对应位置的斜面y相对位置
		var slope_y_first = Global.main_game.main_game_slope.get_all_slope_y(global_position.x)
		move_y_zombie(slope_y_first)
	## 僵尸普通攻击组件连接信号
	#if attack_component is AttackComponentZombieNorm:
		### 攻击组件是否攻击梯子下僵尸
		#attack_component.init_attack_component(is_ignore_ladder)
	## 攻击的检测组件更新是否可以攻击梯子下的植物，是否忽略梯子
	attack_component.detect_component.is_attack_ladder_plant = is_ignore_ladder
	## 两栖类僵尸在水路时变化
	if Global.character_registry.get_zombie_info(zombie_type, CharacterRegistry.ZombieInfoAttribute.ZombieRowType) == CharacterRegistry.ZombieRowType.Both:
		if body_change_on_pool != null:
			zombie_row_type_both_body_update()

	## 舞王僵尸会报错，当前帧最后调用
	call_deferred("judge_battlefield_update_speed")

## 两栖类僵尸body变化
func zombie_row_type_both_body_update():
	## 水路时body变化
	if curr_zombie_row_type == CharacterRegistry.ZombieRowType.Pool:
		for sprite_path in body_change_on_pool.sprite_appear:
			var sprite = get_node(sprite_path)
			sprite.visible = true

		for sprite_path in body_change_on_pool.sprite_disappear:
			var sprite = get_node(sprite_path)
			sprite.visible = false
	else:

		for sprite_path in body_change_on_pool.sprite_appear:
			var sprite = get_node(sprite_path)
			sprite.visible = false

		for sprite_path in body_change_on_pool.sprite_disappear:
			var sprite = get_node(sprite_path)
			sprite.visible = true

#region 宽屏下僵尸是否在战场外
## 判断是否在战场的计时器，每0.3秒判断一次
var judge_battlefield_timer:Timer
## 进入战场信号
signal signal_enter_battlefield

## 出战初始化时选择棋盘指定的末列加速区或既有宽屏入场逻辑。
func judge_battlefield_update_speed() -> void:
	var game: MainGameManager = Global.main_game # 当前角色所用的关卡规则与棋盘。
	if is_instance_valid(game):
		if not game.game_para.accelerate_offscreen_zombies:
			return
		var board: BoardRuntime = game.board # 已装配的格位提供实际世界边界。
		if board != null and board.accelerates_entry():
			var cell: PlantCell = board.cell_at(Vector2i(lane, board.extent.y - 1)) # 当前攻击行的最右列。
			if cell != null:
				move_component.begin_entry_acceleration(cell.get_global_rect().position.x)
			return
	if global_position.x >= 800:
		## 初始化角色速度
		update_speed_factor(2, E_Influence_Speed_Factor.OutBattlefield)
		judge_battlefield_timer = Timer.new()
		judge_battlefield_timer.name = "judge_battlefield_timer"
		judge_battlefield_timer.wait_time = 0.3
		judge_battlefield_timer.one_shot = false
		judge_battlefield_timer.timeout.connect(_on_judge_battlefield_timer_timeout)
		add_child(judge_battlefield_timer)
		judge_battlefield_timer.start()
		## 等待进入战场
		await signal_enter_battlefield
		update_speed_factor(1, E_Influence_Speed_Factor.OutBattlefield)

func _on_judge_battlefield_timer_timeout():
	#print("判断一次是否进入战场")
	if global_position.x < 800:
		signal_enter_battlefield.emit()
		judge_battlefield_timer.queue_free()

#endregion

## 初始化正常出战角色信号连接
func ready_norm_signal_connect():
	super()
	## 入场音效相关
	if not sfx_enter_name.is_empty():
		## 入场音效
		sfx_enter = SoundManager.play_character_SFX(sfx_enter_name)
		## 同一帧多次播放同一音效时不播放新音效
		if sfx_enter:
			is_sfxing = true
			sfx_enter.finished.connect(func():is_sfxing = false)
			hp_component.signal_hp_component_death.connect(_stop_sfx_enter)

	hp_component.signal_zombie_hp_loss.connect(_relay_zombie_hp_loss)
	## 角色死亡时禁用攻击组件
	hp_component.signal_hp_component_death.connect(attack_component.disable_component.bind(ComponentNormBase.E_IsEnableFactor.Death))
	## 攻击组件
	attack_component.signal_change_is_attack.connect(move_component.update_move_factor.bind(move_component.E_MoveFactor.IsAttack))
	attack_component.signal_change_is_attack.connect(change_is_attack)
	hurt_box_component = hurt_box_component as HurtBoxComponentZombie
	## 攻击时受击组件
	attack_component.signal_change_is_attack.connect(hurt_box_component.change_area_attack_appear)

	## 死亡时取消黄油
	hp_component.signal_hp_component_death.connect(death_stop_butter)

	## 血量状态变化组件
	hp_component.signal_hp_loss.connect(hp_stage_change_component.judge_body_change)
	## 防具血量状态变化组件
	hp_component.signal_hp_armor1_loss.connect(hp_stage_change_component.judge_body_change_armor.bind(true))
	hp_component.signal_hp_armor2_loss.connect(hp_stage_change_component.judge_body_change_armor.bind(false))

	## 当前动画结束时，移动组件改变移动状态
	anim_component.signal_animation_finished.connect(move_component._on_animation_finished)

	## 被魅惑信号
	# Attack, detection and hurt-box participants register themselves.

	## 游泳信号
	swim_box_component.signal_change_is_swimming.connect(change_is_swimming)

	## 铁器防具
	match iron_type:
		IronType.IronArmor1:
			hp_component.signal_armor1_death.connect(func():iron_type=IronType.Null)
		IronType.IronArmor2:
			hp_component.signal_armor2_death.connect(func():iron_type=IronType.Null)

	# 出生时已确定掉落资格，复生个体死亡时不抽钱币或冒险材料。
	if allows_loot_drops:
		hp_component.before_death.connect(drop_item_component.capture_death_geometry, CONNECT_ONE_SHOT)
		hp_component.signal_hp_component_death.connect(drop_item_component.drop_coin)

	## 移动僵尸本体y位置,修改对应检测层面节点位置
	move_component.signal_move_body_y.connect(move_y_zombie)

	## 对移动速度影响,只对速度移动模式生效
	signal_update_speed.connect(move_component.owner_update_speed)
	## 对攻击影响,
	signal_update_speed.connect(attack_component.owner_update_speed)

## 将 [param hp_loss] 同步转发给当前波次，受击查询可核对这个固定回调的实际订阅者。
func _relay_zombie_hp_loss(hp_loss: int) -> void:
	signal_zombie_hp_loss.emit(hp_loss, curr_wave)

## 初始化展示角色
func ready_show():
	super()
	move_component.disable_component(ComponentNormBase.E_IsEnableFactor.InitType)

## 改变攻击状态攻击
func change_is_attack(value:bool):
	is_attack = value

## 更新移动方向修正(斜面时使用)
func update_move_dir_y_correct(move_dir_y_correct_slope:Vector2):
	#print("更新移动方向:", move_dir)
	move_component.move_dir_y_correct_slope = move_dir_y_correct_slope


## 角色移动y值(本体移动,同时修改检测层面的节点)
func move_y_zombie(move_y:float):
	position.y += move_y
	for n in node2d_detect_in_slope:
		n.position.y -= move_y

## 改变游泳状态,切换动画时0.2秒过度时间停止移动
func change_is_swimming(value:bool):
	is_swimming = value
	move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsSwimingChange)
	await get_tree().create_timer(0.2, false).timeout
	move_component.update_move_factor(false, MoveComponent.E_MoveFactor.IsSwimingChange)
	if not swim_box_component.swim_pose_locked:
		shadow.visible = not is_swimming

#region 僵尸受伤、死亡、
## 返回属于本场花园飞艇的死亡表现入口。其他战场和独立预览可直接沿用自己的表现。
func airship_death_presentation() -> Node:
	var game: MainGameManager = Global.main_game # 只在本实体所属战斗根节点下寻找表现服务。
	if is_instance_valid(game) and game.is_ancestor_of(self):
		return game.get_node_or_null(^"GardenAirshipDeath")
	return null


## 报告已按原逻辑脱落的 [param visual]；[param local_velocity] 是原碎片坐标的起始速度。
func report_death_residue(visual: Node2D, local_velocity: Vector2) -> void:
	if is_death and not retiring_from_battle and signal_zombie_death_residue.has_connections():
		signal_zombie_death_residue.emit(visual, visual.global_transform.basis_xform(local_velocity))


## 角色死亡
func character_death():
	_capture_tier_death_state()
	super()
	hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	swim_box_component.lock_swim_pose()
	#attack_component.queue_free()

## 死亡动画播完后淡出并释放角色；初代泳池死亡只保留 0.1 秒尾帧。
func _fade_and_remove() -> void:
	var fade_seconds: float = 0.1 if is_swimming else 1.0 # 水面白浪只短暂停留。
	var tween: Tween = create_tween() # 角色退场时一并结束淡出。
	tween.tween_property(self, ^"modulate:a", 0.0, fade_seconds)
	tween.tween_callback(queue_free)

## 死亡不消失(海草\TODO:小推车)
func character_death_not_disappear():
	hp_component.Hp_loss_death(false)

## 死亡直接消失
func character_death_disappear():
	_capture_tier_death_state()
	is_death = true
	is_can_death_language = false
	hp_component.Hp_loss_death(false)
	queue_free()

## 非击杀退场，继续派发原死亡与波次通知。[param keep_body] 为真时保留原死亡演出。
func retire_from_battle(keep_body: bool = false) -> void:
	var was_retiring: bool = retiring_from_battle # 保留嵌套同步退场的状态，未死亡的特例仍可被后续命中击杀。
	retiring_from_battle = true
	if keep_body:
		character_death_not_disappear()
	else:
		character_death_disappear()
	retiring_from_battle = was_retiring

## 被小推车碾压
func be_mowered_run(lawn_mover:LawnMover):
	if not phase_allows_hit():
		return
	## 取消亡语
	is_can_death_language = false
	## 首先死亡无掉落
	hp_component.Hp_loss_death(false)
	## 禁用移动组件 停止移动
	move_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	## 停止动画
	anim_component.stop_anim()

	var zombie_death_bomb:ZombieDeathBomb = get_node_or_null("Body/ZombieDeathBomb")
	if zombie_death_bomb != null:
		zombie_death_bomb.activate_it()
	else:
		await be_mowered_run_anim_norm(lawn_mover)

	queue_free()



## 被小推车碾压动画(普通)
func be_mowered_run_anim_norm(lawn_mover:LawnMover):
	## 先掉落防具
	hp_component = hp_component as HpComponentZombie
	if hp_component.curr_hp_armor1 != 0:
		hp_stage_change_component.judge_body_change_armor(0, 0, true, true)
	if hp_component.curr_hp_armor2 != 0:
		hp_stage_change_component.judge_body_change_armor(0, 0, true, false)

	## 修改本体掉落物（手和头）
	var all_node_drop :Array[ZombieDropBase] = hp_stage_change_component.get_all_body_change()
	for node_drop in all_node_drop:
		node_drop.visible = false
		node_drop.reparent(self)

	## 身体被压扁
	var tween_be_mowered_run:Tween = create_tween()
	tween_be_mowered_run.set_parallel()
	tween_be_mowered_run.tween_property(body, "rotation_degrees", 90, 0.25)
	tween_be_mowered_run.tween_property(body, "scale", Vector2(0.5, 1), 0.25)

	await tween_be_mowered_run.finished
	body.visible = false

	## 掉落本体掉落物
	for node_drop in all_node_drop:
		node_drop.visible = true
		node_drop.acitvate_it_on_ground(lawn_mover.global_position.x)
		SoundManager.play_character_SFX("limbs_pop")
		await get_tree().create_timer(0.1, false).timeout


## 被水草缠住后锁定目标、动作及游泳过渡，等待拖拽动画结算。
func begin_pool_grab() -> void:
	curr_be_attack_status = E_BeAttackStatusZombie.IsDraggedUnder
	attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsDeath)
	move_component.cancel_forced_displacement()
	swim_box_component.lock_swim_pose()

## 只在本次伤害实际击杀了敌方普通僵尸时通知仍存活的魅惑攻击者。
signal signal_hypno_enemy_killed(victim: Zombie000Base)

## [param attack_value] 是本次啃食伤害；[param attacker] 接收生命路由确认的实际死者。
func be_zombie_eat(attack_value: int, attacker: Zombie000Base, receipt: Variant = null) -> void:
	HpComponent.reset_hit_receipt(receipt, self)
	if is_instance_valid(attacker) and not Relations.can_target(attacker, self):
		return
	var scope: CombatHitScope = CombatHitScope.for_plant_attack(attacker)
	var health := hp_component as HpComponentZombie
	var casualty: Zombie000Base = health.apply_hit(attack_value, BulletRegistry.AttackMode.Penetration,
		true, false, true, 1.0, 0, -1, receipt, scope)
	if is_instance_valid(attacker) and attacker.signal_hypno_enemy_killed.has_connections():
		attacker.report_hypno_kill(casualty)

## 以原生穿透入口伤害 [param target]。[param damage] 是原始攻击值。
## [param drop] 和 [param sfx] 沿用原生表现；只在有杀敌监听时构造回执。
func hit_as_hypnotized(target: Zombie000Base, damage: int, drop: bool, sfx: bool, scope: CombatHitScope = null) -> void:
	if not is_instance_valid(target) or (scope == null and not Relations.can_target(self, target)):
		return
	if scope == null:
		scope = CombatHitScope.for_plant_attack(self)
	if not scope.permits_target(target):
		return
	var receipt: Variant = {} if signal_hypno_enemy_killed.has_connections() else null # 不让普通群伤分配无用回执。
	var amount: int = hp_component.outgoing_damage(damage) if hp_component.missing_health_damage_per_percent > 0.0 else damage # 普通爆炸和巨人保留原始基数。
	target.be_attacked_bullet(amount, BulletRegistry.AttackMode.Penetration, drop, sfx, 0, -1, receipt, scope)
	if receipt != null:
		report_hypno_kill(receipt.get("casualty") as Zombie000Base)

## 发布 [param victim] 的一次真实击杀；死亡、退场和友军都没有复制资格。
func report_hypno_kill(victim: Zombie000Base) -> void:
	if is_hypno and not is_death and not is_queued_for_deletion() and is_instance_valid(victim) \
			and victim != self and victim.is_death and not victim.is_hypno and not victim.retiring_from_battle:
		signal_hypno_enemy_killed.emit(victim)

## 承受 [param attack_value] 点爆炸伤害，返回本次实际击杀的僵尸。
## [param is_cherry_bomb] 为 true 时，普通致死爆炸使用原版灰烬演出。
## [param armor_multiplier] 只传递装备防具倍率，不改变灰烬、穿透与转伤行为。
## [param hit_scope] 可观察并去重同一爆炸的实际承伤者。
## [param receipt] 可选实际伤害回执，保留格挡、转伤及防具的结算结果。
func be_bomb(attack_value: int, is_cherry_bomb: bool = false, armor_multiplier: float = 1.0,
		hit_scope: CombatHitScope = null, receipt: Variant = null, fire_based: bool = true) -> Zombie000Base:
	is_can_death_language = false
	var scope: CombatHitScope = hit_scope # 灰烬爆炸明确属于烧死，代伤者也接收同一来源。
	if scope == null:
		scope = CombatHitScope.new() # 范围伤害归因必须随实际承伤者转移。
	var previous_cause: CombatHitScope.DeathCause = scope.death_cause if scope != null else CombatHitScope.DeathCause.NORMAL # 不污染调用方复用的群组。
	var previous_tags: int = scope.hit_tags if scope != null else 0 # 爆炸标签独立于灰烬死因。
	if scope != null:
		scope.hit_tags |= CombatHitScope.HitTag.EXPLOSION | CombatHitScope.HitTag.AREA
	if is_cherry_bomb and fire_based:
		scope.death_cause = CombatHitScope.DeathCause.FIRE
	var casualty: Zombie000Base = (hp_component as HpComponentZombie).apply_hit(
		attack_value, BulletRegistry.AttackMode.Penetration, false, false, true, armor_multiplier,
		0, -1, receipt, scope) # 可能是承受转移伤害的保护者。
	if scope != null:
		scope.death_cause = previous_cause
		scope.hit_tags = previous_tags
	finish_ash_death(is_cherry_bomb)
	set_deferred("is_can_death_language", true)
	return casualty

## 已确认死亡后复用辣椒/樱桃灰烬演出；[param show_ash] 为是否播放焚化。
## 保留原生菌体转化和特殊物种死亡流程，未死亡时无副作用。
func finish_ash_death(show_ash: bool = true) -> void:
	if is_death and not fungal_rebirth_queued and not _preserves_blast_death_animation():
		if show_ash and (not is_swimming or curr_be_attack_status == E_BeAttackStatusZombie.IsDownGround):
			charred_component.play_charred_anim()
			report_death_residue(charred_component, Vector2.ZERO)
		queue_free()


## 返回致死爆炸是否保留物种自身的死亡演出。
func _preserves_blast_death_animation() -> bool:
	return false

## 被大嘴花吞噬：直接清空生命及防具，保留正式死亡通知。
## 不吞噬无敌、已死亡或退场目标；返回是否实际吞噬成功。
func be_chomper_eat() -> bool:
	if is_death or is_queued_for_deletion() or retiring_from_battle or hp_component.is_damage_immune():
		return false
	is_can_death_language = false
	hp_component.Hp_loss_death(false)
	if is_death:
		queue_free()
		return true
	set_deferred("is_can_death_language", true)
	return false

## 承受 [param attack_value] 压砸伤害；[param armor_multiplier] 修正防具消耗，[param hit_scope] 观察真正的承伤者。
## 返回本次实际被压死的敌人，保护者承伤后可能与原目标不同。
func be_squash(attack_value: int = 1800, armor_multiplier: float = 1.0,
		hit_scope: CombatHitScope = null) -> Zombie000Base:
	is_can_death_language = false
	var health := hp_component as HpComponentZombie # 原生穿透及防具状态统一从僵尸生命入口结算。
	var casualty: Zombie000Base = health.apply_hit(attack_value, BulletRegistry.AttackMode.Penetration,
		false, false, true, armor_multiplier, 0, -1, null, hit_scope)
	if is_death:
		queue_free()
	set_deferred("is_can_death_language", true)
	return casualty

#endregion
## 铁器被吸走
## 非一类防具和非二类防具需重写该函数
func be_magnet_iron():
	if not phase_allows_hit():
		return
	match iron_type:
		IronType.IronArmor1:
			(hp_component as HpComponentZombie).remove_magnetic_armor(true)
		IronType.IronArmor2:
			(hp_component as HpComponentZombie).remove_magnetic_armor(false)
		IronType.IronItem:
			loss_iron_item()

## 失去铁器道具的影响,对应子类继承重写
func loss_iron_item():
	iron_node.visible = false
	iron_type = IronType.Null

## 被吹走,在空中的僵尸被三叶草吹时调用
func be_blow_away():
	pass


## 僵尸从墓碑出现
func zombie_up_from_tombstone(anim_multiply:float):
	update_speed_factor(0.0, Character000Base.E_Influence_Speed_Factor.HammerZombieSpeed)
	await zombie_up_from_ground(1/anim_multiply)
	## 从地下出来后恢复动画
	update_speed_factor(anim_multiply, Character000Base.E_Influence_Speed_Factor.HammerZombieSpeed)

## 从地下出来
func zombie_up_from_ground(up_time:float = 1.0):
	is_body_up_from_ground = true
	await body.zombie_body_up_from_ground(up_time)
	is_body_up_from_ground = false

## 跳跃被高坚果停止
func jump_be_stop(_plant:Plant000Base):
	pass


#region 眩晕
## 返回当前是否因眩晕而暂停行动，供独立于动画推进的攻击和位移读取。
func is_stunned() -> bool:
	return influence_speed_factors.get(E_Influence_Speed_Factor.Stun, 1.0) == 0.0


## 返回是否正在执行会自行落地的原生飞行；普通行走及气球不受此临时门禁影响。
## 飞行者独占自身位移和身体抬升，房屋只在该状态结束后判断地面投影。
func is_native_airborne() -> bool:
	return false


## Blover target category is independent from the actual normal hit layer.
func is_blover_flying_target() -> bool:
	return curr_be_attack_status == E_BeAttackStatusZombie.IsSky


## 原生飞行者可接管三叶草向右吹退 [param _cells] 格；[param _flying] 为本次风力判定的天空状态。
## 默认返回 false，由共用风服务继续执行既有地面/气球规则；不得同时建立两条位移。
func handle_blover_wind(_cells: int, _flying: bool, _on_exit: Callable = Callable()) -> bool:
	return false


## 原生免疫三叶草风力的结构可拒绝持续外力，普通角色仍由移动组件执行免控门禁。
func accepts_blover_pressure() -> bool:
	return true


## 原生攻击、跳跃和特殊动作都遵守战场相位、拖拽和完整的硬控状态。
func is_action_suspended() -> bool:
	return not phase_allows_attack() or curr_be_attack_status == E_BeAttackStatusZombie.IsDraggedUnder \
		or is_hard_controlled()


## 请求 [param duration] 原始游戏秒的眩晕。默认取较晚期限；[param stack] 指定续时或替换。
## [param ceiling] 是本次可达到的总秒数，[param carry_limit] 是续时可继承的已结算秒数。
## 返回实际写入的剩余时长；免疫、韧性拒绝及未延长时返回零，不改变其他控制。
func be_stunned(duration: float, stack: ControlSettlement.Stack = ControlSettlement.Stack.REFRESH,
		ceiling: float = INF, carry_limit: float = INF) -> float:
	var applied: float = ControlSettlement.timed(self, E_TimerType.Stun, duration, _end_stun,
		stack, ceiling, carry_limit) # 复用一个原生计时器，续时不重复发出停速信号。
	if applied <= 0.0:
		return 0.0
	if not signal_character_death.is_connected(_end_stun):
		signal_character_death.connect(_end_stun, CONNECT_ONE_SHOT)
	if not is_stunned():
		update_speed_factor(0.0, E_Influence_Speed_Factor.Stun)
	return applied


## 到期或死亡时解除眩晕，让其他速度因子和死亡动画继续生效。
func _end_stun() -> void:
	all_timer[E_TimerType.Stun].stop()
	if is_stunned():
		update_speed_factor(1.0, E_Influence_Speed_Factor.Stun)
#endregion


#region 黄油
## 物种可根据载具、潜地或抛飞状态拒绝黄油，通用资格由结算入口核验。
func can_receive_butter() -> bool:
	return true

## 仅实际写入黄油时调用，供需要切换姿态的物种处理。
func on_butter_control() -> void:
	pass

## [param butter_time] 为黄油秒数，[param stack] 区分新命中和已结算的快照。返回新期限或零。
func be_butter(butter_time: float = 4.0, stack: ControlSettlement.Stack = ControlSettlement.Stack.REFRESH) -> float:
	if not can_receive_butter() or not is_instance_valid(head_node):
		return 0.0
	var applied: float = ControlSettlement.timed(self, E_TimerType.Butter, butter_time,
		_on_butter_timer_timeout, stack) # 已经更长的黄油不覆盖、不重复计费。
	if applied <= 0.0:
		return 0.0
	on_butter_control()
	if not is_instance_valid(butter_splat):
		butter_splat = SceneRegistry.BUTTER_SPLAT.instantiate()
		add_child(butter_splat)
	butter_splat.visible = true
	butter_splat.global_position = head_node.to_global(Vector2(20, 10))
	update_speed_factor(0.0, E_Influence_Speed_Factor.Butter)
	return applied

## 死亡时停止黄油
func death_stop_butter():
	if is_instance_valid(butter_splat):
		_on_butter_timer_timeout()

## 黄油时间计时器结束
func _on_butter_timer_timeout() -> void:
	update_speed_factor(1.0, E_Influence_Speed_Factor.Butter)
	butter_splat.visible = false
#endregion

## [param timers] 为原生控制的已结算剩余秒数，[param after_freeze] 是冻后减速秒数。
## [param elapsed] 扣除快照等待秒数。恢复不会重置目标韧性。
func restore_timed_controls(timers: Dictionary, after_freeze: float, elapsed: float = 0.0) -> void:
	var types := Character000Base.E_TimerType # 依原生计时器种类重建到期回调。
	var freeze: float = timers.get(types.IceFreeze, 0.0) # 冻结可能在等待入场时自然到期。
	var slow: float = float(timers.get(types.IceDecelerate, 0.0)) - elapsed # 已生效减速由旧时钟继续扣除。
	if freeze > 0.0 and freeze <= elapsed:
		slow = maxf(slow, freeze + after_freeze - elapsed)
	restore_cold_clocks(slow, freeze - elapsed, after_freeze)
	var butter: float = float(timers.get(types.Butter, 0.0)) - elapsed # 过期黄油不重新挂到头部。
	if butter > 0.0:
		be_butter(butter, ControlSettlement.Stack.RESTORE)
	be_stunned(float(timers.get(types.Stun, 0.0)) - elapsed, ControlSettlement.Stack.RESTORE)

#region 僵尸吃大蒜换行
## 净化原生限时冻结、减速、眩晕和黄油；不取消物种位移、入场或换行。
func clear_timed_controls() -> void:
	clear_action_stops()
	clear_cold()
	var stun: Timer=all_timer.get(E_TimerType.Stun) as Timer # 原生眩晕。
	if is_instance_valid(stun):
		_end_stun()
	var butter: Timer=all_timer.get(E_TimerType.Butter) as Timer # 原生黄油糊脸。
	if is_instance_valid(butter):
		butter.stop()
		if is_instance_valid(butter_splat):
			_on_butter_timer_timeout()

## 原版厌恶节点只在真实闭颌时按需创建。
var _garlic_reaction: Node

## 重复闭颌不得重置原版厌恶时钟。
func update_lane_on_eat_garlic():
	if has_garlic_reaction() or is_death or is_queued_for_deletion() or is_hypno or not can_receive_control_effects() or not move_component.can_receive_forced_displacement():
		return
	var game: MainGameManager = Global.main_game # 拒绝展示及非战斗实例。
	if not is_instance_valid(game) or not game.is_ancestor_of(self) or not game.zombie_manager.is_game_running():
		return
	var reaction_script: Script = load("res://scripts/character/zombie/garlic_classic_reaction.gd") # 按需加载。
	_garlic_reaction = reaction_script.new()
	add_child(_garlic_reaction)
	_garlic_reaction.start(self)

## 原版厌恶期间禁止再次啃食。
func has_garlic_reaction() -> bool:
	return is_instance_valid(_garlic_reaction) and _garlic_reaction.active()

## 仅大蒜纵向改道服从其厌恶状态的硬控暂停。
func garlic_motion_paused() -> bool:
	return has_garlic_reaction() and _garlic_reaction.motion_paused()


## 选同类相邻行并更新战场登记。实际位移走移动组件，和击飞的斜坡修正相加。
func update_lane(hold_garlic_gate: bool = false) -> void:
	var game: MainGameManager = Global.main_game # 只在当前战斗的僵尸行内切换。
	if is_death or is_queued_for_deletion() or not is_instance_valid(game) or not game.is_ancestor_of(self):
		return
	if not is_instance_valid(game.zombie_manager) or not is_instance_valid(move_component):
		return
	# 在修改行号和父节点前校验，载具被拒绝位移时也不会留下错误战场登记。
	if not move_component.can_receive_forced_displacement():
		return
	var rows: Array[ZombieRow] = game.zombie_manager.all_zombie_rows # 行索引与战斗登记一致。
	if not game.zombie_manager.is_lane_open(lane):
		return
	var available: Array[int] = [] # 能保持当前陆地或水路状态的相邻行。
	for neighbor: int in [lane - 1, lane + 1]: # 当前行的两侧候选。
		if game.zombie_manager.is_lane_open(neighbor) and rows[neighbor].zombie_row_type == curr_zombie_row_type:
			available.append(neighbor)
	if available.is_empty():
		return
	var next_lane: int = available.pick_random() # 大蒜保留原有随机相邻行选择。
	try_shift_to_lane(next_lane,1.0,ComponentNormBase.E_IsEnableFactor.Garlic,hold_garlic_gate)

## 请求确定的同地形相邻行。[param seconds] 为原生位移时间；[param gate] 负责独立攻击门禁。
## 先接纳位移，再提交行号、管理器信号及父节点，拒绝时不会产生错误登记。
func try_shift_to_lane(next_lane: int, seconds: float = 1.0,
		gate: ComponentNormBase.E_IsEnableFactor = ComponentNormBase.E_IsEnableFactor.LaneShift,
		hold_gate: bool = false) -> bool:
	var game: MainGameManager = Global.main_game # 仅操作本实体所属的真实战场。
	if is_death or is_queued_for_deletion() or not is_instance_valid(game) or not game.is_ancestor_of(self) or not is_instance_valid(game.zombie_manager) or not is_instance_valid(move_component) or not is_instance_valid(attack_component):
		return false
	if abs(next_lane-lane)!=1 or not game.zombie_manager.is_lane_open(lane) or not game.zombie_manager.is_lane_open(next_lane) or not move_component.can_receive_forced_displacement() or not is_finite(seconds) or seconds<=0.0:
		return false
	if gate==ComponentNormBase.E_IsEnableFactor.LaneShift and (has_garlic_reaction() or move_component.has_lane_shift()):
		return false
	var rows: Array[ZombieRow] = game.zombie_manager.all_zombie_rows # 与原生索引及渲染行一致。
	var next_row: ZombieRow = rows[next_lane]
	if next_row.zombie_row_type!=curr_zombie_row_type:
		return false
	var row_offset: float = next_row.zombie_create_position.global_position.y-rows[lane].zombie_create_position.global_position.y
	if is_zero_approx(row_offset):
		return false
	attack_component.disable_component(gate)
	var finish: Callable = Callable() if hold_gate else attack_component.enable_component.bind(gate)
	if not move_component.apply_forced_displacement(Vector2(0.0,row_offset),seconds,0.0,finish):
		if finish.is_valid():
			finish.call()
		return false
	lane=next_lane
	signal_lane_update.emit()
	_reparent_with_action_timers(next_row)
	return true

## [param next_row] 为已验证的新行；可逆换父节点时保留动作计时器进度和手动暂停意图。
## SpeedTimer 的真正离树仍会停止；这里只恢复本次换行前实际在运行的计时器。
func _reparent_with_action_timers(next_row: ZombieRow) -> void:
	var saved: Array[Dictionary] = [] # 原生引信和攻击冷却使用正常倍率下的剩余动作秒数。
	for node: Node in find_children("*", "Timer", true, false): # 只收集 SpeedTimer，不改变普通场景计时器。
		var timer: SpeedTimer = node as SpeedTimer # 普通 Timer 不会执行自定义离树 stop。
		if timer != null and not timer.is_stopped():
			saved.append({"timer": timer, "remaining": timer.get_base_time_left(),
				"period": timer.base_wait_time, "paused": timer.manual_paused})
	# 物理重挂会注销再注册水域碰撞；保持已发布水态，待真实重叠更新后统一提交。
	var water: WaterContactArea = swim_box_component.water_contact_area if is_instance_valid(swim_box_component) else null
	if is_instance_valid(water):
		water.begin_relocation()
	is_changing_lane = true
	reparent(next_row)
	is_changing_lane = false
	if is_instance_valid(water):
		water.end_relocation()
	for entry: Dictionary in saved: # 只恢复这次换行亲自暂停的任务，已经停止的动作不重启。
		var timer: SpeedTimer = entry["timer"] as SpeedTimer # 原节点仍属于本角色，不重建计时器。
		if not is_instance_valid(timer) or not timer.is_inside_tree() or is_death:
			continue
		var component: Node = timer.get_parent() # 迁移期间已禁用的攻击或爆炸组件不可被恢复计时重新启动。
		var disabled := false # 只尊重真实组件禁用，不把计时器自身的手动暂停误当作停止。
		while is_instance_valid(component) and component != self:
			if component is ComponentNormBase and not (component as ComponentNormBase).is_enabling:
				disabled = true
				break
			component = component.get_parent()
		if disabled:
			continue
		var remaining: float = float(entry["remaining"]) # 到期任务不以零秒错误重启整个周期。
		if remaining > 0.0:
			timer.manual_paused = bool(entry["paused"])
			timer.start_scaled(remaining)
			timer.base_wait_time = float(entry["period"])

#endregion


#region 梯子
## 梯子检测到僵尸时,僵尸爬过梯子
func start_climbing_ladder():
	move_component.start_ladder()

#endregion

#region 特殊场景状态
## 小僵尸大麻烦
func update_mini_zombie():
	random_speed_range *= 2
	## 舞王僵尸会改变符号,所有这么写
	scale = Vector2(
		0.5 * sign(scale.x),
		0.5 * sign(scale.y)
	)
	hp_component = hp_component as HpComponentZombie
	hp_component.update_mini_zombie_hp()
	hp_stage_change_component.update_mini_zombie_hp_stage_change()
	hurt_box_component.scale *= 2

#endregion

func can_receive_hypnosis() -> bool:
	return super() and not retiring_from_battle \
		and curr_be_attack_status != E_BeAttackStatusZombie.IsDraggedUnder

func _on_hypnotized() -> void:
	move_component.update_previous_ground_global_x()
	move_component._walking_start()

func combat_target_active() -> bool:
	return super() and not retiring_from_battle
