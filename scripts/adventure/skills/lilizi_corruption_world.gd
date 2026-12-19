## 临时世界规则覆写：价格排列、冷却交换、分行动倍率、随机弹药和生产故障。
## 持有独立的来源身份，撤销时只撤销自己，不回写别的角色/植物的状态。
extends Node

const Payload = preload("res://scripts/adventure/skills/lilizi_corruption_payload.gd")
const Entities = preload("res://scripts/adventure/skills/lilizi_corruption_entities.gd")
## 每次取不同的世界规则，不在共享资源表上直接写入。
enum Rule { PRICE, COOLDOWN, LANE, AMMO, PRODUCTION }
var _context: CharacterSkillContext # 锁定阶段身份。
var _rng: RandomNumberGenerator # 本场独立随机流。
var _clock: float = 0.0
var _rules: Array[int] = []
var _cards: Array[WeakRef] = [] # 只保存实际已覆写的卡。
var _actors: Dictionary[int, WeakRef] = {} # 行速来源登记。
var _weapons: Dictionary[int, Dictionary] = {} # 弹药恢复信息。
var _producers: Dictionary[int, Dictionary] = {} # 阳光产出监听。
var _lane_rates: Dictionary[int, float] = {}
var _bonus_sun: int = 0
var _active: bool = true

func _init(context: CharacterSkillContext, rng: RandomNumberGenerator) -> void:
	_context = context
	_rng = rng

func compile_rules() -> void:
	var available: Array[int] = [Rule.PRICE, Rule.COOLDOWN, Rule.LANE, Rule.PRODUCTION]
	_rules.append(Rule.AMMO) # 弹种持续错乱，额外再抽1—3条世界规则。
	for _i: int in range(_rng.randi_range(1, 3)):
		var index: int = _rng.randi_range(0, available.size() - 1)
		_rules.append(available.pop_at(index))
	if Rule.PRICE in _rules:
		_shuffle_prices()
	if Rule.COOLDOWN in _rules:
		_shuffle_cooldowns()
	_tick_actors()

func _battle_cards() -> Array[Card]:
	var result: Array[Card] = []
	if not is_instance_valid(_context.game.card_slot_root):
		return result
	for card: Card in _context.game.card_slot_root.curr_cards:
		if is_instance_valid(card) and card.card_context == Card.CardContext.Battle and not card.is_free_temporary \
			and card.card_reference != null and card.card_reference.card_type == ResourceCardReference.CardType.Plant:
			result.append(card)
	return result

func _shuffle_prices() -> void:
	var cards: Array[Card] = _battle_cards()
	var prices: Array[int] = []
	for card: Card in cards:
		prices.append(card.sun_cost)
	for card: Card in cards:
		var amount: int = prices.pop_at(_rng.randi_range(0, prices.size() - 1))
		card.set_battle_price_offset_source(get_instance_id(), amount - card.sun_cost)
		_cards.append(weakref(card))

func _shuffle_cooldowns() -> void:
	var cards: Array[Card] = _battle_cards()
	var cooldowns: Array[float] = []
	for card: Card in cards:
		cooldowns.append(card._cool_timer if card._is_cooling else 0.0)
	for card: Card in cards:
		var target: float = cooldowns.pop_at(_rng.randi_range(0, cooldowns.size() - 1))
		var current: float = card._cool_timer if card._is_cooling else 0.0
		if target > current:
			card.add_cooldown_penalty(target - current)
		else:
			card.adventure_adjust_remaining_cooldown(target - current)

func _tick_actors() -> void:
	var actors: Array[Character000Base] = []
	actors.assign(CharacterSkillTargetQuery.friendly_plants(_context))
	actors.append_array(_context.hostile_targets(true, false, false))
	for actor: Character000Base in actors:
		if not CharacterSkillTargetQuery.is_valid_unit(_context, actor, false):
			continue
		var id: int = actor.get_instance_id()
		if Rule.LANE in _rules and not _actors.has(id):
			if not _lane_rates.has(actor.lane):
				_lane_rates[actor.lane] = _rng.randf_range(0.50, 1.80)
			var rate: float = _lane_rates[actor.lane]
			if actor is ZB000Base and not actor.can_receive_clockmaker_slowdown():
				continue
			if rate < 1.0:
				actor.set_clockmaker_slowdown(get_instance_id(), rate)
			else:
				actor.set_action_speedup(get_instance_id(), rate)
			_actors[id] = weakref(actor)
		if not actor is Plant000Base:
			continue
		if Rule.AMMO in _rules:
			var weapon: AttackComponentBulletBase = actor.get_node_or_null("AttackComponent") as AttackComponentBulletBase
			if Payload.compatible(weapon):
				var key: int = weapon.get_instance_id()
				if not _weapons.has(key):
					_weapons[key] = {"ref": weakref(weapon), "original": weapon.attack_bullet_type}
				weapon.attack_bullet_type = Payload.roll(_rng)
				_weapons[key]["applied"] = weapon.attack_bullet_type
		if Rule.PRODUCTION in _rules:
			var producer: CreateSunComponent = CreateSunComponent.for_plant(actor as Plant000Base)
			if producer != null and not _producers.has(id):
				var callback: Callable = _on_production
				producer.production_created.connect(callback)
				_producers[id] = {"ref": weakref(producer), "callback": callback}

func _on_production(value: int) -> void:
	if not _active or not _context.is_active() or _bonus_sun >= 300:
		return
	var slot: CardSlotBattle = _context.sun_slots()
	if slot != null:
		var extra: int = mini(300 - _bonus_sun, mini(100, value * _rng.randi_range(0, 2)))
		slot.sun_value += extra
		_bonus_sun += extra

func _process(delta: float) -> void:
	if not _active or not _context.is_active():
		return
	_clock += delta
	if _clock >= 2.0:
		_clock = fmod(_clock, 2.0)
		_tick_actors()
		_prune()

## 周期回收失效弱引用，持续污染不会累积整场死亡对象。
func _prune() -> void:
	for id: int in _actors.keys():
		if not is_instance_valid(_actors[id].get_ref()): _actors.erase(id)
	for id: int in _weapons.keys():
		if not is_instance_valid(_weapons[id].ref.get_ref()): _weapons.erase(id)
	for id: int in _producers.keys():
		if not is_instance_valid(_producers[id].ref.get_ref()): _producers.erase(id)

func shutdown() -> void:
	if not _active:
		return
	_active = false
	for reference: WeakRef in _cards:
		var card: Card = reference.get_ref() as Card
		if is_instance_valid(card):
			card.set_battle_price_offset_source(get_instance_id(), 0)
	for reference: WeakRef in _actors.values():
		var actor: Character000Base = reference.get_ref() as Character000Base
		if is_instance_valid(actor):
			actor.set_action_speedup(get_instance_id(), 1.0)
			actor.set_clockmaker_slowdown(get_instance_id(), 1.0)
	for record: Dictionary in _weapons.values():
		var weapon: AttackComponentBulletBase = record.ref.get_ref() as AttackComponentBulletBase
		if is_instance_valid(weapon) and weapon.attack_bullet_type == record.applied:
			weapon.attack_bullet_type = record.original
	for record: Dictionary in _producers.values():
		var producer: CreateSunComponent = record.ref.get_ref() as CreateSunComponent
		if is_instance_valid(producer) and producer.production_created.is_connected(record.callback):
			producer.production_created.disconnect(record.callback)
	_cards.clear()
	_actors.clear()
	_weapons.clear()
	_producers.clear()
	set_process(false)

func _exit_tree() -> void:
	shutdown()
