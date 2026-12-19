## 按当前章节选择同一剧情身份的资源。资源内容与解锁条件独立，不通过延迟旧对白倒叙主线。
extends RefCounted

const Progress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
const ROOT := "res://resources/adventure/story/"
const SHOP_EARLY := "res://resources/adventure/dave_shop_unlock.tres"
const SHOP_LATE := ROOT + "shop_dave_late.tres"

static func path_for(state: AdventureState, step: String) -> String:
	if step == "shop_dave":
		# 晚领奖或历史大陆探索时，不再声称玩家从未见过埃德加。
		return SHOP_LATE if Progress.temple_doctor_defeated(state) or AdventureStageCatalog.has_wonderland_progress(state) else SHOP_EARLY
	return ROOT + step + ".tres"

static func resolve(state: AdventureState, step: String) -> CrazyDaveDialogResource:
	return load(path_for(state, step)) as CrazyDaveDialogResource
