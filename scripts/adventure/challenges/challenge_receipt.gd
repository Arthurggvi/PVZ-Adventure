## 有界挑战材料的纯值摘要；记录本地事实，不证明没有改客户端或隐藏分支。
extends RefCounted
class_name ChallengeReceipt

## 只解释本地摘要字段，不声称包含完整引擎、输入回放或全部外部资产。
const Codec = preload("res://scripts/adventure/challenges/challenge_summary_codec.gd")
## 所有模式共享本地摘要的覆盖声明。
const COVERAGE: String = Codec.COVERAGE

## 将 [param value] 的排序 JSON 编码为 SHA-256；仅接受调用者准备的基础值。
static func digest(value: Variant) -> String:
	return Codec.digest(value)

## 读取 [param state] 当前己方已确认提交；独立数据实例不冒用正式档案的提交身份。
static func origin(state: AdventureState) -> Dictionary:
	if Global.save_service == null or not Global.save_service.is_current_profile_loaded() \
			or Global.global_game_state.adventure_state != state:
		return {}
	var context: Dictionary = Global.save_service.prepare_operation_context() # 排空己方后台提交后冻结。
	if not context.is_empty():
		context["digest"] = Global.save_service.confirmed_digest()
	return context

## 为 [param state] 的 [param mode]、[param attempt_id] 生成开局材料；不改变状态或写盘。
## [param ruleset] 标识解释协议，[param rules] 与 [param configuration] 为冻结规则及装配摘要。
## [param parent] 是开局事务之前的已确认提交，缺失明确保留为空。
static func start(state: AdventureState, mode: String, attempt_id: String, ruleset: String,
		rules: Variant, configuration: Variant, parent: Dictionary) -> Dictionary:
	var record: Dictionary = {"schema": 1, "coverage": COVERAGE, "mode": mode, "event": "start",
		"attempt_id": attempt_id, "ruleset_id": ruleset, "ruleset_digest": digest(rules),
		"start_commit_id": str(parent.get("commit_id", "")), "start_digest": str(parent.get("digest", "")),
		"config_digest": digest(configuration), "result": "", "elapsed_ms": 0} # 固定平面字段适配有界证据域。
	return _seal(record, state)

## 从 [param opening] 派生 [param result]、[param elapsed_ms] 的结算材料，关联 [param state] 当下来源。
static func finish(opening: Dictionary, state: AdventureState, result: String, elapsed_ms: int) -> Dictionary:
	if opening.is_empty() or elapsed_ms < 0:
		return {}
	var record: Dictionary = opening.duplicate(true) # 不修改已保存的开局记录。
	record["event"] = "finish"
	record["result"] = result
	record["elapsed_ms"] = elapsed_ms
	return _seal(record, state)

## 从 [param state] 的有界材料中寻找 [param mode] 的 [param attempt_id]；过期记录保持未知。
static func opening(state: AdventureState, mode: String, attempt_id: String) -> Dictionary:
	for index: int in range(state.integrity.challenge_evidence.size() - 1, -1, -1): # 最近记录优先。
		var record: Dictionary = state.integrity.challenge_evidence[index] # 只读已提交的纯值记录。
		if record.get("event") == "start" and record.get("mode") == mode and record.get("attempt_id") == attempt_id:
			return record.duplicate(true)
	return {}

## 对 [param record] 加入 [param state] 的已知辅助来源摘要并重新封装，不构成签名。
static func _seal(record: Dictionary, state: AdventureState) -> Dictionary:
	var reasons: Array[String] = state.integrity.assistance_reasons.duplicate() # 排序与插入顺序无关。
	reasons.sort()
	record["assisted"] = not reasons.is_empty()
	record["assistance_digest"] = digest(reasons)
	record.erase("evidence_digest")
	record["evidence_digest"] = digest(record)
	return record

## 提取 [param value] 已加载配置的存储属性；[param depth] 限制循环与异常深度。
## 原生纹理、音频等只记类型和路径，不读像素或遍历大型资产；摘要范围由 COVERAGE 声明。
static func configuration(value: Variant, depth: int = 0) -> Variant:
	if depth > 20:
		return {"omitted": "depth"}
	if value == null or value is bool or value is int or value is float or value is String:
		return value
	if value is StringName:
		return str(value)
	if value is Array:
		var rows: Array = [] # 遵守规则中的数组顺序。
		for entry: Variant in value: # 子资源只转换一次，不加载新资源。
			rows.append(configuration(entry, depth + 1))
		return rows
	if value is Dictionary:
		var fields: Dictionary = {} # 最终 JSON 对键排序，枚举顺序不影响摘要。
		for key: Variant in value: # 规则字典中的 StringName 转为稳定文本键。
			fields[str(key)] = configuration(value[key], depth + 1)
		return fields
	if value is Resource:
		var script: Script = value.get_script() # 原生资源只记引用，不抓取图像或音频数据。
		if script == null:
			return {"class": value.get_class(), "path": value.resource_path}
		var fields: Dictionary = {"script": script.resource_path} # 包含脚本身份，不包含运行时实例 ID。
		for property: Dictionary in value.get_property_list(): # 仅获取引擎标记的存储属性。
			var name: String = str(property.name) # 丢弃引擎自身的 Resource 元信息。
			if (int(property.usage) & PROPERTY_USAGE_STORAGE) == 0 or name in ["script", "resource_name", "resource_local_to_scene"]:
				continue
			fields[name] = configuration(value.get(name), depth + 1)
		return fields
	return {"type": type_string(typeof(value)), "value": var_to_str(value)}

## 以 [param state] 的真实卡片和 [param uids] 构造出战材料，缺失卡不会伪造为有效装配。
static func card_configuration(state: AdventureState, uids: Array[String]) -> Dictionary:
	var cards: Array[Dictionary] = [] # 与玩家确认顺序一致的纯值卡片。
	for uid: String in uids: # 只读现有权威库存。
		if state.cards.has(uid):
			cards.append(state.cards[uid].save_snapshot())
	return {"cards": cards, "equipment": state.equipment.to_dict(), "skills": state.character_skills.to_dict()}
