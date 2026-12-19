## 从 UI 选择构造的研究指令。明确拆分耗材选择与冻结的持久化上下文。
extends RefCounted
class_name AdventureResearchOperation

enum Kind { CRAFT, ENHANCE, PROMOTE }
var kind: Kind
var recipe_id: String = ""
var card_uid: String = ""
var book_id: String = ""
var material_uids: Array = []
var use_pot: bool = false
var fertilizer_id: String = ""
## 强化时选用的生长剂，空字符串表示不使用保底。
var growth_agent_id: String = ""

## 同一次强化重试复用的完整请求；合成与转职没有该收据。
var request: Dictionary = {}

## 规范化 [param operation_mode] 的 [param selection]。耗材槽位顺序不影响报价、摘要或抽样。
static func from_choice(operation_mode: String, selection: Dictionary) -> AdventureResearchOperation:
	var action := AdventureResearchOperation.new() # 只复制业务接受的字段。
	match operation_mode:
		"craft":
			action.kind = Kind.CRAFT
			action.recipe_id = str(selection.get("recipe_id", ""))
			if action.recipe_id.is_empty():
				return null
		"upgrade":
			action.kind = Kind.ENHANCE
			if not selection.get("uid", "") is String or not selection.get("fertilizer", "") is String \
					or not selection.get("growth_agent", "") is String or not selection.get("use_pot", false) is bool:
				return null
			action.card_uid = selection.get("uid", "")
			var raw: Variant = selection.get("materials", []) # 拒绝无法规范编码的槽位和非卡片身份。
			if not raw is Array or raw.size() > 3:
				return null
			for uid: Variant in raw: # 只检查输入格式，回放已消耗卡时不访问库存。
				if PlantCardInstance.uid_number(uid) == 0:
					return null
			action.material_uids = raw.duplicate()
			action.material_uids.sort()
			action.use_pot = bool(selection.get("use_pot", false))
			action.fertilizer_id = str(selection.get("fertilizer", ""))
			action.growth_agent_id = str(selection.get("growth_agent", ""))
		"promotion":
			action.kind = Kind.PROMOTE
			action.card_uid = str(selection.get("uid", ""))
			action.book_id = str(selection.get("book_id", ""))
		_:
			return null
	return action

func mode() -> String:
	match kind:
		Kind.CRAFT: return "craft"
		Kind.ENHANCE: return "upgrade"
		Kind.PROMOTE: return "promotion"
	return ""

func choice() -> Dictionary:
	match kind:
		Kind.CRAFT:
			return {"recipe_id": recipe_id}
		Kind.ENHANCE:
			return {"uid": card_uid, "materials": material_uids.duplicate(),
				"use_pot": use_pot, "fertilizer": fertilizer_id,
				"growth_agent": growth_agent_id}
		Kind.PROMOTE:
			return {"uid": card_uid, "book_id": book_id}
	return {}
