## 逆时草卡槽被动随正式出战栏生效，种植、铲除及模仿生成均不会重复订阅。
extends Node

## 只在当前阶段观察实际战场中的僵尸。
var _game: MainGameManager
## 按卡牌实例保存每次死亡扣除的战斗秒数，不能按物种合并。
var _gears: Dictionary[Card, float] = {}

## [param game] 为卡槽所属的战斗实例。
func _init(game: MainGameManager) -> void:
	_game = game

## [param card] 已在本局卡槽内，和植株出生使用同一份合法转职链。
func bind_card(card: Card) -> void:
	var record := PlantCardInstance.from_dict(card.battle_card_data) # 不读取玩家库存。
	for event: Dictionary in AdventurePromotionCatalog.effects(record).events: # 两个二转分支可以来自不同卡。
		match event.kind:
			"thymewarp_rewind":
				if is_instance_valid(_game.character_skill_runtime):
					_game.character_skill_runtime.ensure_plant_history().enable_status_history(self)
			"thymewarp_gears":
				if _gears.is_empty():
					var manager := _game.zombie_manager # 续战或靶场换卡时已有敌人也要接入。
					manager.signal_zombie_created.connect(_watch)
					manager.signal_living_bosses_changed.connect(_watch_bosses)
					_watch_bosses()
					for zombie: Zombie000Base in manager.all_zombies_1d: # 只在首次安装时扫一次在场名册。
						_watch(zombie)
				_gears[card] = float(event.seconds)

## 僵王拥有独立名册，登记和退场通知只刷新观察列表，不直接减少冷却。
func _watch_bosses() -> void:
	for boss: ZB000Base in _game.zombie_manager.get_living_bosses(): # 同一实体可能多次出现在存活快照中。
		_watch(boss)

## [param zombie] 只观察一次真实死亡，换行、变形退役和直接离树均不发奖。
func _watch(zombie: Character000Base) -> void:
	if is_instance_valid(zombie) and not zombie.is_death and not zombie.is_queued_for_deletion():
		var on_death := _on_death.bind(zombie) # 生成通知和首次名册快照可能处于同一次同步回调中。
		if not zombie.signal_character_death.is_connected(on_death):
			zombie.signal_character_death.connect(on_death, CONNECT_ONE_SHOT)

## [param zombie] 可以是任何来源击杀的僵尸。撤退、阶段清理与未开战的展示对象不影响卡槽。
func _on_death(zombie: Character000Base) -> void:
	if (zombie is Zombie000Base and zombie.retiring_from_battle) or not zombie.is_death or not _game.zombie_manager.is_game_running() \
			or not AdventureCombatAccess.is_active(_game.game_para) or not BattlePhasePolicy.execution_open(_game):
		return
	for card: Card in _gears: # 没有冷却的卡不预存减免，也不影响同物种的另一分支。
		if is_instance_valid(card) and not card.is_queued_for_deletion() and _game.card_manager.card_slot_battle.curr_cards.has(card):
			card.adventure_adjust_remaining_cooldown(-_gears[card])
