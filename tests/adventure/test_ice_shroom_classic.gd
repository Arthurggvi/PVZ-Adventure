## 原版寒冰菇边界及转职回归入口。
extends "res://tests/adventure/test_ice_shroom_classic_base.gd"

func _run() -> void:
	if not OS.get_user_data_dir().contains("ice-classic-audit"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	seed(151515)
	if await _open_board():
		if OS.get_cmdline_user_args().has("--pool"):
			await _water()
		else:
			await _night()
			await _death_fuse()
			await _refreeze()
			await _crush()
			await _day()
			await _promotions()
	print("ICE_AUDIT_END failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

## 旧冻结被本次较短冻结覆盖；冷却窗口重新从施法起算。
func _refreeze()->void:
	var zombie:Zombie000Base=_enemy(Z.Z001Norm,0,5)
	await _frames(5)
	zombie.apply_ice_shroom_cold(6.0,20.0)
	_place(2,2)
	await _await_cast(zombie,10000,100)
	_check(_time(zombie,T.IceFreeze)>=2.95 and _time(zombie,T.IceFreeze)<=4.01,"repeat replaces longer freeze")
	_check(absf(_time(zombie,T.IceDecelerate)-20.0)<0.1,"repeat resets chill")
	_state("REFREEZE",zombie,10000)
	await _clear()

## 清醒免啃食，真实巨人压砸立即引爆。
func _crush()->void:
	var zombie:Zombie000Base=_enemy(Z.Z001Norm,0,5)
	var giant:Zombie000Base=_enemy(Z.Z024Gargantuar,1,5)
	await _frames(5)
	_place(2,2)
	var plant:Plant000Base=_at(2,2).plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm]
	await _frames(5)
	var health:int=plant.hp_component.curr_hp
	plant.be_zombie_eat(99999,zombie)
	_check(is_instance_valid(plant) and not plant.is_death and plant.hp_component.curr_hp==health,"awake bite immune")
	_at(2,2).be_gargantuar_attack(giant)
	_check(zombie.hp_component.get_all_hp()==9980 and zombie.is_cold_frozen(),"crush triggers instant blast")
	_state("CRUSH",zombie,10000)
	await _clear()

## 真实泳池中的鸭子圈僵尸固定冻结三秒。
func _water()->void:
	var zombie:Zombie000Base=_enemy(Z.Z011Duckytube,2,5)
	for i:int in range(120):
		if zombie.is_swimming:
			break
		await _frames(1)
	_check(zombie.is_swimming,"pool target swimming")
	_place(0,2)
	await _await_cast(zombie,zombie.hp_component.get_all_hp(),100)
	_check(absf(_time(zombie,T.IceFreeze)-3.0)<0.1,"water three seconds")
	_check(absf(_time(zombie,T.IceDecelerate)-20.0)<0.1,"water total twenty")
	_state("POOL",zombie,10000)
	await _clear()

## 两条四转路线覆盖全部八本技能书，走正式卡槽和伤害入口。
func _promotions()->void:
	_game.game_para.is_day=false
	var routes:Array=[["cheap_crop","deep_cold","world","tundra"],["regeneration","quick_freeze","echo","dynasty"]]
	for i:int in range(routes.size()):
		var zombie:Zombie000Base=_enemy(Z.Z001Norm,0,5)
		await _frames(5)
		var record:=PlantCardInstance.new()
		record.uid="PC000015"
		record.plant_type=ICE
		record.stars=10
		for j:int in range(4):
			record.set_promotion(j+1,"promotion_ice_shroom_"+routes[i][j])
		_check(AdventurePromotionCatalog.is_valid_chain(record),"valid promotion route")
		_card.battle_card_data=record.to_dict()
		_card.plant_spawn_profile=PlantSpawnProfile.create(record.to_dict(),AdventureResearchBattleEffects.new())
		var wall:Plant000Base=_at(4,2).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
		wall.hp_component.set_spawn_max_health(1000)
		wall.hp_component.curr_hp=100
		var other:Card=_game.card_manager.card_slot_battle.curr_cards[1]
		other.set_card_cool_end()
		other.add_cooldown_penalty(40)
		_place(2,2)
		var sun:int=_game.card_manager.card_slot_battle.sun_value
		var frames:int=await _await_cast(zombie,10000,100)
		_check(frames>0,"promoted cast "+str(i))
		if i==0:
			var deep:Dictionary=AdventureDeepCold.capture(zombie)
			print("DEEP ",deep," damage=",10000-zombie.hp_component.get_all_hp())
			_check(float(deep.get("freeze",0.0))>=5.9 and float(deep.get("freeze",0.0))<=8.1,"deep freeze")
			_check(zombie.hp_component.get_all_hp()==6980,"tundra plus original damage")
			_check(zombie.hp_component.brittleness_stacks==50,"tundra brittleness")
			_check(absf(float(deep.get("slow",0.0))-24.0)<0.1,"deep total 24 seconds")
			_check(_game.zombie_manager.zombie_wave_manager.is_advancement_suspended,"world suspends wave")
			zombie.cancel_ice()
			_check(zombie.is_cold_frozen(),"deep survives fire")
			await _frames(500)
			_check(not _game.zombie_manager.zombie_wave_manager.is_advancement_suspended,"world resumes wave")
		else:
			_check(_time(zombie,T.IceFreeze)>=5.9 and _time(zombie,T.IceFreeze)<=8.1,"quick freeze")
			_check(absf(_time(zombie,T.IceDecelerate)-22.0)<0.1,"quick total")
			_check(_game.card_manager.card_slot_battle.sun_value==sun+15,"quick sun reward")
			_check(other._cool_timer<21.0,"echo halves cooldown")
			_check(_card._cool_timer<47.0,"regeneration and quick cooldown")
			_check(wall.hp_component.curr_hp==600,"dynasty healing")
			_check(is_equal_approx(wall.influence_speed_factors.get(F.Dynasty,1.0),2.0),"dynasty double speed")
			print("QUICK cooldown=",_card._cool_timer," echo=",other._cool_timer)
		await _clear()
