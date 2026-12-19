## 单个敌人的固定词条状态。复用本体生命、移动、啃咬及来源合成，不创建 Timer。
extends RefCounted
class_name RiftEnemyAffixActor

## 真实敌人弱引用。
var _ref: WeakRef
## 冻结机制配置及显示名称。
var rules: Dictionary
var names: PackedStringArray
## 仅统计本体出场后其他敌军真实阵亡。
var _deaths: int=0
## 限时先锋是否仍有效。
var _haste: bool=false

## [param zombie] 已登记实体；[param plan] 固定出生规则。
func _init(zombie: Zombie000Base,plan: Dictionary) -> void:
	_ref=weakref(zombie)
	rules=plan.rules.duplicate()
	names=plan.names.duplicate()

## 返回当前有效敌方活体。
func living() -> Zombie000Base:
	var zombie: Zombie000Base=_ref.get_ref() as Zombie000Base # 不保留尸体。
	return zombie if RiftEnemyArea.alive(zombie) else null

## 返回原生组件；仅合法普通啃咬类具有此入口。
func bite() -> AttackComponentZombieNorm:
	var zombie: Zombie000Base=_ref.get_ref() as Zombie000Base # 可在退场时撤销来源。
	return zombie.attack_component as AttackComponentZombieNorm if is_instance_valid(zombie) else null

## [param program] 单场统一事件时间线。
func start(program: RiftAffixProgram) -> void:
	var zombie: Zombie000Base=living() # 已完成原生 ready 和登记。
	if zombie==null:
		return
	var hp: HpComponentZombie=zombie.hp_component as HpComponentZombie # 真正伤害路由。
	var source: int=get_instance_id() # 独立效果来源。
	hp.hit_barrier_charges=int(rules.get("hit_barrier",0))
	hp.body_hit_cap_fraction=float(rules.get("body_cap",0.0))
	hp.area_damage_reduction=float(rules.get("area_reduction",0.0))
	if rules.has("entry_immunity"):
		hp.set_immunity_source(source,true)
		_schedule(program,zombie,"immunity",float(rules.entry_immunity))
	_haste=rules.has("entry_haste")
	if _haste:
		_schedule(program,zombie,"haste",5.0)
	_refresh_movement(zombie)
	var attack: AttackComponentZombieNorm=bite() # 原生啃食权限。
	if attack!=null:
		attack.first_bite_multiplier=float(rules.get("first_bite",1.0))
		if rules.has("bite_leech"):
			attack.bite_damage_resolved.connect(_on_bite_loss)
	if rules.has("entry_freeze"):
		program.submit({"enemy_event":"freeze","origin":zombie.global_position,"lane":zombie.lane,"seconds":rules.entry_freeze})
	for kind: String in ["purge","regen","medic"]: # 共用战斗秒时间线。
		var seconds: float=_interval(kind)
		if seconds>0.0:
			_schedule(program,zombie,kind,seconds)

## [param kind] 对应定期机制的真实时间间隔。
func _interval(kind: String) -> float:
	match kind:
		"purge": return float(rules.get("purge_interval",0.0))
		"regen": return 1.0 if rules.has("regen_fraction") else 0.0
		"medic": return 3.0 if rules.has("medic_heal") else 0.0
	return 0.0

## [param program] 统一事件时间线；[param zombie] 真实目标；[param kind] 机制；[param seconds] 有效战斗秒。
func _schedule(program: RiftAffixProgram,zombie: Zombie000Base,kind: String,seconds: float) -> void:
	program.submit({"enemy_event":"tick","id":zombie.get_instance_id(),"kind":kind},seconds)

## [param program] 当前战场；[param kind] 已到期的机制。
func tick(program: RiftAffixProgram,kind: String) -> void:
	var zombie: Zombie000Base=living() # 死亡、魅惑后不再续约。
	if zombie==null:
		return
	match kind:
		"immunity": zombie.hp_component.set_immunity_source(get_instance_id(),false)
		"haste":
			_haste=false
			_refresh_movement(zombie)
		"purge": RiftEnemyPurge.apply(zombie,program.ammo)
		"regen": zombie.hp_component.heal(roundi(zombie.hp_component.max_hp*float(rules.regen_fraction)))
		"medic":
			for ally: Zombie000Base in RiftEnemyArea.allies(program.game,zombie.global_position,zombie.lane,2,zombie.get_instance_id()):
				ally.hp_component.heal(roundi(ally.hp_component.max_hp*float(rules.medic_heal)))
	var seconds: float=_interval(kind) # 只续约周期词条，不重放登场效果。
	if seconds>0.0:
		_schedule(program,zombie,kind,seconds)

## 只接受一次经原生死亡信号确认的其他敌人阵亡。
func ally_died() -> void:
	var zombie: Zombie000Base=living() # 退场个体不再增长。
	if zombie==null or not (rules.has("death_move") or rules.has("death_bite")):
		return
	_deaths+=1
	_refresh_movement(zombie)
	var attack: AttackComponentZombieNorm=bite() # 血怒是独立加算因子。
	if attack!=null and rules.has("death_bite"):
		attack.update_attack_value(1.0+float(_deaths)*float(rules.death_bite),AttackComponentZombieNorm.E_AttackValueFactor.EncounterBite)

## [param zombie] 真实移动组件宿主；先锋和狂热分属独立乘区。
func _refresh_movement(zombie: Zombie000Base) -> void:
	if is_instance_valid(zombie.move_component) and (rules.has("death_move") or rules.has("entry_haste")):
		var rate: float=1.0+float(_deaths)*float(rules.get("death_move",0.0)) # 不指数增长。
		rate*=float(rules.entry_haste) if _haste else 1.0
		zombie.move_component.set_move_rate_source(get_instance_id(),rate)

## [param loss] 原生实际承伤回执总损失。
func _on_bite_loss(loss: int) -> void:
	var zombie: Zombie000Base=living() # 禁疗等拦截仍由原生 heal 结算。
	if zombie!=null:
		zombie.hp_component.heal(floori(loss*float(rules.bite_leech)))

## 撤销本词条宿主来源，不影响其他机制与原生等阶。
func clear() -> void:
	var zombie: Zombie000Base=_ref.get_ref() as Zombie000Base # 此时可能刚退出阵营。
	if not is_instance_valid(zombie):
		return
	var hp: HpComponentZombie=zombie.hp_component as HpComponentZombie # 仍存在才撤销。
	if is_instance_valid(hp):
		hp.set_immunity_source(get_instance_id(),false)
		hp.hit_barrier_charges=0
		hp.body_hit_cap_fraction=0.0
		hp.area_damage_reduction=0.0
	if is_instance_valid(zombie.move_component):
		zombie.move_component.set_move_rate_source(get_instance_id(),1.0)
	var attack: AttackComponentZombieNorm=bite() # 独立啃咬来源。
	if is_instance_valid(attack):
		attack.first_bite_multiplier=1.0
		attack.update_attack_value(1.0,AttackComponentZombieNorm.E_AttackValueFactor.EncounterBite)
		if attack.bite_damage_resolved.is_connected(_on_bite_loss):
			attack.bite_damage_resolved.disconnect(_on_bite_loss)
