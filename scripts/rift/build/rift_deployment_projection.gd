## 构筑的只读部署候选。使用与实际装配相同的费用账本及完整阵容的容量投影。
extends RefCounted
class_name RiftDeploymentProjection

## [param build] 原账本，[param uid] 新落点的卡，[param cell] 空值代表撤回，只有 [param allow_history] 的灰烬可重用历史落点。
static func preview(build: RiftBuildState, uid: String, cell: StringName, allow_history: bool) -> Dictionary:
	var before: int = build.used_capacity() # 当前实际已占用容量。
	if not build.inventory.has_card(uid, "base"):
		return {"allowed":false, "used":before, "after":before, "limit":build.effective_capacity()}
	var candidate: Dictionary[String,StringName] = build.formation() # 独立阵容副本，绝不更改真实占格。
	candidate.erase(uid)
	var legal: bool = true # 先独立验证卡的使用资格及目标地块身份。
	if not cell.is_empty():
		if allow_history:
			legal = bool(build.base_definition(uid).get("ash", false)) and build.cell_for(uid).is_empty()
		else:
			legal = candidate.find_key(cell) == null
		candidate[uid] = cell
	var after: int = build._cost(candidate, build._sockets) # 所有已装弹药和临时战场预算均由原费用函数处理。
	var limit: int = build.effective_capacity(candidate) if legal else build.effective_capacity() # 邻接贡献使用合法候选。
	return {"allowed":legal and after <= limit, "used":before, "after":after, "limit":limit}
