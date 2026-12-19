## 单次乱流构筑权威：卡实例由库存持有，装配与部署只记录 UID，不持有战斗节点。
extends RefCounted
class_name RiftBuildState
## 只读静态目录。
var catalog: RiftBuildCatalog
## 独立实例与附魔账本。
var inventory: RiftCardInventory
## 本局容量上限。
var capacity_limit: int
## 可选真实战场的完整候选容量投影；非战斗为空。
var formation_capacity: Callable
## 本场临时生成的纯容量投影，非战斗为空。
var combat_capacity_adjustment: Callable
## 开战冻结阵容贡献，-1 表示尚未冻结。
var frozen_capacity_bonus: int = -1
## 房间开战前阳光快照，不属于持久化构筑。
var entry_sun: int = 0
## 从Run冻结的单场特权；不随战果写回永久构筑。
var event_battle: Dictionary={}
## 本场独立射击随机种子；由房间入口派生，不落盘战斗运行态。
var combat_seed: int
## 装配事务成功后通知所有受影响基座；不在读档/失败候选中修改视觉。
signal equipment_changed(affected: Array[String])
## 基座 UID -> 稳定槽位列表。
var _sockets: Dictionary = {}
## 基座 UID -> 真实地块身份；本场死亡保留部署。
var _formation: Dictionary[String, StringName] = {}
## [param source] 定义目录；[param starter] 是否发放初始卡；[param run_seed] 发放种子；[param starter_loot] 可选入场权重。
func _init(source: RiftBuildCatalog, starter: bool = true, run_seed: int = -1, starter_loot: RiftLootProfile = null) -> void:
	catalog = source
	capacity_limit = source.capacity
	combat_seed = source.combat_seed
	inventory = RiftCardInventory.new(source, run_seed if run_seed >= 0 else source.combat_seed)
	if not starter:
		return
	# 原开发夹具中的预附魔仅为可选演示；先正常随机发放全体卡，不因零上限丢失卡或重抽。
	for kind: String in ["base", "projectile"]: # 两类初始卡沿用唯一发放入口及原 UID 顺序。
		var starters: Array[String] = source.starter_bases if kind == "base" else source.starter_projectiles
		for id: String in starters: # 正常取得的独立卡实例。
			var uid: String = grant(kind, id, 0, [], starter_loot) # 固定品种但属性按同一稀有度池抽取。
			var sample: Array = source.starter_affixes.get(uid, []) # 仅供开发验证，非正式奖励规则。
			if not sample.is_empty():
				inventory.replace_affixes(uid, sample) # 整组合法才安装，超限保留裸卡，不截断或重抽。
## [param kind]、[param id]、[param stars]、[param records] 固定发放约束；[param profile] 可选场景权重。
func grant(kind: String, id: String, stars: int = 0, records: Array = [], profile: RiftLootProfile = null) -> String:
	var pool: RiftCardRollPool = RiftCardRollPool.compile(catalog, profile if profile != null else catalog.loot, [{"kind":kind,"definition":id,"stars":stars,"affixes":records}]) # 固定品种也由同一池计算档位。
	return grant_draw(pool,"")
## [param pool] 已编译获取池，[param scope] 当前确定用途；成功才初始化真实槽位。
func grant_draw(pool: RiftCardRollPool,scope: String) -> String:
	var uid: String = inventory.grant_draw(pool,scope) # 唯一实际发放入口。
	if inventory.has_card(uid, "base"):
		initialize_slots(uid)
	return uid
## [param uid] 新基座或解码基座的空槽；已有槽绝不覆盖。
func initialize_slots(uid: String) -> void:
	if _sockets.has(uid) or not inventory.has_card(uid, "base"):
		return
	var slots: Array[String] = [] # 固定槽数。
	slots.resize(int(inventory.definition(uid).slots))
	slots.fill("")
	_sockets[uid] = slots
## 基座 UID 列表。
func base_ids() -> Array[String]:
	return inventory.ids("base")
## 弹药 UID 列表。
func projectile_ids() -> Array[String]:
	return inventory.ids("projectile")
## [param uid] 基座定义副本。
func base_definition(uid: String) -> Dictionary:
	return inventory.definition(uid) if inventory.has_card(uid, "base") else {}
## [param uid] 弹药离手快照。
func projectile_definition(uid: String) -> Dictionary:
	if not inventory.has_card(uid, "projectile"):
		return {}
	var data: Dictionary = inventory.definition(uid) # 冻结弹药属性。
	data["uid"] = uid
	data["affixes"] = affixes(uid)
	return data
## [param uid] 已解析词条。
func affixes(uid: String) -> Array:
	return inventory.affixes(uid)
## [param uid] 独立槽位副本。
func sockets(uid: String) -> Array[String]:
	var result: Array[String] = [] # 不暴露账本数组。
	result.assign(_sockets.get(uid, []))
	return result
## [param uid] 有弹槽且全部为空时返回 true。未知基座和无弹槽基座返回 false。
func needs_ammo(uid: String) -> bool:
	var slots: Array[String] = sockets(uid) # 以真实槽位及其装配身份判断缺弹。
	return not slots.is_empty() and slots.count("") == slots.size()
## [param uid] 出生快照。
func snapshot(uid: String) -> Dictionary:
	var data: Dictionary = base_definition(uid) # 只接受基座。
	if data.is_empty():
		return {}
	data["plant_type"] = int(data.species)
	data["uid"] = uid
	var instance: Dictionary = inventory.card(uid) # 实例属性与静态定义严格分离。
	data["stars"] = int(instance.stars)
	data["fire_strategy"] = str(instance.fire_strategy)
	data["affixes"] = affixes(uid)
	return data
## [param uid] 当前所有非空弹药的快照。
func equipped(uid: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 槽位稳定顺序。
	for projectile: String in sockets(uid): # 仅非空槽参与。
		if not projectile.is_empty():
			result.append(projectile_definition(projectile))
	return result
## [param uid] 部署地块，未部署返回空。
func cell_for(uid: String) -> StringName:
	return _formation.get(uid, &"")
## 当前阵容副本。
func formation() -> Dictionary[String, StringName]:
	return _formation.duplicate()
## [param formation_data] 完整候选；开战后仅使用被冻结的阵容容量。
func effective_capacity(formation_data: Variant = null) -> int:
	if frozen_capacity_bonus >= 0:
		return capacity_limit + frozen_capacity_bonus
	return capacity_limit + int(formation_capacity.call(_formation if formation_data == null else formation_data)) if formation_capacity.is_valid() else capacity_limit
## 当前使用容量，从同一构筑账本派生。
func used_capacity() -> int:
	return _cost(_formation, _sockets)
## [param formation_data] 与 [param equipment] 为事务候选。
func _cost(formation_data: Dictionary, equipment: Dictionary) -> int:
	var total: int = 0 # 不缓存第二份可变余额。
	for uid: String in formation_data: # 已部署基座及其弹药。
		total += int(inventory.loadout_capacity(uid,equipment[uid]).total)
	return total + int(combat_capacity_adjustment.call(formation_data,equipment)) if combat_capacity_adjustment.is_valid() else total
## [param uid] 基座，[param slot] 槽位，[param projectile] 弹药；空值卸下。
func can_equip(uid: String, slot: int, projectile: String) -> bool:
	var candidate: Dictionary = _equipment_candidate(uid,slot,projectile)
	return not candidate.is_empty() and _cost(_formation,candidate)<=effective_capacity(_formation)
## 真实候选投影（仅返回选中基座和战场容量差异，不暴露可变装备账本）。
func preview_equip(uid: String,slot: int,projectile: String) -> Dictionary:
	var candidate: Dictionary=_equipment_candidate(uid,slot,projectile)
	if candidate.is_empty(): return {}
	var used: int=_cost(_formation,candidate)
	var limit: int=effective_capacity(_formation)
	return {"slots":candidate[uid].duplicate(),"used_before":used_capacity(),"used_after":used,"limit":limit,"allowed":used<=limit}
## 只读候选与提交共用同一容量及唯一归属规则。
func _equipment_candidate(uid: String,slot: int,projectile: String) -> Dictionary:
	return RiftEquipmentCandidate.create(_sockets,inventory,uid,slot,projectile)
## [param uid] 基座，[param slot] 槽位，[param projectile] 弹药；空值卸下。
func try_equip(uid: String, slot: int, projectile: String) -> bool:
	var candidate: Dictionary = _equipment_candidate(uid,slot,projectile)
	if candidate.is_empty() or _cost(_formation,candidate)>effective_capacity(_formation):
		return false
	var affected: Array[String] = [] # 包括移走弹药的旧归属；无订阅时不额外遍历。
	if equipment_changed.has_connections():
		for base: String in candidate: # 对比已通过容量验证的最终槽位。
			if candidate[base] != _sockets[base]:
				affected.append(base)
	_sockets = candidate
	if not affected.is_empty():
		equipment_changed.emit(affected)
	return true
## [param uid] 与 [param cell] 战前部署；空值撤下，同格互斥。
func try_deploy(uid: String, cell: StringName) -> bool:
	return _place(uid, cell, false)
## [param uid] 未使用灰烬，[param cell] 已由原生棋盘检查的真实格。
func try_reserve_cast(uid: String, cell: StringName) -> bool:
	if cell.is_empty():
		return false
	return _place(uid, cell, true)
## [param uid]、[param cell] 的只读完整候选；[param allow_history] 仅灰烬可复用历史格。
func preview_deploy(uid: String, cell: StringName, allow_history: bool=false) -> Dictionary:
	return RiftDeploymentProjection.preview(self, uid, cell, allow_history)
## [param uid]、[param cell]、[param allow_history] 通过同一预览后同步提交。
func _place(uid: String, cell: StringName, allow_history: bool) -> bool:
	if not preview_deploy(uid, cell, allow_history).allowed:
		return false
	if cell.is_empty():
		_formation.erase(uid)
	else:
		_formation[uid] = cell
	return true
## [param uid] 消费基座；装备解除后弹药仍归库存。只在非战斗候选事务使用。
func consume_base(uid: String) -> bool:
	if not inventory.has_card(uid, "base") or RiftEventMirrors.locked(inventory,uid):
		return false
	_formation.erase(uid)
	_sockets.erase(uid)
	return inventory.consume(uid)
## [param include_formation] 只在备战检查点保存阵容；战后清除本场历史部署。
func to_dict(include_formation: bool = false) -> Dictionary:
	var cells: Dictionary = {} # StringName 显式转换为 JSON 字符串。
	if include_formation:
		for uid: String in _formation: # 仅真实稳定身份。
			cells[uid] = str(_formation[uid])
	return {"inventory": inventory.to_dict(), "capacity": capacity_limit, "sockets": _sockets.duplicate(true), "formation": cells}
