## 只在原生气泡显示时解析已登记资源的语句；不复制或修改剧情资源和演出时序。
extends RefCounted
class_name DialogueDisplayText

static func line(dialogue: CrazyDaveDialogResource, detail: CrazyDaveDialogDetailResource) -> String:
	if dialogue == null or not dialogue.resource_path.begins_with("res://"):
		return detail.text
	var index: int = dialogue.dialog_detail_list.find(detail)
	var group := "line"
	if index < 0:
		index = dialogue.dialog_detail_long_time_idle_list.find(detail)
		group = "idle"
	if index < 0:
		return detail.text
	var identity: String = dialogue.resource_path.trim_prefix("res://").trim_suffix(".tres").replace("/", ".")
	return Global.localization.revision_text("dialogue.dave.%s.%s.%d" % [identity, group, index], detail.text)
