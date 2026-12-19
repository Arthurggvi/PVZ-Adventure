## v3 合法构筑升级至固定节奏能力契约。返回明确保留/退回的身份，不修改输入。
extends RefCounted

static func parts(record: Dictionary,catalog: RiftAffixCatalog)->Array[Dictionary]:
	var result: Array[Dictionary]=RiftEventComposite.parts(str(record.id))
	for item: Dictionary in result:
		if not catalog.valid_book(item):
			return []
	return result

static func plan(catalog: RiftAffixCatalog,previous: Array)->Dictionary:
	var keep: Array[Dictionary]=[]
	var returned: Array[Dictionary]=[]
	for record: Dictionary in previous:
		var id: Dictionary={"id":record.id,"quality":record.quality}
		var blocked: bool=false
		for key: String in RiftAffixCatalog.Magazine.FULL_BLOCKED:
			blocked=blocked or record.effects.has(key)
		if not blocked:
			keep.append(id)
			continue
		if record.effects.has("mag_full"):
			var members: Array[Dictionary]=parts(id,catalog)
			if members.is_empty():
				return {}
			keep.append({"id":"magazine_full","quality":0})
			for item: Dictionary in members:
				if item.id!="magazine_full":
					returned.append(item)
		else:
			if not catalog.valid_book(id):
				return {}
			returned.append(id)
	return {"keep":keep,"returned":returned}
