## 复用原生豌豆碰撞与扣血；冥弹仅在真实处决成功时继续穿透。
extends BulletLinear000Base
class_name RepeaterPeaProjectile

## 本颗弹体的冻结战斗来源，母株死亡后仍可完成已经发出的攻击。
var shot: RepeaterShotContext
## 唯一弹体变种，不把多个词条叠在一颗豌豆上。
var kind: StringName = &""
## 本次命中是否实际完成处决；仅供本次同步命中结果使用。
var _executed: bool = false

## 原生身体就绪后安装纯视觉；特殊颜色命中使用对应碎光，避免绿色碎屑覆盖。
func _ready() -> void:
	super()
	if shot == null or not shot.is_active():
		queue_free()
		return
	is_can_up = false
	unique_target_hits = true
	disable_bullet_effect()
	if kind == &"hades":
		max_attack_num = -1
	impact_resolved.connect(_on_impact)
	RepeaterProjectileVisual.attach(self, kind)

## 双发的明确冰弹变种继承怒涛；其他变种不因偶然施加控制而增伤。
func is_cold_projectile() -> bool:
	return kind == &"frost" or super()

## [param enemy] 为本次实体或空的坡面命中；每次尝试先清除处决标记，不能继承上一击。
func attack_once(enemy: Character000Base) -> void:
	var nested: bool = _inside_native_hit # 回执可能立刻触发另一颗实际命中的结算。
	var outer_execution: bool = _executed # 保留外层处决结果。
	_executed = false
	super(enemy)
	if nested:
		_executed = outer_execution

## 为直击状态记录实际承伤者与防具。晨星的分裂位置仍取碰撞对象 [param enemy]。
func _attack_enemy(enemy: Character000Base) -> void:
	if is_instance_valid(enemy) and kind != &"morning":
		require_impact_receipt()
	super(enemy)

## [param zombie] 已通过原生碰撞资格；低于一成有效战斗生命的非魅惑非巨人僵尸可被冥弹处决。
## Boss 不进入该类型分支；处决通过既有最终死亡入口，保留掉落与死亡通知。
func _attack_zombie(zombie: Zombie000Base) -> void:
	if kind == &"hades" and not zombie.is_hypno and zombie.hp_component.max_hp > 0 \
			and not zombie is Zombie024Gargantuar and zombie.hp_component.living_health_fraction() < 0.1:
		var execution: Node2D = RepeaterExecutionVisual.capture(shot.game.bullets, zombie.body) # 冻结当前姿态，后续不引用将死角色。
		# 使用原生最终生命调整和死亡通知，关闭残肢表现但保留独立的正常掉落信号。
		zombie.hp_component.apply_unblocked_loss(zombie.hp_component.get_all_hp(),
			BulletRegistry.AttackMode.Norm, false, false, true,
			CombatHitScope.for_cause(CombatHitScope.DeathCause.HADES))
		if is_instance_valid(zombie) and zombie.is_death:
			last_impact_casualty = zombie
			_executed = true
			if is_instance_valid(zombie.body):
				zombie.body.hide()
			return
		if is_instance_valid(execution):
			execution.queue_free()
	super(zombie)

## [param zombie]、[param mode]、[param armor] 与 [param bonus] 沿用普通直击。
## 冥弹未触发处决但靠普通伤害击杀时同样排除冰雕，后续独立缠怨不继承本击死因。
func _apply_zombie_impact(zombie: Zombie000Base, mode: BulletRegistry.AttackMode,
		armor: float, bonus: Vector2i) -> Zombie000Base:
	if kind != &"hades":
		return super(zombie, mode, armor, bonus)
	return HitTransaction.apply_zombie_damage(zombie, attack_value, mode,
		trigger_be_attack_sfx, armor, bonus, _impact_receipt(),
		CombatHitScope.for_cause(CombatHitScope.DeathCause.HADES))

## [param target] 为已完成直击的实体；[param position] 是原生世界命中位置。
func _on_impact(target: Character000Base, position: Vector2) -> void:
	if kind == &"hades" and not _executed:
		queue_free()
	if shot == null or not shot.is_same_battle():
		return
	if kind == &"hades":
		RepeaterHadesImpact.spawn(shot.game.bullets, position, direction, _executed, z_index) # 独立冥界裂隙，处决与普通命中采用不同压力。
	else:
		RepeaterImpactVisual.spawn(shot.game.bullets, kind, position, direction, z_index)
	if not shot.is_active():
		return
	if kind == &"morning" and is_instance_valid(target):
		RepeaterStarFork.split(self, target, shot, 0)
	elif not _executed and is_instance_valid(target):
		var receipt: Variant = _impact_receipt() # 本次直击的击前防具与接收者由生命路由一起提供。
		var recipient := HpComponent.hit_recipient(receipt) # 格挡仍算命中，拒绝和重复命中不施控。
		if is_instance_valid(recipient):
			RepeaterProjectileEffects.impact(kind, recipient, position, shot, bool(receipt.get("had_armor2", false)))
