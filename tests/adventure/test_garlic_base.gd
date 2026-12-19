## 大蒜真实棋盘回归：转职书、周期时钟、护甲、伤害上限与死亡。
extends "res://tests/adventure/test_squash_promotions.gd"

const GARLIC:=CharacterRegistry.PlantType.P037Garlic
const Poison=preload("res://scripts/adventure/adventure_garlic_poison_effect.gd")
const IDs:Array[String]=["cheap_crop","endurance","healthy","tough_skin","solar","gloom","golden_leaf","reaper"]

func _run()->void:
	if not _check(OS.get_user_data_dir().contains("garlic-audit"),"isolated user profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	seed(37001)
	_catalog()
	if await _open_board():
		await _poison_clock()
		await _aura()
		await _extra()
	print("GARLIC_RESULT=", "PASS" if _failures==0 else "FAIL"," failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _open_board()->bool:
	var level:ResourceLevelData=load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	level.start_sun=50000
	level.prechosen_cards=[ResourceCardReference.create(ResourceCardReference.CardType.Plant,GARLIC)]
	Global.game_para=level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn")==OK,"native lawn"):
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

func _record(choices:Array[int])->PlantCardInstance:
	var card:=PlantCardInstance.new()
	card.uid="PC000037"
	card.plant_type=GARLIC
	card.stars=10
	for i:int in range(choices.size()):
		card.set_promotion(i+1,"promotion_garlic_"+IDs[choices[i]])
	return card

func _catalog()->void:
	var record:=_record([])
	for tier:int in range(1,5):
		var expected:Array[String]=[]
		for i:int in [tier*2-2,tier*2-1]:
			var id:String="promotion_garlic_"+IDs[i]
			expected.append(id)
			_check(ItemRegistry.has_item(id),"registered "+id)
		_check(LibraryRules.pool(tier,GARLIC)==expected,"library "+str(tier))
		_check(AdventurePromotionCatalog.options(record).map(func(b:Dictionary):return b.id)==expected,"research "+str(tier))
		record.set_promotion(tier,expected[0])
	var normal:Dictionary=AdventureResearchBattleEffects.new().card_stats(_record([]).to_dict(),50,7.5)
	var cheap:Dictionary=AdventureResearchBattleEffects.new().card_stats(_record([0]).to_dict(),50,7.5)
	_check(cheap.sun_cost==normal.sun_cost-25 and is_equal_approx(cheap.cooldown,normal.cooldown*0.5),"cost and cooldown")

func _garlic(row:int,col:int,choices:Array[int])->Plant037Garlic:
	var cell:PlantCell=_at(row,col)
	var record:=_record(choices)
	_check(AdventurePromotionCatalog.is_valid_chain(record),"valid route "+str(choices))
	_card.battle_card_data=record.to_dict()
	_card.plant_spawn_profile=PlantSpawnProfile.create(record.to_dict(),AdventureResearchBattleEffects.new())
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	var placed:bool=_game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	_check(placed,"real placement "+str(choices))
	return cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant037Garlic

func _enemy(row:int,col:int,kind:int=CharacterRegistry.ZombieType.Z001Norm,friendly:bool=false)->Zombie000Base:
	var cell:PlantCell=_at(row,col)
	var manager:ZombieManager=_game.zombie_manager
	var zombie:Zombie000Base=manager.create_norm_zombie(kind,manager.all_zombie_rows[row],{
		Zombie000Base.E_ZInitAttr.Lane:row,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false,
		Zombie000Base.E_ZInitAttr.StartsHypnotized:friendly,
	},cell.get_spawn_global_position())
	zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
	zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	zombie.drop_item_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	zombie.hp_component.set_spawn_max_health(10000)
	return zombie

func _poison_clock()->void:
	var z:=_enemy(2,4,CharacterRegistry.ZombieType.Z005Bucket)
	var hp:=z.hp_component as HpComponentZombie
	var armor:int=hp.curr_hp_armor1
	_check(Poison.apply_to(z,1),"first poison")
	_check(hp.curr_hp==10000 and Poison.active_stacks(z)==1,"no immediate tick")
	await _frames(30)
	Poison.apply_to(z,2)
	_check(hp.curr_hp==10000,"stack not hit")
	await _frames(35)
	_check(hp.curr_hp==9400 and hp.curr_hp_armor1==armor,"3 stacks at original one-second boundary")
	_check(z.body.change_color.get(BodyCharacter.E_ChangeColors.GarlicPoison)==Poison.GARLIC_TINT,"green channel")
	Poison.apply_to(z,2)
	await _frames(60)
	_check(hp.curr_hp==8400 and Poison.active_stacks(z)==5,"5 stacks one tick")
	z.update_lane()
	await _frames(60)
	_check(hp.curr_hp==7400 and Poison.active_stacks(z)==5,"retains poison through real lane switch")
	z.get_node(NodePath(Poison.NODE_NAME)).clear()
	_check(z.body.change_color.get(BodyCharacter.E_ChangeColors.GarlicPoison)==Color.WHITE,"tint cleared")
	print("POISON_HP=",hp.curr_hp," armor=",hp.curr_hp_armor1)
	await _clear()

func _aura()->void:
	var plant:=_garlic(2,3,[0,2])
	var a:=_enemy(1,4)
	var b:=_enemy(3,2)
	var out:=_enemy(0,4)
	var ally:=_enemy(2,4,CharacterRegistry.ZombieType.Z001Norm,true)
	await _frames(170)
	_check(Poison.active_stacks(a)==0,"no aura before 3 seconds")
	await _frames(15)
	_check(Poison.active_stacks(a)==1 and Poison.active_stacks(b)==1 and Poison.active_stacks(out)==0 and Poison.active_stacks(ally)==0,"3x3 hostility")
	_check(a.hp_component.curr_hp==10000,"first aura no immediate damage")
	await _frames(65)
	_check(a.hp_component.curr_hp==9800,"one layer 200 per second")
	await _frames(115)
	_check(Poison.active_stacks(a)==2,"six seconds stack")
	print("AURA stacks=",Poison.active_stacks(a)," hp=",a.hp_component.curr_hp)
	plant.be_shovel_kill()
	await _frames(65)
	_check(Poison.active_stacks(a)==2,"source removal retains poison")
	await _clear()

func _hit(plant:Plant000Base,damage:int,impact:CombatHitScope.PlantImpact=CombatHitScope.PlantImpact.DIRECT)->void:
	plant.be_hit_from(damage,null,BulletRegistry.AttackMode.Penetration,false,false,impact)

func _sun_count()->int:
	return _game.suns.get_child_count()

func _coin_count()->int:
	return _game.drop_item_manager.dim_coin.all_drop_coin_parent.get_child_count()


## 由扩展测试执行额外用例。
func _extra()->void:
	pass
