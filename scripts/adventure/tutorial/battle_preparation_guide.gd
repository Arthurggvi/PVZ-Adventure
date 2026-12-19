## 原生选卡的局部短提示，只读本次实际卡槽，不代选、不阻拦开始。
extends Node

## 提示、地形文案与水面准备目标均使用各自的唯一来源。
const Tip = preload("res://scripts/adventure/tutorial/journey_tip.gd")
const Catalog = preload("res://scripts/adventure/tutorial/journey_guide_catalog.gd")
const Destination = preload("res://scripts/adventure/quests/quest_destination.gd")
const WaterExit = preload("res://scripts/adventure/tutorial/water_preparation_action.gd")
const SchoolPhase = preload("res://scripts/adventure/abandoned_school/school_phase_runtime.gd")
## 当前选卡宿主、真实关卡与绑定的档案，均随本场释放。
var _chooser: Control
var _level: ResourceLevelData
var _state: AdventureState
## 本次最多一条可关闭提示；必要的天梯扣次说明单独保留。
var _tip: Control
var _step := ""
var _cost: Label
var _start: Control
var _open := true

## [param chooser] 是原生选卡板，[param level] 不是历史阵容或残留会话。
func setup(chooser: Control, level: ResourceLevelData) -> void:
	_chooser = chooser
	_level = level
	_state = Global.global_game_state.adventure_state
	_start = chooser.get_node_or_null("CardSlotCandidate/TextureButton")
	if level.battle_policy is LadderBattlePolicy and _start != null:
		_cost = Label.new()
		_cost.text = Global.localization.revision_text("ui.guide.battle_preparation_guide.setup", "开战后消耗一次每日次数")
		# 开始按钮左侧的页脚空位，和按钮居中对齐，避开最后一排卡片。
		_cost.position = Vector2(-137, 0)
		_cost.size = Vector2(132, _start.size.y)
		_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cost.add_theme_font_override("font", Tip.FONT)
		_cost.add_theme_font_size_override("font_size", 12)
		_cost.add_theme_color_override("font_color", Color("ffe5a0"))
		_cost.add_theme_color_override("font_outline_color", Color("302311"))
		_cost.add_theme_constant_override("outline_size", 2)
		if Global.mobile.enabled:
			_start.position.x = 119
			_start.size.x = 147
			_cost.position = Vector2(-113, -6)
			_cost.size = Vector2(111, 64)
			_cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_cost.add_theme_font_size_override("font_size", 17)
		_start.add_child(_cost)
	refresh.call_deferred()

## [param opened] 来自真实候选板开合；关闭教程也不会隐藏必要消费说明。
func set_open(opened: bool) -> void:
	_open = opened
	if is_instance_valid(_cost):
		_cost.visible = opened
	if opened:
		refresh.call_deferred()
	else:
		_clear_tip()

## 候选变更或开合时才读取有限卡槽，不逐帧扫描卡片和档案。
func refresh() -> void:
	if not _open or not is_instance_valid(_chooser) or not _chooser._is_choosing() \
			or not AdventureSession.owns_battle(_level) or AdventureSession.is_stage_preview \
			or Global.global_game_state.adventure_state != _state or AdventureSession.active_stage == null:
		_clear_tip()
		return
	var stage: StageDefinition = AdventureSession.active_stage # 只有确认所有权后才读当前关卡。
	var id: String = str(stage.stage_id)
	var water_board: bool = id == "wonderland.psychedelic_current" and AdventureSession.active_phase_kind == StagePhaseDefinition.Kind.NORMAL
	var selected := {} # 真正进入本次出战槽的植物物种。
	var has_water := false
	for card: Card in _chooser.card_slot_battle.curr_cards:
		if card.card_reference.card_type == ResourceCardReference.CardType.Plant:
			var species: int = card.card_reference.content_id # 模仿植物仍按其真实物种判断。
			selected[species] = true
			has_water = has_water or (water_board and Destination.water_species(species))
	if water_board and not has_water:
		if not Destination.water_ready(_state):
			if Tip.pending(_state, "guide_water_prepare"):
				var destination: Dictionary = Destination.water(_state, Global.adventure_inventory, Global.global_game_state)
				if not destination.is_empty():
					_show("guide_water_prepare", Global.localization.revision_text("ui.guide.battle_preparation_guide.refresh", "乘风破浪\n") + str(destination.get("hint", Global.localization.revision_text("ui.guide.battle_preparation_guide.refresh", "先准备能在水面展开的卡组。"))),
						null, _prepare_water, Global.localization.revision_text("ui.guide.battle_preparation_guide.refresh", "先去准备"))
					return
		elif Tip.pending(_state, "guide_water_select"):
			_show("guide_water_select", Global.localization.revision_text("ui.guide.battle_preparation_guide.refresh", "乘风破浪\n把能在水面展开的卡选进卡槽，再开始。"))
			return
	var first_clear: bool = not AdventureStageCatalog.is_cleared(_state, stage.stage_id, StagePhaseDefinition.Kind.NORMAL)
	if first_clear and id == "zombie_island.lawn" and Tip.pending(_state, "guide_start_cards") \
			and (not selected.has(CharacterRegistry.PlantType.P002SunFlower) or not selected.has(CharacterRegistry.PlantType.P001PeaShooterSingle)):
		_show("guide_start_cards", Global.localization.revision_text("ui.guide.battle_preparation_guide.refresh", "未雨绸缪\n先带上向日葵和豌豆射手，阳光和火力都备齐。"), _start)
		return
	if first_clear and id == "zombie_island.fallen_camp" and Tip.pending(_state, "guide_start_wallnut") \
			and not selected.has(CharacterRegistry.PlantType.P004WallNut):
		var walnut: Control = _candidate(CharacterRegistry.PlantType.P004WallNut) # 只有本次候选页真正有卡才建议选上。
		if walnut != null:
			_show("guide_start_wallnut", Global.localization.revision_text("ui.guide.battle_preparation_guide.refresh", "有备无患\n带上坚果，给后排多留些输出时间。"), walnut)
			return
	var school_enabled: bool = Global.main_game.battle_phase_policy is SchoolPhase # 不启用关卡原本关闭的双相。
	var message: String = Catalog.stage_hint(id, school_enabled)
	if id == "wonderland.psychedelic_current" and not water_board:
		message = "" # 洋流续战已换成陆地，不再重复全水准备说明。
	var page: String = str(Catalog.STAGE_PAGES.get(id, "")) # 提示与手册使用同一稳定页身份。
	if not message.is_empty() and Tip.pending(_state, "guide_" + page):
		_show("guide_" + page, Catalog.title(page) + "\n" + message)
	elif not _level.is_day and not _level.is_day_sun and Tip.pending(_state, "guide_night"):
		_show("guide_night", Global.localization.revision_text("ui.guide.battle_preparation_guide.refresh", "未雨绸缪\n夜里不落阳光，记得带产阳光的植物。"))
	else:
		_clear_tip()

## [param species] 只查本次可选择的候选卡，缺卡时不创造假入口。
func _candidate(species: int) -> Control:
	for container: CardCandidateContainer in _chooser.card_slot_candidate.get_all_candidates():
		var card: Card = container.card # 卡片在移动中也保持同一业务身份。
		if card.card_reference.card_type == ResourceCardReference.CardType.Plant and card.card_reference.content_id == species:
			return card
	return null

## [param step] 确定持久关闭身份；[param action] 仅在玩家点击时执行。
func _show(step: String, message: String, target: Control = null, action: Callable = Callable(), caption: String = "") -> void:
	if step == _step and is_instance_valid(_tip):
		_tip.revise(message, target)
		return
	_clear_tip()
	_step = step
	_tip = Tip.show_once(Global.main_game.canvas_layer_ui, _state, step, message, target, action, caption)
	if Global.mobile.enabled and is_instance_valid(_tip):
		_tip.beside_tray(_chooser.get_node("CardSlotCandidate"))

## 准备按钮仍走原会话的离场和返图事务，不直接跳场景。
func _prepare_water() -> void:
	if not WaterExit.request(_chooser, _level, _state) and is_instance_valid(_tip):
		_tip.revise(Global.localization.revision_text("ui.guide.battle_preparation_guide._prepare_water", "暂时无法返回地图，请稍后再试。"))

## 隐藏未读说明不伪造阅读记录；主动关闭由 JourneyTip 保存。
func _clear_tip() -> void:
	if is_instance_valid(_tip):
		_tip.queue_free()
	_tip = null
	_step = ""

## 提示挂在战场 UI 上，选卡宿主退出时一并回收。
func _exit_tree() -> void:
	_clear_tip()
