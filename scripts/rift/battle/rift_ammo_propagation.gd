## 电弧、易燃种子及死亡传播的派生事务；复用原生形状查询、生命路由和弹体发射。
extends RefCounted
class_name RiftAmmoPropagation
const Blast = preload("res://scripts/rift/battle/rift_ammo_blast.gd")

## 当前战场宿主。
var _game: MainGameManager
## 单场范围查询工具。
var _targets: RiftAmmoTargets
## 仅负责表现的共享画布。
var _art: RiftAmmoFieldArt

## [param game] 战场；[param art] 共享画布。
func _init(game: MainGameManager, art: RiftAmmoFieldArt) -> void:
	_game = game
	_targets = RiftAmmoTargets.new(game)
	_art = art

## [param event] 冻结事件；[param receiver] 已有主弹真实回执入口。
func resolve(event: Dictionary, receiver: Callable) -> void:
	if not RiftShotEmitter.is_battle_active(_game):
		return
	match str(event.ammo_event):
		"chain": _chain(event,receiver)
		"seed": _explode(event,receiver)
		"blast": Blast.resolve(_game,_art,event,receiver)
		"parasite": _spread(event, receiver)

## [param event] 电能链来源；每跳从上一个真实承伤位置重新查询，不递归引发主弹词条。
func _chain(event: Dictionary,receiver: Callable) -> void:
	var point: Vector2 = event.point # 当前链起点。
	var excluded: Dictionary = event.excluded.duplicate() # 本条链已命中名单。
	var shot: Dictionary = event.shot # 普通伤害倍率，不复制首发增伤。
	var spec: Dictionary = event.spec # 冻结链参数。
	var source: Dictionary=RiftAmmoImpact.secondary_source(shot)
	var scope := CombatHitScope.new() # 真实代伤者也只能消费一次。
	scope.hit_tags = CombatHitScope.HitTag.ELECTRIC # 导体监听真实伤害而非弹体外观。
	for id: int in excluded: # 排除第一颗主弹的接触及承伤身份。
		scope.exclude_identity(id)
	for index: int in int(spec.count): # 每跳最多选择一个新目标。
		var candidates: Array[Character000Base] = _targets.nearby(point, float(spec.radius) * float(shot.pitch), int(shot.statuses), excluded)
		if candidates.is_empty():
			return
		var struck: bool = false # 已被代伤或失效的候选不消耗一跳。
		for candidate: Character000Base in candidates: # 使用距离顺序，逐个复核。
			if not is_instance_valid(candidate):
				continue
			var id: int = candidate.get_instance_id() # 接触身份。
			var at: Vector2 = candidate.hurt_box_component.global_position # 真实弧终点。
			excluded[id] = true
			var damage: int = maxi(1, roundi(float(shot.damage) * float(shot.regular_factor) * pow(float(spec.decay), index + 1))) # 连锁附伤不继承首发倍率。
			var receipt: Dictionary = RiftAmmoImpact.apply_reported(candidate,damage,int(shot.ammo_damage_mode) as BulletRegistry.AttackMode,scope,source,receiver)
			if receipt.is_empty() or bool(receipt.get("duplicate_hit", false)):
				continue
			var recipient: Variant = receipt.get("recipient") # 真正承伤者可能不同。
			if is_instance_valid(recipient):
				excluded[recipient.get_instance_id()] = true
				if is_instance_valid(recipient.hurt_box_component):
					at = recipient.hurt_box_component.global_position
			_art.emit_fx("chain", point, at)
			point = at
			struck = true
			break
		if not struck:
			return

## [param event] 已消费种子；使用原有敌方受击几何与普通伤害分流。
func _explode(event: Dictionary,receiver: Callable) -> void:
	var shot: Dictionary = event.shot # 易燃种子自己的出战来源倍率。
	var source: Dictionary=RiftAmmoImpact.secondary_source(shot)
	var spec: Dictionary = event.spec # 只使用明确的爆炸参数。
	var center: Vector2 = event.point # 已冻结引爆位置。
	var ignited: bool = bool(event.ignited)
	var scope: CombatHitScope = CombatHitScope.for_cause(CombatHitScope.DeathCause.FIRE if ignited else CombatHitScope.DeathCause.NORMAL) # Only fire detonation can ignite another mark.
	scope.hit_tags = CombatHitScope.HitTag.EXPLOSION | CombatHitScope.HitTag.AREA
	var damage: int = maxi(1, roundi(float(spec.damage if ignited else spec.death_damage) * float(shot.regular_factor))) # 不二次乘首发词条。
	for target: Character000Base in _targets.nearby(center, float(spec.radius) * float(shot.pitch), int(shot.statuses), {}):
		if is_instance_valid(target):
			RiftAmmoImpact.apply_reported(target,damage,int(shot.ammo_damage_mode) as BulletRegistry.AttackMode,scope,source,receiver)
	_art.emit_fx("seed", center, center, float(spec.radius) * float(shot.pitch))

## [param event] 感染者死亡位置；[param receiver] 新孢子的真实命中入口。
## 使用原生弹体飞向最多两个实际近邻，沿途碰撞也有效，传播深度严格递减。
func _spread(event: Dictionary, receiver: Callable) -> void:
	var shot: Dictionary = event.shot # 原感染孢子来源快照。
	var spec: Dictionary = event.spec # 冻结传播规则。
	var point: Vector2 = event.point # 死亡锚点。
	var radius: float = float(spec.radius) * float(shot.pitch) # 真实格距。
	var excluded: Dictionary = {} # 避免再次撞击源尸体。
	excluded[int(event.excluded)] = true
	var count: int = 0 # 实际成功释放的传播弹数量。
	for target: Character000Base in _targets.nearby(point, radius, int(shot.statuses), excluded):
		if count >= int(spec.count):
			break
		if not is_instance_valid(target) or not target is Zombie000Base:
			continue
		var at: Vector2 = target.hurt_box_component.global_position # 飞向真实邻近锚点。
		var heading: Vector2 = _game.bullets.to_local(at) - _game.bullets.to_local(point) # 与原生弹体方向同一坐标空间。
		if heading.length_squared() < 0.001:
			heading = Vector2.RIGHT
		var child: Dictionary = RiftShotEmitter.propagated_spore(shot, spec, _game.bullets.to_local(point), heading.normalized(), radius, int(event.lane), int(event.excluded)) # 仍使用同一弹体发射协议。
		if RiftShotEmitter.spawn(_game, child, receiver):
			count += 1
	_art.emit_fx("parasite", point, point)

## 原战场范围查询唯一实例。
func targets() -> RiftAmmoTargets:
	return _targets
