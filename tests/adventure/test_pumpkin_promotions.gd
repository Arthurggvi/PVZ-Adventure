extends "res://tests/adventure/test_squash_promotions.gd"
## Real card-slot and board regression for all eight pumpkin books.
const P = CharacterRegistry.PlantType
const SLOT = CharacterRegistry.PlacePlantInCell
const IDS: Array[String] = ["double","repair","transfer","armor","regen","rage","cap","freeze"]
const UID = "PC000031"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("pumpkin-promotion-audit"), "isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_catalog()
	if await _open_board():
		await _transfer_regen_cap()
		await _repair_death()
		await _shovel_death()
	print("PUMPKIN_PROMOTION_RESULT=", "PASS" if _failures==0 else "FAIL", " failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _record(choices: Array[int], uid: String=UID) -> PlantCardInstance:
	var record := PlantCardInstance.new()
	record.uid=uid
	record.plant_type=P.P031Pumpkin
	record.stars=10
	for tier:int in choices.size():
		record.set_promotion(tier+1,"promotion_pumpkin_"+IDS[choices[tier]])
	return record

func _catalog() -> void:
	for mask:int in range(16):
		var choices:Array[int]=[]
		for tier:int in range(4):
			choices.append(tier*2+((mask>>tier)&1))
		_check(AdventurePromotionCatalog.is_valid_chain(_record(choices)), "route "+str(mask))
	for tier:int in range(1,5):
		var pool:Array[String]=LibraryRules.pool(tier,P.P031Pumpkin)
		for index:int in [tier*2-2,tier*2-1]:
			var id:String="promotion_pumpkin_"+IDS[index]
			_check(ItemRegistry.has_item(id) and pool.has(id), "book registry "+id)
	var plain:Dictionary=AdventureResearchBattleEffects.new().card_stats(_record([]).to_dict(),125,30.0)
	var repair:Dictionary=AdventureResearchBattleEffects.new().card_stats(_record([1]).to_dict(),125,30.0)
	_check(is_equal_approx(repair.cooldown,plain.cooldown*0.75), "repair cooldown")

func _open_board() -> bool:
	var level:ResourceLevelData=load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.is_day=true
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	level.start_sun=50000
	level.prechosen_cards=[ResourceCardReference.create(ResourceCardReference.CardType.Plant,P.P031Pumpkin)]
	Global.game_para=level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn")==OK,"open board"):
		return false
	for i:int in range(480):
		await get_tree().physics_frame
		_game=Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots:CardSlotBattle=_game.card_manager.card_slot_battle
			if slots!=null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context==Card.CardContext.Battle:
				_card=slots.curr_cards[0]
				return true
	return _check(false,"card ready")

func _configure(choices:Array[int],uid:String=UID)->void:
	var record:=_record(choices,uid)
	_card.battle_card_data=record.to_dict()
	_card.plant_spawn_profile=PlantSpawnProfile.create(record.to_dict(),AdventureResearchBattleEffects.new())
	_card._apply_profile_card_stats()

func _click(cell:PlantCell,expected:bool=true)->Plant031Pumpkin:
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	var placed:bool=_game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	_check(placed==expected,"placement expected "+str(expected))
	return cell.plant_in_cell.get(SLOT.Shell) as Plant031Pumpkin

func _hit(plant:Plant000Base,amount:int,scope:CombatHitScope=null,receipt:Variant=null)->void:
	plant.hp_component.Hp_loss(amount,BulletRegistry.AttackMode.Norm,true,false,true,0,-1,receipt,scope)

func _transfer_regen_cap()->void:
	var cell:=_at(2,2)
	var body:=cell.create_plant(P.P004WallNut,false,false)
	var negative:=AdventurePlantNegativeEffects
	_check(negative.apply(body,negative.Kind.DEGRADATION,1,0.1),"old debuff")
	_hit(body,600)
	var baseline:=_record([])
	var profile:=PlantSpawnProfile.create(baseline.to_dict(),AdventureResearchBattleEffects.new())
	var plain:=_at(0,2).create_plant(P.P031Pumpkin,false,false,false,false,profile)
	_configure([0,2,4,6])
	var shell:=_click(cell)
	if not _check(is_instance_valid(shell) and is_instance_valid(plain),"promoted and plain shell"):
		return
	var max_hp:int=shell.hp_component.max_hp
	_check(max_hp==plain.hp_component.max_hp*2,"double maximum after stars")
	await _frames(2)
	_check(not body.can_receive_negative_effects() and not shell.can_receive_negative_effects(),"both immune")
	_check(body.hp_component.total_degradation_fraction()==0.0,"old debuff purged")
	_check(not negative.apply(body,negative.Kind.ICE_FREEZE,2,7.0),"host freeze denied")
	var start_hp:int=body.hp_component.curr_hp
	var receipt:Dictionary={}
	_hit(body,100,CombatHitScope.for_area(),receipt)
	_check(shell.hp_component.curr_hp==max_hp-200 and body.hp_component.curr_hp==start_hp,"exact doubled transfer")
	_check(CombatHitScope.receipt_loss(receipt)==200,"actual transfer receipt")
	var before:int=shell.hp_component.curr_hp
	var scope:=CombatHitScope.for_area()
	_hit(body,100,scope)
	_hit(body,100,scope)
	_hit(shell,100,scope)
	_check(shell.hp_component.curr_hp==before-300,"area original identities and dedup")
	before=shell.hp_component.curr_hp
	_hit(shell,500000)
	_check(shell.hp_component.curr_hp==before-floori(max_hp*0.05),"direct hit cap")
	before=shell.hp_component.curr_hp
	shell.be_hit_instantly(CombatHitScope.for_plant_attack(null,CombatHitScope.PlantImpact.CRUSH))
	_check(shell.hp_component.curr_hp==before-floori(max_hp*0.10),"instant crush cap")
	before=shell.hp_component.curr_hp
	shell.hp_component.Hp_loss(500000,BulletRegistry.AttackMode.Norm,true,false,true,0,-1,null,CombatHitScope.for_plant_attack(null,CombatHitScope.PlantImpact.CRUSH))
	_check(shell.hp_component.curr_hp==before-floori(max_hp*0.10),"numeric crush cap")
	before=shell.hp_component.curr_hp
	await _frames(65)
	_check(shell.hp_component.curr_hp==before+roundi(max_hp*0.01),"shell 1 percent")
	_check(body.hp_component.curr_hp==start_hp+roundi(body.hp_component.max_hp*0.01),"host 1 percent")
	shell.be_shovel_kill()
	_check(body.can_receive_negative_effects(),"no lingering shell immunity")
	await _clear()

func _repair_death()->void:
	var cell:=_at(2,2)
	var body:=cell.create_plant(P.P004WallNut,false,false)
	_configure([1,3,5,7])
	var old:=_click(cell)
	if not _check(is_instance_valid(old),"repair shell"):
		return
	var slots:CardSlotBattle=_game.card_manager.card_slot_battle
	var sun:int=slots.sun_value
	_click(cell,false)
	_check(slots.sun_value==sun,"intact rejected without payment")
	_hit(old,1)
	_click(cell,false)
	_check(slots.sun_value==sun,"uncracked damage rejected")
	var threshold:int=old.hp_stage_change_component.boundary_value_hp[0]
	_hit(old,old.hp_component.curr_hp-threshold)
	_configure([1,3,5,7],"PC000131")
	_click(cell,false)
	_check(slots.sun_value==sun,"another card cannot repair")
	_configure([1,3,5,7])
	var nearby:=_spawn(_at(2,3),5000)
	var outside:=_spawn(_at(2,5),5000)
	nearby.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	outside.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	var old_id:int=old.get_instance_id()
	var expected_armor:int=roundi(old.hp_component.max_hp*0.5)
	var new_shell:=_click(cell)
	if not _check(is_instance_valid(new_shell) and new_shell.get_instance_id()!=old_id,"repair replaces instance"):
		return
	await _frames(3)
	_check(new_shell.hp_component.curr_hp==new_shell.hp_component.max_hp,"new shell full")
	_check(cell.plant_in_cell.get(SLOT.Norm)==body and body.hp_component.bonus_armor==expected_armor,"host preserved and armor once")
	_check(body.hp_component.is_damage_immune() and body.influence_speed_factors.get(Character000Base.E_Influence_Speed_Factor.PumpkinDeathAttackRate,1.0)==3.0,"rage immediate")
	_check(nearby.has_stored_freeze() and not outside.has_stored_freeze(),"real 3x3 freeze")
	_check(absf(_card._cool_timer-_card.cool_time*0.5)<0.2,"repair starts and halves own cooldown")
	_check(slots.sun_value==sun-_card.sun_cost,"repair charged once")
	await _frames(305)
	_check(not body.hp_component.is_damage_immune() and body.influence_speed_factors.get(Character000Base.E_Influence_Speed_Factor.PumpkinDeathAttackRate,1.0)==1.0,"rage expires")
	await _clear()

func _shovel_death()->void:
	var cell:=_at(2,2)
	var body:=cell.create_plant(P.P004WallNut,false,false)
	_configure([0,3,5,7])
	var shell:=_click(cell)
	if not _check(is_instance_valid(shell),"death shell"):
		return
	var armor:int=roundi(shell.hp_component.max_hp*0.5)
	var remaining:float=_card._cool_timer
	shell.be_shovel_kill()
	_check(body.hp_component.bonus_armor==armor and body.hp_component.is_damage_immune(),"shovel triggers armor and rage")
	_check(is_equal_approx(_card._cool_timer,remaining*0.5),"shovel halves remaining cooldown")
	await _clear()
