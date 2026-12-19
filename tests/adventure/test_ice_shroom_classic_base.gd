## 寒冰菇原版引信及冻结、减速、物种资格的真实战斗回归。
extends "res://tests/adventure/test_squash_promotions.gd"
const ICE := CharacterRegistry.PlantType.P015IceShroom
const COFFEE := CharacterRegistry.PlantType.P036CoffeeBean
const Z := CharacterRegistry.ZombieType
const T := Character000Base.E_TimerType
const F := Character000Base.E_Influence_Speed_Factor

func _open_board() -> bool:
	var pool: bool=OS.get_cmdline_user_args().has("--pool")
	var path: String="res://resources/level_date_resource/mode_adventure/adventure_03_pool.tres" if pool else "res://resources/level_date_resource/mode_adventure/adventure_01_day.tres"
	var level: ResourceLevelData=load(path).duplicate(true)
	level.is_day=false
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	level.start_sun=50000
	level.prechosen_cards=[ResourceCardReference.create(ResourceCardReference.CardType.Plant,ICE),ResourceCardReference.create(ResourceCardReference.CardType.Plant,COFFEE)]
	Global.game_para=level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame02Back.tscn" if pool else "res://scenes/main/MainGame01Front.tscn")==OK,"open real board"):
		return false
	for i: int in range(420):
		await get_tree().physics_frame
		_game=Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle=_game.card_manager.card_slot_battle
			if slots!=null and slots.curr_cards.size()>=2 and slots.curr_cards[0].card_context==Card.CardContext.Battle:
				_card=slots.curr_cards[0]
				return true
	return _check(false,"battle ready")

func _place(row:int,col:int,card_index:int=0)->bool:
	var card: Card=_game.card_manager.card_slot_battle.curr_cards[card_index]
	card.set_card_cool_end()
	card.judge_card_ready()
	_game.hand_manager._click_card(card)
	var result:bool=_game.hand_manager.hm_character.click_cell(_at(row,col))
	_game.hand_manager._cancel_selection()
	return _check(result,"native card placement "+str(card_index))

func _enemy(kind:int,row:int,col:int,hypno:bool=false,offset:float=0.0)->Zombie000Base:
	var cell:PlantCell=_at(row,col)
	var mgr:ZombieManager=_game.zombie_manager
	var zombie:Zombie000Base=mgr.create_norm_zombie(kind,mgr.all_zombie_rows[row],{
		Zombie000Base.E_ZInitAttr.Lane:row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false,
		Zombie000Base.E_ZInitAttr.StartsHypnotized:hypno,
	},cell.get_spawn_global_position()+Vector2(offset,0))
	if _check(is_instance_valid(zombie),"spawn "+str(kind)):
		zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		zombie.hp_component.set_spawn_max_health(10000)
		zombie.drop_item_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	return zombie

func _time(zombie:Character000Base,kind:Character000Base.E_TimerType)->float:
	var timer:Timer=zombie.all_timer.get(kind) as Timer
	return timer.time_left if is_instance_valid(timer) else 0.0

func _state(label:String,zombie:Zombie000Base,before:int)->void:
	if not is_instance_valid(zombie):
		print(label," gone")
		return
	print(label," damage=",before-zombie.hp_component.get_all_hp()," frozen=",zombie.is_cold_frozen(),
		" cold=",zombie.is_cold_slowed()," freeze_left=",snappedf(_time(zombie,T.IceFreeze),0.001),
		" slow_left=",snappedf(_time(zombie,T.IceDecelerate),0.001),
		" followup=",zombie.time_ice_end_decelerate," cold_factor=",zombie.raw_cold_rate(),
		" status=",zombie.curr_be_attack_status," hypno=",zombie.is_hypno,
		" resilience=",zombie.has_control_resilience())

func _await_cast(zombie:Zombie000Base,previous:int,maximum:int)->int:
	for i:int in range(maximum):
		await get_tree().physics_frame
		if zombie.hp_component.get_all_hp()<previous:
			return i+1
	return -1

func _night()->void:
	var names:Array[String]=["norm","chilled","balloon","pogo","zamboni","digger","pole","hypno","offscreen","bucket"]
	var units:Array[Zombie000Base]=[
		_enemy(Z.Z001Norm,0,5),
		_enemy(Z.Z001Norm,1,5),
		_enemy(Z.Z017Balloon,2,5),
		_enemy(Z.Z019Pogo,3,5),
		_enemy(Z.Z013Zamboni,4,5),
		_enemy(Z.Z018Digger,0,7),
		_enemy(Z.Z004PoleVaulter,1,7),
		_enemy(Z.Z001Norm,2,7,true),
		_enemy(Z.Z001Norm,3,8,false,150.0),
		_enemy(Z.Z005Bucket,4,7)
	]
	await _frames(5)
	var health:Array[int]=[]
	for zombie:Zombie000Base in units:
		health.append(zombie.hp_component.get_all_hp() if is_instance_valid(zombie) else -1)
	units[1].be_ice_decelerate(10.0)
	var speed:float=units[0].speed_factor_product()
	var sun:int=_game.card_manager.card_slot_battle.sun_value
	_place(2,2)
	var fuse:int=await _await_cast(units[0],health[0],240)
	print("NIGHT_FUSE_FRAMES=",fuse," SUN_COST=",sun-_game.card_manager.card_slot_battle.sun_value," CARD_COOLDOWN_CONFIG=",Global.character_registry.get_plant_info(ICE,CharacterRegistry.PlantInfoAttribute.CoolTime))
	for i:int in range(units.size()):
		_state("AT_CAST "+names[i],units[i],health[i])
	_check(abs(fuse-60)<=1,"one-second fuse")
	_check(sun-_game.card_manager.card_slot_battle.sun_value==75,"75 sun")
	for i:int in [0,1,6,9]:
		_check(health[i]-units[i].hp_component.get_all_hp()==20,"20 damage "+names[i])
		_check(units[i].is_cold_frozen(),"frozen "+names[i])
		_check(absf(_time(units[i],T.IceDecelerate)-20.0)<0.1,"parallel 20s "+names[i])
	_check(_time(units[0],T.IceFreeze)>=3.95 and _time(units[0],T.IceFreeze)<=6.01,"fresh range")
	_check(_time(units[1],T.IceFreeze)>=2.95 and _time(units[1],T.IceFreeze)<=4.01,"chilled range")
	for i:int in [2,3]:
		_check(health[i]==units[i].hp_component.get_all_hp() and not units[i].is_cold_frozen() and units[i].is_cold_slowed(),"slow-only "+names[i])
	for i:int in [4,5,7]:
		_check(health[i]==units[i].hp_component.get_all_hp() and not units[i].is_cold_slowed(),"immune "+names[i])
	_check(is_zero_approx(units[0].speed_factor_product()),"frozen stops motion")
	print("FROZEN_SPEED_RATIO=",units[0].speed_factor_product()/speed)
	var late:Zombie000Base=_enemy(Z.Z001Norm,0,6)
	await _frames(12)
	_state("LATE_SPAWN",late,10000)
	_check(not late.is_cold_slowed() and late.hp_component.get_all_hp()==10000,"late spawn unaffected")
	units[1].cancel_ice()
	_check(not units[1].is_cold_slowed() and not units[1].is_cold_frozen(),"fire cancellation")
	_state("AFTER_FIRE_CANCEL",units[1],health[1])
	var thaw:int=12
	while units[0].is_cold_frozen() and thaw<420:
		await get_tree().physics_frame
		thaw+=1
	print("THAW_FRAME_DELTA=",thaw," THAW_SPEED_RATIO=",units[0].speed_factor_product()/speed)
	_state("AT_THAW",units[0],health[0])
	_check(absf(units[0].speed_factor_product()/speed-0.5)<0.01,"thawed half speed")
	var end:int=thaw
	while units[0].is_cold_slowed() and end<1500:
		await get_tree().physics_frame
		end+=1
	print("COLD_END_FRAME_DELTA=",end," RESTORED_SPEED_RATIO=",units[0].speed_factor_product()/speed)
	_check(abs(end-1200)<=2 and absf(units[0].speed_factor_product()/speed-1.0)<0.01,"total 20 seconds")
	await _clear()

func _death_fuse()->void:
	var zombie:Zombie000Base=_enemy(Z.Z001Norm,0,5)
	await _frames(5)
	_place(2,2)
	var plant:Plant000Base=_at(2,2).plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm]
	await _frames(5)
	plant.be_attacked_bullet(999999,BulletRegistry.AttackMode.Penetration,false,false)
	await _frames(2)
	_state("KILLED_BEFORE_FUSE",zombie,10000)
	_check(zombie.hp_component.get_all_hp()==10000 and not zombie.is_cold_slowed(),"ordinary destruction does not trigger")
	await _clear()

func _day()->void:
	_game.game_para.is_day=true
	var zombie:Zombie000Base=_enemy(Z.Z001Norm,0,5)
	await _frames(5)
	_place(2,2)
	await _frames(180)
	var plant:Plant000Base=_at(2,2).plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm]
	print("DAY_SLEEP=",is_instance_valid(plant) and plant.is_sleeping," DAMAGE_BEFORE_COFFEE=",10000-zombie.hp_component.get_all_hp())
	_check(is_instance_valid(plant) and plant.is_sleeping and zombie.hp_component.get_all_hp()==10000,"day sleep prevents cast")
	_place(2,2,1)
	var frames:int=await _await_cast(zombie,10000,420)
	print("COFFEE_TO_CAST_FRAMES=",frames)
	_state("DAY_AFTER_COFFEE",zombie,10000)
	_check(frames>0 and zombie.hp_component.get_all_hp()==9980,"coffee wakes then casts")
	await _clear()
