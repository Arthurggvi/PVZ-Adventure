## 每日试炼轻量界面构件。复用原生主题和物品名称，不拥有任何业务数据。
extends RefCounted
class_name DailyTrialUI

## 原生背包植物名称解析。
const InventoryData = preload("res://scripts/adventure/ui/inventory_data.gd")
## [param value] 文本，[param pixels] 字号；可自动换行的居中标签。
static func label(value: String, pixels: int) -> Label:
	var result := Label.new() # 原生主题字体。
	result.text = value
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.add_theme_font_size_override("font_size", pixels)
	return result

## [param value] 按钮文案；统一触控高度。
static func button(value: String) -> Button:
	var result := Button.new() # 不另建主题和输入规则。
	result.text = value
	result.custom_minimum_size.y = 48
	result.add_theme_font_size_override("font_size", 23)
	return result

## 为 [param host] 创建原生结算面板，返回纵向内容容器。
static func panel(host: Node) -> VBoxContainer:
	var cover := ColorRect.new() # 全屏输入遮罩及原生主题背景。
	cover.color = Color(0.025, 0.045, 0.065, 0.94)
	host.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new() # 适配横屏逻辑视口。
	cover.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new() # 原生界面边框。
	frame.theme = load("res://data/PVZ_theme.tres") as Theme
	frame.custom_minimum_size = Vector2(590, 0)
	center.add_child(frame)
	var margin := MarginContainer.new() # 统一边距。
	for edge: String in ["left", "top", "right", "bottom"]: # 四边内边距。
		margin.add_theme_constant_override("margin_" + edge, 22)
	frame.add_child(margin)
	var stack := VBoxContainer.new() # 标题、情报、奖励、操作。
	stack.add_theme_constant_override("separation", 12)
	margin.add_child(stack)
	return stack

## [param offer] 为实际冻结奖励，按阶展示四本具体技能书。
static func reward_text(offer: Dictionary) -> String:
	if offer.is_empty():
		return ""
	var lines: PackedStringArray = [Global.localization.revision_text("ui.daily_trial.daily_trial_ui.reward_text", "金币 ×%d") % int(offer.coins)] # 精确显示冻结金额。
	for row: Dictionary in DailyTrialRewards.material_rewards(offer): # 与实际发放使用同一清单。
		var item: Dictionary = ItemRegistry.get_item_definition(str(row.id)) # 原生道具名称。
		lines.append("%s ×%d" % [DailyTrialDisplayText.item_name(str(row.id), str(item.get("name", row.id))), int(row.count)])
	lines.append(Global.localization.revision_text("ui.daily_trial.daily_trial_ui.reward_text", "%s · 四阶转职书各一本") % InventoryData.plant_name(int(offer.plant)))
	for id: String in offer.books: # 实际技能书，不能展示不存在的通用书。
		var item: Dictionary = ItemRegistry.get_item_definition(id) # 真实背包目录。
		lines.append(DailyTrialDisplayText.item_name(id, str(item.get("name", id))))
	return "\n".join(lines)
