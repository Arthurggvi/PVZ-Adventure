## 战斗短提示只接真实结果通知，不监听教学点击来推进任务。
extends Node

const Tip = preload("res://scripts/adventure/tutorial/journey_tip.gd")
## 当前阶段的唯一战场与真实档案。
var _battle: MainGameManager
var _state: AdventureState
## 同阶段不重复打断；持久关闭仍由共用提示保存。
var _offered := {}
var _tip: Control

## [param battle] 来自已经验证所有权的主线运行时。
func setup(battle: MainGameManager) -> void:
	_battle = battle
	_state = Global.global_game_state.adventure_state

## [param battle] 的机制刚刚发生真实事件，[param step] 只决定说明内容。
static func report(battle: MainGameManager, step: String) -> void:
	if not is_instance_valid(battle) or not is_instance_valid(battle.adventure_runtime):
		return
	var guide: Node = battle.adventure_runtime.get_node_or_null("JourneyEvents") # 本阶段持有，不注册新的全局服务。
	if guide != null:
		guide.offer(step)

## [param species] 是已经成功消耗并种下的卡牌物种，预种植与技能召唤不走此入口。
func card_committed(species: int) -> void:
	if not _valid():
		return
	var stage: StringName = AdventureSession.active_stage.stage_id # 真实运行时只在所属关卡解释入门动作。
	if AdventureStageCatalog.is_cleared(_state, stage, StagePhaseDefinition.Kind.NORMAL):
		return
	if stage == &"zombie_island.lawn" and species == CharacterRegistry.PlantType.P002SunFlower:
		offer("guide_start_sunflower")
	elif stage == AdventureStageRegistry.FALLEN_CAMP_ID and species == CharacterRegistry.PlantType.P004WallNut:
		offer("guide_start_wallnut_placed")

## [param step] 必须属于下列真实事件；只替换局部提示，不暂停战场。
func offer(step: String) -> void:
	if not _valid() or _offered.has(step) or not Tip.pending(_state, step):
		return
	var message := "" # 文案不包含未发生的事件，也不承诺改变机制。
	match step:
		"guide_start_sunflower": message = Global.localization.revision_text("ui.guide.battle_journey_events.offer", "开源节流\n向日葵会持续产阳光，再补上豌豆守住来路。")
		"guide_start_wallnut_placed": message = Global.localization.revision_text("ui.guide.battle_journey_events.offer", "坚如磐石\n坚果挡在前面，给后排多留些输出时间。")
		"guide_church_remains": message = Global.localization.revision_text("ui.guide.battle_journey_events.offer", "拨云见日\n亡影占格，路灯花持续照射可清除；黑暗中铲除也会留下亡影。")
		"guide_church_blocked": message = Global.localization.revision_text("ui.guide.battle_journey_events.offer", "拨云见日\n首领正在阻断净化，先处理它和分身，再照亮亡影。")
		"guide_mushroom_infection": message = Global.localization.revision_text("ui.guide.battle_journey_events.offer", "死灰复燃\n孢子感染了附近僵尸，它们死后还会留下菌尸。")
	if message.is_empty():
		return
	_offered[step] = true
	clear()
	_tip = Tip.show_once(_battle.canvas_layer_ui, _state, step, message)
	if Global.mobile.enabled and is_instance_valid(_tip):
		_tip.follow_bar(_battle.card_slot_root.get_node("BattleBar"), _battle.get_node("%MainGameMenuButton"))

## 只接纳本档真实主线战斗，不把独立模式或预览的事件写进教程。
func _valid() -> bool:
	return is_instance_valid(_battle) and _battle.is_inside_tree() and _battle.zombie_manager.is_game_running() \
		and AdventureSession.owns_battle(_battle.game_para) and not AdventureSession.is_stage_preview \
		and AdventureSession.active_stage != null and Global.global_game_state.adventure_state == _state

## 阶段结束时隐藏说明，不伪造阅读或完成事件。
func clear() -> void:
	if is_instance_valid(_tip):
		_tip.queue_free()
	_tip = null

func _exit_tree() -> void:
	clear()
