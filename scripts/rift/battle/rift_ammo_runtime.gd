## 乱流特有弹药效果投影；复用原生控制、治疗、生命回执和战场派生队列。
extends RefCounted
class_name RiftAmmoRuntime

## 原战场宿主。
var _game: MainGameManager
## 统一派生队列入口，由已有 RiftCombatEffects 持有。
var _enqueue: Callable
## 实际承伤附着账本。
var _marks: RiftAmmoMarks
## 场内共享程序画布。
var _art: RiftAmmoFieldArt
## 派生目标查询和执行器。
var _propagation: RiftAmmoPropagation
## 附魔复用已有附着死亡及实际伤害观察，不另连接第二个状态管理器。
var affix_death_observer: Callable
var affix_damage_observer: Callable
## Same-frame death claims unify native death callbacks and direct lethal receipts.
var _parasite_death_claims: Dictionary[int, bool] = {}
## Authoritative deployed-plant query; bound by the combat program.
var injured_in_lane: Callable

## [param game] 当前宿主；[param host] 已有词条节点；[param enqueue] 原派生队列入口。
func _init(game: MainGameManager, host: Node, enqueue: Callable) -> void:
	_game = game
	_enqueue = enqueue
	_marks = RiftAmmoMarks.new(host.get_instance_id())
	_art = RiftAmmoFieldArt.for_bullets(game.bullets) # 全场已有弹体容器内唯一表现画布。
	_art.marks = _marks
	_propagation = RiftAmmoPropagation.new(game, _art)

## [param receipt] 真实承伤回执，[param point] 碰撞位置，[param contact_id] 接触者身份；
## [param shot] 已冻结的弹药来源。零实伤不添加新状态，不产生治疗。
func on_hit(receipt: Dictionary, point: Vector2, contact_id: int, shot: Dictionary) -> void:
	if not RiftShotEmitter.is_battle_active(_game):
		return
	var loss: int = int(receipt.get("actual_loss", 0)) # 实际消耗血池，不含溢出伤害。
	var target := HpComponent.hit_recipient(receipt) # 真实承伤者可能是保护者。
	if loss <= 0 or not is_instance_valid(target) or target.is_hypno:
		return
	var id: int = target.get_instance_id() # 真实承伤者身份。
	var alive: bool = not target.is_death and not target.hp_component.is_death and not target.is_queued_for_deletion() # 同步扣血可能致死。
	var at: Vector2 = target.hurt_box_component.global_position if is_instance_valid(target.hurt_box_component) else point # 真实受击位置。
	var direct: bool = str(shot.get("impact_kind", "direct")) == "direct" # 溅射不递归触发主弹机制。
	for spec: Dictionary in shot.effects: # 每个已注册效果独立执行。
		match str(spec.kind):
			"slow":
				if alive and (not target is Zombie000Base or target.hp_component.curr_hp_armor2 <= 0 or int(shot.damage_mode) != BulletRegistry.AttackMode.Norm):
					AdventurePlantNegativeEffects.apply(target, AdventurePlantNegativeEffects.Kind.ICE_SLOW, 0, float(spec.seconds))
			"fire":
				if alive:
					target.cancel_ice()
					if target is Zombie027Explorer:
						target.relight_from_fire()
			"butter":
				if alive and target is Zombie000Base:
					target.be_butter(float(spec.seconds))
			"slime", "sunder", "seed":
				if alive and direct:
					mark(target, spec, shot) # 命中表现由弹体唯一原生通知触发。
			"parasite":
				if direct:
					if alive:
						mark(target, spec, shot)
					elif receipt.get("casualty") == target and _eligible_lethal_parasite(target):
						_queue_parasite(target, at, spec, shot)
			"leech":
				if direct:
					_heal_lane(shot, loss, float(spec.fraction), at)
			"push":
				if alive and direct and target is Zombie000Base:
					target.apply_projectile_knockback(float(spec.cells) * float(shot.pitch))
			"chain":
				if direct:
					var excluded: Dictionary = {} # 接触者与实际承伤者均不重复消费。
					excluded[id] = true
					excluded[contact_id] = true
					_enqueue.call({"ammo_event": "chain", "point": at, "excluded": excluded, "spec": spec, "shot": shot})

## [param shot] 母株弱引用；[param loss] 实际血池消耗；[param fraction] 治疗比例；[param at] 命中位置。
func _heal_lane(shot: Dictionary, loss: int, fraction: float, at: Vector2) -> void:
	var source: WeakRef = shot.get("source_plant") as WeakRef
	var plant: Plant000Base = source.get_ref() as Plant000Base if source != null else null
	if not is_instance_valid(plant) or plant.is_death or plant.hp_component.is_death or plant.is_queued_for_deletion() or not _game.is_ancestor_of(plant):
		return
	if not injured_in_lane.is_valid():
		return
	var recipient: Plant000Base = injured_in_lane.call(plant.lane) as Plant000Base
	if not is_instance_valid(recipient):
		return
	if recipient.hp_component.heal(floori(loss * fraction)) > 0:
		_art.emit_fx("leech", at, recipient.hurt_box_component.global_position)

## Only genuine eligible zombie casualties can start a new infection.
func _eligible_lethal_parasite(target: Character000Base) -> bool:
	var zombie: Zombie000Base = target as Zombie000Base
	return is_instance_valid(zombie) and not zombie.is_hypno and not zombie.retiring_from_battle and zombie.character_init_type == Character000Base.E_CharacterInitType.IsNorm and zombie.can_receive_negative_effects()

## Existing infection and direct lethal impact share this single claim.
func _queue_parasite(target: Zombie000Base, at: Vector2, spec: Dictionary, shot: Dictionary) -> void:
	var id: int = target.get_instance_id()
	if int(spec.generations) <= 0 or _parasite_death_claims.has(id):
		return
	_parasite_death_claims[id] = true
	_enqueue.call({"ammo_event": "parasite", "point": at, "excluded": id, "lane": target.lane, "spec": spec, "shot": RiftAffixShot.clean(shot)})

## [param loss] 实际损失，[param cause] 原生死因，[param tags] 实际伤害语义，[param id] 附着者。
## 种子与附魔一次性反应共享该真实伤害监听。
func _on_damage(loss: int, cause: CombatHitScope.DeathCause, tags: int, id: int) -> void:
	if not RiftShotEmitter.is_battle_active(_game):
		return
	if affix_damage_observer.is_valid():
		affix_damage_observer.call(loss,cause,tags,id)
	if cause != CombatHitScope.DeathCause.FIRE:
		return
	var target: Variant = _marks.entries.get(id, {}).get("target") # 只读取当前状态。
	if not target is WeakRef:
		return
	var recipient: Variant = target.get_ref() # 实际承伤者仍须有效。
	if not is_instance_valid(recipient) or recipient.is_hypno or recipient.is_death:
		return
	var mark: Dictionary = _marks.take(id, "seed") # 消费先于队列，防止同步引燃重入。
	if not mark.is_empty():
		_enqueue.call({"ammo_event": "seed", "point": recipient.hurt_box_component.global_position, "spec": mark.spec, "shot": mark.shot, "ignited": true})

## [param cause] 原生致死归因；[param id] 真实目标身份。
func _on_mark_death(cause: CombatHitScope.DeathCause, id: int) -> void:
	var record: Dictionary = _marks.take_death(id) # 先撤销监听与状态来源。
	if record.is_empty() or not RiftShotEmitter.is_battle_active(_game):
		return
	var target: Variant = record.target.get_ref() # 死亡信号仍可读取真实锚点。
	if not is_instance_valid(target) or target.is_hypno or target.retiring_from_battle:
		return
	if affix_death_observer.is_valid():
		affix_death_observer.call(record,cause,target)
	var at: Vector2 = target.hurt_box_component.global_position # 冻结真实死亡位置。
	if record.marks.has("seed"):
		var seed_mark: Dictionary = record.marks.seed
		_enqueue.call({"ammo_event": "seed", "point": at, "spec": seed_mark.spec, "shot": seed_mark.shot, "ignited": cause == CombatHitScope.DeathCause.FIRE})
	if record.marks.has("parasite"):
		var mark: Dictionary = record.marks.parasite
		_queue_parasite(target, at, mark.spec, mark.shot)

## [param event] 原物理队列中已冻结的弹药派生；[param receiver] 统一主弹回执入口。
func resolve(event: Dictionary, receiver: Callable) -> void:
	_propagation.resolve(event, receiver)

## [param delta] 由原有战场唯一物理步推进，只遍历实际附着记录。
func advance(delta: float) -> void:
	_parasite_death_claims.clear()
	_marks.advance(delta)
	_art.advance(delta)

## 战场退出时撤销本模式独占倍率及信号；不清理其他来源。
func clear() -> void:
	_parasite_death_claims.clear()
	injured_in_lane = Callable()
	_marks.clear()
	if is_instance_valid(_art):
		_art.marks = null
		_art.queue_free()

## [param target] 真实受击者，[param spec] 附着定义，[param shot] 来源。所有新旧附着共用唯一账本。
func mark(target: Character000Base,spec: Dictionary,shot: Dictionary) -> bool:
	return _marks.apply(target,spec,shot,{"death":_on_mark_death,"damage":_on_damage,"bite":_on_bite,"heal":_redirect_heal})

## [param id] 当前目标真实记录，只供同场事件观察。
func mark_record(id: int) -> Dictionary:
	return _marks.entries.get(id,{})

## [param id] 当前目标的状态集合。用于采集，不写回。
func mark_snapshot(id: int) -> Dictionary:
	return mark_record(id).get("marks",{})

## [param id] 与 [param kind] 一次性消费标记。
func take_mark(id: int,kind: String) -> Dictionary:
	return _marks.take(id,kind)

## [param _victim] 原啃咬目标，[param amount] 原生啃咬伤害，[param id] 真正啃咬者。反噬只消费一次。
func _on_bite(_victim: Node,amount: int,id: int) -> void:
	if not RiftShotEmitter.is_battle_active(_game) or amount<=0:
		return
	var record: Dictionary=mark_record(id)
	if record.is_empty():
		return
	var mark_data: Dictionary=take_mark(id,"backlash")
	if not mark_data.is_empty():
		_enqueue.call({"affix_event":"reflect_bite","target":record.target,"damage":amount,"attribution":RiftAmmoImpact.secondary_source(mark_data.shot)})

## [param amount] 原本可实际恢复的生命，[param id] 被禁疗者。只转移给仍在场的真实发射者。
func _redirect_heal(amount: int,id: int) -> bool:
	if not RiftShotEmitter.is_battle_active(_game):
		return false
	var mark_data: Dictionary=mark_snapshot(id).get("antiheal",{})
	if mark_data.is_empty():
		return false
	var source: WeakRef=mark_data.shot.get("source_plant") as WeakRef
	var plant: Plant000Base=source.get_ref() as Plant000Base if source!=null else null
	if not is_instance_valid(plant) or plant.is_death or plant.is_queued_for_deletion() or not _game.is_ancestor_of(plant):
		return false
	plant.hp_component.heal(amount)
	return true # 已转移的有效治疗不能再回到原目标。

## [param id] 净化该目标的所有乱流弹药附着，使用原账本解除协议。
func purge(id: int) -> void:
	_marks.purge(id)

## 同场唯一真实受击范围查询，不为附魔另建物理索引。
func targets() -> RiftAmmoTargets:
	return _propagation.targets()

## 同场唯一程序视觉画布。
func field_art() -> RiftAmmoFieldArt:
	return _art
