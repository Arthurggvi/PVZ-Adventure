## 尖刺秋葵：真实选卡、十次连击、贯穿刺弹、状态登记与到期。
extends "res://tests/adventure/test_squash_promotions.gd"

## 正式植物枚举，覆盖真实目录身份。
const POKRA = CharacterRegistry.PlantType.P064Pokra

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
			var reference := ResourceCardReference.create(ResourceCardReference.CardType.Plant, POKRA) # 查找新物种的实际选卡引用。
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
			print("POKRA_CHOSEN")
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle = _game.card_manager.card_slot_battle # 正式卡栏准备完成后返回。
			if slots != null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context == Card.CardContext.Battle:
				_card = slots.curr_cards[0]
				return true
	return _check(false, "battle card ready")









const Stall = preload("res://scripts/adventure/adventure_stall_effect.gd")
var _spikes: int = 0
func _on_bullet_entered(node: Node) -> void:
	if node is Bullet000NormBase and node.bullet_type == BulletRegistry.BulletType.Bullet024PokraSpike:
		_spikes += 1

func _run() -> void:
	print("POKRA_AUDIT user_dir=",OS.get_user_data_dir())
	if not _check(OS.get_user_data_dir().contains("pokra-audit"),"isolated directory"):
		get_tree().quit(1)
		return
	Global.save_service.stop_autosave()
	if not _check(AdventureRecipeCatalog.recipe_id(POKRA) == "recipe_p064" and ItemRegistry.has_item("recipe_p064"),"recipe catalog"):
		get_tree().quit(1)
		return
	if not await _open_board():
		get_tree().quit(1)
		return
	var slots: CardSlotBattle = _game.card_manager.card_slot_battle
	_check(_card.battle_remaining_cooldown() > 6.7 and _card.battle_remaining_cooldown() <= 7.0,"opening cooldown")
	await get_tree().create_timer(7.1).timeout
	var cell: PlantCell = _at(2,2)
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	await get_tree().create_timer(0.35).timeout
	var ok: bool = _game.hand_manager.hm_character.click_cell(cell)
	_game.hand_manager._cancel_selection()
	if not _check(ok,"actual placement"):
		get_tree().quit(1)
		return
	var plant := cell.plant_in_cell[CharacterRegistry.PlacePlantInCell.Norm] as Plant000Base
	_check(plant.hp_component.curr_hp==300 and slots.sun_value==4775,"base hp and actual cost")
	_check(_card.battle_remaining_cooldown()>6.7,"actual card cooldown")
	_game.bullets.child_entered_tree.connect(_on_bullet_entered)
	Global.config_service.display_zombie_HP_label = true
	var near: Zombie000Base = _spawn(_at(2,3),5000)
	var second: Zombie000Base = _spawn(_at(2,4),5000)
	var far: Zombie000Base = _spawn(_at(2,7),5000)
	var adjacent: Zombie000Base = _spawn(_at(1,3),5000)
	var rear: Zombie000Base = _spawn(_at(2,0),5000)
	for z: Zombie000Base in [near,second,far,adjacent,rear]:
		z.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	await get_tree().physics_frame
	var initial_speed: float = near.speed_factor_product()
	print("POKRA_SPEED_BEFORE speed=",initial_speed," factors=",near.influence_speed_factors," action=",near.action_rate()," resilience=",near.has_control_resilience())
	for frame: int in range(240):
		await get_tree().physics_frame
		if near.hp_component.curr_hp<5000:
			break
	_check(near.hp_component.curr_hp==4975 and second.hp_component.curr_hp==4975,"first actual jab hits both eligible targets")
	print("POKRA_SPEED_HIT speed=",near.speed_factor_product()," factors=",near.influence_speed_factors," action=",near.action_rate()," resilience=",near.has_control_resilience())
	_check(is_equal_approx(near.raw_standard_slow_rate(),0.7) and is_equal_approx(near.speed_factor_product(),initial_speed*0.7),"registered movement and action slow")
	var effect: Node = near.get_node_or_null(NodePath(Stall.NODE_NAME))
	_check(is_instance_valid(effect) and effect._remaining>1.8,"one canonical 2s stall")
	var visual: Node2D = near.body.get_node_or_null(^"PokraStallVisual")
	_check(is_instance_valid(visual) and visual.visible,"native status has original visible wisps")
	_check(near.body.change_color.has(BodyCharacter.E_ChangeColors.Stall),"registered stall tint")
	var bounds: Rect2 = preload("res://scripts/battle/plant_target_query.gd").bounds(near)
	var impacts: int = 0
	for child: Node in _game.bullets.get_children():
		if child is Node2D and child.get_name().begins_with("PokraImpact"):
			if bounds.has_point(child.global_position):
				impacts += 1
	# The second same-row hit may have an auto-generated node name. Check actual first contact separately.
	_check(impacts >= 1,"first melee effect anchored inside real hurtbox")
	_check(is_instance_valid(visual) and visual.global_position.distance_to(bounds.get_center()) < 1.0,"status attached to hurtbox centre")
	_check(not near.has_stored_cold(),"stall is not a cold status")
	near.move_component.set_surface_slow_source(get_instance_id(),0.5)
	_check(is_equal_approx(near.move_component.effective_move_rate(),0.5 / 0.7),"sap surface only supplements the stronger slow")
	near.move_component.set_surface_slow_source(get_instance_id(),1.0)
	var source: RepeaterShotContext = RepeaterShotContext.from_plant(plant)
	var ally: Zombie000Base = _spawn(_at(4,7),5000,true)
	_check(not AdventurePlantNegativeEffects.apply(ally,AdventurePlantNegativeEffects.Kind.STALL,source.source_id,2.0,0.0,{"battle":source}),"registry rejects friendly targets")
	_check(ally.get_node_or_null(NodePath(Stall.NODE_NAME))==null,"no status registered on ally")
	ally.queue_free()

	near.be_ice_decelerate(12.0)
	print("POKRA_SPEED_COLD speed=",near.speed_factor_product()," factors=",near.influence_speed_factors)
	_check(is_equal_approx(near.speed_factor_product(),initial_speed*0.5),"cold + stall strongest, not multiplicative")
	near.cancel_ice()
	print("POKRA_SPEED_THAW speed=",near.speed_factor_product()," factors=",near.influence_speed_factors)
	_check(not near.has_stored_cold() and is_equal_approx(near.speed_factor_product(),initial_speed*0.7),"fire thaw cannot clear stall")
	_check(near.body.change_color.has(BodyCharacter.E_ChangeColors.Stall),"fire thaw leaves stall tint")
	print("POKRA_STALL rate=",near.raw_standard_slow_rate()," cold=",near.raw_cold_rate())
	# Wait until real tenth jab; inspect the counts before the finisher leaves.
	for frame: int in range(300):
		await get_tree().physics_frame
		if near.hp_component.curr_hp==4750 and second.hp_component.curr_hp==4750:
			break
	print("POKRA_MELEE hp=",[near.hp_component.curr_hp,second.hp_component.curr_hp,far.hp_component.curr_hp]," spikes=",_spikes)
	_check(near.hp_component.curr_hp==4750 and second.hp_component.curr_hp==4750,"exactly ten 25 damage jabs per target")
	_check(far.hp_component.curr_hp==5000 and _spikes==0,"no projectile before all ten jabs")
	_check(near.get_node_or_null(NodePath(Stall.NODE_NAME))==effect,"same status identity, refresh not stack")
	_check(near.body.get_node_or_null(^"PokraStallVisual")==visual,"refresh keeps one visual without restarting")
	for frame: int in range(180):
		await get_tree().physics_frame
		if far.hp_component.curr_hp<5000:
			break
	print("POKRA_FINISH hp=",[near.hp_component.curr_hp,second.hp_component.curr_hp,far.hp_component.curr_hp])
	_check(_spikes==1 and near.hp_component.curr_hp==4650 and second.hp_component.curr_hp==4650 and far.hp_component.curr_hp==4900,"single piercing shot hits each once")
	_check(adjacent.hp_component.curr_hp==5000 and rear.hp_component.curr_hp==5000,"no neighboring or rear damage")
	var remote_effect: Node = far.get_node_or_null(NodePath(Stall.NODE_NAME))
	_check(is_instance_valid(remote_effect) and remote_effect._remaining>2.8 and is_equal_approx(far.raw_standard_slow_rate(),0.7),"ranged 3s stall")
	# 实际录像与普通测试都保留3秒休息，并检查减速自然到期。
	await get_tree().create_timer(1.2).timeout
	_check(_spikes==1 and near.hp_component.curr_hp==4650,"no attacks during rest")
	if OS.get_cmdline_user_args().has("--record"):
		await get_tree().create_timer(6.0).timeout
		_check(_spikes>=2,"second complete combo after rest")
	else:
		plant.be_shovel_kill()
		await get_tree().create_timer(2.1).timeout
		_check(is_equal_approx(near.raw_standard_slow_rate(),1.0) and is_equal_approx(far.raw_standard_slow_rate(),1.0),"status expiry after source removal")
		print("POKRA_SPEED_END speed=",near.speed_factor_product()," factors=",near.influence_speed_factors)
		_check(is_equal_approx(near.speed_factor_product(),initial_speed),"original action speed restored")
		_check(not near.body.change_color.has(BodyCharacter.E_ChangeColors.Stall),"stall tint cleared")
		_check(not is_instance_valid(near.body.get_node_or_null(^"PokraStallVisual")),"expired original wisps removed")
	print("POKRA_RESULT=","PASS" if _failures==0 else "FAIL"," failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)
