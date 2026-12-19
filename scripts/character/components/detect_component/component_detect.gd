extends ComponentNormBase
## 攻击射线检测组件,根据owner自动选择敌人层
class_name DetectComponent

const Relations = preload("res://scripts/battle/combat_relations.gd")
const ActiveQuery = preload("res://scripts/battle/plant_target_query.gd")
const ActivePolicy = preload("res://scripts/battle/plant_active_target_policy.gd")
## 主动武器声明实际可达范围；接触、道具与其他特殊检测保持原生碰撞。
@export_enum("Physical", "Lane Forward", "Neighbor Forward", "Field", "Lane Both") var active_scope: int = 0
## 负数代表整个可见攻击行；短程武器声明真实世界射程。
@export var active_reach: float = -1.0
@export var active_prefer_air: bool = false
## Optional weapon-specific reachability, shared by the gate and target selection.
var active_candidate_filter: Callable
## 原生固定直射武器实际弹口；非投射范围保留植株根节点基准。
var active_linear_muzzles: Array[Marker2D] = []
## 原生弹体实际受击半径，用于出生接触与射程宽相。
var active_linear_radius: float = 0.0
## 独立主动载荷的开火资格；不扩大原生弹体或持续脉冲的伤害候选。
var _active_extensions: Dictionary[int, Callable] = {}
var _active_left: float = 0.0
var _reported_target: int = -1
var _reported_state: int = -1

## 每帧判断是否检测当前敌人
## 敌人进入\离开\状态变化时检测
## 敌人进入时连接状态变化函数，离开时不断开
## **植物和僵尸通用**
#region 检测层以及对应的值
## 层类型
enum E_LayType{
	PlantEnemy,		## 植物的敌人
	ZombieEnemy,	## 僵尸的敌人
	Item,			## 道具
}
## 可以检测的道具
enum E_ItemType{
	Brain = 1,	## 脑子（我是僵尸模式）
	Pot = 2,	## 罐子
	Other = 4,	## 占位
}

## 层类型对应的值（检测）
const C_LayTypeValueDetection:Dictionary[E_LayType, int]={
	E_LayType.PlantEnemy:4,		## 僵尸
	E_LayType.ZombieEnemy:2+32,	## 植物+魅惑僵尸
	E_LayType.Item:2048,		## 道具
}
## 攻击中的僵尸状态
const C_AttackZombieDetection:= 16
## 层类型对应的值（真实）
const C_LayTypeValueReal:Dictionary[E_LayType, int]={
	E_LayType.PlantEnemy:512,		## 僵尸
	E_LayType.ZombieEnemy:256+1024,	## 植物+魅惑僵尸
	E_LayType.Item:4096,			## 道具
}
#endregion

## 是否使用行属性进行攻击判断
@export var is_lane:=true
## 检测组件是否为检测层(否时为检测真实层,杨桃)
@export var is_dectection := true
## 是否检测攻击中的僵尸
@export var is_detect_attack:=false
## 只对活体植物触发的接触攻击可跳过独立的友方屏障。
@export var detect_friendly_barriers := true
## 只有物理接触型碾压器会检查藏匿植物，主动攻击保持默认筛选。
var detects_hidden_plant_contacts: bool = false
@export_group("可检测道具")
## 是否检测脑子
@export_flags("1 脑子", "2 罐子", "4 占位") var is_detect_items:int = 0
## 检测到的道具
var brain:BrainOnZombieMode
## 罐子
var pot:ScaryPot

## 当前检测层
var curr_collision_lay:int = 0
## 更新当前检测层，同时改所有的检测节点的检测层
## curr_character[int]: 当前角色，用于判断敌人类型，1:植物的敌人，2:僵尸的敌人, 3:两者都有
func update_curr_collision_lay(curr_character:int, defer_physics: bool = false):
	## 如果检测层面
	if is_dectection:
		_set_curr_collision_lay_value(curr_character, C_LayTypeValueDetection)

		if is_detect_attack:
			curr_collision_lay |= C_AttackZombieDetection
	else:
		_set_curr_collision_lay_value(curr_character, C_LayTypeValueReal)

	## 更新所有检测区域的敌人mask层
	for node in get_children():
		if node is Area2D:
			var area_2d = node as Area2D
			if defer_physics:
				area_2d.set_deferred("collision_mask", curr_collision_lay)
			else:
				area_2d.collision_mask = curr_collision_lay
## 设置当前检测层
## curr_character[int]: 当前角色，用于判断敌人类型，1:植物的敌人，2:僵尸的敌人, 3:两者都有
## lay_type_value[Dictionary]: 检测层面\真实层面对应的检测层数值
func _set_curr_collision_lay_value(curr_character:int, lay_type_value:Dictionary[E_LayType, int]):
	curr_collision_lay = 0
	if curr_character & 1:
		curr_collision_lay |= lay_type_value[E_LayType.PlantEnemy]
	if curr_character & 2:
		curr_collision_lay |= lay_type_value[E_LayType.ZombieEnemy]
	## 检测道具
	if is_detect_items != 0 and not (owner is Zombie000Base and owner.is_hypno):
		curr_collision_lay |= lay_type_value[E_LayType.Item]

## 是否仍将架梯格视为攻击目标；不可爬梯的僵尸和非僵尸查询保留原规则。
var is_attack_ladder_plant:=true

## 检测到的敌人
## (不能攻击是因为敌人状态不在攻击状态中，连接状态变化信号)
## 检测到的可以被攻击的一个敌人,给特殊植物\僵尸\抛物线子弹使用
var enemy_can_be_attacked :Character000Base = null
## 转职额外监听的战场检测器。普通射线继续按照原配置工作。
var _homing_field: DetectComponent
## 本探测器额外接受的全场目标状态，零表示未安装跟踪转职。
var _homing_state: int = 0
## 当局共享的地面跟踪候选，按重叠顺序缓存。
var _homing_ground: Array[Character000Base] = []
## 当局共享的空中跟踪候选，与地面缓存同步更新。
var _homing_air: Array[Character000Base] = []
## 区域或状态变化后才重建候选；实际查询仍复核存活和受击资格。
var _homing_dirty: bool = true
## 是否需要判断检测敌人
var need_judge := false:
	set(value):
		need_judge = value
		if value:
			_homing_dirty = true
		# 仅重叠或目标状态产生变化时唤醒更新，保留在渲染帧末前的合并判断。
		set_process(value and is_enabling)

## 检测区域列表
var all_ray_area:Array[Area2D]
## 原生监视声明仅在真正消费重叠集合时恢复。
var _native_monitoring: Array[bool] = []
## 检测区域的方向,部分植物发射子弹使用
var ray_area_direction:Array[Vector2]
@export_group("可以攻击的敌人状态")
## 可以攻击的敌人状态
@export_flags("1 正常", "2 悬浮", "4 地刺", "8 低矮") var can_attack_plant_status:int = 9
@export_flags("1 正常", "2 跳跃", "4 水下", "8 空中", "16 地下") var can_attack_zombie_status:int = 1

## 外部需要的组件（攻击行为组件）连接该信号
## 检测到可攻击敌人，可以攻击信号
signal signal_can_attack
## 无可攻击敌人，取消攻击信号
signal signal_not_can_attack

## 仅物种原生接触契约声明；普通关卡保持原来的射线通知。
enum PhaseContactMode { NONE, PULSE, TRIGGER, PREPARED_ACTION }
var _phase_contact_mode: PhaseContactMode = PhaseContactMode.NONE
var _phase_target_action: PhaseTargetAction
## 独立接触通知不含目标引用，也不发主动锁敌信号。
signal signal_phase_contact
## 无目标攻击准备状态不是索敌结果；原有目标信号不承担此职责。
signal signal_phase_preparation_changed(value: bool)

func configure_phase_contact(mode: PhaseContactMode, action: PhaseTargetAction = null) -> void:
	if owner is Plant000Base and is_instance_valid(owner.battle_phase_policy):
		_phase_contact_mode = mode
		_phase_target_action = action
		if not owner.battle_phase_policy.permissions_changed.is_connected(refresh_phase_detection):
			owner.battle_phase_policy.permissions_changed.connect(refresh_phase_detection)
		_sync_monitoring_mode()
		refresh_phase_detection()

func refresh_phase_detection() -> void:
	_reported_target = -1
	enemy_can_be_attacked = null
	need_judge = true

## 查询真实接触而不持久化锁定；沿用原生阵营、行、受击及物种触发资格。
func phase_contact_targets() -> Array[Character000Base]:
	if not is_enabling or not owner is Plant000Base or not is_instance_valid(owner.battle_phase_policy) \
			or _phase_contact_mode == PhaseContactMode.NONE or not owner.battle_phase_policy.allows_contact_execution(owner):
		return []
	if _phase_contact_mode == PhaseContactMode.PREPARED_ACTION and (not is_instance_valid(_phase_target_action) or not _phase_target_action.execution_open()):
		return []
	return _collect_candidates(true)

func _ready() -> void:
	set_process(need_judge and is_enabling)
	set_physics_process(is_enabling and uses_active_scope())
	if owner is Plant000Base:
		update_curr_collision_lay(1)
		owner.combat_lane_changed.connect(_on_combat_lane_changed)
	elif owner is Zombie000Base:
		owner.register_faction_participant(self)
		update_curr_collision_lay(1 if owner.is_hypno else 2)
	elif owner is MainGameManager:
		update_curr_collision_lay(1)
	else:
		printerr("组件owner不是植物或者僵尸基类角色")

	## 连接所有子节点（area2d）的信号[三线、杨桃等有多个射线area2d]
	for i:int in range(get_child_count()):
		var area_2d:Area2D = get_child(i)
		area_2d.area_entered.connect(_on_area_2d_area_entered)
		area_2d.area_exited.connect(_on_area_2d_area_exited)
		all_ray_area.append(area_2d)
		_native_monitoring.append(area_2d.monitoring)
		ray_area_direction.append(Vector2(cos(area_2d.rotation), sin(area_2d.rotation)))
	_sync_monitoring_mode()

	## 如果是角色类型(世界有一个全局检测组件,用于追踪型子弹检查敌人)
	if owner is Character000Base and owner.lane == -1 and owner.character_init_type == Character000Base.E_CharacterInitType.IsNorm:
		printerr(owner.name + "lane == -1且为正常出战初始化类型")

## 索敌名册与真实接触互斥使用检测区域；原生射线方向与形状仍可被实际弹体或接触计划读取。
func _sync_monitoring_mode() -> void:
	var physical: bool = not uses_active_scope() or _phase_contact_mode != PhaseContactMode.NONE
	for index: int in all_ray_area.size():
		var area: Area2D = all_ray_area[index]
		if is_instance_valid(area):
			area.set_deferred("monitoring",physical and _native_monitoring[index])

## 共享名册的主动武器不依赖重叠事件。每 0.05 游戏秒复查，换行/启用亦立即刷新。
func _physics_process(delta: float) -> void:
	if not is_enabling or not uses_active_scope() or _phase_contact_mode != PhaseContactMode.NONE:
		return
	_active_left -= delta
	if _active_left <= 0.0:
		_active_left = 0.05
		judge_is_have_enemy()

func _process(_delta):
	if need_judge and is_enabling:
		need_judge = false
		judge_is_have_enemy()

## 启用组件
func enable_component(is_enable_factor:E_IsEnableFactor):
	super(is_enable_factor)
	if is_enabling:
		_reported_target = -1
		_active_left = 0.0
		set_physics_process(uses_active_scope())
		need_judge = true

## 禁用组件
func disable_component(is_enable_factor:E_IsEnableFactor):
	super(is_enable_factor)
	set_physics_process(false)
	_reported_target = -1
	enemy_can_be_attacked = null
	signal_not_can_attack.emit()
	need_judge = false

#region 敌人进入、离开或状态更新（植物：梯子状态、僵尸：状态）
## 敌人进入当前区域，若为同一行，当前帧进行判断是否可以攻击
func _on_area_2d_area_entered(area: Area2D) -> void:
	if uses_active_scope() and _phase_contact_mode == PhaseContactMode.NONE:
		return # 名册索敌不订阅每个历史重叠对象。
	var enemy = area.owner
	# 道具仍由后续查询处理，不读取非角色节点的行属性。
	if not enemy is Character000Base:
		need_judge = true
		return
	if is_lane and not (enemy is ZB000Base or enemy is FriendlyBattleBarrier) and owner.lane != enemy.lane \
			and not (enemy is Zombie000Base and (enemy as Zombie000Base).covers_attack_lane(owner.lane)):
		var game: MainGameManager = Global.main_game # 静态棋盘仍在物理入区时过滤异行角色。
		if not is_instance_valid(game) or game.board == null or not game.board.uses_projected_combat_lanes():
			return
	# 浮台可能在双方仍重叠时跨行。订阅后仍由选敌查询复核实际同行资格。
	if is_lane and enemy is Plant000Base and not enemy.combat_lane_changed.is_connected(_on_combat_lane_changed):
		enemy.combat_lane_changed.connect(_on_combat_lane_changed)
	if enemy is ZB000Base:
		if not enemy.signal_status_update.is_connected(_on_enemy_boss_status_update):
			enemy.signal_status_update.connect(_on_enemy_boss_status_update)
	elif enemy is Plant000Base:
		if not enemy.signal_ladder_update.is_connected(_on_enemy_plant_ladder_update.bind(enemy)):
			enemy.signal_ladder_update.connect(_on_enemy_plant_ladder_update.bind(enemy))
		if owner is Zombie000Base:
			_watch_plant_freeze(enemy)
	elif enemy is Zombie000Base:
		if not enemy.signal_character_be_hypno.is_connected(_on_enemy_faction_changed):
			enemy.signal_character_be_hypno.connect(_on_enemy_faction_changed)
		if not enemy.signal_status_update.is_connected(_on_enemy_zombie_status_update.bind(enemy)):
			enemy.signal_status_update.connect(_on_enemy_zombie_status_update.bind(enemy))
		if not enemy.signal_lane_update.is_connected(_on_enemy_zombie_lane_update.bind(enemy)):
			enemy.signal_lane_update.connect(_on_enemy_zombie_lane_update.bind(enemy))
	# 使用具名回调去重；多个区域重叠同一角色时也只订阅一次。
	if not enemy.signal_character_death.is_connected(_on_enemy_target_removed):
		enemy.signal_character_death.connect(_on_enemy_target_removed)
	if not enemy.tree_exiting.is_connected(_on_enemy_target_removed):
		enemy.tree_exiting.connect(_on_enemy_target_removed)
	need_judge = true


## 平台换行可能先于下次物理进出通知，重新检查已有重叠。
func _on_combat_lane_changed() -> void:
	need_judge = true

## 状态变化只标记重查；受击框实际启停产生的进入/退出事件仍会再次刷新重叠结果。
func _on_enemy_boss_status_update() -> void:
	need_judge = true


## 死亡或移除后重新选取目标，不能把旧的敌人引用继续用于攻击。
func _on_enemy_target_removed() -> void:
	need_judge = true

func _on_enemy_faction_changed() -> void:
	if is_instance_valid(enemy_can_be_attacked) and owner is Character000Base \
			and not Relations.can_target(owner, enemy_can_be_attacked):
		enemy_can_be_attacked = null
		signal_not_can_attack.emit()
	need_judge = true

## 敌人离开当前射线检测区域
@warning_ignore("unused_parameter")
func _on_area_2d_area_exited(area: Area2D) -> void:
	if not uses_active_scope() or _phase_contact_mode != PhaseContactMode.NONE:
		need_judge = true

## 搭梯立即撤销已失效的目标；拆梯及其他候选仍由正常事件合并查询处理。
func _on_enemy_plant_ladder_update(_plant: Plant000Base) -> void:
	if is_instance_valid(enemy_can_be_attacked) and enemy_can_be_attacked is Plant000Base \
			and _is_bypassed_ladder_plant(enemy_can_be_attacked):
		enemy_can_be_attacked = null
		signal_not_can_attack.emit()
	need_judge = true

## 越障只取决于僵尸原生能力和当前梯子是否可通行，不读取等阶或受击配置。
func _is_bypassed_ladder_plant(plant: Plant000Base) -> bool:
	if is_attack_ladder_plant or not is_instance_valid(plant.plant_cell):
		return false
	var ladder: Ladder = plant.plant_cell.ladder
	return is_instance_valid(ladder) and ladder.allows_passage()

## 订阅 [param plant] 的冻结变化；同格保护层即使由另一株的重叠选中，也要能刷新目标。
func _watch_plant_freeze(plant: Plant000Base) -> void:
	if not plant.signal_cold_frozen_changed.is_connected(_on_enemy_plant_frozen_changed):
		plant.signal_cold_frozen_changed.connect(_on_enemy_plant_frozen_changed)

## 立即丢弃冻结目标，防止下一次伤害或咬合帧使用旧引用；重叠结果仍由合并查询更新。
func _on_enemy_plant_frozen_changed() -> void:
	if is_instance_valid(enemy_can_be_attacked) and enemy_can_be_attacked is Plant000Base \
			and enemy_can_be_attacked.is_cold_frozen():
		enemy_can_be_attacked = null
	need_judge = true

## 僵尸敌人状态变化时函数，与状态变化信号连接
@warning_ignore("unused_parameter")
func _on_enemy_zombie_status_update(zombie:Zombie000Base):
	need_judge = true

## 僵尸敌人行变化时函数，与行变化信号连接
@warning_ignore("unused_parameter")
func _on_enemy_zombie_lane_update(zombie:Zombie000Base):
	need_judge = true
#endregion

## 正式战场身份。展示角色、离树角色及道具模式保留原有物理检测。
func _query_game() -> MainGameManager:
	return ActivePolicy.game_for(self)

func uses_active_scope() -> bool:
	return owner is MainGameManager or (active_scope != ActiveQuery.Scope.PHYSICAL \
		and is_detect_items == 0 and owner is Plant000Base \
		and owner.character_init_type == Character000Base.E_CharacterInitType.IsNorm)

## 转职安装范围与原生配置共用；不再用关闭目标门禁模拟扩展范围。
func configure_active_scope(scope: int, reach: float = -1.0, filter: Callable = Callable()) -> void:
	active_scope = scope
	active_reach = reach
	active_candidate_filter = filter
	_active_left = 0.0
	_reported_target = -1
	if is_inside_tree():
		_sync_monitoring_mode()
		set_physics_process(is_enabling and uses_active_scope())
		need_judge = true

## 指定行、方向和状态的同一查询入口；供齐射、投手及双头武器实际选敌。
func active_lane_targets(row: int, direction: float = 1.0, states: int = -1,
		first_only: bool = false) -> Array[Character000Base]:
	return ActivePolicy.lane_targets(self, row, direction, states, first_only)

func active_candidates(first_only: bool = false, states: int = -1) -> Array[Character000Base]:
	if not is_enabling and owner is Plant000Base:
		return []
	return ActivePolicy.collect(self, first_only, states)

## 每个实际载荷只登记一个来源，撤销时不影响其他转职或共生来源。
func set_active_extension(source_id: int, provider: Callable) -> void:
	if provider.is_valid():
		if _active_extensions.get(source_id, Callable()) == provider:
			return
		_active_extensions[source_id] = provider
	elif not _active_extensions.erase(source_id):
		return
	_reported_target = -1
	_active_left = 0.0
	need_judge = true

## 先查原生攻击范围，再询问额外可达路径。额外路线不能污染主弹的命中范围。
func first_active_target(states: int = -1) -> Character000Base:
	var mask: int = can_attack_zombie_status if states < 0 else states & can_attack_zombie_status
	if not is_enabling or mask == 0 or (owner is Character000Base and not owner.phase_allows_aim()):
		return null
	var candidates: Array[Character000Base] = active_candidates(true, mask)
	if not candidates.is_empty():
		return candidates[0]
	for provider: Callable in _active_extensions.values():
		if not provider.is_valid():
			continue
		var candidate: Variant = provider.call(mask)
		if is_instance_valid(candidate) and ActiveQuery.eligible(candidate, mask):
			return candidate
	return null

## 更新布尔开火许可；状态、目标身份变化才通知，避免重复重置攻击时钟。
func _publish_active_target() -> bool:
	var target: Character000Base
	if is_instance_valid(_homing_field):
		target = _homing_field.find_homing_target(_homing_state)
	if target == null and active_prefer_air:
		target = first_active_target(Zombie000Base.E_BeAttackStatusZombie.IsSky)
	if target == null:
		target = first_active_target()
	return _report_active_target(target)

func _report_active_target(target: Character000Base) -> bool:
	enemy_can_be_attacked = target
	var id: int = target.get_instance_id() if target != null else 0
	var state: int = target.curr_be_attack_status if target is Zombie000Base else 0
	if id != _reported_target or state != _reported_state:
		_reported_target = id
		_reported_state = state
		if target != null:
			signal_can_attack.emit()
		else:
			signal_not_can_attack.emit()
	return target != null

#region 检测是否有敌人\道具
## 优先检查转职额外开放的全场目标，再按原射线顺序收集可攻击的角色或道具。
func judge_is_have_enemy() -> bool:
	if not is_enabling:
		return false
	if _phase_contact_mode != PhaseContactMode.NONE:
		enemy_can_be_attacked = null
		if _phase_contact_mode == PhaseContactMode.PULSE:
			var producing: bool = is_enabling and owner.battle_phase_policy.allows_unbound_actor_charge(owner)
			signal_phase_preparation_changed.emit(producing)
			return false
		if _phase_contact_mode == PhaseContactMode.TRIGGER and not phase_contact_targets().is_empty():
			signal_phase_contact.emit()
		return false # 接触执行不报告主动索敌成功。
	if owner is Character000Base and not owner.phase_allows_aim():
		if uses_active_scope():
			return _report_active_target(null)
		enemy_can_be_attacked = null
		signal_not_can_attack.emit()
		return false
	if uses_active_scope():
		return _publish_active_target()
	if is_instance_valid(_homing_field):
		var target: Character000Base = _homing_field.find_homing_target(_homing_state) # 全场候选和本地射线共用原生开火信号。
		if target != null:
			enemy_can_be_attacked = target
			signal_can_attack.emit()
			return true
	var areas: Array[Area2D] = [] # 同一组候选供屏障优先筛选和普通目标遍历使用。
	for ray: Area2D in all_ray_area: # 射线顺序决定同优先级目标的遍历次序。
		# 物理射线只有启用监测才拥有有效重叠集合；关闭的原生射线不参与查询。
		if ray.monitoring:
			areas.append_array(ray.get_overlapping_areas())
	return judge_enemy_in_areas(areas)

## 从 [param areas] 的重叠结果中选取可攻击的角色或道具，更新目标并发射检测信号。
## 同时适用于监听区域及即时物理查询；返回是否选中目标。
func judge_enemy_in_areas(areas: Array[Area2D]) -> bool:
	brain = null
	pot = null
	if owner is Character000Base and not owner.phase_allows_aim():
		enemy_can_be_attacked = null
		return false
	if detect_friendly_barriers and owner is Zombie000Base and get_tree().has_group(FriendlyBattleBarrier.GROUP):
		for area: Area2D in areas: # 屏障贴到植物时，重叠范围内的地面攻击仍优先交给屏障。
			if area.owner is FriendlyBattleBarrier and _on_detect_character(area.owner):
				signal_can_attack.emit()
				return true
	for area: Area2D in areas: # 其余重叠按原顺序检查角色及道具资格。
		if area.owner is Character000Base:
			if _on_detect_character(area.owner):
				signal_can_attack.emit()
				return true
		elif area.owner is MainGameItemBase:
			if _on_detect_main_game_item(area.owner):
				signal_can_attack.emit()
				return true
	enemy_can_be_attacked = null
	signal_not_can_attack.emit()
	return false

## 当检测到道具
func _on_detect_main_game_item(curr_main_game_item:MainGameItemBase)->bool:
	if owner is Zombie000Base and owner.is_hypno:
		return false
	## 可以检测罐子 并且 检测到罐子
	if is_detect_items & E_ItemType.Pot and curr_main_game_item is ScaryPot:
		print("检测到罐子")
		pot = curr_main_game_item
		return true
	## 可以检测脑子 并且 检测到脑子
	elif is_detect_items & E_ItemType.Brain and curr_main_game_item is BrainOnZombieMode:
		print("检测到脑子")
		brain = curr_main_game_item
		return true
	else:
		#print("未检测到道具")
		return false

## 当检测到角色
func _on_detect_character(enemy:Character000Base) -> bool:
	## 如果角色可以被攻击，更新当前可以被攻击的角色
	if _judge_enemy_is_can_be_attack(enemy):
		if enemy is Plant000Base:
			enemy_can_be_attacked = get_first_be_hit_plant_in_cell(enemy, owner is Zombie000Base)
		elif enemy is Zombie000Base or enemy is ZB000Base or enemy is EnemyStructureBase or enemy is FriendlyBattleBarrier:
			enemy_can_be_attacked = enemy
		if not is_instance_valid(enemy_can_be_attacked):
			return false
		if enemy_can_be_attacked is Zombie000Base and not enemy_can_be_attacked.signal_character_be_hypno.is_connected(_on_enemy_faction_changed):
			enemy_can_be_attacked.signal_character_be_hypno.connect(_on_enemy_faction_changed)
		if not enemy_can_be_attacked.signal_character_death.is_connected(_on_enemy_target_removed):
			enemy_can_be_attacked.signal_character_death.connect(_on_enemy_target_removed)
		return true
	else:
		return false

## [param plant] 是实际碰撞植物；壳与普通层仍优先，伴生在承托层之前受击。
## [param skip_frozen] 用于僵尸接触索敌，雪球瞄准仍能查询具有拦截资格的冰封层。
func get_first_be_hit_plant_in_cell(plant: Plant000Base, skip_frozen: bool = false) -> Plant000Base:
	if not is_instance_valid(plant) or not is_instance_valid(plant.plant_cell):
		return null
	var cell: PlantCell = plant.plant_cell # 读取当前格子，不缓存已经移除的目标。
	for slot: CharacterRegistry.PlacePlantInCell in [CharacterRegistry.PlacePlantInCell.Shell,
			CharacterRegistry.PlacePlantInCell.Norm, CharacterRegistry.PlacePlantInCell.Imitater]: # 保留既有前排优先级。
		var candidate: Variant = cell.plant_in_cell.get(slot) # 模仿者槽可能不存在，必须使用安全查询。
		if _can_hit_plant_layer(candidate, skip_frozen):
			return candidate as Plant000Base
	var accept_companion: Callable = _can_hit_companion.bind(skip_frozen) # 伴生沿用正常占位的主动攻击资格。
	var companion: Plant000Base = cell.first_companion_plant(accept_companion) # 不占位植物仍可被普通僵尸啃食。
	if companion != null:
		return companion
	var support: Variant = cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Down) # 前排为空才攻击承托。
	if _can_hit_plant_layer(support, skip_frozen):
		return support as Plant000Base
	var floating: Variant = cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Float) # 保留悬浮状态资格。
	if (can_attack_plant_status & 2) and _can_hit_plant_layer(floating, skip_frozen):
		return floating as Plant000Base
	return null

## [param candidate] 是当前种植层的引用，可不存在；[param skip_frozen] 控制接触攻击的冻结过滤。
func _can_hit_plant_layer(candidate: Variant, skip_frozen: bool) -> bool:
	return is_instance_valid(candidate) and not candidate.is_death and not candidate.is_queued_for_deletion() \
		and _can_focus_plant(candidate) and (not skip_frozen or _is_unfrozen_plant(candidate))

## 为 [param plant] 区分主动索敌与沿路接触；非敌方查询可照常读取植物。
func _can_focus_plant(plant: Plant000Base) -> bool:
	return not plant.battle_hidden_from_zombies or detects_hidden_plant_contacts \
		or not (owner is Zombie000Base or owner is ZB000Base)

## [param plant] 为正式伴生候选，[param skip_frozen] 为现有的啃食冻结规则。
func _can_hit_companion(plant: Plant000Base, skip_frozen: bool) -> bool:
	return _can_focus_plant(plant) and (not skip_frozen or _is_unfrozen_plant(plant))

## 订阅已经进入索敌范围的 [param plant]，返回该层是否未冻结。
func _is_unfrozen_plant(plant: Plant000Base) -> bool:
	_watch_plant_freeze(plant)
	return not plant.is_cold_frozen()

## 判断敌人状态是否可以被攻击
func _judge_enemy_is_can_be_attack(enemy:Character000Base)->bool:
	if owner is Character000Base and not owner.phase_allows_aim():
		return false
	return _matches_candidate(enemy)

## 纯受击与物种几何资格，和主动索敌许可分开；接触读取不写目标缓存。
func _matches_candidate(enemy: Character000Base) -> bool:
	if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or enemy.is_death or not enemy.phase_allows_hit():
		return false
	if owner is Character000Base and not Relations.can_target(owner, enemy):
		return false
	if is_instance_valid(_homing_field) and not matches_homing_target(enemy, can_attack_zombie_status):
		return false # 转职回退到原生射线时仍核对当前阵营与受击资格。
	if enemy is FriendlyBattleBarrier:
		return detect_friendly_barriers and owner is Zombie000Base and enemy.can_intercept(owner) \
			and (can_attack_plant_status & Plant000Base.E_BeAttackStatusPlant.IsNorm) != 0
	# 魅惑僵尸跳过僵王。其余攻击者由受击组件读取僵王的受击窗口和入屏状态。
	if enemy is ZB000Base:
		return not (owner is Zombie000Base and owner.is_hypno) \
			and enemy.character_init_type == Character000Base.E_CharacterInitType.IsNorm \
			and is_instance_valid(enemy.hurt_box_component) and enemy.hurt_box_component.can_be_hit() \
			and (can_attack_zombie_status & Zombie000Base.E_BeAttackStatusZombie.IsNorm) != 0
	## 先判断行属性
	if is_lane and owner.lane != enemy.lane \
			and not (enemy is Zombie000Base and (enemy as Zombie000Base).covers_attack_lane(owner.lane)):
		return false
	if enemy is EnemyStructureBase:
		return enemy.hurt_box_component.is_enabling \
			and (can_attack_zombie_status & Zombie000Base.E_BeAttackStatusZombie.IsNorm) != 0
	## 如果敌人为植物
	if enemy is Plant000Base:
		if _is_bypassed_ladder_plant(enemy):
			return false
		return _can_focus_plant(enemy) and (enemy.curr_be_attack_status & can_attack_plant_status) != 0 \
			and (not owner is Zombie000Base or not enemy.is_cold_frozen())

	elif enemy is Zombie000Base:
		return (enemy.curr_be_attack_status & can_attack_zombie_status) != 0 \
			and is_instance_valid(enemy.hurt_box_component) and enemy.hurt_box_component.can_be_hit()

	## 其余东西
	else:
		#print("检测到非角色类敌人")
		return false

#endregion

#region 检测组件提供的通用方法
## 已承诺动作按原生最前目标顺序取瞬时接触，不写入任何持久目标引用。
func first_phase_contact() -> Character000Base:
	var best: Character000Base = null
	for candidate: Character000Base in phase_contact_targets():
		if best == null or candidate.hurt_box_component.global_position.x < best.hurt_box_component.global_position.x:
			best = candidate
	return best

## 更新可攻击敌人为第一个敌人(最前面的敌人),投手类使用
func update_first_enemy()->Character000Base:
	if uses_active_scope():
		var best: Character000Base
		for candidate: Character000Base in active_candidates():
			if best == null or candidate.hurt_box_component.global_position.x < best.hurt_box_component.global_position.x:
				best = candidate
		return best
	enemy_can_be_attacked = null
	for ray_area in all_ray_area:
		if not ray_area.monitoring:
			continue
		var all_enemy_area = ray_area.get_overlapping_areas()
		for enemy_area in all_enemy_area:
			var enemy := enemy_area.owner as Character000Base
			## 如果敌人可以被攻击
			if _judge_enemy_is_can_be_attack(enemy):
				if is_instance_valid(enemy_can_be_attacked):
					# 博士根节点可远离受击框，排序统一依据实际受击组件的位置。
					if enemy_can_be_attacked.hurt_box_component.global_position.x > enemy.hurt_box_component.global_position.x:
						enemy_can_be_attacked = enemy
				else:
					enemy_can_be_attacked = enemy
	#print(enemy_can_be_attacked.global_position.x, enemy_can_be_attacked.name)
	return enemy_can_be_attacked


## 按受击框遍历顺序返回可攻击的角色。同一角色只收录第一次通过资格检查的结果。
func get_all_enemy_can_be_attacked()->Array[Character000Base]:
	if owner is Character000Base and not owner.phase_allows_aim():
		return []
	if uses_active_scope():
		return active_candidates()
	return _collect_candidates(false)

## [param contact] 仅供已声明且被许可的物理接触查询，仍经原生物种资格。
func _collect_candidates(contact: bool) -> Array[Character000Base]:
	var all_enemy_can_be_attacked: Array[Character000Base] = [] # 按原遍历顺序收录。
	var seen: Dictionary[int, bool] = {} # 不必对每个受击框重复线性搜索输出数组。
	for ray_area: Area2D in all_ray_area: # 每条射线使用自己的当前重叠集合。
		if not ray_area.monitoring:
			continue
		for enemy_area: Area2D in ray_area.get_overlapping_areas(): # 同一角色可能由多个受击框命中。
			var enemy := enemy_area.owner as Character000Base # 道具没有角色受击资格。
			# 保持各检测组件逐受击框的资格判断及其状态更新，例如倭瓜的锁定。
			if not is_instance_valid(enemy) \
					or not (_matches_candidate(enemy) if contact else _judge_enemy_is_can_be_attack(enemy)):
				continue
			var id: int = enemy.get_instance_id() # 用同一角色实例的身份去重。
			if not seen.has(id):
				seen[id] = true
				all_enemy_can_be_attacked.append(enemy)
	return all_enemy_can_be_attacked

#endregion

#region 被魅惑
## 僵尸被魅惑
func apply_owner_faction() -> void:
	update_curr_collision_lay(1 if owner.is_hypno else 2, true)
	enemy_can_be_attacked = null
	brain = null
	pot = null
	_reported_target = -1
	_homing_dirty = true
	signal_not_can_attack.emit()
	need_judge = true

#endregion

#region 特殊使用：仙人掌、全局攻击
## 监听 [param field] 的进出和受击状态变化，为本植物额外开放 [param state] 的全场目标。
func add_field_homing_targets(field: DetectComponent, state: int) -> void:
	if not is_instance_valid(field):
		return
	_homing_field = field
	_homing_state = state
	field.signal_can_attack.connect(_on_enemy_target_removed)
	field.signal_not_can_attack.connect(_on_enemy_target_removed)
	field.enable_component(ComponentNormBase.E_IsEnableFactor.Global)
	need_judge = true


## 返回本战场单一地面或空中 [param state] 的跟踪候选。调用方只读重叠快照，并复核当前状态。
func field_homing_targets(state: int) -> Array[Character000Base]:
	if owner is Character000Base and not owner.phase_allows_aim():
		return []
	var game: MainGameManager = _query_game()
	if is_instance_valid(game):
		return game.plant_target_query.field_targets(game, state)
	if _homing_dirty:
		_homing_dirty = false
		_homing_ground.clear()
		_homing_air.clear()
		for target: Character000Base in get_all_enemy_can_be_attacked(): # 只采样一次区域变化，供各株和弹体共用。
			if matches_homing_target(target, Zombie000Base.E_BeAttackStatusZombie.IsNorm):
				_homing_ground.append(target)
			elif matches_homing_target(target, Zombie000Base.E_BeAttackStatusZombie.IsSky):
				_homing_air.append(target)
	return _homing_air if state == Zombie000Base.E_BeAttackStatusZombie.IsSky else _homing_ground


## 查询可命中的 [param state] 目标。[param origin] 有限时选最近受击点，[param excluded] 跳过已命中的实例。
func find_homing_target(state: int, origin: Vector2 = Vector2.INF, excluded: Dictionary[int, bool] = {}) -> Character000Base:
	var game: MainGameManager = _query_game()
	if is_instance_valid(game) and origin.is_finite():
		return game.plant_target_query.nearest(game, origin, state, false, excluded)
	var nearest: Character000Base = null # 空值表示没有与当前弹种相符的目标。
	var best_distance: float = INF # 按世界坐标的距离平方比较，等距保留原检测顺序。
	for candidate: Variant in field_homing_targets(state): # 受击、魅惑和退场可能发生在重叠通知之前。
		if not is_instance_valid(candidate):
			continue
		var target: Character000Base = candidate # 有效实例才允许传入强类型的受击查询。
		if not matches_homing_target(target, state) or excluded.has(target.get_instance_id()):
			continue
		if not origin.is_finite():
			return target
		var point: Node2D = homing_target_point(target) # 高低受击点可以与逻辑行中心不同。
		var distance: float = origin.distance_squared_to(point.global_position) # 不需要开平方。
		if distance < best_distance:
			best_distance = distance
			nearest = target
	return nearest


## [param target] 须为有效敌人且符合弹体的 [param states]。僵王和设施走普通受击状态。
static func matches_homing_target(target: Character000Base, states: int) -> bool:
	if not is_instance_valid(target) or target.is_death or Relations.faction_of(target) != Relations.Side.HOSTILE or target.is_queued_for_deletion() \
			or not target.is_inside_tree() or not is_instance_valid(target.hurt_box_component) \
			or not target.hurt_box_component.can_be_hit() or not is_instance_valid(target.hurt_box_component.hurt_box_real):
		return false
	if target is Zombie000Base:
		return not target.retiring_from_battle and (target.curr_be_attack_status & states) != 0
	return (target is ZB000Base or target is EnemyStructureBase) \
		and target.character_init_type == Character000Base.E_CharacterInitType.IsNorm \
		and (states & Zombie000Base.E_BeAttackStatusZombie.IsNorm) != 0


## 从 [param target] 取实际受击形状的中心；没有具名形状时使用受击区域原点。
static func homing_target_point(target: Character000Base) -> Node2D:
	var area: Area2D = target.hurt_box_component.hurt_box_real # 不使用影子或角色脚点。
	if not is_instance_valid(area):
		return null
	var center := area.get_node_or_null(^"CollisionShape2D") as Node2D # 普通目标的形状通常有这一固定名称。
	return center if center != null else area


## 判断是否有空中僵尸。制导分支可用 [param origin] 选择最近的全场目标，普通仙人掌保留本行检测。
func judge_zombie_in_sky(origin: Vector2 = Vector2.INF) -> bool:
	if _homing_state == Zombie000Base.E_BeAttackStatusZombie.IsSky and is_instance_valid(_homing_field):
		var target: Character000Base = _homing_field.find_homing_target(_homing_state, origin) # 空中形态与开火共用战场候选。
		if target != null:
			enemy_can_be_attacked = target
			return true
	if uses_active_scope():
		var sky: Character000Base = first_active_target(Zombie000Base.E_BeAttackStatusZombie.IsSky)
		if is_instance_valid(sky):
			enemy_can_be_attacked = sky
			return true
		return false
	for ray_area in all_ray_area:
		if not ray_area.monitoring:
			continue
		var all_enemy_area = ray_area.get_overlapping_areas()
		for enemy_area in all_enemy_area:
			if enemy_area.owner is Character000Base:
				var enemy:Character000Base = enemy_area.owner
				## 复用存活及行状态判断，避免选中已经死亡的空中僵尸。
				if not _judge_enemy_is_can_be_attack(enemy):
					continue
				## 检测到僵尸 and 可以攻击状态 and 在空中
				if enemy is Zombie000Base \
				and enemy.curr_be_attack_status & can_attack_zombie_status \
				and enemy.curr_be_attack_status == Zombie000Base.E_BeAttackStatusZombie.IsSky:
					enemy_can_be_attacked = enemy
					return true
	return false



## 更新敌人 enemy_can_be_attacked,追踪型子弹
##TODO: 全局子弹判定敌人(植物)
"""
追踪子弹首次检测敌人直接锁定,直到敌人死亡,在选择下一个敌人(当前检测组件保存敌人)，若敌人死亡，重新选择
第一次索敌时有空中敌人先攻击空中敌人
选择敌人时按照靠近房子的顺序选择
发射子弹的植物,若前一格有敌人,优先索敌前一格敌人,不使用全局索敌
"""
func update_enemy_track_bullet(origin: Vector2 = Vector2.INF, states: int = -1) -> Character000Base:
	var game: MainGameManager = _query_game()
	var mask: int = can_attack_zombie_status if states < 0 else states
	if not is_instance_valid(game):
		return null
	var point: Vector2 = origin if origin.is_finite() else game.global_position
	return game.plant_target_query.nearest(game, point, mask, true)

#endregion
