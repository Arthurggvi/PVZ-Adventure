## 将已冻结路线投影为三张牌的只读内容，不抽取下一房、不编译战斗。
extends RefCounted
class_name RiftRoutePresentation

## [param state] 已持久化快照；起手期间仅预览同一随机流决定的首轮路线。
static func choices(state: RiftRunState) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 页面显示模型不持有业务回调。
	if state == null or (state.data.phase != RiftRunState.ROUTE and not state.is_starter_draft()): return result
	var ids: Array = state.data.route # 起手阶段没有可点击的已冻路线，预览只读、不写存档。
	if state.is_starter_draft():
		ids = RiftOfferGenerator.routes(state.rules, int(state.data.seed), int(state.data.floor),
			int(state.data.room), str(state.data.get("theme", "")))
	for id: String in ids: # 使用同一地区身份和类型，确认子弹后可原位启用。
		if id==RiftEventJourney.FORWARD:
			result.append({"id":id,"kind":"event","title":"继续前进"})
			continue
		var room: Dictionary = state.rules.rooms.get(id,{}) # 只读类型与已有短标签。
		var kind: String = str(room.get("kind","")) # 素材与标签共用同一权威类型。
		var title: String = {"combat":"普通战斗","elite":"精英战斗","shop":"商店","blacksmith":"铁匠铺","event":"事件"}.get(kind,"未知去向") # 牌面短名来自房型，不从遭遇内部的波次名拼接。
		result.append({"id":id,"kind":kind,"title":title})
	return result
