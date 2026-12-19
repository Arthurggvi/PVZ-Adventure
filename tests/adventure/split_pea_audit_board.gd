## 裂荚射手真实草坪回归：卡片、所有四转组合、方向、冻结、禁用及高速边界。
extends "res://tests/adventure/test_squash_promotions.gd"

const SPLIT := CharacterRegistry.PlantType.P029SplitPea
const K := ["k","kk","kkk","kkkk"]
const TWO := ["2","22","222","2222"]
var shots: Array[Vector2i] = []
## 弹口、实弹冻结伤害倍率与最终整数伤害。
var damage_samples: Array[Vector3] = []
var _track: bool = false

func _open_board() -> bool:
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.is_day=true
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	level.start_sun=50000
	level.prechosen_cards=[ResourceCardReference.create(ResourceCardReference.CardType.Plant,SPLIT)]
	Global.game_para=level
	if not _check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn")==OK,"open lawn"):
		return false
	for i: int in range(480):
		await get_tree().physics_frame
		_game=Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME:
			var slots: CardSlotBattle=_game.card_manager.card_slot_battle
			if slots!=null and not slots.curr_cards.is_empty() and slots.curr_cards[0].card_context==Card.CardContext.Battle:
				_card=slots.curr_cards[0]
				return true
	return _check(false,"cards ready")

func _make(mask: int, stars: int=10) -> Plant029SplitPea:
	var record:=PlantCardInstance.new()
	record.uid="PC000029"
	record.plant_type=SPLIT
	record.stars=stars
	if mask>=0:
		for tier: int in range(4):
			var ids: Array[String]=[]
			for book: Dictionary in AdventurePromotionCatalog.options(record):
				ids.append(book.id)
			var a: String="promotion_split_pea_"+K[tier]
			var b: String="promotion_split_pea_"+TWO[tier]
			_check(ids.has(a) and ids.has(b) and ids.size()==2 and ItemRegistry.has_item(a) and ItemRegistry.has_item(b),"both books tier %d"%tier)
			_check(LibraryRules.pool(tier+1,SPLIT).has(a) and LibraryRules.pool(tier+1,SPLIT).has(b),"library tier %d"%tier)
			record.set_promotion(tier+1,b if mask & (1<<tier) else a)
		_check(AdventurePromotionCatalog.is_valid_chain(record),"chain mask %d"%mask)
	_card.plant_spawn_profile=PlantSpawnProfile.create(record.to_dict(),AdventureResearchBattleEffects.new())
	_card.set_card_cool_end()
	_card.judge_card_ready()
	_game.hand_manager._click_card(_card)
	var cell: PlantCell=_at(2,4)
	_check(_game.hand_manager.hm_character.click_cell(cell),"plant split pea")
	_game.hand_manager._cancel_selection()
	var plant:=cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm) as Plant029SplitPea
	if is_instance_valid(plant):
		plant.update_speed_factor(1.0,Character000Base.E_Influence_Speed_Factor.InitRandomSpeed)
	return plant

func _target(row: int,col: int,friendly: bool=false) -> Zombie000Base:
	var z: Zombie000Base=_spawn(_at(row,col),50000,friendly)
	if is_instance_valid(z):
		z.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	return z

func _shot(node: Node) -> void:
	if _track and node is Bullet000NormBase:
		var side: int=1 if node.direction.x<0.0 else 0
		shots.append(Vector2i(side,Engine.get_process_frames()))
		damage_samples.append(Vector3(side, node.source_damage_multiplier, node.attack_value))

func _ticks(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame

func _count() -> Vector2i:
	var result:=Vector2i.ZERO
	for shot: Vector2i in shots:
		result[shot.x]+=1
	return result

func _cycle(plant: Plant029SplitPea, frames: int=65) -> Vector2i:
	var attack: AttackComponentBulletSplitPea=plant.attack_component
	attack.set_cancel_attack()
	attack.bullet_attack_cd_timer.stop()
	attack._rear_only_phase=false
	shots.clear()
	damage_samples.clear()
	_track=true
	attack.bullet_attack_cd_timer.start_scaled(0.05)
	await _ticks(frames)
	_track=false
	return _count()

func _reset() -> void:
	_track=false
	await _clear()
	for bullet: Node in _game.bullets.get_children():
		if bullet is Bullet000Base:
			bullet.queue_free()
	await _ticks(4)
