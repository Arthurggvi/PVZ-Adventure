## 火龙草正式草坪的混选、伤害分流、传播与生命周期验收。
extends "res://tests/adventure/test_squash_promotions.gd"
const DRAGON = CharacterRegistry.PlantType.P055Snapdragon
const Dragon = preload("res://scripts/character/plant/plant_055_snapdragon.gd")
const Rules = preload("res://scripts/adventure/research/snapdragon_promotion_rules.gd")
const Effects = preload("res://scripts/adventure/research/snapdragon_hit_effects.gd")
const Wave = preload("res://scripts/adventure/research/snapdragon_kill_wave.gd")
const SUFFIXES = [["blaze","slayer"],["omen","ruin"],["execute","wave"],["blood","hades"]]
func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("snapdragon-audit"),"isolated profile"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_check_books()
	if await _open_board():
		await _matrix()
		await _edges()
		await _waves()
		await _actual_attacks()
	print("SNAPDRAGON_RESULT=", "PASS" if _failures==0 else "FAIL"," failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)
func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.is_day=true
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	level.start_sun=50000
	level.prechosen_cards=[ResourceCardReference.create(ResourceCardReference.CardType.Plant,DRAGON)]
	Global.game_para=level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn")==OK,"open real lawn"):
		return false
	for _frame: int in range(600):
		await get_tree().physics_frame
		_game=Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle=_game.card_manager.card_slot_battle
			if slots!=null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context==Card.CardContext.Battle:
				_card=slots.curr_cards[0]
				return true
	return _check(false,"board ready")
func _record_for(route: int, tiers: int=4) -> PlantCardInstance:
	var record:=PlantCardInstance.new()
	record.uid="PC000055"
	record.plant_type=DRAGON
	record.stars=10
	for tier: int in range(tiers):
		record.set_promotion(tier+1,"promotion_snapdragon_"+SUFFIXES[tier][(route>>tier)&1])
	return record
func _check_books() -> void:
	for tier: int in range(4):
		var record: PlantCardInstance=_record_for(0,tier)
		var ids: Array[String]=[]
		var expected: Array[String]=[]
		for suffix: String in SUFFIXES[tier]:
			var id: String="promotion_snapdragon_"+suffix
			expected.append(id)
			_check(ItemRegistry.has_item(id),"item "+id)
		for book: Dictionary in AdventurePromotionCatalog.options(record):
			ids.append(book.id)
		_check(ids==expected and LibraryRules.pool(tier+1,DRAGON)==expected,"library tier "+str(tier))
func _dragon(row: int,col: int,route: int,tiers: int=4) -> Dragon:
	var profile: PlantSpawnProfile=PlantSpawnProfile.create(_record_for(route,tiers).to_dict(),AdventureResearchBattleEffects.new())
	var plant: Dragon=_at(row,col).create_plant(DRAGON,false,false,false,false,profile) as Dragon
	if _check(is_instance_valid(plant),"spawn dragon "+str(route)):
		plant.set_physics_process(false)
	return plant
func _enemy(row: int,col: int,hp: int=10000) -> Zombie000Base:
	var enemy: Zombie000Base=_spawn(_at(row,col),hp)
	enemy.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	return enemy
func _effects(plant: Dragon) -> RefCounted:
	var result=Effects.new()
	result.shot=RepeaterShotContext.from_plant(plant)
	result.rules=plant._rules.duplicate()
	return result
func _hit(effects: RefCounted,enemy: Character000Base,amount: int) -> void:
	effects.hit(enemy,amount,CombatHitScope.for_area())
func _clear() -> void:
	for child: Node in _game.bullets.get_children():
		if child is SnapdragonFlame or child.get_script()==Wave or child.get_script()==Wave.WaveArt:
			child.queue_free()
	await super()
func _matrix() -> void:
	for route: int in range(16):
		var plant: Dragon=_dragon(2,1,route)
		if plant==null:
			continue
		var enemy: Zombie000Base=_enemy(2,2)
		var health:=enemy.hp_component as HpComponentZombie
		await _frames(4)
		var effects: RefCounted=_effects(plant)
		var hades: bool=(route&8)!=0
		var ruin: bool=(route&2)!=0
		_check(Rules.columns(plant._rules)==2+(2 if (route&1)==0 else 0)+(2 if hades else 0),"range "+str(route))
		_check(Rules.palette(plant._rules)==(4 if hades else 3),"palette "+str(route))
		_check(is_equal_approx(float(plant.influence_speed_factors.get(Character000Base.E_Influence_Speed_Factor.AdventurePromotionAttackRate,1.0)),1.3),"rate "+str(route))
		var before: int=health.curr_hp
		var max_before: int=health.max_hp
		_hit(effects,enemy,100)
		var expected_damage: int = 115 if (route&4)==0 else 100 # 斩戈仅提高直击。
		if not hades:
			expected_damage = roundi(float(expected_damage)*1.35) # 血炎与斩戈依次结算，保留整数取整规则。
		_check(plant.attack_value==40,"promoted base damage "+str(route))
		_check(health.curr_hp==before-expected_damage,"body route "+str(route)+" actual "+str(health.curr_hp))
		_check(health.max_hp==max_before-(expected_damage if hades else 0),"maximum route "+str(route))
		var burn:=enemy.get_node_or_null("AdventureBurnEffect") as AdventurePeriodicDamageEffect
		var charge:=enemy.get_node_or_null("AdventureDetonationChargeEffect") as AdventureDetonationChargeEffect
		_check((burn!=null and burn._remaining>=4.99)==ruin,"burn route "+str(route))
		_check((charge!=null and charge._points==1.0)==ruin,"charge route "+str(route))
		print("SNAPDRAGON_ROUTE ",route," range=",Rules.columns(plant._rules)," body=",health.curr_hp," max=",health.max_hp)
		await _clear()

func _edges() -> void:
	var plant: Dragon=_dragon(2,1,0)
	var enemy: Zombie000Base=_enemy(2,2)
	var health:=enemy.hp_component as HpComponentZombie
	await _frames(4)
	var effects: RefCounted=_effects(plant)
	health.max_hp_armor1=1000
	health.max_hp_armor2=1000
	health.curr_hp_armor1=1000
	health.curr_hp_armor2=1000
	health.damage_block.set_source(123,10)
	health.damage_reduction.set_source(124,0.5)
	health.grant_bonus_armor(40)
	_hit(effects,enemy,100)
	_check(health.curr_hp==9889 and health.curr_hp_armor1==1000 and health.curr_hp_armor2==1000 and health.bonus_armor==0,"blood: double raw, block/DR/bonus preserved; actual "+str(health.curr_hp))
	health.curr_hp=2000
	_hit(effects,enemy,20)
	_check(not enemy.is_death,"strict 20% survives")
	health.curr_hp=1999
	health.damage_immune=true
	_hit(effects,enemy,20)
	_check(not enemy.is_death and health.curr_hp==1999,"execute immune")
	health.damage_immune=false
	_hit(effects,enemy,20)
	_check(enemy.is_death and health.death_cause==CombatHitScope.DeathCause.FIRE,"execute below threshold")
	await _clear()
	plant=_dragon(2,1,8)
	enemy=_enemy(2,2)
	health=enemy.hp_component as HpComponentZombie
	await _frames(4)
	effects=_effects(plant)
	health.damage_block.set_source(123,10000)
	health.damage_reduction.set_source(124,0.99)
	health.area_damage_reduction=0.99
	health.body_hit_cap_fraction=0.001
	health.grant_bonus_armor(10000)
	_hit(effects,enemy,400)
	_check(health.curr_hp==9540 and health.max_hp==9540 and health.bonus_armor==10000,"hades bypass all numerical mitigation")
	health.damage_immune=true
	_hit(effects,enemy,400)
	_check(health.curr_hp==9540 and health.max_hp==9540,"hades true immunity")
	health.damage_immune=false
	health.combat_minimum_hp=9500
	_hit(effects,enemy,400)
	_check(health.curr_hp==9540 and health.max_hp==9540,"hades protects special stage floor")
	health.combat_minimum_hp=0
	_hit(effects,enemy,20000)
	_check(enemy.is_death and health.max_hp>0,"hades lethal safe denominator")
	await _clear()

func _waves() -> void:
	var plant: Dragon=_dragon(2,1,6)
	var first: Zombie000Base=_enemy(2,3,100)
	var second: Zombie000Base=_enemy(2,3,400)
	var third: Zombie000Base=_enemy(2,3,2000)
	var outside: Zombie000Base=_enemy(4,7,2000)
	await _frames(4)
	var effects: RefCounted=_effects(plant)
	_hit(effects,first,200)
	await _frames(8)
	_check(second.is_death,"wave kills next zombie")
	_check(third.hp_component.curr_hp==1100,"two independent waves 450 each; actual "+str(third.hp_component.curr_hp))
	_check(outside.hp_component.curr_hp==2000,"wave far boundary")
	var burn:=third.get_node_or_null("AdventureBurnEffect") as AdventurePeriodicDamageEffect
	_check(burn!=null and burn._remaining>6.5,"seven second burn")
	await _clear()

func _actual_attacks() -> void:
	for route: int in [0,1,8,9]:
		var plant: Dragon=_dragon(2,1,route)
		var target: Zombie000Base=_enemy(2,2,100000)
		await _frames(5)
		var launched: Array[int]=[]
		var listen:=func(node: Node) -> void:
			if node is SnapdragonFlame:
				launched.append(Engine.get_physics_frames())
		_game.bullets.child_entered_tree.connect(listen)
		plant._cooldown=0.0
		plant.set_physics_process(true)
		await _frames(220)
		plant.set_physics_process(false)
		_game.bullets.child_entered_tree.disconnect(listen)
		_check(launched.size()>=2,"real repeated attacks "+str(route))
		_check(target.hp_component.curr_hp<100000,"real contact "+str(route))
		print("SNAPDRAGON_LAUNCH ",route," frames=",launched)
		await _clear()
