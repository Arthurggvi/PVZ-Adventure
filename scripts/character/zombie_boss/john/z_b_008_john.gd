## 约翰复用原生僵王生命与登记；技能战斗和公共抽招分别接到既有表现信号。
extends ZB000Base
class_name ZB008John

## 只含四招结算，不改变技能时钟或公共增援。
const Death=preload("res://scripts/character/zombie_boss/john/death/death_director.gd")
const PhaseTwo=preload("res://scripts/character/zombie_boss/john/phase_two/phase_controller.gd")
var _phase_two:PhaseTwo
var phase_two_overloaded:bool=false
const Combat = preload("res://scripts/character/zombie_boss/john/john_combat.gd")
## 与乔共用的配合、狂暴选招和原生增援入口。
const Runtime = preload("res://scripts/character/zombie_boss/shared/furnace_boss_runtime.gd")
## 单人遭遇可在自身生命跌破半血时启动原生狂暴。
const EncounterRules = preload("res://scripts/character/zombie_boss/john/john_encounter_rules.gd")
## 纯表现验收须在入树前关闭；正常出战默认开启。
@export var combat_enabled: bool = true
## 原始表现控制器，公开动作入口继续返回是否接纳请求。
@onready var presentation: Node2D = $Body/JohnPresentation
## 本实例独占的技能结算节点，不参与全局缓存。
var _combat: Combat
## 生效于本次遭遇的半血触发开关，由工厂在入树前安装。
var _enrage_below_half_health: bool = false

## 接纳约翰专用的 [param configuration]，通用调参仍由基类验证。
func install_skill_configuration(configuration: Resource) -> bool:
	if configuration is EncounterRules:
		_enrage_below_half_health = configuration.enrage_below_half_health
		return true
	return super.install_skill_configuration(configuration)

## 保留调用方在入树前设置的 IsNorm/IsShow；只有正式类型安装战斗适配。
func _ready() -> void:
	super._ready()
	play_phase_roar_on_threshold=false
	if combat_enabled and character_init_type == E_CharacterInitType.IsNorm:
		_combat = Combat.new()
		_combat.name = &"JohnCombat"
		add_child(_combat)
		_combat.bind(self, presentation)
		var scheduler:Node=Runtime.install(self, presentation, [&"stomp", &"stellar", &"earthbreaker", &"barrage"])
		if is_instance_valid(Global.main_game) and Global.main_game.has_node("FurnaceDirector") and Global.main_game.is_ancestor_of(self):
			_phase_two=PhaseTwo.new();_phase_two.name=&"JohnPhaseTwo";add_child(_phase_two)
			_phase_two.bind(self, presentation, scheduler, _enrage_below_half_health)

## 播放本角色在正式生成点的首次入场，演出随原身体节点暂停和释放。
func play_spawn_entrance() -> void:
	presentation.call(&"play_entrance")


## [param action] 为公开四招名称；异步准备是否接纳由原表现入口唯一决定。
func play_action(action: StringName) -> bool:
	if is_instance_valid(_phase_two) and _phase_two.transitioning:return false
	return bool(presentation.call(&"play_action", action))

## [param manager] 为原生战场登记器；[param spawn_lane] 为目标行，负一沿用中路默认。
## 使用实际行最右列内一格的脚点，十一列熔炉对应第 9 列；由基类入场接口记录 home/lane/depth。
func get_default_boss_spawn_position(manager: ZombieManager, spawn_lane: int = -1) -> Vector2:
	var fallback: Vector2 = super.get_default_boss_spawn_position(manager, spawn_lane) # 先确定原生目标，禁止换行时另选不同列。
	if manager.all_zombie_rows.is_empty():
		return fallback
	if manager.main_game.board == null:
		return fallback
	var row: int = spawn_lane if spawn_lane >= 0 else floori(manager.all_zombie_rows.size() / 2.0) # 保留真实请求行。
	var cells: Array[PlantCell] = manager.main_game.board.row_cells(row) # 副本仅用于本次入场坐标，不修改占格。
	var last_column: int = -1 # 以真实逻辑列识别行末，稀疏棋盘不假定数组连续。
	for cell: PlantCell in cells: # 当前行实际存在的最右逻辑列。
		last_column = maxi(last_column, cell.row_col.y)
	var chosen: PlantCell # 离最右列内一格最近的现存地块。
	for cell: PlantCell in cells: # 缺失期望列时向左选取，只有单格时保留该格。
		if cell.row_col.y <= maxi(0, last_column - 1) and (chosen == null or cell.row_col.y > chosen.row_col.y):
			chosen = cell
	if chosen == null and not cells.is_empty():
		chosen = cells[0]
	var destination: Vector2 = manager.zombie_boss_root.to_local(chosen.get_spawn_global_position()) if chosen != null else fallback # 保留原行所选的真实列位。
	return destination

## 保留出生/读档的有限坐标检查，所有有效行交由原生定位。
func place_boss_at_spawn(manager: ZombieManager, spawn_position: Vector2, home_local_x: float = INF) -> void:
	if not spawn_position.is_finite():
		return
	super.place_boss_at_spawn(manager, spawn_position, home_local_x)

## 原生换行允许所有有效行，仍拒绝越界与无目标哨兵值。
func advance_boss_lane_change(manager: ZombieManager, distance: float) -> bool:
	if boss_target_lane < 0 or boss_target_lane >= manager.all_zombie_rows.size():
		boss_target_lane = -1
		return true
	return super.advance_boss_lane_change(manager, distance)


## [param _remaining_hp] 和 [param _is_drop] 属于共用血量信号。约翰的阶段由熔炉狂暴控制器提交。
func _on_shared_boss_hp_loss(_remaining_hp: int, _is_drop: bool) -> void:
	pass

## 提交解除限制后的原生二阶段。[param animated] 控制是否通知阶段切换演出。
func commit_enraged_phase(animated: bool) -> void:
	if phase_two_overloaded:
		return
	phase_two_overloaded = true
	boss_phase = 2
	if animated:
		signal_boss_phase_changed.emit(2)
	signal_status_update.emit()

func phase_state_for_save()->Dictionary:
	return _phase_two.save_state() if is_instance_valid(_phase_two) else {}
func restore_phase_state(data:Dictionary)->void:
	if is_instance_valid(_phase_two):_phase_two.restore_state(data)

## Formal death waits for the cinematic, but forced cleanup retains the original immediate route.
func delays_victory_for_defeat_presentation()->bool:
	return forced_defeat_source.is_empty() and combat_enabled and is_instance_valid(Global.main_game) and Global.main_game.is_ancestor_of(self) and Global.main_game.has_node("FurnaceDirector") and has_node("FurnaceBossRuntime")
func drop_diamond_after_presentation()->bool:
	return delays_victory_for_defeat_presentation()
func begin_furnace_death(source:Node2D)->bool:
	if not delays_victory_for_defeat_presentation() or has_node("JohnDeath"):return false
	var director:Death=Death.new();director.name=&"JohnDeath";add_child(director)
	if not director.begin(self,source):
		director.queue_free();return false
	return true
