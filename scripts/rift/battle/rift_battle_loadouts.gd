## 单场装备/词条配方权威。永久卡始终查询原构筑；临时单位拥有独立冻结配方，不写入永久库存。
extends RefCounted
class_name RiftBattleLoadouts

## 原始构筑；仅真实持有卡的装配继续使用原事务。
var build: RiftBuildState
## 本场基座继承覆盖，包含开战与战中继承。
var _overlays: Dictionary = {}
## 临时战斗身份 -> 出生快照、物理弹槽、来源卡及生成类型。
var _temporary: Dictionary = {}
## 仅临时单位的独立弹药身份 -> 冻结定义。
var _payloads: Dictionary = {}
## 本场单调身份序号，不复用。
var _next: int = 1

## [param source] 本场独立永久构筑。
func _init(source: RiftBuildState) -> void:
	build=source

## [param uid] 独立战斗身份；临时单位不属于永久卡库存。
func is_temporary(uid: String) -> bool:
	return _temporary.has(uid)

## [param uid] 实际战斗卡的有效词条，继承不修改永久书目。
func records(uid: String) -> Array:
	if _overlays.has(uid):
		return _overlays[uid].duplicate(true)
	if _temporary.has(uid):
		return _temporary[uid].snapshot.affixes.duplicate(true)
	if _payloads.has(uid):
		return _payloads[uid].affixes.duplicate(true)
	return build.affixes(uid)

## [param uid] 独立基座身份。返回同一配方的新快照。
func snapshot(uid: String) -> Dictionary:
	var result: Dictionary = _temporary[uid].snapshot.duplicate(true) if is_temporary(uid) else build.snapshot(uid)
	if not result.is_empty():
		result.affixes=records(uid)
		RiftAffixCatalog.Magazine.project_base(result,RiftAffixCatalog.effect_map(result.affixes))
	return result

## [param uid] 当前物理弹槽，空槽严格保留。
func sockets(uid: String) -> Array[String]:
	var result: Array[String]=[]
	if is_temporary(uid):
		result.assign(_temporary[uid].sockets)
		return result
	return build.sockets(uid)

## [param uid] 当前弹药身份；克隆弹药与原卡主弹计数各自独立。
func projectile(uid: String) -> Dictionary:
	if _payloads.has(uid):
		return _payloads[uid].duplicate(true)
	var result: Dictionary=build.projectile_definition(uid)
	if not result.is_empty():
		result["definition_id"]=str(build.inventory.card(uid).definition)
	return result

## 真实装备物种；不为弹槽计数复制完整弹药资源。
func ammo_type(uid: String) -> String:
	return str(_payloads[uid].definition_id) if _payloads.has(uid) else build.inventory.definition_id(uid)

## 当前物理槽上的刻印；临时实体使用冻结配方。
func slot_marks(base: String,slot: int) -> Array:
	if is_temporary(base):
		return RiftEventCardMods.slot_marks(build.catalog,_temporary[base].snapshot.get("event_mods",{}),slot)
	return build.inventory.slot_marks(base,slot)

## 真实取弹、槽位投影与派生载荷共用此合并规则。
func records_at(base: String,slot: int,ammo: String) -> Array:
	var own: Array=records(ammo)
	var marks: Array=slot_marks(base,slot)
	return own if marks.is_empty() else RiftAffixCatalog.merge_effective(own,marks)

func projectile_at(base: String,slot: int,ammo: String) -> Dictionary:
	var result: Dictionary=projectile(ammo)
	if not result.is_empty():
		var marks: Array=slot_marks(base,slot)
		if not marks.is_empty():
			result.affixes=RiftAffixCatalog.merge_effective(result.affixes,marks)
	return result

## [param uid] 基座非空弹药；死亡快照也只从这一入口读取。
func equipped(uid: String) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var slots: Array[String]=sockets(uid)
	for index: int in slots.size():
		if not slots[index].is_empty():
			result.append(projectile_at(uid,index,slots[index]))
	return result

## [param overlays] 已完成开战候选；战中继承在同一集合中更新。
func install_opening(overlays: Dictionary) -> void:
	_overlays=overlays.duplicate(true)

## [param uid] 接收者，[param inherited] 已冻结的合法词条。重复同ID保留最高品质。
func inherit(uid: String,inherited: Array) -> void:
	var recipient: Dictionary=snapshot(uid)
	if recipient.is_empty():
		return
	_overlays[uid]=RiftClassicFormation.inherit_base(build.catalog.affix_catalog,records(uid),inherited,int(recipient.slots),str(recipient.fire_strategy))

## [param uid] 永久基座或真实临时单位的原始占用容量。
func cost(uid: String) -> int:
	if is_temporary(uid):
		return int(_temporary[uid].cost)
	return int(build.inventory.loadout_capacity(uid,build.sockets(uid)).total)

## [param source] 被复制的完整配方，[param kind] clone/reserve，[param factor] 基础生命与伤害比例。
## 返回独立待部署身份；冻结弹药并重写所有运行身份，不发永久卡。
func create_temporary(source: String,kind: String,factor: float) -> String:
	var recipe: Dictionary=snapshot(source)
	if recipe.is_empty() or bool(recipe.get("ash",false)) or not kind in ["clone","reserve"]:
		return ""
	var uid: String="T%d"%_next
	_next+=1
	var slots: Array[String]=[]
	for payload: String in sockets(source): # 按真实槽序复制，每个装备身份唯一。
		if payload.is_empty():
			slots.append("")
			continue
		var copy: Dictionary=projectile(payload)
		var child: String=uid+":P%d"%slots.size()
		copy.uid=child
		_payloads[child]=copy
		slots.append(child)
	recipe.uid=uid
	recipe["spawn_scale"]=float(recipe.get("spawn_scale",1.0))*factor
	_temporary[uid]={"snapshot":recipe,"sockets":slots,"kind":kind,"source":source,"cost":cost(source)}
	return uid

## [param uid] 仅未成功部署的临时配方可以撤销；成功者保留供真实亡语、复生与晚到弹体查询。
func discard_candidate(uid: String) -> void:
	if not is_temporary(uid):
		return
	for payload: String in _temporary[uid].sockets:
		_payloads.erase(payload)
	_temporary.erase(uid)
	_overlays.erase(uid)

## 整批提交失败时丢弃所有开战临时继承候选。
func cancel_opening() -> void:
	_overlays.clear()

## [param uid] 战斗身份对应的唯一永久经济来源。
func economic_owner(uid: String) -> String:
	return str(_temporary[uid].source) if is_temporary(uid) else uid
