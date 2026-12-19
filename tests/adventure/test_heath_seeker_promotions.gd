## 石楠八本书、全部四转组合与实际草坪弹道回归；只在隔离存档执行。
extends "res://tests/adventure/test_squash_promotions.gd"

## 实际物种、发射脚本和原弹体工厂。
const HEATH := CharacterRegistry.PlantType.P053HeathSeeker
const Heath = preload("res://scripts/character/plant/plant_053_heath_seeker.gd")
const Dart = preload("res://scenes/bullet/heath_seeker_dart.tscn")
const Suffixes := [["bloom","flow"],["sharp","fragments"],["frost","burst"],["symphony","fanfare"]]

## 只在隔离用户目录执行全部矩阵。
func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("heath-audit"),"isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_catalog_heath()
	if await _open_board():
		if not OS.get_cmdline_user_args().has("--edges"):
			await _matrix()
		await _direct_cases()
		await _split_case()
	print("HEATH_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## 使用原生草坪和实际卡槽。
func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.is_day = true
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 50000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant,HEATH)]
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn")==OK,"open lawn"):
		return false
	for _frame: int in range(480):
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle
			if is_instance_valid(slots) and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card=slots.curr_cards[0]
				return true
	return _check(false,"battle ready")

## 构造合法的真实卡片快照。
func _record(route: int, tiers: int=4) -> PlantCardInstance:
	var record := PlantCardInstance.new()
	record.uid="PC000053"
	record.plant_type=HEATH
	record.stars=10
	for tier: int in range(tiers):
		record.set_promotion(tier+1,"promotion_heath_seeker_"+Suffixes[tier][(route>>tier)&1])
	return record

## 验证物品、研究及图书馆的权威目录。
func _catalog_heath() -> void:
	for tier: int in range(4):
		var expected: Array[String] = []
		for suffix: String in Suffixes[tier]:
			var id: String = "promotion_heath_seeker_"+suffix
			expected.append(id)
			_check(ItemRegistry.has_item(id),"registered "+id)
		var found: Array[String] = []
		for book: Dictionary in AdventurePromotionCatalog.options(_record(0,tier)):
			found.append(book.id)
		_check(found==expected and LibraryRules.pool(tier+1,HEATH)==expected,"book tier "+str(tier))

## 真实种植；通过卡槽确认可以同时验证冷却归属。
func _heath(route: int, tiers: int=4, use_card: bool=false) -> Heath:
	var profile: PlantSpawnProfile = PlantSpawnProfile.create(_record(route,tiers).to_dict(),AdventureResearchBattleEffects.new())
	var cell: PlantCell = _at(2,1)
	var plant: Plant000Base
	if use_card:
		_card.plant_spawn_profile=profile
		_card.set_card_cool_end()
		_card.judge_card_ready()
		_game.hand_manager._click_card(_card)
		_check(_game.hand_manager.hm_character.click_cell(cell),"card placement")
		_game.hand_manager._cancel_selection()
		plant=cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm)
	else:
		plant=cell.create_plant(HEATH,false,false,false,false,profile)
	_check(is_instance_valid(plant),"real plant route "+str(route))
	return plant as Heath

## 读取当前有效飞镖。
func _darts() -> Array[HeathSeekerDart]:
	var result: Array[HeathSeekerDart]=[]
	for node: Node in _game.bullets.get_children():
		if node is HeathSeekerDart and not node.is_queued_for_deletion():
			result.append(node)
	return result

## 清除本用例生成的弹体与敌人，不引爆华彩。
func _clear() -> void:
	for dart: HeathSeekerDart in _darts():
		dart.queue_free()
	await super()

## 16条完整路线及无转职原版发射量，实际收集入树事件而非只检查公式。
func _matrix() -> void:
	for route: int in range(-1,16):
		var plant: Heath = _heath(maxi(route,0),0 if route<0 else 4)
		if plant==null:
			continue
		var expected: int = 9 if route<0 else (10+(3 if (route&1)==0 else 0))*(2 if (route&8)==0 else 1)
		var emitted: Array[int]=[]
		var listen := func(node: Node) -> void:
			if node is HeathSeekerDart and not node._child:
				emitted.append(Engine.get_physics_frames())
		_game.bullets.child_entered_tree.connect(listen)
		await _frames(120)
		_game.bullets.child_entered_tree.disconnect(listen)
		_check(emitted.size()==expected,"route %d actual roots %d/%d"%[route,emitted.size(),expected])
		_check(not is_instance_valid(plant) or plant.is_death,"mother released")
		print("HEATH_ROUTE ",route," shots=",emitted.size()," expected=",expected)
		await _clear()

## 在真实场上创建受控飞镖，接触回调及伤害仍使用正式实现。
func _fire(plant: Heath, target: Character000Base, child: bool=false) -> HeathSeekerDart:
	plant.set_physics_process(false)
	var shot: RepeaterShotContext=RepeaterShotContext.from_plant(plant)
	if plant._volley.shot == null:
		plant._volley.begin(shot)
	var dart: HeathSeekerDart=Dart.instantiate()
	var point: Vector2=AdventureJalapenoFootprint.hit_center(target)
	dart.init_bullet({Bullet000NormBase.E_InitParasAttr.BulletLane:target.lane,
		Bullet000NormBase.E_InitParasAttr.Position:_game.bullets.to_local(point),
		Bullet000NormBase.E_InitParasAttr.Direction:Vector2.RIGHT,
		Bullet000NormBase.E_InitParasAttr.AttackContext:shot.attack_context})
	dart.configure(shot,100,250,plant._volley,child)
	_game.bullets.add_child(dart)
	dart.set_physics_process(false)
	return dart

## 折锐与凝冰使用真实血池、防具、状态系统。
func _direct_cases() -> void:
	var plant: Heath=_heath(0)
	plant.set_physics_process(false)
	var first: Zombie000Base=_spawn(_at(2,5),10000)
	var second: Zombie000Base=_spawn(_at(2,7),10000)
	var health:=first.hp_component as HpComponentZombie
	health.max_hp_armor1=1000
	health.curr_hp_armor1=1000
	await _frames(6)
	var dart: HeathSeekerDart=_fire(plant,first)
	dart._on_area_2d_attack_area_entered(first.hurt_box_component.hurt_box_real)
	_check(health.curr_hp_armor1==800,"armored direct doubles 100")
	_check(health.brittleness_stacks==20,"frost brittleness 20")
	var cold: Dictionary=AdventureDeepCold.capture(first)
	_check(float(cold.get("freeze",0.0))>0.0 and float(cold.get("slow",0.0))>0.0,"special cold applied")
	dart._on_area_2d_attack_area_entered(first.hurt_box_component.hurt_box_real)
	_check(health.curr_hp_armor1==800,"same dart duplicate refused")
	dart._on_area_2d_attack_area_entered(second.hurt_box_component.hurt_box_real)
	_check(second.hp_component.curr_hp==9750,"terminal 250 unarmored")
	await _clear()

## 实际飞镖致死才产生两枚30%派生弹，子弹只穿透一次且不递归分裂。
func _split_case() -> void:
	var plant: Heath = _heath(2,2) # 茂盛、碎花路线。
	plant.set_physics_process(false)
	var first: Zombie000Base = _spawn(_at(2,5),90) # 母弹的真实击杀目标。
	var other: Zombie000Base = _spawn(_at(2,7),10000) # 小弹第一次穿透目标。
	var last: Zombie000Base = _spawn(_at(2,8),90) # 第二次接触以75点终结伤害击杀。
	var untouched: Zombie000Base = _spawn(_at(0,8),10000) # 第三次接触不得造成伤害。
	await _frames(6)
	var dart: HeathSeekerDart = _fire(plant,first)
	dart._on_area_2d_attack_area_entered(first.hurt_box_component.hurt_box_real)
	dart.queue_free() # 隔离小弹试验，母弹不再参与后续伤害。
	await _frames(2)
	var children: Array[HeathSeekerDart] = [] # 收集实际入树的两枚子弹。
	for entry: HeathSeekerDart in _darts():
		if entry._child:
			children.append(entry)
			entry.set_physics_process(false)
	_check(children.size()==2,"two real split darts")
	for entry: HeathSeekerDart in children:
		_check(entry.attack_value==30 and entry._final_damage==75 and entry.max_attack_num==2,"child damage/contact limit")
	if children.size()==2:
		children[1].queue_free() # 排除另一枚小飞镖的自然接触。
		var child: HeathSeekerDart = children[0] # 只测试单枚派生弹的命中额度。
		var spawned: Array[int] = [] # 统计随后产生的派生弹，而不是仅比较某一帧的存量。
		var listen := func(node: Node) -> void:
			if node is HeathSeekerDart:
				spawned.append(node.get_instance_id())
		_game.bullets.child_entered_tree.connect(listen)
		child._on_area_2d_attack_area_entered(other.hurt_box_component.hurt_box_real)
		_check(other.hp_component.curr_hp==9970 and not child.is_queued_for_deletion(),"child first pierce 30")
		child._on_area_2d_attack_area_entered(other.hurt_box_component.hurt_box_real)
		_check(other.hp_component.curr_hp==9970,"child duplicate contact refused")
		child._on_area_2d_attack_area_entered(last.hurt_box_component.hurt_box_real)
		print("CHILD_SECOND hp=",last.hp_component.curr_hp," dead=",last.is_death," hits=",child.curr_attack_num," queued=",child.is_queued_for_deletion())
		_check(last.is_death and child.is_queued_for_deletion(),"child second contact terminates")
		child._on_area_2d_attack_area_entered(untouched.hurt_box_component.hurt_box_real)
		_check(untouched.hp_component.curr_hp==10000,"child third contact refused")
		await _frames(3)
		_game.bullets.child_entered_tree.disconnect(listen)
		_check(spawned.is_empty(),"child kill does not recursively split")
	await _clear()
