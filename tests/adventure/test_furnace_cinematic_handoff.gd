## Real Furnace acceptance: freeze living units through actual sibling death,
## run both native phase cinematics, verify cleanup and relative echo depth.
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
const Depth=preload("res://scripts/character/zombie_boss/john/phase_two/echo_depth.gd")
var game:MainGameManager

func _ready()->void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(100.,true,false,true).timeout.connect(func():push_error("FURNACE_HANDOFF_TIMEOUT");get_tree().quit(2))
	_run.call_deferred()

func _mode()->String:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--branch="):return arg.trim_prefix("--branch=")
	return "john"

func _wait(seconds:float)->void:
	await get_tree().create_timer(seconds).timeout

func _check(condition:bool,label:String)->bool:
	if condition:return true
	push_error("FURNACE_HANDOFF_FAIL "+label)
	get_tree().quit(1)
	return false

func _run()->void:
	game=await Stage.open(self,false,true,false)
	if not _check(is_instance_valid(game),"stage"):return
	var manager:ZombieManager=game.zombie_manager
	var john:ZB000Base=manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John)
	var joe:ZB000Base=manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe)
	if not _check(is_instance_valid(john) and is_instance_valid(joe),"pair"):return
	john.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	joe.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	await _wait(1.0)
	var branch:String=_mode()
	if branch=="double":
		# Both targets enter the very same native plant explosion resolution.
		var areas:Array[Area2D]=[]
		for b:ZB000Base in [john,joe]:
			for area:Area2D in b.hurt_box_component.find_children("*","Area2D",true,false):
				areas.append(area)
		var victims:Array[Character000Base]=CombatExplosion.resolve_plant_blast(areas,0,-1,Zombie000Base.E_BeAttackStatusZombie.IsNorm,9999999,false,null,-1,true)
		if not _check(john.is_death and joe.is_death and victims.size()==2,"same bomb double kill"):return
		if not _check(not bool(john.get_node("JohnPhaseTwo").get("transitioning")) and not bool(joe.get_node("JoePhaseTwo").get("transitioning")),"no surviving phase"):return
		var john_id:int=john.get_instance_id()
		var joe_id:int=joe.get_instance_id()
		Engine.time_scale=4.0
		var until:int=Time.get_ticks_msec()+30000
		while (is_instance_id_valid(john_id) or is_instance_id_valid(joe_id)) and Time.get_ticks_msec()<until:
			await get_tree().process_frame
		if not _check(not is_instance_id_valid(john_id) and not is_instance_id_valid(joe_id),"both death presentations retire"):return
		await _wait(.3)
		var lease:Node=game.get_node_or_null("FurnaceCinematicPause")
		if not _check(is_instance_valid(lease) and lease.get("_owners").is_empty() and lease.get("_frozen").is_empty(),"double kill lease released"):return
		print("FURNACE_HANDOFF_PASS branch=double")
		Engine.time_scale=1.
		await Stage.close(self,game)
		get_tree().quit(0)
		return
	var cancel:bool=branch=="cancel"
	var cancel_partial:bool=branch=="joe-cancel"
	if cancel:branch="john"
	elif cancel_partial:branch="joe"
	var survivor:ZB000Base=john if branch=="john" else joe
	var peer:ZB000Base=joe if branch=="john" else john
	var c:Node=survivor.get_node("JohnPhaseTwo" if branch=="john" else "JoePhaseTwo")
	var cell:PlantCell=game.board.cell_at(Vector2i(0,1))
	var plant:Plant000Base=cell.living_plants()[0]
	var zombie:Zombie000Base=manager.all_zombies_1d[0]
	var pos:Vector2=zombie.global_position
	var plant_mode:Node.ProcessMode=plant.process_mode
	var zombie_mode:Node.ProcessMode=zombie.process_mode
	var id:int=peer.get_instance_id()
	var support:Node=manager.get_node("FurnaceBossReinforcements")
	var support_mode:Node.ProcessMode=support.process_mode
	if branch=="john":
		survivor.hp_component.apply_unblocked_loss(survivor.hp_component.curr_hp-int(survivor.hp_component.max_hp*.05),BulletRegistry.AttackMode.Norm,false,false)
	var survivor_hp:int=survivor.hp_component.curr_hp
	if branch=="john":
		# Explicitly verify the helper accounts for the inherited 3600 Boss root.
		var probe:=Node2D.new();game.add_child(probe)
		Depth.place(probe,john.get("presentation"))
		if not _check(probe.z_index<3600+john.z_index and probe.z_index>3500,"relative echo z"):return
		probe.queue_free()
	peer.hp_component.Hp_loss_death(false)
	# Separate ordinary hit must not be mistaken for the open blast exception.
	survivor.be_attacked_bullet(9999999,BulletRegistry.AttackMode.Norm,false,false)
	if not _check(not survivor.is_death and survivor.hp_component.curr_hp==survivor_hp,"independent hit blocked"):return
	await _wait(.3)
	if not _check(bool(c.get("transitioning")) and is_instance_id_valid(id),"death precedes transition"):return
	if not _check(not plant.can_process() and not zombie.can_process() and not support.can_process(),"units frozen"):return
	if not _check(plant.hurt_box_component.is_enabling and zombie.hurt_box_component.is_enabling,"hitboxes not disabled"):return
	var area:CollisionObject2D=plant.hurt_box_component.find_children("*","CollisionObject2D",true,false)[0]
	if not _check(area.disable_mode==CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE,"physical hurtbox retained"):return
	await _wait(1.)
	if not _check(zombie.global_position.is_equal_approx(pos),"stationary zombie"):return
	print("FURNACE_HANDOFF_PAUSE_PASS branch=",branch)
	if cancel:
		await Stage.close(self,game)
		if not _check(not is_instance_valid(game),"cancel frees battle lease"):return
		print("FURNACE_HANDOFF_PASS branch=cancel")
		get_tree().quit(0)
		return
	Engine.time_scale=4.0
	var limit:int=Time.get_ticks_msec()+65000
	while not is_instance_valid(c.get("_cine")) and Time.get_ticks_msec()<limit:
		await get_tree().process_frame
	if not _check(is_instance_valid(c.get("_cine")) and not is_instance_id_valid(id),"no overlap with corpse"):return
	if cancel_partial:
		# Abort after the first native receiver swap, but before publication.
		var cine:Node=c.get("_cine")
		var auth:Node=cine.get("authority")
		var light:RefCounted=auth.get("lighting")
		while light.get("leases").is_empty() and Time.get_ticks_msec()<limit:
			await get_tree().process_frame
		if not _check(bool(auth.get("_binding")) and not bool(auth.get("_bound")) and not light.get("leases").is_empty(),"partial authority state"):return
		var leases:Array=light.get("leases").duplicate()
		c.call("_cancel")
		for lease:Dictionary in leases:
			if not _check(lease.mat.shader==lease.old,"partial shader rollback"):return
		if not _check(light.get("leases").is_empty() and light.get("_pending_leases").is_empty(),"all receiver leases released"):return
		await get_tree().process_frame
		if not _check(not is_instance_valid(auth) and not bool(c.get("transitioning")) and int(c.get("reserved"))==0,"partial cinematic retired"):return
		print("FURNACE_HANDOFF_PASS branch=joe-cancel")
		Engine.time_scale=1.0
		await Stage.close(self,game)
		get_tree().quit(0)
		return
	if branch=="john":
		for n:Node in game.find_children("*","Node2D",true,false):
			var script:Script=n.get_script()
			if script!=null and script.resource_path.ends_with("/joe/joe_body.gd"):
				_check(false,"duplicate Joe body")
				return
	while bool(c.get("transitioning")) and Time.get_ticks_msec()<limit:
		await get_tree().process_frame
	if not _check(bool(c.get("committed")) and survivor.boss_phase==2 and not bool(c.get("transitioning")),"full phase handover"):return
	await _wait(.3)
	if not _check(support.process_mode==support_mode,"reinforcement resumed"):return
	if is_instance_valid(plant) and not plant.is_death:
		if not _check(plant.process_mode==plant_mode,"plant restored"):return
	if is_instance_valid(zombie) and not zombie.is_death:
		if not _check(zombie.process_mode==zombie_mode,"zombie restored"):return
	var expected_hp: int = maxi(survivor_hp, ceili(survivor.hp_component.max_hp * 0.3)) # 噩梦熔炉独存阶段的生命下限。
	if not _check(survivor.hp_component.curr_hp==expected_hp,"HP recovery floor"):return
	if branch=="john":
		var echoes:RefCounted=survivor.get_node("JohnPhaseTwoOverload").get("echoes")
		var records:Array=echoes.get("_records")
		if not _check(not records.is_empty(),"native echo created"):return
		for rec:Dictionary in records:
			if not _check(rec.root.z_index<3600+survivor.z_index,"native echo behind body"):return
		# Exercise the real second-phase triple gravity attack, not just a static depth probe.
		for row:int in range(4):
			var target:PlantCell=game.board.cell_at(Vector2i(row,3))
			if target.living_plants().is_empty():
				var fixture:Plant000Base=target.create_plant(CharacterRegistry.PlantType.P024TallNut,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
				if is_instance_valid(fixture):
					var attack:AttackComponentBase=fixture.get_node_or_null("AttackComponent") as AttackComponentBase
					if is_instance_valid(attack):attack.disable_component(ComponentNormBase.E_IsEnableFactor.InitType)
		if not _check(john.play_action(&"stomp"),"phase II gravity request"):return
		var visuals:RefCounted=john.get_node("JohnCombat").get("_echo_visuals")
		var seen:bool=false
		var until:int=Time.get_ticks_msec()+25000
		while not seen and Time.get_ticks_msec()<until:
			for rec:Dictionary in visuals.get("_slots"):
				if not rec.mesh.is_visible_in_tree():continue
				if not _check(rec.mesh.get_canvas()==john.get("presentation").get_canvas() and rec.silhouette.z_index<3600+john.z_index,"gravity silhouette world depth"):return
				seen=true
			await get_tree().process_frame
		if not _check(seen,"live gravity silhouettes"):return
		print("FURNACE_HANDOFF_GRAVITY_DEPTH_PASS")
	if branch=="joe":
		var giants:int=0
		for z:Zombie000Base in manager.all_zombies_1d:
			if is_instance_valid(z) and not z.is_death and z.zombie_type==CharacterRegistry.ZombieType.Z024Gargantuar:
				giants+=1
				if not _check(z.can_process(),"summoned giant resumed"):return
		if not _check(giants==4,"four real giants landed"):return
	print("FURNACE_HANDOFF_PASS branch=",branch," phase=",survivor.boss_phase)
	Engine.time_scale=1.0
	await Stage.close(self,game)
	get_tree().quit(0)
