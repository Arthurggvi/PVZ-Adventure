## 单次火龙草喷火的冻结命中规则、持续伤害来源及死亡传播。
extends RefCounted

## 火浪独立节点避免在当前伤害路由内递归击杀。
const Wave = preload("res://scripts/adventure/research/snapdragon_kill_wave.gd")
const Rules = preload("res://scripts/adventure/research/snapdragon_promotion_rules.gd") ## 共用颜色定义。
## 直击与火浪的数值共享权威目录，避免转职文本和战斗实现分离。
const Books = preload("res://scripts/adventure/research/research_snapdragon_promotion_books.gd")
## 火浪的固定基础伤害和范围，不重复乘星级或触发直接命中专属词条。
const WAVE_DAMAGE: int = Books.WAVE_DAMAGE
const WAVE_STATUS: int = 11

## 本次攻击的战局和伤害上下文。
var shot: RepeaterShotContext
## 每次出手的只读转职集合。
var rules: Dictionary[String, bool] = {}
## 已传播的真实死亡ID，避免持续状态及直接攻击重复触发。
var _credited: Dictionary[int, bool] = {}
## 在死亡回调改变位置或受击框前冻结真实死亡点。
var _death_points: Dictionary[int, Dictionary] = {}

## 记录 [param enemy] 真实死亡位置和有效行，包括实际代伤者。
func remember_death(enemy: Character000Base) -> void:
	if not rules.has("snapdragon_wave"):
		return
	var point: Vector2 = AdventureJalapenoFootprint.hit_center(enemy) # 真受击框的世界位置。
	var lane: int = enemy.lane # 普通敌人使用其真实攻击行。
	if enemy is ZB000Base:
		lane = shot.game.zombie_manager.get_boss_lane_at_y(point.y + 30.0)
	_death_points[enemy.get_instance_id()] = {"point":point, "lane":lane}

## 对 [param enemy] 结算 [param base_damage]；[param scope] 属于这一整次火焰的实际承伤账本。
## [param secondary] 为火浪伤害，不继承直击的处决、最大生命削减或引爆值。
func hit(enemy: Character000Base, base_damage: int, scope: CombatHitScope, secondary: bool = false) -> void:
	if not shot.is_active() or not is_instance_valid(enemy) or enemy.is_death:
		return
	var context: PlantAttackContext = shot.attack_context # 主火焰使用冻结出战修饰。
	var damage: int = context.modify_damage(base_damage, enemy) if context != null and not secondary else base_damage
	if not secondary and rules.has("snapdragon_execute"):
		damage = roundi(float(damage) * Books.EXECUTE_DIRECT_MULTIPLIER)
	if not secondary and rules.has("snapdragon_blood"):
		damage = roundi(float(damage) * Books.BLOOD_DIRECT_MULTIPLIER)
	var fire: bool = not Bullet006PeaFire.is_fire_resistant(enemy) # 原生抗火仅阻止解冻及普通火焰死因。
	scope.death_cause = CombatHitScope.DeathCause.FIRE if fire else CombatHitScope.DeathCause.NORMAL
	scope.before_death = remember_death if rules.has("snapdragon_wave") else Callable()
	scope.ignore_equipment = false
	scope.direct_health_loss = false
	scope.maximum_health_loss = false
	scope.execute_fraction = 0.0
	scope.allow_zombie_transfer = true
	if fire:
		enemy.cancel_ice()
	var casualty: Character000Base # 真实死者可能是护卫。
	var recipient: Character000Base = enemy # 状态只交给实际承伤者。
	if enemy is Zombie000Base:
		var health := enemy.hp_component as HpComponentZombie # 共用原生装备、护卫及血池路由。
		if not is_instance_valid(health):
			return
		var fire_torch: bool = fire and enemy is Zombie027Explorer # 仅探险家需要采集血量变化。
		var before: int = health.get_all_hp() if fire_torch else 0 # 用于探险家重燃判断。
		var execute: bool = not secondary and rules.has("snapdragon_execute") and damage > 0 \
			and health.max_hp > 0 and float(health.curr_hp) / float(health.max_hp) < 0.2 and enemy.can_receive_negative_effects() \
			and not health.is_damage_immune() and health.combat_minimum_hp <= health.death_hp \
			and health.would_die_from_damage(health.curr_hp)
		if execute:
			scope.death_cause = CombatHitScope.DeathCause.FIRE
			scope.direct_health_loss = true
			scope.execute_fraction = 0.2 # 已于命中前核实阈值，直扣不再套用单击上限。
			scope.allow_zombie_transfer = false
			scope.hit_tags = 0 # 直接处决不再受范围抗性削减。
			damage = health.curr_hp - health.death_hp
			enemy.is_can_death_language = false
		elif not secondary and rules.has("snapdragon_hades"):
			scope.direct_health_loss = true
			scope.maximum_health_loss = true
			scope.allow_zombie_transfer = false
		elif not secondary and rules.has("snapdragon_blood"):
			scope.ignore_equipment = true
		var receipt: Variant = {} if secondary or rules.has("snapdragon_ruin") else null # 仅状态路线需要实际承伤者回执。
		var armor: float = context.armor_multiplier if context != null and not secondary else 1.0
		casualty = health.apply_hit(damage, BulletRegistry.AttackMode.Norm, not execute, false,
			true, armor, 0, -1, receipt, scope)
		scope.hit_tags = CombatHitScope.HitTag.AREA # 还原整次火焰的范围语义。
		if execute and is_instance_valid(enemy):
			enemy.finish_ash_death()
			enemy.set_deferred("is_can_death_language", true)
		if receipt is Dictionary:
			recipient = receipt.get("recipient") as Character000Base
			if bool(receipt.get("duplicate_hit", false)):
				recipient = null
		if is_instance_valid(enemy) and is_instance_valid(enemy.body):
			enemy.body.body_light()
			if fire_torch and health.get_all_hp() < before and not enemy.is_death:
				(enemy as Zombie027Explorer).relight_from_fire()
	else:
		# Boss及设施始终走原生伤害，不削减最大生命，也不参与斩戈处决。
		remember_death(enemy)
		enemy.be_attacked_bullet(damage, BulletRegistry.AttackMode.Norm, true, false, 0, -1, null, scope)
		if is_instance_valid(enemy) and enemy is ZB000Base and enemy.is_death:
			casualty = enemy
	if not secondary:
		shot.on_kill(casualty)
	_record_kill(casualty)
	if not shot.is_active() or not is_instance_valid(recipient) or recipient.is_death:
		return
	if secondary or rules.has("snapdragon_ruin"):
		# 统一灼烧负责刷新时长和免疫；来源可脱离母株，但不能越过战局。
		AdventurePlantNegativeEffects.apply(recipient, AdventurePlantNegativeEffects.Kind.BURN,
			shot.source_id, 7.0 if secondary else 5.0, 0.0,
			{"on_kill": _on_burn_kill, "before_death": remember_death, "source_active": shot.is_active})
	if not secondary and rules.has("snapdragon_ruin"):
		AdventurePlantNegativeEffects.apply(recipient, AdventurePlantNegativeEffects.Kind.DETONATION_CHARGE,
			shot.source_id, 1.0, 0.0, {"on_detonate": RepeaterAreaEffects.detonate.bind(shot, _record_kill)})

## [param casualty] 为公共灼烧确认的真实死者，归因与原喷火共享。
func _on_burn_kill(casualty: Character000Base) -> void:
	shot.on_kill(casualty)
	_record_kill(casualty)

## 只为本次实际击杀的 [param casualty] 派生一次火浪。
func _record_kill(casualty: Character000Base) -> void:
	if not rules.has("snapdragon_wave") or not is_instance_valid(casualty) or not casualty.is_death or not shot.is_active():
		return
	var id: int = casualty.get_instance_id() # 只保存实际死亡身份，不强持有尸体。
	if _credited.has(id):
		return
	_credited[id] = true
	if not _death_points.has(id):
		remember_death(casualty)
	var data: Dictionary = _death_points[id] # 尽量使用死亡前真实受击点。
	Wave.spawn(shot, data.point, data.lane, Rules.palette(rules), resolve_wave)
	_death_points.erase(id)

## [param footprint] 与火浪视觉共用同一真实矩形；[param lane] 用于行边界裁切。
func resolve_wave(footprint: Rect2, lane: int) -> void:
	if not shot.is_active():
		return
	var scope := CombatHitScope.for_area() # 每个火浪独立，同一真实受击者只扣一次。
	scope.attacker_id = shot.source_id
	var shape := RectangleShape2D.new() # 同一3×3矩形，不重复推算格距。
	shape.size=footprint.size
	var areas: Array[Area2D] = CombatExplosion.query_shape(shot.game.get_world_2d().direct_space_state,shape,Transform2D(0.0,footprint.get_center()),RepeaterFieldQueries.ENEMY_HURT_MASK)
	for target: Character000Base in CombatExplosion.plant_blast_targets(areas, lane, 1, WAVE_STATUS):
		if not shot.is_active():
			break
		hit(target, WAVE_DAMAGE, scope, true)
