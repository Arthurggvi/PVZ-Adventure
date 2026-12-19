## 乱流实际命中桥接。主弹与原生溅射共用实际承伤去重，不直接改写生命池。
extends RefCounted
class_name RiftAmmoImpact

## [param target] 目标；[param damage] 已缩放伤害；[param mode] 防具路由；
## [param scope] 本次攻击真实承伤去重组；[param armor] 额外装备防具倍率。
## 返回原生命中回执，包括代伤、实际损失、实际死者。
static func apply(target: Character000Base, damage: int, mode: BulletRegistry.AttackMode, scope: CombatHitScope, armor: float = 1.0) -> Dictionary:
	var receipt: Dictionary = {} # 统一回执，不使用手写血量差。
	if not CombatExplosion.can_hit_plant_blast(target, -1, -1, 31) or damage <= 0:
		return receipt
	if target is Zombie000Base:
		(target.hp_component as HpComponentZombie).apply_hit(damage, mode, true, false, true, armor, 0, -1, receipt, scope)
		if is_instance_valid(target) and is_instance_valid(target.body):
			target.body.body_light()
	else:
		target.be_attacked_bullet(damage, mode, true, false, 0, -1, receipt, scope)
	return receipt

## 冻结二次伤害所需的最小归因；只保留明确的被动规则、身份与弱引用。
## 不携带弹种机制、主弹触发指令、碰撞上下文或目标节点。
static func freeze_source(base_uid: String,ammo_uid: String,plant: WeakRef,passives: Dictionary) -> Dictionary:
	return {"base_uid":base_uid,"ammo_uid":ammo_uid,"source_plant":plant,"classic_impact":passives.duplicate(true),"impact_kind":"secondary"}

static func secondary_source(shot: Dictionary) -> Dictionary:
	return freeze_source(str(shot.get("base_uid","")),str(shot.get("ammo_uid","")),shot.get("source_plant") as WeakRef,shot.get("classic_impact",{}))

## 唯一真实承伤及回执提交入口。调用者共享原生去重 scope；不得重新构造伤害或伪造击杀。
## [param source] 为已冻结的次级来源（原生溅射保留其既有溅射协议）。
static func apply_reported(target: Character000Base,damage: int,mode: BulletRegistry.AttackMode,scope: CombatHitScope,source: Dictionary,receiver: Callable) -> Dictionary:
	if not is_instance_valid(target):
		return {}
	var point: Vector2=target.hurt_box_component.global_position if is_instance_valid(target.hurt_box_component) else target.global_position
	var identity: int=target.get_instance_id()
	var receipt: Dictionary=apply(target,damage,mode,scope)
	if not receipt.is_empty() and not bool(receipt.get("duplicate_hit",false)) and receiver.is_valid() and not source.is_empty():
		receiver.call(receipt,point,identity,source)
	return receipt

## [param bullet] 原生弹体；[param shot] 冻结效果；[param receiver] 真实命中入口.
## 原生溅射区域与碰撞形状继续负责范围；命中分摊改为卡片明确的单目标伤害。
static func configure(bullet: Bullet000NormBase, shot: Dictionary, receiver: Callable, program: RiftAffixProgram=null) -> void:
	var effects: Array = shot.effects # 本发静态机制列表。
	var armor: Dictionary = RiftAmmoRules.find(effects, "armor") # 尖刺只增加防具伤害。
	bullet.armor_damage_multiplier = float(armor.get("factor", 1.0))
	bullet.use_native_payload_status = false # 寒冰、黄油统一按实际承伤回执应用。
	var splash: SpatterComponent = bullet.get_node_or_null("SpatterComponent") as SpatterComponent # 复用原区域。
	if splash == null:
		return
	var spec: Dictionary = RiftAmmoRules.find(effects, "splash") # 明确的逐目标基础溅射数值。
	if spec.is_empty():
		splash.sum_attack_value = 0
		splash.range_attack_value = Vector2i.ZERO
		return
	var damage: int = int(spec.damage) # 入树初始化将统一应用卡牌伤害倍率。
	splash.sum_attack_value = damage
	splash.range_attack_value = Vector2i(damage, damage)
	var scope: CombatHitScope = bullet.hit_scope.with_added_tags(CombatHitScope.HitTag.AREA) if bullet.hit_scope!=null else CombatHitScope.for_area() # 共享承伤去重，但范围标签仅属于二次伤害。
	var secondary: Dictionary = shot.duplicate() # 二次命中不递归触发主弹词条或连锁。
	secondary["impact_kind"] = "splash"
	if scope.adjust_damage.is_valid():
		scope.adjust_damage=RiftClassicImpact.adjust.bind(weakref(bullet),program,secondary)
	splash.hit_override = _splash_hit.bind(secondary, scope, receiver, bullet.attack_validity)

## [param target] 原生区域命中；[param damage] 已缩放值；[param shot] 二次命中快照；
## [param scope] 本弹去重组；[param receiver] 真实回执入口；[param validity] 战场门禁。
static func _splash_hit(target: Character000Base, damage: int, shot: Dictionary, scope: CombatHitScope, receiver: Callable, validity: Callable) -> void:
	if not validity.is_valid() or not bool(validity.call()) or not is_instance_valid(target):
		return
	if not RiftAmmoRules.find(shot.effects,"fire").is_empty():
		scope.death_cause=CombatHitScope.DeathCause.FIRE # 经过火炬后的真实溅射沿用当前弹药火属性。
		scope.hit_tags |= CombatHitScope.HitTag.FIRE_SPLASH
	apply_reported(target,damage,int(shot.damage_mode) as BulletRegistry.AttackMode,scope,shot,receiver)
