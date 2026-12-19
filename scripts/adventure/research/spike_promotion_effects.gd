## 地刺转职的单株运行时。仅带动态词条时创建；攻击仍由原生关键帧驱动。
extends Node2D

const Negative = preload("res://scripts/adventure/adventure_plant_negative_effects.gd")
const Visual = preload("res://scripts/adventure/research/spike_promotion_visual.gd")
var _visual: Visual
var _plant: Plant000Base
var _health: HpComponentPlant
var _rules: Dictionary = {}
## 意志只消费一次；计时器仅在触发期间存在。
var _will_used: bool = false
var _will_active: bool = false

func configure(plant: Plant000Base, event: Dictionary) -> void:
	_plant = plant
	_rules[str(event.kind)] = event.duplicate(true)

func _ready() -> void:
	_health = _plant.get_node("HpComponent") as HpComponentPlant
	if _rules.has("spike_crown"):
		# 原生必杀路由负责护甲、转伤、致死拦截以及正常死亡。
		_health.crush_health_fraction = float(_rules["spike_crown"].fraction)
		_health.scoped_crush_cap_fraction = _health.crush_health_fraction
	if _rules.has("spike_will"):
		_health.combat_lethal_available = _can_intercept_lethal
		_health.combat_body_filter = _filter_body_loss
		_health.healing_redirect = _block_locked_healing
	if DisplayServer.get_name()!="headless":
		_visual=Visual.new()
		_visual.name=&"SpikePromotionVisual"
		_visual.configure(_rules,_health)
		add_child(_visual)

func present_pulse(count: int,points: PackedVector2Array)->void:
	if is_instance_valid(_visual):
		_visual.pulse(count,points)

func crush_feedback()->void:
	if is_instance_valid(_visual):
		_visual.crush()

## [param amount] 已完成卡片伤害倍率；同一次命中的人数在首个敌人死亡前固定。
func ordinary_damage(amount: int, enemy_count: int) -> int:
	var damage: int = amount + int(_rules.get("spike_frost", {}).get("damage", 0))
	if _rules.has("spike_earth"):
		var rule: Dictionary = _rules["spike_earth"]
		damage = roundi(damage * (1.0 + minf(float(rule.cap), enemy_count * float(rule.per_enemy))))
	return damage

## 只看目标当前本体损失，不将护甲缺口误作已损生命；在主伤之前计算。
func missing_health_bonus(target: Character000Base) -> int:
	if not _rules.has("spike_execution") or not is_instance_valid(target.hp_component):
		return 0
	var hp: HpComponent = target.hp_component
	return floori(maxi(0, hp.max_hp - hp.curr_hp) * float(_rules["spike_execution"].fraction))

## 仅在存活目标的实际命中后登记状态；共同走已有负面与控制韧性入口。
func after_hit(target: Character000Base, shot: RepeaterShotContext) -> void:
	if not is_instance_valid(target) or target.is_death or target.is_queued_for_deletion():
		return
	if _rules.has("spike_long_road") and target is Zombie000Base:
		(target as Zombie000Base).apply_projectile_knockback(float(_rules["spike_long_road"].distance))
	if _rules.has("spike_frost"):
		Negative.apply(target, Negative.Kind.FREEZE_CHARGE, _plant.get_instance_id(),
			float(_rules["spike_frost"].freeze))
	if _rules.has("spike_voltage") and target is Zombie000Base and shot != null and shot.is_active():
		_apply_voltage(target, shot)

## 与仙人掌共用同一战局感电运行时，保留全局触发间隔、链条预算和现有表现。
func _apply_voltage(target: Character000Base, shot: RepeaterShotContext) -> void:
	var script: Script = load("res://scripts/adventure/research/cactus_battle_effects.gd")
	var runtime: Node = shot.game.bullets.get_node_or_null(^"CactusBattleEffects")
	if runtime == null:
		runtime = script.new(shot.game)
		shot.game.bullets.add_child(runtime)
	Negative.apply(target, Negative.Kind.CACTUS_SHOCK, shot.source_id, 1.0, 0.0,
		{"cactus_runtime":runtime,"shot":shot})

## 即死和普通致命伤害进入相同的实际本体损失过滤器。
func _can_intercept_lethal(_scope: CombatHitScope) -> bool:
	return _will_active or not _will_used

func _filter_body_loss(amount: int, _scope: CombatHitScope, _receipt: Variant) -> int:
	if not _will_active and not _will_used and amount >= _health.curr_hp - _health.death_hp:
		_will_used = true
		_will_active = true
		var timer := Timer.new()
		timer.one_shot = true
		timer.wait_time = float(_rules["spike_will"].seconds)
		timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
		# 无效化只停止行动，不延长已承诺的战斗死亡时间；暂停仍冻结倒计时。
		timer.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(timer)
		timer.timeout.connect(_finish_will, CONNECT_ONE_SHOT)
		timer.start()
		if is_instance_valid(_visual):
			_visual.will(timer)
	if _will_active:
		return mini(amount, maxi(0, _health.curr_hp - _health.death_hp - 1))
	return amount

## 锁血期普通治疗不改变1点生命的状态，也不延长倒计时。
func _block_locked_healing(_amount: int) -> bool:
	return _will_active

## 十秒结束直接进入原有生命死亡流程；不能再次触发，也不伪装成铲除。
func _finish_will() -> void:
	_will_active = false
	if is_instance_valid(_plant) and not _plant.is_death and not _plant.is_queued_for_deletion():
		_health.Hp_loss_death()
