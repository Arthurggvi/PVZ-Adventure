## 装备提示只解释真实背包与已提交的装配，不自动领取或装备。
extends "res://scripts/adventure/tutorial/journey_context_guide.gd"

## [param host] 的 [param rows] 有实际装备时才介绍按钮，空背包不制造不存在的目标。
func inventory(host: Control, rows: Array[Dictionary]) -> void:
	if rows.is_empty() or _step == "guide_outfit":
		return
	present(host, "guide_equipment", Global.localization.revision_text("ui.guide.journey_player_guide.inventory", "选中装备，再点“装备”。限时装备从领取起计时。"))

## [param state] 实际装上 [param uid] 后才在 [param host] 解释技能切换；预览和保存失败不触发。
func equipped(host: Control, state: AdventureState, uid: String) -> void:
	if state == null or not state.equipment.equipped.values().has(uid):
		return
	var item: EquipmentDefinition = EquipmentCatalog.definition(state.equipment.owned.get(uid, "")) # 用同一装备目录识别时装。
	if item != null and item.slot == EquipmentDefinition.Slot.OUTFIT:
		present(host, "guide_outfit", Global.localization.revision_text("ui.guide.journey_player_guide.equipped", "时装已换上，出战技能随角色切换。可在技能栏查看。"))
