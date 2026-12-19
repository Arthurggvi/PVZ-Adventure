## 战斗卡片的只读投影。身份与效果始终来自当前构筑，不维护第二份容量。
extends RefCounted
class_name RiftBattleCards

## [param build] 当前构筑，[param uid] 稳定卡身份，[param kind] 交互语义，[param known_owners] 批量列表已取得的弹药归属。
static func item(build: RiftBuildState,uid: String,kind: String="base",known_owners: Variant=null) -> Dictionary:
	var record: Dictionary=build.inventory.card(uid) # 权威卡实例。
	if record.is_empty(): return {}
	var owners: Dictionary={} # 基座无需检查反向装备引用。
	if record.kind=="projectile":
		owners=RiftAssemblyModel.owner_map(build) if known_owners==null else known_owners
	var detail: Dictionary=RiftAssemblyModel.card(build,uid,owners) # 战场卡面与悬停都用实际装配。
	var cost: int=int(detail.capacity.total) if record.kind=="base" else int(detail.cost) # 部署整组时计入已装弹药。
	var result: Dictionary={"uid":uid,"kind":kind,"title":str(detail.name),"body":"","detail":detail,"icon":RiftUiArt.texture(str(detail.art)),"rarity":int(detail.score),"stars":int(detail.stars),"count":str(cost)} # 统一卡面和浮签的容量口径。
	result["draggable"]=kind!="roster"
	if kind=="ash":
		result.body="投放后仍占用容量"
	return result

## [param build] 当前构筑，[param fighting] 是否交战；备战仅列待部署常驻卡。
static func bases(build: RiftBuildState,fighting: bool) -> Array[Dictionary]:
	var items: Array[Dictionary]=[] # 按原库存顺序维护身份。
	for uid: String in build.base_ids(): # 常驻基座与灰烬分区。
		if bool(build.base_definition(uid).get("ash",false)): continue
		if not fighting and not build.cell_for(uid).is_empty(): continue
		items.append(item(build,uid,"roster" if fighting else "base"))
	return items

## [param build] 当前构筑；仅列本场可用UID，成功后补位，已用历史仍在完整索引中。
static func ashes(build: RiftBuildState) -> Array[Dictionary]:
	var items: Array[Dictionary]=[] # 灰烬固定区域。
	for uid: String in build.base_ids(): # 每张实例分别处理。
		if not bool(build.base_definition(uid).get("ash",false)): continue
		if not build.cell_for(uid).is_empty(): continue
		items.append(item(build,uid,"ash"))
	return items

## [param build] 当前构筑；完整本体索引不因死亡重排。
static func roster(build: RiftBuildState) -> Array[Dictionary]:
	var items: Array[Dictionary]=[] # 可装配的永久本体。
	for uid: String in build.base_ids(): # 灰烬也允许检查其真实弹槽。
		var data: Dictionary=item(build,uid,"roster") # 完整索引不丢失已用身份。
		if bool(build.base_definition(uid).get("ash",false)) and not build.cell_for(uid).is_empty(): data.body="本场已用，仍占容量，下场恢复"
		items.append(data)
	return items

## [param build] 当前构筑；先列未装弹药，组内保留原库存顺序和 UID。
static func ammunition(build: RiftBuildState) -> Array[Dictionary]:
	var loose: Array[Dictionary] = [] # 可随手取用的弹药在前。
	var fitted: Array[Dictionary] = [] # 已嵌入弹槽的实物在同一条轨道末尾。
	var owners: Dictionary = RiftAssemblyModel.owner_map(build) # 以真实槽位认定装配状态。
	for uid: String in build.projectile_ids(): # 同种独立实例不合并。
		var data: Dictionary = item(build, uid, "ammo", owners) # 卡面与拖放共享同一归属。
		if not owners.has(uid):
			loose.append(data)
			continue
		var owner: Dictionary = owners[uid] # 卸弹和跨株拖动的原始来源。
		var mount: Dictionary = data.detail.get("mount", {}) # 只取装配基座的画面，不显示槽号。
		data["owner"] = str(owner.base)
		data["slot"] = int(owner.slot)
		data["mount_icon"] = RiftUiArt.texture(str(mount.art)) if mount.has("art") else null
		data["body"] = "已装配"
		fitted.append(data)
	loose.append_array(fitted)
	return loose
