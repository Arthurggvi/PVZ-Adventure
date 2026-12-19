## 磁力菇转职与宿主绑定的正式棋盘回归。
extends "res://tests/adventure/test_magnet_original.gd"

const IDS:Array[String]=["eternity","flux","field","slingshot","conversion","gravity","phobia","attachment"]

func _run()->void:
	if not _check(OS.get_user_data_dir().contains("magnet-promotion-audit"),"isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	seed(32012)
	_catalog()
	if await _open_board():
		await _eternity()
		await _batch()
		await _gravity()
		await _slingshot()
		await _attachment()
		await _host_combat()
	print("MAGNET_PROMOTION_RESULT=","PASS" if _failures==0 else "FAIL"," failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _record(choices:Array[int])->PlantCardInstance:
	var record:=PlantCardInstance.new()
	record.uid="PC000032"
	record.plant_type=MAGNET
	record.stars=10
	for i:int in choices.size():
		record.set_promotion(i+1,"promotion_magnet_"+IDS[choices[i]])
	return record

func _catalog()->void:
	var record:=_record([])
	for tier:int in range(1,5):
		var expected:Array[String]=[]
		for i:int in [tier*2-2,tier*2-1]:
			var id:String="promotion_magnet_"+IDS[i]
			expected.append(id)
			_check(ItemRegistry.has_item(id),"book "+id)
		_check(LibraryRules.pool(tier,MAGNET)==expected,"library "+str(tier))
		_check(AdventurePromotionCatalog.options(record).map(func(b:Dictionary):return b.id)==expected,"research "+str(tier))
		record.set_promotion(tier,expected[0])
	for mask:int in range(16):
		var choices:Array[int]=[]
		for tier:int in range(4):
			choices.append(tier*2+((mask>>tier)&1))
		_check(AdventurePromotionCatalog.is_valid_chain(_record(choices)),"route "+str(mask))
	var stats:Dictionary=AdventureResearchBattleEffects.new().card_stats(_record([1,2,4,7]).to_dict(),100,7.5)
	_check(is_equal_approx(stats.cooldown,6.75),"half cooldown then +3")

func _promoted(row:int,col:int,choices:Array[int],expected:bool=true)->Plant032MagnetShroom:
	var cell:PlantCell=_at(row,col)
	var record:=_record(choices)
	_card.battle_card_data=record.to_dict()
	_card.plant_spawn_profile=PlantSpawnProfile.create(record.to_dict(),AdventureResearchBattleEffects.new())
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	var placed:bool=_game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	_check(placed==expected,"place "+str(choices)+" expected "+str(expected))
	if not placed:
		return null
	var base:Variant=cell._companion_plants.get(int(MAGNET))
	if is_instance_valid(base):
		return base as Plant032MagnetShroom
	return cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant032MagnetShroom

func _wall(row:int,col:int)->Plant000Base:
	return _at(row,col).create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)

func _eternity()->void:
	_game.game_para.is_day=true
	var far:=_iron_enemy(4,7)
	var plant:=_promoted(0,1,[0])
	await _frames(12)
	_check(not plant.is_sleeping and _taken(far),"eternity in daylight and far lane")
	await _clear()
	_game.game_para.is_day=false

func _batch()->void:
	var wall:=_wall(2,3)
	var units:Array[Zombie000Base]=[]
	var total:int=0
	for i:int in range(14):
		var z:=_iron_enemy(2,4)
		var hp:=z.hp_component as HpComponentZombie
		hp.curr_hp_armor1=100+i*10
		units.append(z)
	var plant:=_promoted(2,2,[1,2,4,6])
	await _frames(8)
	var component:MagnetComponent=plant.magnet_component
	_check(component.cycle.items.size()==13,"1+2+10 capacity")
	for item:Dictionary in component.cycle.items:
		total+=int(item.hp)
	var taken:int=0
	for z:Zombie000Base in units:
		if _taken(z):
			taken+=1
	_check(taken==13 and total>0,"13 actual equipment claims")
	_check(absf(component.attack_cd_timer.get_base_time_left()-19.5)<0.4,"7.5+12 seconds")
	_check(wall.hp_component.bonus_armor==0,"no premature conversion")
	component.attack_cd_timer.start_scaled(0.05)
	await _frames(8)
	_check(wall.hp_component.bonus_armor==total,"conversion equals actual remaining equipment")
	print("BATCH count=",taken," durability=",total)
	await _clear()

func _gravity()->void:
	var z:=_iron_enemy(2,3)
	var victim:=_spawn(_at(2,3),5000)
	var outside:=_spawn(_at(2,5),5000)
	victim.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	outside.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	var start:float=victim.global_position.x
	_promoted(2,2,[1,2,5])
	await _frames(40)
	_check(_taken(z) and victim.hp_component.curr_hp==4400,"gravity 600")
	_check(absf(victim.global_position.x-start-_game.board.local_pitch(_at(2,3)).x)<3.0,"one cell displacement")
	_check(outside.hp_component.curr_hp==5000,"gravity outside unaffected")
	await _clear()

func _slingshot()->void:
	var z:=_iron_enemy(1,4)
	z.hp_component.set_spawn_max_health(5000)
	z.hp_component.curr_hp_armor1=720
	var outside:=_spawn(_at(4,3),5000)
	outside.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	var wall:=_wall(2,3)
	var plant:=_promoted(2,2,[1,3,4])
	await _frames(8)
	_check(_taken(z),"slingshot captures equipment")
	plant.magnet_component.attack_cd_timer.start_scaled(0.05)
	await _frames(80)
	_check(z.hp_component.curr_hp==4280 and outside.hp_component.curr_hp==5000,"three lane throw actual durability")
	_check(wall.hp_component.bonus_armor==720,"same snapshot armor")
	await _clear()

func _attachment()->void:
	var empty:=_promoted(0,2,[0,2,4,7])
	_check(is_instance_valid(empty) and not empty.is_floor_companion() and empty.hurt_box_component.is_enabling,"empty normal magnet")
	_check(_at(0,2).plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm]==empty,"normal occupies grid")
	var host:=_wall(2,2)
	var shell:=_at(2,2).create_plant(CharacterRegistry.PlantType.P031Pumpkin,false,false)
	var base:=_promoted(2,2,[0,2,4,7])
	_check(is_instance_valid(base) and base.is_floor_companion() and base.attached_host()==host,"bound to normal host not pumpkin")
	_check(_at(2,2).plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm]==host and _at(2,2).plant_in_cell[CharacterRegistry.PlacePlantInCell.Shell]==shell,"both original slots unchanged")
	_check(not base.hurt_box_component.is_enabling and base.hp_component.is_damage_immune(),"not separately targetable")
	_check(_at(2,2).first_companion_plant()==null,"not in companion target list")
	_check(base.body.has_node("MagnetAttachmentBase") and not empty.body.has_node("MagnetAttachmentBase"),"base only on occupied grid")
	_promoted(2,2,[0,2,4,7],false)
	shell.character_death_disappear()
	await _frames(5)
	_check(is_instance_valid(base) and not base.is_death,"pumpkin death preserves base")
	_check(_at(2,2).relocate_plant(host,_at(2,3)),"relocate host")
	await _frames(5)
	_check(is_instance_valid(base) and base.plant_cell==_at(2,3) and base.attached_host()==host,"base follows host")
	var ref:WeakRef=weakref(base)
	host.be_shovel_kill()
	await _frames(6)
	_check(ref.get_ref()==null and not _at(2,3)._companion_plants.has(int(MAGNET)),"host removal retires base")
	await _clear()

## 南瓜的正常索敌顺序、范围伤害名单及消化中的宿主死亡。
func _host_combat()->void:
	var cell:PlantCell=_at(2,2) # 宿主、外壳和基座共占同一格。
	var host:=_wall(2,2)
	var front:=_wall(2,3)
	var shell:=cell.create_plant(CharacterRegistry.PlantType.P031Pumpkin,false,false)
	var base:=_promoted(2,2,[1,3,4,7])
	var zombie:=_iron_enemy(2,4)
	zombie.hp_component.set_spawn_max_health(5000)
	zombie.hp_component.curr_hp_armor1=750
	await _frames(12)
	_check(base.magnet_component.is_attack_cd and _taken(zombie),"attached real attack source")
	_check(cell.living_plants().size()==2 and cell.living_plants(true).size()==3,"base omitted only from independent plants")
	var attack:=zombie.attack_component as AttackComponentZombieNorm # 原生啃食器的实际保护层查询。
	_check(attack.detect_component.get_first_be_hit_plant_in_cell(host,true)==shell,"pumpkin receives normal bite")
	shell.be_zombie_eat(100000,zombie)
	await _frames(3)
	_check(is_instance_valid(base) and attack.detect_component.get_first_be_hit_plant_in_cell(host,true)==host,"shell dead, host next")
	base.be_attack_to_death(false)
	_check(not base.is_death,"forced attack cannot kill base")
	base.hp_component.set_immunity_source(320032,true) # 模拟额外技能无敌，宿主死亡仍须无条件退场。
	var base_ref:WeakRef=weakref(base)
	host.be_zombie_eat(100000,zombie)
	_check(base.is_death and not cell._companion_plants.has(int(MAGNET)),"host bite death releases base immediately")
	await _frames(500)
	_check(base_ref.get_ref()==null and front.hp_component.bonus_armor==0 and zombie.hp_component.curr_hp==5000,"unfinished digestion canceled on host death")
	await _clear()
