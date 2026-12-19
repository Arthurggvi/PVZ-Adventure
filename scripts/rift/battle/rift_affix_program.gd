## 单场附魔事件门面；由原 RiftCombatEffects 唯一持有，所有子机制共用原物理步和派生队列。
extends Node
class_name RiftAffixProgram

## 当前战场与构筑，只在本场有效。
var game: MainGameManager
var build: RiftBuildState
## 单场有效配方权威：永久装备动态、临时装备冻结。
var loadouts: RiftBattleLoadouts
## 原宿主真实命中回执入口。
var receive_hit: Callable
## 原有派生队列入口。
var enqueue: Callable
## 统一延迟时间线，复用原物理步。
var timeline := RiftAffixTimeline.new()
## 原弹药状态、查询、共享画布。
var ammo: RiftAmmoRuntime
var targets: RiftAmmoTargets
var art: RiftAmmoFieldArt
## 按事件职责划分，无额外物理循环。
var fire: RiftAffixFire
var hits: RiftAffixHits
var flight: RiftAffixFlight
var life: RiftAffixLife
## 经典词条共享事件域。
var classic: RiftClassicRuntime
## 原生功能基座共享域。
var support: RiftBaseSupport
## 本场自动承托与试炼，不进入永久构筑。
var auto_lily: bool=false
var trials: RiftTrialProjection
## 本场暂存附魔阳光；成功房间结算才入账。
var earned_sun: int = 0
signal sun_changed(amount: int)
## 真实已入场基座；弱引用不保留尸体。
var plants: Dictionary[String, WeakRef] = {}
## 全局只读机制存在集合，避免无相关词条时复制每发弹药或连接敌方死亡。
var flags: Dictionary = {}

## [param host] 原战场，[param cards] 独立构筑，[param queue] 派生队列，[param ammo_runtime] 原弹药门面。
func setup(host: MainGameManager, cards: RiftBuildState, queue: Callable, ammo_runtime: RiftAmmoRuntime, receiver: Callable) -> void:
	game = host
	build = cards
	loadouts = RiftBattleLoadouts.new(cards)
	receive_hit = receiver
	enqueue = queue
	ammo = ammo_runtime
	targets = ammo_runtime.targets()
	art = ammo_runtime.field_art()
	for kind: String in ["base", "projectile"]: # 战斗中只换装备，不改变卡实例词条。
		for uid: String in build.inventory.ids(kind):
			flags.merge(RiftAffixCatalog.effect_map(build.affixes(uid)),true)
			if kind=="base":
				for index: int in build.sockets(uid).size():
					var marks: Array=build.inventory.slot_marks(uid,index)
					if not marks.is_empty():
						flags.merge(RiftAffixCatalog.effect_map(marks),true)
	fire = RiftAffixFire.new(self)
	hits = RiftAffixHits.new(self)
	flight = RiftAffixFlight.new(self)
	life = RiftAffixLife.new(self)
	classic = RiftClassicRuntime.new(self)
	support = RiftBaseSupport.new(self)
	build.equipment_changed.connect(_on_magazine_equipment)
	ammo.injured_in_lane = lowest_injured_in_lane
	ammo.affix_death_observer = hits.reactions.on_mark_death
	ammo.affix_damage_observer = hits.reactions.on_mark_damage

## 装备提交后同步更新受影响实体的攻速，不逐帧扫描弹槽。
func _on_magazine_equipment(affected: Array[String]) -> void:
	for uid: String in affected:
		var actor: RiftClassicActor=classic.actors.get(uid)
		if actor!=null and actor.rules.has("mag_speed"):
			actor.refresh(timeline.elapsed)

## [param uid] 卡牌实例。返回当前实际活体，不保留已退场节点。
func living(uid: String) -> Plant000Base:
	var ref: WeakRef = plants.get(uid) # 只查询本场实际部署。
	var plant: Plant000Base = ref.get_ref() as Plant000Base if ref != null else null
	return plant if is_instance_valid(plant) and plant.is_inside_tree() and not plant.is_death and not plant.hp_component.is_death and not plant.is_queued_for_deletion() else null

## [param plant] 已入场的真实基座，[param uid] 实例。
func lowest_injured_in_lane(lane: int) -> Plant000Base:
	if lane < 0:
		return null
	var best: Plant000Base
	var best_fraction: float = 1.0
	for uid: String in plants:
		var candidate: Plant000Base = living(uid)
		if candidate == null or candidate.lane != lane or candidate.is_hypno or candidate.hp_component.max_hp <= 0:
			continue
		var fraction: float = float(candidate.hp_component.curr_hp) / float(candidate.hp_component.max_hp)
		if fraction < best_fraction or (best != null and fraction == best_fraction and candidate.get_instance_id() < best.get_instance_id()):
			best = candidate
			best_fraction = fraction
	return best

## Register the real deployed base.
func register(plant: Plant000Base, uid: String, nominal: int, selector: RiftAmmoSelector) -> void:
	plants[uid] = weakref(plant)
	fire.forget_group(uid) # 复生实体的原生请求编号从头开始，不得继承尚未离手的旧组。
	life.bind_plant(plant, uid)
	classic.register(plant, uid, nominal, selector)
	support.register(uid)

## 回滚尚未开战的批次。必须匹配真实实体身份，不能误撤销后来复生或替换的角色。
func unregister_prepared(plant: Plant000Base,uid: String) -> void:
	if RiftShotEmitter.is_battle_active(game):
		return
	var reference: WeakRef=plants.get(uid)
	if reference==null or reference.get_ref()!=plant:
		return
	plants.erase(uid)
	classic.actors.erase(uid)
	fire.forget_group(uid)
	support.unregister_prepared(uid)

## [param plant] 真实基座；复用棋盘邻接拓扑，返回稳定 UID 顺序。
func neighbors(plant: Plant000Base) -> Array[String]:
	var result: Array[String] = [] # 使用原生邻格索引，不做屏幕距离猜测。
	if not is_instance_valid(plant.plant_cell):
		return result
	var adjacent: Array[PlantCell] = game.board.neighbors(plant.plant_cell)
	for uid: String in plants: # 实际存活卡而非整个背包。
		var other: Plant000Base = living(uid)
		if other != null and other != plant and other.plant_cell in adjacent:
			result.append(uid)
	result.sort()
	return result

## [param amount] 来自真实亡语的阳光。只暂存，不能直接发冒险货币。
func add_sun(amount: int) -> void:
	if amount > 0:
		earned_sun += amount
		sun_changed.emit(earned_sun)

## [param shot] 已冻结的原生弹药，[param seconds] 延迟战斗秒。
func emit_shot(shot: Dictionary, seconds: float = 0.0) -> void:
	submit({"shot": shot}, seconds)

## [param event] 已冻结事件，[param seconds] 延迟战斗秒；统一走原安全队列。
func submit(event: Dictionary, seconds: float = 0.0) -> void:
	if not RiftShotEmitter.is_battle_active(game):
		return
	if seconds > 0.0:
		timeline.schedule(event, seconds)
	else:
		enqueue.call(event)

## [param delta] 原物理战斗秒。延迟队列只推进一次。
func advance(delta: float) -> void:
	for event: Dictionary in timeline.advance(delta):
		enqueue.call(event)
	hits.advance()
	classic.advance(delta)
	support.advance(delta)

## [param event] 原队列提交的真实派生。
func resolve(event: Dictionary) -> void:
	match str(event.get("affix_event", "")):
		"bounce", "swarm", "blink", "detour", "area", "spread", "push": flight.resolve(event)
		"reworked_hit": hits.reworked.resolve(event)
		"fork": RiftAffixFireCopies.fork(self, event.shot, int(event.lane))
		"revive_capture", "revive", "death_freeze", "scavenge", "symbiosis": life.resolve(event)
		"reflect_bite": hits.resolve_bite(event)
		"classic_roster", "classic_doom", "classic_transfer", "classic_spawn", "classic_reserve": classic.resolve(event)

## [param receipt] 实际伤害回执，[param point] 碰撞点，[param contact_id] 原接触者，[param shot] 冻结弹药。
func impact(receipt: Dictionary, point: Vector2, contact_id: int, shot: Dictionary) -> void:
	# 已经结算的次级伤害只消费被动回执，不重放弹药附着、主弹生成或分裂权限。
	if str(shot.get("impact_kind","direct"))=="secondary":
		classic.hit(receipt,shot)
		return
	hits.before_payload(receipt, point, contact_id, shot)
	ammo.on_hit(receipt, point, contact_id, shot)
	hits.after_payload(receipt, point, contact_id, shot)
	classic.hit(receipt, shot)

## 由原宿主退出树时调用；取消未来事件与原生监听，不延长战场生命。
func clear() -> void:
	if build.equipment_changed.is_connected(_on_magazine_equipment):
		build.equipment_changed.disconnect(_on_magazine_equipment)
	ammo.injured_in_lane = Callable()
	ammo.affix_death_observer = Callable()
	ammo.affix_damage_observer = Callable()
	hits.clear()
	life.clear()
	classic.clear()
	classic = null
	support = null
	timeline.clear()
	plants.clear()
	fire = null
	hits = null
	flight = null
	life = null
	enqueue = Callable()
	receive_hit = Callable()

## [param uid] 本场有效词条；弹药永久词条不变，基座可有临时继承。
func records(uid: String) -> Array:
	return loadouts.records(uid)

## [param uid] 原出生配方与当前临时词条。
func base_snapshot(uid: String) -> Dictionary:
	return loadouts.snapshot(uid)
