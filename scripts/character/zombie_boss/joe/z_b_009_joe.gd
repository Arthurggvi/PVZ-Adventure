## 九号僵王乔；原生血量登记、四招结算和公共抽招接在同一演出时钟上。
extends ZB000Base
class_name ZB009Joe

## 正式四招适配器，不持有第二套特效或动作。
const PhaseTwo=preload("res://scripts/character/zombie_boss/joe/phase_two/phase_controller.gd")
var _phase_two:PhaseTwo
var phase_two_authority:bool=false
const Combat = preload("res://scripts/character/zombie_boss/joe/joe_combat.gd")
## 与约翰共用的配合、狂暴选招和持续援军入口。
const Runtime = preload("res://scripts/character/zombie_boss/shared/furnace_boss_runtime.gd")
## 工厂可为本场乔配置单人狂暴和电压数值。
const EncounterRules = preload("res://scripts/character/zombie_boss/joe/joe_encounter_rules.gd")
## 纯表现验收入树前关闭；正式出战默认开启。
@export var combat_enabled: bool = true
## 原身体下唯一表现控制器。
@onready var presentation: Node2D = $Body/JoePresentation
## 只随本体存在的正式技能适配器。
var _combat: Combat
## 入树前冻结的专属参数，普通遭遇使用原生默认。
var _encounter_rules: EncounterRules
const DeathEntry=preload("res://scripts/character/zombie_boss/joe/death/entry.gd")
var _death_entry:Node

## 安装 [param configuration] 的独立遭遇参数，其他配置交由基类。
func install_skill_configuration(configuration: Resource) -> bool:
	if configuration is EncounterRules:
		if not configuration.is_valid():
			return false
		_encounter_rules = configuration.duplicate(true) as EncounterRules
		return true
	return super.install_skill_configuration(configuration)

## 保留出生前原生类型与300000血量，只为正式登记的角色接战斗。
func _ready() -> void:
	super._ready()
	play_phase_roar_on_threshold=false
	if combat_enabled and character_init_type == E_CharacterInitType.IsNorm:
		_combat = Combat.new(); _combat.name = &"JoeCombat"; add_child(_combat)
		presentation.set("combat", _combat)
		if not _combat.configure(self, presentation, presentation.call("context_for_action"), _encounter_rules):
			push_error("乔未接入正式战场技能上下文。")
			return
		var scheduler:Node=Runtime.install(self, presentation, [&"stellar", &"boundary", &"summon", &"voltage"])
		if is_instance_valid(scheduler) and is_instance_valid(Global.main_game) and Global.main_game.has_node("FurnaceDirector"):
			_phase_two=PhaseTwo.new();_phase_two.name=&"JoePhaseTwo";add_child(_phase_two)
			var enrage_below_half: bool = _encounter_rules != null and _encounter_rules.enrage_below_half_health # 单人试炼使用自身生命触发。
			_phase_two.bind(self, presentation, scheduler, enrage_below_half)
			hp_component.signal_hp_loss.connect(_warm_death)

## 播放本角色在正式生成点的首次入场，演出随原身体节点暂停和释放。
func play_spawn_entrance() -> void:
	presentation.call(&"play_entrance")


## 接纳[param request]后异步准备；action_started才是完整动作开始。
func play_action(request: StringName) -> bool:
	if is_instance_valid(_phase_two) and _phase_two.transitioning:return false
	return bool(presentation.call("play_action", request)) if is_node_ready() else false

## 预取单招[param request]，不同时驻留四招资源。
func prepare_action(request: StringName) -> bool:
	return bool(presentation.call("prepare_action", request)) if is_node_ready() else false

## 查询[param request]准备状态，不发生同步读取。
func is_action_ready(request: StringName) -> bool:
	return bool(presentation.call("is_action_ready", request)) if is_node_ready() else false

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

## [param _remaining_hp] 与 [param _is_drop] 属于共用血量信号。乔的阶段由熔炉接管控制器提交。
func _on_shared_boss_hp_loss(_remaining_hp: int, _is_drop: bool) -> void:
	pass

## 提交接管后的原生二阶段。[param animated] 控制是否通知阶段变化。
func commit_enraged_phase(animated: bool) -> void:
	if phase_two_authority:
		return
	phase_two_authority = true
	boss_phase = 2
	if animated:
		signal_boss_phase_changed.emit(2)
	signal_status_update.emit()

func reserved_enemy_spawn_slots()->int:
	return _phase_two.reserved if is_instance_valid(_phase_two) else 0
func phase_state_for_save()->Dictionary:
	return _phase_two.save_state() if is_instance_valid(_phase_two) else {}
func restore_phase_state(data:Dictionary)->void:
	if is_instance_valid(_phase_two):_phase_two.restore_state(data)

## 与约翰使用同一原生奖励与结算等待协议。
func delays_victory_for_defeat_presentation()->bool:
	return forced_defeat_source.is_empty() and combat_enabled and is_instance_valid(Global.main_game) and Global.main_game.is_ancestor_of(self) and Global.main_game.has_node("FurnaceDirector") and has_node("FurnaceBossRuntime")
func drop_diamond_after_presentation()->bool:
	return delays_victory_for_defeat_presentation()
func _ensure_death_entry()->Node:
	if not is_instance_valid(_death_entry):
		_death_entry=DeathEntry.new();_death_entry.name=&"JoeDeathEntry";add_child(_death_entry)
		_death_entry.setup(self,presentation)
	return _death_entry
func _warm_death(hp:int,_drop:bool)->void:
	if hp>0 and hp<=hp_component.max_hp*.20 and delays_victory_for_defeat_presentation():
		_ensure_death_entry().prepare(phase_two_authority)
func begin_furnace_death(source:Node2D)->bool:
	if not delays_victory_for_defeat_presentation() or source!=presentation or has_node("JoeDeath"):return false
	return bool(_ensure_death_entry().begin())
