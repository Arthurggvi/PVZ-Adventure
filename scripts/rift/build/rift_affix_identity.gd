## 已解析词条的统一身份账本。永久校验、继承与槽位刻印共用成员冲突规则。
extends RefCounted

const Magazine=preload("res://scripts/rift/build/rift_magazine_rules.gd")

## 复合魔典占用自身及全部内部书目的身份；书目仍保持完整，不拆分存档或品质。
static func members(id: String) -> Array[String]:
	var result: Array[String]=[id]
	if id.begins_with(RiftEventComposite.PREFIX):
		for part: Dictionary in RiftEventComposite.parts(id):
			result.append(str(part.id))
	return result

## 原子申请整本书的身份；失败不污染已接受成员。
static func claim(seen: Dictionary,id: String) -> bool:
	var keys: Array[String]=members(id)
	for key: String in keys:
		if seen.has(key):
			return false
	for key: String in keys:
		seen[key]=true
	return true

## [param own] 与 [param incoming] 均来自已验证的目录记录。
## 受体原书优先；仅同一外层身份可取更高品质。部分重叠的复合书整体休眠。
## 不改变已合法的不同书目叠加规则，不创建虚构的复合成员记录。
static func merge(own: Array,incoming: Array) -> Array:
	var result: Array=own.duplicate(true)
	var seen: Dictionary={}
	var positions: Dictionary={}
	for index: int in result.size():
		var id: String=str(result[index].id)
		claim(seen,id)
		positions[id]=index
	for record: Dictionary in incoming:
		var id: String=str(record.id)
		if positions.has(id):
			var index: int=int(positions[id])
			if int(record.quality)>int(result[index].quality):
				var replacement: Array=result.duplicate()
				replacement[index]=record
				if _compatible(replacement):
					result[index]=record.duplicate(true)
			continue
		var candidate: Dictionary=seen.duplicate()
		if not claim(candidate,id):
			continue
		var combined: Array=result.duplicate()
		combined.append(record)
		if not _compatible(combined):
			continue
		seen=candidate
		positions[id]=result.size()
		result.append(record.duplicate(true))
	return result

## 两组已解析记录合并时，模式冲突与目录一致；其余受体槽数/策略由基座继承最终复核。
static func _compatible(records: Array) -> bool:
	var effects: Dictionary={}
	for record: Dictionary in records:
		effects.merge(record.effects,true)
	return Magazine.compatible(effects)
