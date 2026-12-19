## 单场乱流战场：备战编队装配，开战后仅接受灰烬投放。
extends Node
class_name RiftBattleRuntime

## 肉鸽独立的战斗动态资源计划。
const BattleResources = preload("res://scripts/rift/battle/rift_battle_resources.gd")
## 本局战场宿主。
var _game: MainGameManager
## 唯一构筑状态。
var _build: RiftBuildState
## 已预检的固定阵容。
var _encounter: RiftEncounterDefinition
## 出场调度器。
var _director: RiftEncounterDirector
## 本场词条、命中与派生事件队列。
var _effects: RiftCombatEffects
## 统一真实植物部署事务。
var _deployment: RiftFormationDeployment
## 当前模式的交互视图，不拥有战斗状态。
var _panel: RiftBattleView
## 场景内交互接口，正式视图和旧点击入口共享同一事务。
var _port: RiftBattleUiPort
## 当前被选中的基座 UID。
var _selected: String
## 独立备战静态预览。
var _preview: RiftFormationPreview
## 准备阶段可接受构筑操作。
var _prepared: bool = false
## 入场视觉就绪与开战事务锁独立；失败也须释放切场遮幕。
var _entry_ready: bool = false
## 结算后不再接受出场、换装或布阵。
var _finished: bool = false
## 房间结算回调；只接收真实结果，不由面板决定奖励。
var _settlement: Callable
## 本场唯一结算桥与时钟。
var _bridge: RiftRunBattleBridge
## 已结束但尚未成功落盘的结果，离场前必须重试。
var _pending_result: Dictionary = {}
## 当前合法返回目标。
var _return_scene: String
## 绑定 [param game]、[param build]、[param encounter]、[param settlement] 及 [param return_scene]；只在宿主初始化完毕后调用。
func setup(game: MainGameManager, build: RiftBuildState, encounter: RiftEncounterDefinition,
		settlement: Callable = Callable(), return_scene: String = "res://scenes/adventure/wonderland_map.tscn",bridge: RiftRunBattleBridge=null) -> void:
	_game = game
	_build = build
	_encounter = encounter
	_settlement = settlement
	_bridge=bridge
	_return_scene = return_scene
	set_physics_process(false)
## 建立实际阵容和界面；原型资源配置错误时只允许返回。
func _ready() -> void:
	_panel = RiftBattleHud.new() if _bridge!=null and _bridge.is_formal() else RiftBattlePanel.new()
	_game.canvas_layer_ui.add_child(_panel)
	var native: Node = _game.canvas_layer_ui.get_node_or_null("All_UI") # 原菜单/倍速优先命中，空白处由原布局穿透。
	if _panel is RiftBattleHud and native != null:
		_game.canvas_layer_ui.move_child(native, -1)
	_panel.setup(_build)
	_panel.base_selected.connect(func(uid: String): _selected = uid)
	_panel.equip_requested.connect(_equip)
	_panel.start_requested.connect(_start)
	_panel.exit_requested.connect(request_exit)
	_selected = _panel.selected_base()
	_port = RiftBattleUiPort.new(self)
	if not _encounter.threat_rejection().is_empty() or not _encounter.is_valid(_game,_build.catalog.enemy_affixes) or not RiftThemeEnvironment.prepare_graves(_game,_encounter,_build.combat_seed):
		_finished = true
		_panel.bind_battle(_port)
		_panel.refresh("遭遇配置无效", false, true)
		_entry_ready=true
		return
	if not _panel is RiftBattleHud:
		RiftEnemyPreview.attach(self,_game,_encounter,_build.catalog.enemy_affixes,_panel)
	_build.formation_capacity = _formation_bonus # 仅本场真实棋盘可投影邻接容量。
	_effects = RiftCombatEffects.new()
	_effects.setup(_game, _build, _encounter.trials,_encounter.auto_lily)
	_effects.program.sun_changed.connect(_panel.set_pending_sun)
	add_child(_effects)
	_deployment = RiftFormationDeployment.new(_game, _build, _effects)
	_director = RiftEncounterDirector.new(_encounter, _build.catalog.enemy_affixes, _effects, self,_bridge!=null)
	if _bridge!=null:
		_bridge.attach(self)
	if not _panel is RiftBattleHud:
		for cell: PlantCell in _game.board.cells(): # 只有旧面板使用棋盘的原生点击。
			cell.click_cell.connect(_deploy)
	_preview = RiftFormationPreview.new(_game, _build, _effects.program, _panel)
	var issue: String = preload("res://scripts/rift/battle/rift_formation_admission.gd").validate(_deployment,_build,_game.board)
	var visuals_ready: bool=false
	if issue.is_empty():
		visuals_ready=await _preview.refresh()
	if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(_game) or _game.is_queued_for_deletion():
		return
	_prepared = visuals_ready and (_director.prepare_opening(_game) if _panel is RiftBattleHud else true)
	_finished = not _prepared
	if not issue.is_empty():
		push_error("Rift birth contract: "+issue)
	if _prepared and _bridge != null and _bridge.is_formal():
		var menu: BattlePauseMenu=_game.get_node_or_null(^"%BattlePauseMenu") as BattlePauseMenu
		if menu!=null: menu.enable_journey_retirement(RiftBattleReturn.retire.bind(self))
		SoundManager.set_rift_music_state(&"prep")
		if _encounter.boss != null:
			_game.mode_music_refresh_requested.connect(_boss_music_ready)
	_panel.bind_battle(_port)
	_panel.refresh("选基座后点击前五列部署；再次点击撤下" if _prepared else "开场阵容配置无效 · 返回路线", false, _finished)
	_entry_ready=true
## 只接收当前可操作战场的输入；原生菜单暂停时拒绝迟到的释放动作。
func accepts_input() -> bool:
	return _prepared and not _finished and _port != null and not _port.modal_open() and _game.main_game_progress in [MainGameManager.E_MainGameProgress.PREPARE, MainGameManager.E_MainGameProgress.MAIN_GAME]
## 仅备战且未被原生模态挡住时可以编辑构筑。
func accepts_assembly() -> bool:
	return accepts_input() and _game.main_game_progress == MainGameManager.E_MainGameProgress.PREPARE
## [param uid]、[param slot]、[param projectile] 统一备战装配、卸弹及转移；战斗开始后冻结。
func _equip(uid: String, slot: int, projectile: String) -> void:
	if not accepts_assembly():
		return
	var accepted: bool = _build.try_equip(uid, slot, projectile) # 装配结果决定是否刷新成功反馈。
	_panel.refresh("装配成功" if accepted else "装配失败：容量或槽位限制", _is_fighting()) # 装弹不重建植物外观。
	RiftUiFeedback.cue(_panel,"socket" if accepted else "error")
## [param cell] 是旧验证面板的点击目标，保留同格撤回操作。
func _deploy(cell: PlantCell) -> void:
	if not accepts_input() or _selected.is_empty() or cell.row_col.y >= 5:
		return
	var recall: bool = not _is_fighting() and _build.cell_for(_selected) == cell.cell_id
	if not (_port.recall(_selected) if recall else _port.deploy(_selected, cell)):
		_panel.refresh("此处不可部署或撤回", _is_fighting())
		RiftUiFeedback.cue(_panel, "error")
## 先整批预检，再同步提交真实部署；中途失败回收本批已提交植物。
func _start() -> void:
	if not accepts_assembly() or _build.formation().is_empty():
		return
	_prepared = false # 原生入场信号在提交中不得重入更改已预检的阵容或配方。
	var committed: bool = _deployment.commit_formation() # 同步提交，失败则恢复备战操作。
	_prepared = true
	if not committed:
		_panel.refresh("阵容提交失败，已撤销本批", false)
		return
	if _bridge != null and _bridge.is_formal() and _is_fighting():
		SoundManager.set_rift_music_state(&"battle")
	_director.activate_opening()
	_preview.clear()
	RiftEnemyPreview.hide_for(self)
	var retained_species: Dictionary = BattleResources.active_plant_species(_build, _encounter, _effects.program.flags.has("reserve")) # 替补、灰烬和原阵容依旧可随时生成。
	Global.character_registry.release_unused_plant_scenes(_game, retained_species)
	_panel.refresh("战斗进行中 · 可投放灰烬", true)
	RiftUiFeedback.cue(_panel,"trial")
	set_physics_process(true)
## [param delta] 有效战斗秒；自然波次关闭，结束申请延迟至本物理步同步回调结束。
func _physics_process(delta: float) -> void:
	if not _is_fighting():
		return
	_effects.flush(delta) # 派生队列先于清场判定；同步亡语中新产生的事件保留至下一物理步。
	_director.advance(_game, delta)
	if _director.failed or _effects.enemy.failed or _director.boss_escaped:
		_game.finish_mode_battle(false)
	elif can_win():
		_game.finish_mode_battle.call_deferred(true)
## [param zombie] 树外原生出生实例；本局词条执行器负责试炼与亡语投影。
func prepare_enemy_spawn(zombie: Zombie000Base) -> bool:
	return is_instance_valid(_effects) and _effects.prepare_enemy_spawn(zombie)
## 真实敌人和待生成队列都由原权威查询。
func can_win() -> bool:
	return _director != null and is_instance_valid(_effects) and not _effects.enemy.failed and not _effects.has_pending() and _director.can_win(_game)
## 只接受冻结遭遇内实际登场且已允许音乐的 Boss，阶段变化保留同一编曲。
func _boss_music_ready() -> void:
	if _finished or not _is_fighting(): return
	for boss: ZB000Base in _game.zombie_manager.get_living_bosses(): # 以登记后的实体核实登场。
		if boss.is_boss_music_ready():
			SoundManager.set_rift_music_state(&"boss")
			return

## 当前正式战斗是否仍接受操作。
func _is_fighting() -> bool:
	return _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME
## [param victory] 为宿主一次性结算结果；局内奖励交给房间事务，本场不写正式冒险奖励。
func finish(victory: bool) -> void:
	if _finished:
		return
	_finished = true
	if _bridge!=null:
		_bridge.stop()
	set_physics_process(false)
	TreePauseManager.start_tree_pause(TreePauseManager.E_PauseFactor.GameOver)
	if _director.failed or _effects.enemy.failed:
		_panel.refresh("遭遇配置错误 · 不扣容错", false, true)
		return
	if _bridge != null and _bridge.is_formal():
		SoundManager.set_rift_music_state(&"win" if victory else &"loss")
	if _bridge!=null or _settlement.is_valid():
		_pending_result = {"victory": victory, "build": _build.to_dict(), "affix_sun": _effects.program.earned_sun if victory else 0, "classic_rewards": _effects.program.classic.rewards.snapshot() if victory else {}}
		if _bridge!=null:
			_pending_result["facts"]=_bridge.facts(_director.statistics)
		if not _submit_result():
			_panel.refresh("结果尚未保存 · 点击重试", false, true)
		return
	_panel.refresh("胜利" if victory else "失败", false, true)
## 已冻结战果委托同一保存与呈现入口；失败保留原事务。
func _submit_result() -> bool:
	return RiftBattleReturn.submit_result(self)
## 使用原切场器返回来源；尚未落盘的结果先重试，目标被接受才解除暂停。
func request_exit() -> bool:
	return RiftBattleReturn.request(self)
## [param formation] 完整候选；仅在实际战场求值，不写入永久容量。
func _formation_bonus(formation: Dictionary) -> int:
	return RiftClassicFormation.capacity_bonus(_game.board, _build, formation)
## 场景加载失败保留原战果与返回操作。
func _return_failed() -> void:
	_panel.refresh("战果已保存 · 返回失败，请重试" if _finished else "返回失败，可继续战斗或重试。",_is_fighting(),_finished)

## 退出时终止所有未完成的视觉事务并释放棋盘引用。
func _exit_tree() -> void:
	_prepared = false
	if _preview != null:
		_preview.clear()
		_preview = null
	if _port != null:
		_port.close()
		_port = null
	if _build != null:
		_build.formation_capacity = Callable()
