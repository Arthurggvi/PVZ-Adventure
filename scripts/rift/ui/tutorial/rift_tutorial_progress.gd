## 裂隙教学仅使用现有玩家档案，不参与 Run 随机、经济与战场事务。
extends RefCounted
class_name RiftTutorialProgress

## 共享教学档案事务。
const Progress := preload("res://scripts/adventure/tutorial/tutorial_progress.gd")

## 当前已加载的档案；开发探针与未加载档案不弹教学。
static func profile() -> AdventureState:
	if not is_instance_valid(Global.save_service) or not Global.save_service.is_current_profile_loaded() or Global.global_game_state == null:
		return null
	return Global.global_game_state.adventure_state

## [param state] 教学显示时的档案，[param step] 受登记的稳定节点。
static func pending(state: AdventureState,step: String) -> bool:
	return state != null and state == profile() and not state.tutorial_steps.get("rift_skip",false) and not state.tutorial_steps.get(step,false)

## [param state] 原教学档案，[param step] 真实已完成的节点。
static func finish(state: AdventureState,step: String) -> bool:
	if not pending(state,step): return false
	return Progress.mark_step(state,Global.global_game_state,Global.save_service.save_now,step)

## 手册上的首引导开关，只改变教学域。
static func toggle(state: AdventureState) -> bool:
	if state == null or state != profile(): return false
	return Progress.update_steps(state,Global.global_game_state,Global.save_service.save_now,{"rift_skip":not state.tutorial_steps.get("rift_skip",false)})

## 从头观看；保留普通冒险教学与任何旅程。
static func reset(state: AdventureState) -> bool:
	if state == null or state != profile(): return false
	var changes: Dictionary = {} # 只清理已登记裂隙教学节点。
	for step: String in Progress.RIFT_STEPS:
		changes[step] = false
	return Progress.update_steps(state,Global.global_game_state,Global.save_service.save_now,changes)
