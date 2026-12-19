## 任务显示文案与旧目录缓存键分离，不迁移任务记录或折叠状态。
extends RefCounted

## [param source] 是旧目录仍使用的中文分组键。
static func group_id(source: String) -> String:
	var index: int = AdventureQuestCatalog.GROUPS.find(source)
	return AdventureQuestCatalog.GROUP_IDS[index] if index >= 0 else source

## [param source] 保留旧中文分组原文，语言不参与目录分组、折叠或图标选择。
static func group_caption(source: String) -> String:
	return Global.localization.text("quest.group.%s" % group_id(source), source)

## 所有地区共用 [param source] 的分类标题；保留活动信旧调用的 [param _letter] 位置。
static func group_detail(source: String, _letter: bool = false) -> String:
	return group_caption(source)
