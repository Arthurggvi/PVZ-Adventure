## 狸狸子专属的有界事件解释器：每个实体1—3条独立配方，事件可以继续派生但不会同步递归。
extends Node
const Effects = preload("res://scripts/adventure/skills/lilizi_corruption_rule_effects.gd")

enum Trigger { ATTACK, HURT, DEATH, PRODUCTION, CLOCK }
enum Target { FRIEND, ENEMY, SAME_LANE, NEARBY, SELF }
enum Effect { DAMAGE, HEAL, FREEZE, SUN, SHOT, SPAWN, ARMOR, TELEPORT, HYPNO }
const QUEUE_LIMIT: int = 128
const STEP_LIMIT: int = 8
const MAX_DEPTH: int = 4
const MAX_EVENTS: int = 3600
const RULE_LIMIT: int = 600
var _context: CharacterSkillContext # 阶段身份。
var _rng: RandomNumberGenerator
var _rules: Dictionary[int, Dictionary] = {} # 独立规则ID，而不是按实体覆盖。
var _actor_counts: Dictionary[int, int] = {}
var _links: Dictionary[String, Dictionary] = {} # 每个原生信号仅连接一次，分发多个规则。
var _events: Array[Dictionary] = []
var _next_id: int = 0
var _depth: int = -1 # 当前分派链的深度，-1为自然事件。
var _event_total: int = 0
var _active: bool = true
var _elapsed: float = 0.0
var _tick: float = 0.0
var _effects: RefCounted
var _infect: Callable # 由本战场运行时接收传播目标。

func _init(context: CharacterSkillContext, rng: RandomNumberGenerator, infect: Callable) -> void:
	_context = context
	_rng = rng
	_infect = infect
	_effects = Effects.new(context, rng, infect)

## [param actor] 只接收真实活体；再次编译在三条上限内追加，而非覆盖已有规则。
func install(actor: Character000Base, extra: bool = false) -> void:
	if not CharacterSkillTargetQuery.is_valid_unit(_context, actor, false) or _rules.size() >= RULE_LIMIT:
		return
	var id: int = actor.get_instance_id()
	if _actor_counts.has(id) and not extra:
		return
	var count: int = mini(3 - _actor_counts.get(id, 0), _rng.randi_range(1, 3) if not extra else 1)
	var triggers: Array[int] = [Trigger.HURT, Trigger.DEATH, Trigger.CLOCK]
	var attack: AttackComponentBulletBase = actor.get_node_or_null("AttackComponent") as AttackComponentBulletBase
	var producer: CreateSunComponent = CreateSunComponent.for_plant(actor as Plant000Base) if actor is Plant000Base else null
	if attack != null:
		triggers.append(Trigger.ATTACK)
	if producer != null:
		triggers.append(Trigger.PRODUCTION)
	for _i: int in range(count):
		var trigger: int = triggers[_rng.randi_range(0, triggers.size() - 1)]
		var effect: int = _rng.randi_range(0, Effect.size() - 1)
		var target: int = _rng.randi_range(0, Target.size() - 1)
		_add(actor, attack, producer, trigger, effect, target)
		if _rules.size() >= RULE_LIMIT:
			break

## 错误地址/友伤事件只加真实攻击触发规则，优先不破坏既有物种特殊攻击协议。
func add_attack_fault(actor: Plant000Base, friendly: bool) -> bool:
	var weapon: AttackComponentBulletBase = actor.get_node_or_null("AttackComponent") as AttackComponentBulletBase
	if weapon == null or _rules.size() >= RULE_LIMIT:
		return false
	if _actor_counts.get(actor.get_instance_id(), 0) >= 3:
		for key: int in _rules.keys():
			if int(_rules[key].actor_id) == actor.get_instance_id():
				_remove(key)
				break
	_add(actor, weapon, null, Trigger.ATTACK, Effect.DAMAGE, Target.FRIEND if friendly else Target.NEARBY)
	return true

func _add(actor: Character000Base, attack: AttackComponentBulletBase, producer: CreateSunComponent, trigger: int, effect: int, target: int) -> void:
	_next_id += 1
	var key: int = _next_id
	var actor_id: int = actor.get_instance_id()
	_actor_counts[actor_id] = _actor_counts.get(actor_id, 0) + 1
	_rules[key] = {"actor": weakref(actor), "actor_id": actor_id, "trigger": trigger, "effect": effect, "target": target,
		"chance": _rng.randf_range(0.25, 0.72), "value": _rng.randi_range(1, 6), "next": _elapsed + _rng.randf_range(1.0, 4.0),
		"interval": _rng.randf_range(2.0, 7.0), "last": -10.0}
	match trigger:
		Trigger.HURT: _listen(key, actor.hp_component, &"combat_hp_damaged", true)
		Trigger.DEATH: _listen(key, actor, &"signal_character_death", false)
		Trigger.ATTACK: _listen(key, attack, &"signal_shoot_bullet", false)
		Trigger.PRODUCTION: _listen(key, producer, &"production_created", true)

## 真实信号只连接一次；同一触发器上的任意规则统一分发。
func _listen(key: int, source: Object, event: StringName, has_amount: bool) -> void:
	if not is_instance_valid(source) or not source.has_signal(event):
		return
	var group: String = "%d:%s" % [source.get_instance_id(), event]
	_rules[key]["link"] = group
	if _links.has(group):
		_links[group]["keys"].append(key)
		return
	var callback: Callable = _on_group_amount.bind(group) if has_amount else _on_group.bind(group)
	source.connect(event, callback)
	_links[group] = {"source": weakref(source), "event": event, "callback": callback, "keys": [key]}

func _on_group_amount(_amount: int, group: String) -> void:
	_on_group(group)

func _on_group(group: String) -> void:
	var link: Dictionary = _links.get(group, {})
	for key: int in link.get("keys", []):
		_on_event(key)

func _on_event(key: int) -> void:
	if not _active or not _context.is_active() or _events.size() >= QUEUE_LIMIT or _event_total >= MAX_EVENTS or _depth >= MAX_DEPTH:
		return
	var rule: Dictionary = _rules.get(key, {})
	if rule.is_empty() or _elapsed - float(rule.last) < 0.12 or _rng.randf() > float(rule.chance):
		return
	var actor: Character000Base = rule.actor.get_ref() as Character000Base
	if not is_instance_valid(actor):
		return
	if int(rule.trigger) == Trigger.DEATH and ((actor is Plant000Base and not actor.death_recording_enabled) or (actor is Zombie000Base and actor.retiring_from_battle)):
		return # 铲除、实体转换和非击杀退役不伪造亡语。
	rule.last = _elapsed
	_event_total += 1
	_events.append({"rule": rule.duplicate(), "point": actor.global_position, "lane": actor.lane, "depth": _depth + 1})

func _process(delta: float) -> void:
	if not _active or not _context.is_active():
		return
	_elapsed += delta
	_tick += delta
	if _tick >= 0.25:
		_tick = fmod(_tick, 0.25)
		for key: int in _rules.keys():
			var rule: Dictionary = _rules[key]
			var actor: Object = rule.actor.get_ref()
			if not is_instance_valid(actor) or actor.is_queued_for_deletion() or actor.is_death:
				_remove(key)
			elif int(rule.trigger) == Trigger.CLOCK and _elapsed >= float(rule.next):
				rule.next = _elapsed + float(rule.interval)
				_on_event(key)
	if _events.is_empty():
		return
	var friends: Array[Plant000Base] = CharacterSkillTargetQuery.friendly_plants(_context)
	var enemies: Array[Character000Base] = _context.hostile_targets(false)
	for _i: int in range(mini(STEP_LIMIT, _events.size())):
		if not _context.is_active():
			break
		var event: Dictionary = _events.pop_front()
		_depth = int(event.depth)
		_effects.dispatch(event, friends, enemies)
	_depth = -1

func _remove(key: int) -> void:
	var rule: Dictionary = _rules.get(key, {})
	if not rule.is_empty():
		var id: int = int(rule.actor_id)
		var count: int = int(_actor_counts.get(id, 1)) - 1
		if count <= 0:
			_actor_counts.erase(id)
		else:
			_actor_counts[id] = count
	_rules.erase(key)
	var group: String = rule.get("link", "")
	var link: Dictionary = _links.get(group, {})
	if not link.is_empty():
		link["keys"].erase(key)
		if link["keys"].is_empty():
			var source: Object = link.source.get_ref()
			if is_instance_valid(source) and source.is_connected(link.event, link.callback):
				source.disconnect(link.event, link.callback)
			_links.erase(group)

func shutdown() -> void:
	_active = false
	_events.clear()
	for key: int in _rules.keys():
		_remove(key)
	_effects = null
	_infect = Callable()
	set_process(false)
