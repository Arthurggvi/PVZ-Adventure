## 仅翻译已公开的事件投影；不读取隐藏奖励、概率、分支或写入旅程状态。
extends RefCounted

## 同 ID 的事件可能有不同目录版本，文本版本不相同则拒绝复用旧译文。
static func field(id: String, key: String, source: String) -> String:
	return Global.localization.revision_text("rift.event.%s.%s" % [id, key], source)

## [param view] 由正式公开视图生成；只对文案字段创建独立副本。
static func project(id: String, view: Dictionary) -> Dictionary:
	if view.is_empty() or Global.localization.get_locale() == "zh_CN":
		return view
	var result: Dictionary = view.duplicate(true)
	for key: String in ["name", "story"]:
		if result.has(key):
			result[key] = field(id, key, str(result[key]))
	if result.has("clue"):
		result.clue = clue(str(result.clue))
	for choice: Dictionary in result.get("choices", []):
		choice.label = field(id, "choice.%s.label" % str(choice.id), str(choice.label))
	return result

## 事件 UI 的唯一查询入口，仍由原有 Flow 决定何时可以公开哪些字段。
static func view(state: RiftRunState) -> Dictionary:
	var public: Dictionary = RiftEventFlow.view(state)
	return project(str(state.data.get("event", {}).get("id", "")), public)

## 只解析已公开的谜题句子。视觉钟表仍使用原始观察拆分，翻译后不再作为解析输入。
static func clue(source: String) -> String:
	if Global.localization.get_locale() == "zh_CN" or source.is_empty():
		return source
	var result := PackedStringArray()
	for line: String in source.split("\n", false):
		if line.contains("门："):
			result.append(Global.localization.text("rift.puzzle.clock.line", "%s：%s") % [clock_title(line), clock_observation(line)])
		elif line.contains("箱："):
			var name: String = line.get_slice("箱：", 0)
			var observation: String = line.get_slice("箱：", 1)
			var negative: bool = observation.begins_with("宝物不在")
			var prefix: String = "宝物不在" if negative else "宝物在"
			if observation.begins_with(prefix) and observation.ends_with("箱。"):
				var other: String = observation.trim_prefix(prefix).trim_suffix("箱。")
				var template: String = Global.localization.text("rift.puzzle.box.not_in", "%s箱：宝物不在%s箱。") if negative else Global.localization.text("rift.puzzle.box.in", "%s箱：宝物在%s箱。")
				result.append(template % [name, other])
			else:
				result.append(line)
		else:
			result.append(line)
	return "\n".join(result)

static func clock_title(source: String) -> String:
	return Global.localization.text("rift.puzzle.clock.door", "%s门") % source.get_slice("门", 0)

static func clock_observation(source: String) -> String:
	var observation: String = source.get_slice("：", 1)
	return Global.localization.revision_text("rift.puzzle.clock.observation", observation)

## 只在揭晓后翻译冻结的叙事，不更改回执、随机分支或持久化格式。
static func receipt_story(id: String, source: String) -> String:
	return field(id, "receipt.story", source)

static func selection_title(id: String) -> String:
	return Global.localization.revision_text("rift.event.selection.%s" % id, str(RiftEventSelection.TITLES.get(id, "")))

const EFFECT_NAMES := {"slow":"寒冷","fire":"火焰","armor":"破甲","butter":"黄油","chain":"连锁","slime":"黏液","parasite":"寄生","sunder":"裂甲","seed":"易燃","leech":"吸血","push":"击退"}

static func effect_name(id: String) -> String:
	return Global.localization.revision_text("rift.event.effect.%s" % id, str(EFFECT_NAMES.get(id, id)))

static func strategy_name(id: String) -> String:
	return Global.localization.revision_text("rift.strategy.%s.name" % id, RiftFireStrategy.label(id))

## 试炼标签在调用者按原始结构取出标题或完整名称后解析。
static func trial_label(id: String, source: String) -> String:
	return Global.localization.revision_text("rift.trial.%s.label" % id, source)

## 资源名称与旧档解析前缀分离；不会将译文用于旧回执判定。
const RESOURCE_NAMES := {"sun":"阳光","life":"生命","capacity":"容量","income":"额外阳光","loan":"还款"}

static func resource_name(id: String) -> String:
	return Global.localization.revision_text("rift.event.outcome.resource.%s" % id, str(RESOURCE_NAMES.get(id, "")))

static func legacy_resource(source: String) -> String:
	return Global.localization.revision_text("rift.event.legacy.resource", source)
