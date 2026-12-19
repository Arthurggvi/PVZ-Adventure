## 火鸡投手：真实选卡、落地、友方实体、啄食、受击与越界回收。
extends "res://tests/adventure/test_squash_promotions.gd"

## 正式植物枚举，覆盖真实目录身份。
const TURKEY = CharacterRegistry.PlantType.P061TurkeyPult

## 通过普通选卡页打开真实草坪战场，隔离无关天降资源和自动出怪。
func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true) # 独立关卡副本，不改正式资源。
	level.is_day = true
	level.look_show_zombie = true
	level.can_choosed_card = true
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 5000
	level.prechosen_cards = []
	level.max_choosed_card_num = 6
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK, "open board"):
		return false
	var chosen: bool = false # 只提交一次实际选卡。
	for _frame: int in range(1800): # 限定备战和开战的等待步数。
		await get_tree().physics_frame
		_game = Global.main_game
		if not chosen and is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.CHOOSE_CARD and _game.card_manager.is_norm_appeared:
			var chooser: CardSlotNorm = _game.card_manager.card_slot_norm # 正式选卡页。
			var reference := ResourceCardReference.create(ResourceCardReference.CardType.Plant, TURKEY) # 查找新物种的实际选卡引用。
			var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_candidate(reference) # 普通卡目录构造的候选。
			if not _check(is_instance_valid(candidate) and candidate.visible, "actual candidate registered and unlocked"):
				return false
			var pages: CardSlotCandidate = chooser.card_slot_candidate # 通过真实分页 API 打开植物所在页。
			var page: int = pages.all_show_page.find(candidate.get_parent().get_parent()) # 对应的真实候选页。
			if not _check(page >= 0, "candidate page"):
				return false
			pages.change_page(page - pages.curr_page)
			await get_tree().create_timer(0.8).timeout
			candidate.card._on_button_pressed()
			await get_tree().create_timer(0.8).timeout
			if not _check(chooser.card_slot_battle.curr_cards.has(candidate.card), "actual chooser selection"):
				return false
			chooser._on_texture_button_pressed()
			chosen = true
			print("TURKEY_CHOSEN")
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle # 正式卡栏准备完成后返回。
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "battle card ready")






## 原生战场的友方登记是唯一出生计数。
var _turkeys: Array[Zombie000Base] = []
var _projectiles: int = 0
func _on_zombie_created(zombie: Zombie000Base) -> void:
	if zombie.zombie_type == CharacterRegistry.ZombieType.Z045TofuTurkey:
		_turkeys.append(zombie)
func _on_bullet_entered(node: Node) -> void:
	if node is Bullet000NormBase and node.bullet_type == BulletRegistry.BulletType.Bullet021Turkey:
		_projectiles += 1

func _run() -> void:
	print("TURKEY_AUDIT user_dir=", OS.get_user_data_dir())
	if not _check(OS.get_user_data_dir().contains("turkeypult-audit"),"isolated directory"):
		get_tree().quit(1)
		return
	Global.save_service.stop_autosave()
	if not _check(AdventureRecipeCatalog.recipe_id(TURKEY) == "recipe_p061" and ItemRegistry.has_item("recipe_p061"), "recipe catalog"):
		get_tree().quit(1)
		return
	if not await _open_board():
		get_tree().quit(1)
		return
	var cell: PlantCell = _at(2,1)
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	await get_tree().create_timer(0.35).timeout
	var ok: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	if not _check(ok,"real card placement"):
		get_tree().quit(1)
		return
	var plant := cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant000Base
	_check(plant.hp_component.curr_hp == 300,"plant HP")
	_check(_game.card_manager.card_slot_battle.sun_value == 4850,"150 sun actual payment")
	_game.zombie_manager.signal_zombie_created.connect(_on_zombie_created)
	_game.bullets.child_entered_tree.connect(_on_bullet_entered)
	Global.config_service.display_zombie_HP_label = true
	Global.config_service.display_plant_HP_label = true
	_check(not Global.global_read_data.blacklist_refresh_zombie_types.has(CharacterRegistry.ZombieType.Z001Norm), "ordinary pool preserved")
	_check(Global.global_read_data.blacklist_refresh_zombie_types.has(CharacterRegistry.ZombieType.Z045TofuTurkey), "summon excluded from natural pool")
	if OS.get_cmdline_user_args().has("--natural"):
		await _natural_battle(plant)
		return
	var target: Zombie000Base = _spawn(_at(2,4),5000)
	var next: Zombie000Base = _spawn(_at(2,7),5000)
	var outside: Zombie000Base = _spawn(_at(1,4),5000)
	for zombie: Zombie000Base in [target,next,outside]:
		zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	var initial_count: int = _game.zombie_manager.curr_zombie_num
	# 以实际生成信号观察命中后的独立实体，不读取调试代理。
	for frame: int in range(360):
		await get_tree().physics_frame
		if _turkeys.size() >= 1:
			break
	if not _check(_turkeys.size() == 1 and _projectiles == 1,"exactly one actual spawned ally"):
		print("TURKEY_FAILED spawns=",_turkeys.size()," projectiles=",_projectiles)
		get_tree().quit(1)
		return
	var turkey: Zombie000Base = _turkeys[0]
	_check(is_instance_valid(turkey) and turkey.is_hypno,"friendly actual actor")
	_check(turkey.hp_component.curr_hp == 110 and not turkey.allows_loot_drops,"110 hp, no loot")
	_check(_game.zombie_manager.curr_zombie_num == initial_count and _game.zombie_manager.all_zombies_be_hypno.has(turkey),"friendly actor excluded from enemy population")
	print("TURKEY_LAND target=",target.hp_component.curr_hp," turkey=",turkey.global_position," target_pos=",target.global_position)
	_check(target.hp_component.curr_hp == 4980,"20 direct damage on landing")
	await get_tree().create_timer(1.7).timeout
	var damage: int = 4980-target.hp_component.curr_hp
	print("TURKEY_PECK damage=",damage," attack=",turkey.is_attack," pos=",turkey.global_position," target=",target.global_position)
	_check(damage >= 132 and damage % 44 == 0,"native peck events cause actual damage")
	_check(next.hp_component.curr_hp == 5000 and outside.hp_component.curr_hp == 5000,"no far or other row damage")
	# 母株被铲后已落地火鸡独立存续。
	plant.be_shovel_kill()
	# 保留真实敌人的受击链，以普通生命结算杀死当前目标。
	target.hp_component.Hp_loss_death(false)
	await get_tree().create_timer(4.0).timeout
	var advanced: int = 5000-next.hp_component.curr_hp
	print("TURKEY_ADVANCE damage=",advanced," pos=",turkey.global_position," next=",next.global_position," turkey_hp=",turkey.hp_component.curr_hp)
	_check(advanced > 0 and advanced % 44 == 0,"surviving ally walks and pecks next enemy after source removed")
	_check(outside.hp_component.curr_hp == 5000,"adjacent untouched")
	# 敌方的真实啃咬入口消耗友军HP（不直接赋值测试）。
	var health: int = turkey.hp_component.curr_hp
	turkey.be_zombie_eat(40,next)
	_check(turkey.hp_component.curr_hp == health-40,"native enemy bite damages turkey")
	turkey.be_zombie_eat(1000,next)
	await get_tree().create_timer(1.8).timeout
	_check(not is_instance_valid(turkey) or turkey.is_death,"death and original die animation")
	_check(_game.zombie_manager.all_zombies_be_hypno.is_empty(),"dead ally unregisters")
	print("TURKEY_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## 独立实机演示：第一只火鸡自然击杀并推进，下一敌人使用原生索敌反击。
func _natural_battle(plant: Plant000Base) -> void:
	var weak: Zombie000Base = _spawn(_at(2,4),180)
	var fighter: Zombie000Base = _spawn(_at(2,7),5000)
	var other: Zombie000Base = _spawn(_at(1,4),5000)
	weak.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	other.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	var first: Zombie000Base
	for frame: int in range(360):
		await get_tree().physics_frame
		if not _turkeys.is_empty():
			first = _turkeys[0]
			break
	if not _check(is_instance_valid(first),"natural first spawn"):
		get_tree().quit(1)
		return
	var observed_advance: bool = false
	var observed_counter: bool = false
	var first_start: float = first.global_position.x
	for frame: int in range(720):
		await get_tree().physics_frame
		if is_instance_valid(first) and first.global_position.x > first_start + 70.0:
			observed_advance = true
		if is_instance_valid(first) and first.hp_component.curr_hp < 110:
			observed_counter = true
		if observed_advance and observed_counter and fighter.hp_component.curr_hp < 5000:
			break
	print("TURKEY_NATURAL first_dead=",not is_instance_valid(weak) or weak.is_death," advance=",observed_advance," counter=",observed_counter," second_hp=",fighter.hp_component.curr_hp)
	_check(not is_instance_valid(weak) or weak.is_death,"first target killed by real pecks")
	_check(observed_advance,"naturally advances to next target")
	_check(observed_counter,"enemy AI naturally attacks friendly turkey")
	_check(fighter.hp_component.curr_hp < 5000 and other.hp_component.curr_hp == 5000,"same row contact only")
	# 保持敌方原生索敌，观察第一只火鸡自然承伤死亡及原版消散动作。
	await get_tree().create_timer(2.0).timeout
	_check(not is_instance_valid(first) or first.is_death,"enemy naturally kills first turkey")
	# 停止后续发射；移除唯一阻塞敌人以验证已存在火鸡实际越界注销。
	if is_instance_valid(plant):
		plant.be_shovel_kill()
	if is_instance_valid(fighter):
		fighter.hp_component.Hp_loss_death(false)
	await get_tree().create_timer(9.0).timeout
	_check(_game.zombie_manager.all_zombies_be_hypno.is_empty(),"remaining allies retire after moving beyond row")
	print("TURKEY_NATURAL_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
