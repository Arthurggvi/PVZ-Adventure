## 大蒜受伤、亡语及全路线回归。
extends "res://tests/adventure/test_garlic_base.gd"

func _extra()->void:
	await _rewards()
	await _gloom()
	await _death()
	await _routes()
	await _instant_with_floor()

func _rewards()->void:
	var plant:=_garlic(2,3,[1,3,4,6])
	var hp:=plant.hp_component as HpComponentPlant
	var maximum:int=hp.max_hp
	var cap:int=floori(maximum*0.02)
	var normal_sun:int=_sun_count()
	var normal_coin:int=_coin_count()
	_hit(plant,999999)
	_check(hp.curr_hp==maximum-cap,"2 percent cap")
	for i:int in range(4):
		_hit(plant,999999)
	_check(hp.curr_hp==maximum-5*cap,"five capped hits")
	print("REWARD max=",maximum," cap=",cap," sun=",_sun_count()-normal_sun," gold=",_coin_count()-normal_coin)
	# 精确10000血池用于阈值与护甲，先清掉此前的不足阈值余数。
	await _clear_all()
	plant=_garlic(2,3,[1,3,4,6])
	hp=plant.hp_component
	hp.set_spawn_max_health(10000)
	normal_sun=_sun_count()
	normal_coin=_coin_count()
	hp.grant_bonus_armor(500)
	for i:int in range(3):
		_hit(plant,50000)
	_check(hp.curr_hp==9900 and hp.bonus_armor==0 and _coin_count()==normal_coin+1 and _sun_count()==normal_sun,"gold includes armor, sun excludes armor")
	_hit(plant,900,CombatHitScope.PlantImpact.CRUSH)
	_check(hp.curr_hp==9000 and _sun_count()==normal_sun+1 and _coin_count()==normal_coin+3,"crush bypass and thresholds")
	plant.be_hit_instantly(CombatHitScope.for_plant_attack(null,CombatHitScope.PlantImpact.CRUSH))
	_check(plant.is_death and _sun_count()==normal_sun+10 and _coin_count()==normal_coin+21,"lethal loss counted once")
	await _clear_all()

func _gloom()->void:
	var plant:=_garlic(2,3,[0,3,5])
	var z:=_enemy(2,4)
	plant.be_zombie_eat_once(z)
	_check(z.hp_component.brittleness_stacks==50,"bite adds fifty")
	await _frames(32)
	_check(z.hp_component.brittleness_stacks==50,"garlic lane change retains debuff")
	await _clear()

func _death()->void:
	var plant:=_garlic(2,3,[1,2,4,7])
	var a:=_enemy(1,3)
	var out:=_enemy(0,3)
	_hit(plant,999999)
	_check(plant.is_death and Poison.active_stacks(a)==20 and Poison.active_stacks(out)==0,"reaper twenty in range")
	_check(a.hp_component.curr_hp==10000,"reaper delayed")
	await _frames(65)
	_check(a.hp_component.curr_hp==6000,"twenty stacks 40 percent")
	await _clear()
	plant=_garlic(2,3,[1,2,4,7])
	a=_enemy(1,3)
	plant.be_shovel_kill()
	await _frames(5)
	_check(Poison.active_stacks(a)==0,"no shovel reaper")
	await _clear()

func _routes()->void:
	var baseline:=_garlic(2,3,[])
	var hp:int=baseline.hp_component.max_hp
	await _clear()
	for mask:int in range(16):
		var choices:Array[int]=[]
		for tier:int in range(4):
			choices.append(tier*2+((mask>>tier)&1))
		var plant:=_garlic(2,3,choices)
		_check(plant.hp_component.max_hp==(2*hp if choices[0]==1 else hp),"health route "+str(mask))
		await _clear()
	print("GARLIC_ROUTES=16")

func _clear_all()->void:
	await _clear()
	for coin:Node in _game.drop_item_manager.dim_coin.all_drop_coin_parent.get_children():
		coin.queue_free()
	await _frames(3)

## 原生必杀因生命下限而转入数值伤害时，皮糙肉厚仍不得把它裁成普通2%。
func _instant_with_floor()->void:
	var plant:=_garlic(2,3,[1,3,4,6])
	var hp:=plant.hp_component as HpComponentPlant
	hp.set_spawn_max_health(10000)
	hp.combat_minimum_hp=10
	var coins:int=_coin_count()
	var suns:int=_sun_count()
	plant.be_hit_instantly(CombatHitScope.for_plant_attack(null))
	_check(not plant.is_death and hp.curr_hp==10,"instant converted to numeric bypasses cap")
	_check(_sun_count()==suns+9 and _coin_count()==coins+19,"instant floor awards actual loss only")
	await _clear_all()
