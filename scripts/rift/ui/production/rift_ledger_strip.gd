## 每日与累计账本的只读视觉组件。只消费仓库返回的摘要，不拥有计分逻辑。
extends HBoxContainer
class_name RiftLedgerStrip

## [param ledger] 已校验的分页摘要；不显示虚假的默认效率。
func setup(ledger: Dictionary) -> void:
	if ledger.is_empty():
		RiftUiStyle.label(self,Global.localization.revision_text("ui.rift.ui.production.rift_ledger_strip.setup", "暂无法读取历练账本。"),23)
		return
	var efficiency: float=float(ledger.efficiency)
	_metric("下局奖励效率","%.1f%%"%(efficiency*100.0),Color("a9d39e") if efficiency>=0.8 else Color("e4b675"))
	_metric("今日已结算","%d 局"%int(ledger.daily_runs),RiftUiStyle.GOLD)
	_metric("累计对局","%d 局"%int(ledger.total_runs),RiftUiStyle.CREAM)
	_metric("累计已结算耗时",RiftSettlementPanel.duration(int(ledger.total_ms)),RiftUiStyle.CREAM)

## [param title] 指标名称，[param value] 真实数值，[param accent] 强调色。
func _metric(title: String,value: String,accent: Color) -> void:
	var panel:=PanelContainer.new()
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel",RiftUiStyle.style(Color("30251e"),Color("836d4c"),10))
	add_child(panel)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",3)
	panel.add_child(column)
	RiftUiStyle.label(column,title,21)
	RiftUiStyle.label(column,value,33,accent)
