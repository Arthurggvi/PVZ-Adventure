## 真实学校：残影不能绕过准备凭证和执行相位，仅邻行存在敌人时应兑现一次已承诺咬合。
extends "res://tests/adventure/test_school_combat_tasks.gd"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("school_phase_20261202"),"isolated profile"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "school-echo-plan-"+str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"isolated account"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_chomper_echo_plan")
	_runtime.remaining=60.0
	var plant := _place(Species.P007Chomper,1,3,["promotion_chomper_rapid_chew","promotion_chomper_steel_teeth","promotion_chomper_abundance","promotion_chomper_ksksk"]) as Plant007Chomper
	if not _check(is_instance_valid(plant),"promoted real chomper"):
		get_tree().quit(1)
		return
	var prey: Zombie000Base = _enemy(2,3)
	prey.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	var victim: WeakRef=weakref(prey)
	await _frames(30)
	var action: PhaseTargetAction = plant.get_node("PhaseTargetAction")
	_check(action.state==PhaseTargetAction.State.PREPARED,"one prepared credential")
	_check(not plant.is_bite and not plant.is_chewing and prey.hp_component.curr_hp==100000,"monochrome has no echo contact damage")
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.FILM),"film ready")
	await _frames(12)
	_check(action.state==PhaseTargetAction.State.EXECUTING or plant.is_chewing,"only adjacent echo begins prepared bite")
	await _frames(130)
	var target: Variant = victim.get_ref()
	_check(not is_instance_valid(target) or target.is_death or target.hp_component.curr_hp<100000,"echo actual film attack")
	_check(plant.is_chewing,"real echo starts shared digestion")
	print("SCHOOL_ECHO_PLAN_RESULT failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)
