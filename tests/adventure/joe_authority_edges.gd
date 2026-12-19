## Short production edge checks: real sibling fade, and saved authority restore.
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
func _ready()->void:
	get_tree().current_scene=null;process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func mode()->String:
	for a:String in OS.get_cmdline_user_args():
		if a.begins_with("--edge="):return a.trim_prefix("--edge=")
	return "reverse"
func wait(s:float)->void:await get_tree().create_timer(s).timeout
func _run()->void:
	get_tree().create_timer(40.,true,false,true).timeout.connect(func():push_error("EDGE_TIMEOUT");get_tree().quit(2))
	var game:MainGameManager=await Stage.open(self,false,true,false)
	assert(is_instance_valid(game))
	var manager:ZombieManager=game.zombie_manager
	var joe:ZB000Base=manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe)
	assert(is_instance_valid(joe))
	joe.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	var support:Node=manager.get_node_or_null("FurnaceBossReinforcements")
	if support!=null:support.set_process(false)
	await wait(.5)
	if mode()=="reverse":
		var john:ZB000Base=manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John)
		assert(is_instance_valid(john))
		john.place_boss_at_spawn(manager,john.get_default_boss_spawn_position(manager,2))
		joe.place_boss_at_spawn(manager,joe.get_default_boss_spawn_position(manager,1))
		john.get_node("FurnaceBossRuntime").call("suspend_for_phase")
		await wait(.75)
		var id:int=joe.get_instance_id()
		var controller:Node=john.get_node("JohnPhaseTwo")
		joe.hp_component.Hp_loss_death(false)
		await wait(.25)
		assert(is_instance_id_valid(id) and not is_instance_valid(controller.get("_cine")))
		var deadline:int=Time.get_ticks_msec()+20000
		while not is_instance_valid(controller.get("_cine")) and Time.get_ticks_msec()<deadline:
			await get_tree().process_frame
		assert(is_instance_valid(controller.get("_cine")) and not is_instance_id_valid(id))
		print("JOE_EDGE_REVERSE_PASS real_joe_exit_before_john_camera=true")
	else:
		# The same optional per-Boss save extension used by ZombieManager.
		joe.call("restore_phase_state",{"authority":true,"clock":120.25})
		await wait(.3)
		assert(joe.boss_phase==2 and bool(joe.get("phase_two_authority")))
		var c:Node=joe.get_node("JoePhaseTwo")
		assert(not bool(c.get("transitioning")) and not is_instance_valid(c.get("_cine")))
		var service:Node=game.get_node("FurnaceDirector/JoeEmergencyAuthority")
		assert(is_instance_valid(service) and service.alarm_player.playing)
		assert(float(service.t)>=120.25 and service.lighting.banks==Vector4.ZERO)
		var slot:CardSlotBattle=game.card_manager.card_slot_battle
		slot.sun_value=8
		await wait(2.2)
		assert(slot.sun_value==0 and int(service.get("drain_total"))==8)
		var save:Dictionary=joe.call("phase_state_for_save")
		assert(bool(save.authority) and float(save.clock)>120.25)
		print("JOE_EDGE_RESTORE_PASS no_replay=true zero_floor=true clock=",save.clock)
	await Stage.close(self,game);get_tree().quit(0)

