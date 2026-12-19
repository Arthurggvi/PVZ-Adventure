## 原生泳池中潜水僵尸的大蒜改道与再次索敌回归。
extends "res://tests/adventure/test_garlic_classic.gd"

func _open_board()->bool:
	var level:ResourceLevelData=load("res://resources/level_date_resource/mode_adventure/adventure_03_pool.tres").duplicate(true)
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	level.start_sun=50000
	level.prechosen_cards=[ResourceCardReference.create(ResourceCardReference.CardType.Plant,GARLIC)]
	Global.game_para=level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame02Back.tscn")==OK,"native pool"):
		return false
	for i:int in range(480):
		await get_tree().physics_frame
		_game=Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots:CardSlotBattle=_game.card_manager.card_slot_battle
			if slots!=null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context==Card.CardContext.Battle:
				_card=slots.curr_cards[0]
				return true
	return _check(false,"native card ready")

func _state(z:Zombie012Snorkle)->Dictionary:
	var playback:AnimationNodeStateMachinePlayback=z.anim_component.animation_tree.get("parameters/StateMachine/playback")
	return {"lane":z.lane,"pos":str(z.global_position),"swimming":z.is_swimming,"status":z.curr_be_attack_status,"attack":z.is_attack,"factors":str(z.move_component.move_factors),"move":z.move_component.is_move,"speed":z.speed_factor_product(),"animation":str(playback.get_current_node()),"time":playback.get_current_play_position(),"garlic":z.has_garlic_reaction(),"target":str(z.attack_component.detect_component.enemy_can_be_attacked)}

func _run()->void:
	if not OS.get_user_data_dir().contains("snorkel-garlic-audit"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	seed(12037)
	if await _open_board():
		await _swim_trial(2,3)
		await _swim_trial(3,2)
		await _duel(2,true)
		await _duel(3,false)
		await _swim_trial(2,3,&"tier5")
		await _duel(2,true,&"tier5")
		await _duel(3,false,&"tier5")
	print("SNORKEL_GARLIC_RESULT failures=",_failures)
	get_tree().quit(int(_failures>0))

## 同一原生工厂；高阶对照必须先实际安装能力再魅惑。
func _spawn_snorkel(row:int,col:int,tier:StringName)->Zombie012Snorkle:
	var cell:PlantCell=_at(row,col)
	var manager:ZombieManager=_game.zombie_manager
	var modifier:ZombieSpawnModifier=AdventureZombieTierBinding.new(tier) if not tier.is_empty() else null
	var z:Zombie012Snorkle=manager.create_norm_zombie(Z.Z012Snorkle,manager.all_zombie_rows[row],{
		Zombie000Base.E_ZInitAttr.Lane:row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false,
	},cell.get_spawn_global_position(),Callable(),modifier) as Zombie012Snorkle
	if is_instance_valid(z):
		z.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
		z.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		z.drop_item_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
		z.hp_component.set_spawn_max_health(10000)
	return z

func _swim_trial(row:int,dest:int,tier:StringName=&"")->void:
	var cell:PlantCell=_at(row,3)
	_check(cell.create_plant(CharacterRegistry.PlantType.P017LilyPad,false,false)!=null,"lily support")
	var plant:Plant037Garlic=_native(row,3)
	if not tier.is_empty():
		plant.hp_component.set_spawn_max_health(4000) # 测试耐久，防止五阶先吃死目标。
	var plant_hp:int=plant.hp_component.curr_hp
	var z:Zombie012Snorkle=_spawn_snorkel(row,5,tier)
	if not _check(z!=null,"native snorkel"):
		return
	# 等实际入水动画完成才释放行走/攻击；不手动写潜水状态。
	_check(await _until(func():return z.is_swimming and z.curr_be_attack_status==Zombie000Base.E_BeAttackStatusZombie.IsDownPool,300),"submerged")
	z.attack_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
	z.move_component.update_move_factor(false,MoveComponent.E_MoveFactor.IsDisable)
	z.global_position.x=_at(row,4).get_spawn_global_position().x-42.0
	var water_changes:Array[bool]=[]
	z.swim_box_component.water_contact_area.water_contact_changed.connect(func(value:bool):water_changes.append(value))
	var reaction:int=-1
	var shift:int=-1
	var end:int=-1
	var final_start:float=0.0
	var last:String=""
	for i:int in range(480):
		await get_tree().physics_frame
		if not is_instance_valid(z): break
		var s:Dictionary=_state(z)
		var key:String=str([s.lane,s.swimming,s.status,s.attack,s.factors,s.animation,s.garlic])
		if key!=last or i%60==0:
			print("TRACE ",i," ",JSON.stringify(s))
			last=key
		if reaction<0 and z.has_garlic_reaction(): reaction=i
		if shift<0 and z.lane!=row: shift=i
		if shift>=0 and end<0 and not z.has_garlic_reaction() and not z.move_component._forced_motions.has(MoveComponent.E_ForcedMotion.LaneShift):
			end=i
			final_start=z.global_position.x
		if end>=0 and i-end>=120: break
	_check(reaction>=0 and shift>=0 and end>=0 and z.lane==dest,"actual garlic lane switch and release")
	_check(end>=0 and final_start-z.global_position.x>10.0,"forward swim after lane switch")
	_check(z.is_swimming and z.curr_be_attack_status==Zombie000Base.E_BeAttackStatusZombie.IsDownPool and z.move_component.is_move,"stable underwater locomotion")
	_check(water_changes.is_empty(),"water-to-water transfer publishes no false exit")
	var next_cell:PlantCell=_at(dest,1)
	_check(next_cell.create_plant(CharacterRegistry.PlantType.P017LilyPad,false,false)!=null,"next target support")
	var next:Plant000Base=next_cell.create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	_check(is_instance_valid(next),"next target")
	if is_instance_valid(next):
		var hp:int=next.hp_component.curr_hp
		_check(await _until(func():return next.hp_component.curr_hp<hp,600),"resumed actual attack in new row")
	_check(plant.hp_component.curr_hp<plant_hp,"actual garlic bite dealt damage")
	print("SWIM_TRIAL tier=",tier," row=",row," reaction=",reaction," shift=",shift," end=",end," damage=",plant_hp-plant.hp_component.curr_hp," moved=",final_start-z.global_position.x)
	await _clear()

## Both opponents enter the pool through the original swim animation; no manual target/status injection.
func _duel(row:int,friendly_wins:bool,tier:StringName=&"")->void:
	var ally:Zombie012Snorkle=_spawn_snorkel(row,2,tier)
	var enemy:Zombie012Snorkle=_spawn_snorkel(row,5,tier)
	if not _check(is_instance_valid(ally) and is_instance_valid(enemy),"native opposing snorkels"):
		return
	_check(await _until(func():return ally.is_swimming and enemy.is_swimming and ally.curr_be_attack_status==Zombie000Base.E_BeAttackStatusZombie.IsDownPool and enemy.curr_be_attack_status==Zombie000Base.E_BeAttackStatusZombie.IsDownPool,300),"both submerged")
	ally.be_hypno()
	_check(ally.is_hypno and _game.zombie_manager.all_zombies_be_hypno.has(ally),"real charm transition and roster")
	var winner:Zombie012Snorkle=ally if friendly_wins else enemy
	var loser:Zombie012Snorkle=enemy if friendly_wins else ally
	# 保留原生掉头死亡阈值以上足够生命，双方都有多个真实啃食周期。
	loser.hp_component.set_spawn_max_health(loser.hp_component.death_hp+(1000 if not tier.is_empty() else 220))
	ally.global_position.x=320.0
	enemy.global_position.x=395.0
	for z:Zombie012Snorkle in [ally,enemy]:
		z.attack_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
		z.move_component.update_move_factor(false,MoveComponent.E_MoveFactor.IsDisable)
	var winner_hp:int=winner.hp_component.curr_hp
	var bitten:bool=false
	var killed:bool=false
	var last:String=""
	for i:int in range(480):
		await get_tree().physics_frame
		if not is_instance_valid(winner): break
		var state:Dictionary={"winner":_state(winner),"loser":_state(loser) if is_instance_valid(loser) else {}}
		var key:String=str([winner.is_attack,winner.curr_be_attack_status,loser.is_attack if is_instance_valid(loser) else false])
		if i%60==0 or key!=last:
			print("DUEL ",i," ",JSON.stringify(state))
			last=key
		bitten=bitten or winner.hp_component.curr_hp<winner_hp
		if not is_instance_valid(loser) or loser.is_death:
			killed=true
			break
	_check(bitten and killed,"opposite snorkels deal real melee damage")
	var x:float=winner.global_position.x
	await _frames(180)
	var distance:float=(winner.global_position.x-x)*(1.0 if friendly_wins else -1.0)
	_check(killed and winner.is_swimming and not winner.is_attack and winner.curr_be_attack_status==Zombie000Base.E_BeAttackStatusZombie.IsDownPool and winner.move_component.is_move and distance>15.0,"duel survivor resumes correct direction")
	print("DUEL_END tier=",tier," friendly_wins=",friendly_wins," killed=",killed," bitten=",bitten," distance=",distance," state=",JSON.stringify(_state(winner)))
	await _clear()
