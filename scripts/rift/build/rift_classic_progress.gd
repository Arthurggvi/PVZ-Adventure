## 持久卡实例的跨房间计数校验；移除/洗炼词条后清理失去的进度。
extends RefCounted
class_name RiftClassicProgress

## 只有这两个永久身份允许保存三次胜利计数。
const IDS: Array[String]=["classic_veteran","classic_treasure"]

## [param raw] 保存进度，[param records] 已解析永久词条，[param replacing] 当前是否合法替换词条。
## 返回规范字典，非法拒绝；替换时失去对应词条的进度被撤销。
static func normalize(raw: Variant,records: Array,replacing: bool) -> Variant:
	if not raw is Dictionary:
		return null
	var result: Dictionary={}
	var installed: Dictionary={}
	for record: Dictionary in records:
		installed[str(record.id)]=true
	for id: Variant in raw:
		if not id is String or not id in IDS or not PlantCardInstance.is_positive_integer(raw[id]) or int(raw[id])>=3:
			return null
		if installed.has(id):
			result[id]=int(raw[id])
		elif not replacing:
			return null
	return result
